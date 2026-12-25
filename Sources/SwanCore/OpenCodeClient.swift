// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Connects to the OpenCode service already running on this Mac (its v2 API). OpenCode writes its
//          address and password to a private state file on each start; they are read fresh for every call, never
//          stored or shown, and only sent to this Mac. If the service is off, `opencode service start` starts it.
// SRP/DRY check: Pass - OpenCode only; direct model servers are LocalModels.swift.
import Foundation

public struct PermissionAsk: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    /// The session that asked, which may be a helper agent's rather than the chat's own.
    public let sessionID: String
    public let action: String
    public let resources: [String]
    public let message: String?
}

public struct OpenCodeAgent: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    let mode: String
    let hidden: Bool
}

/// Everything OpenCode has written since one prompt.
public struct OpenCodeTurn: Sendable {
    public let replies: [ChatMessage]
    /// True once OpenCode has recorded that it finished with this prompt.
    public let finished: Bool
    public let failure: String?
}

public struct OpenCodeClient: Sendable {
    public init() {}

    public func models() async throws -> [ModelChoice] {
        struct Model: Decodable {
            struct Cost: Decodable { let input: Double; let output: Double }
            let id: String, providerID: String, name: String
            let enabled: Bool
            let cost: [Cost]
        }
        let providers: Envelope<[Provider]> = try await get("/api/provider")
        let names = Dictionary(providers.data.map { ($0.id, $0.name ?? $0.id) }, uniquingKeysWith: { first, _ in first })
        let models: Envelope<[Model]> = try await get("/api/model")
        return models.data.filter(\.enabled).map { model in
            ModelChoice(route: .openCode(provider: model.providerID), model: model.id, name: model.name,
                        source: names[model.providerID] ?? model.providerID,
                        costsMoney: model.cost.contains { $0.input > 0 || $0.output > 0 })
        }
    }

    /// The agents a person can choose between, such as Plan (looks only) and Build (can change files).
    public func agents() async throws -> [OpenCodeAgent] {
        let reply: Envelope<[OpenCodeAgent]> = try await get("/api/agent")
        return reply.data.filter { !$0.hidden && $0.mode != "subagent" }
    }

    public func createSession(title: String, model: ModelChoice, agent: String, folder: URL) async throws -> String {
        struct Created: Decodable { let id: String }
        let reply: Envelope<Created> = try await send("POST", "/api/session", [
            "title": title, "agent": agent, "model": try Self.reference(model), "location": ["directory": folder.path],
        ])
        return reply.data.id
    }

    public func use(model: ModelChoice, agent: String, in session: String) async throws {
        try await post("/api/session/\(session)/model", ["model": try Self.reference(model)])
        try await post("/api/session/\(session)/agent", ["agent": agent])
    }

    public func prompt(_ text: String, pictures: [ChatPicture] = [], in session: String) async throws -> String {
        struct Queued: Decodable { let id: String }
        var body: [String: Any] = ["text": text]
        if !pictures.isEmpty {
            // As data and not as a file address, so OpenCode never has to ask to read the app's own folder.
            body["files"] = try pictures.map { picture in
                guard let address = picture.address() else { throw EngineError(message: "\(picture.name) is no longer on this Mac.") }
                return ["uri": address, "name": picture.name]
            }
        }
        let reply: Envelope<Queued> = try await send("POST", "/api/session/\(session)/prompt", body)
        return reply.data.id
    }

    /// Every session working right now.
    public func running() async throws -> Set<String> {
        struct Status: Decodable {}
        let reply: Envelope<[String: Status]> = try await get("/api/session/active")
        return Set(reply.data.keys)
    }

    /// Helper agents work in sessions of their own under the chat's session.
    public func children(of session: String) async throws -> [String] {
        struct Child: Decodable { let id: String }
        let reply: Envelope<[Child]> = try await get("/api/session?parentID=\(session)")
        return reply.data.map(\.id)
    }

    /// What has happened since the given prompt.
    public func turn(in session: String, after prompt: String) async throws -> OpenCodeTurn {
        // Newest first, page by page, until the prompt turns up. If it never does, OpenCode has only queued it, and
        // anything found belongs to an earlier prompt.
        var recent: [Message] = []
        var path = "/api/session/\(session)/message?order=desc&limit=100"
        while true {
            let page: Page = try await get(path)
            if let end = page.data.firstIndex(where: { $0.id == prompt }) {
                recent += page.data[..<end]
                break
            }
            recent += page.data
            guard let next = page.cursor.next, !page.data.isEmpty,
                  let cursor = next.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
                return OpenCodeTurn(replies: [], finished: false, failure: nil)
            }
            path = "/api/session/\(session)/message?limit=100&cursor=\(cursor)"
        }
        let idle = recent.first { $0.type == "idle" }
        let failure: String? = switch idle?.outcome {
        case "failed": idle?.error?.message ?? "OpenCode could not finish."
        case "interrupted": "OpenCode was interrupted."
        default: nil
        }
        return OpenCodeTurn(replies: Self.replies(recent.reversed()), finished: idle != nil, failure: failure)
    }

    private static func replies(_ messages: [Message]) -> [ChatMessage] {
        messages.filter { $0.type == "assistant" }.map { message in
            let parts = message.content ?? []
            func joined(_ type: String) -> String { parts.filter { $0.type == type }.compactMap(\.text).joined(separator: "\n\n") }
            return ChatMessage(id: message.id, role: .assistant, text: joined("text"), reasoning: joined("reasoning"),
                               tools: parts.filter { $0.type == "tool" }
                                   .map { "\($0.name ?? "tool") (\($0.state?.status ?? "running"))" },
                               problem: message.error?.message)
        }
    }

    /// Returns false when nothing was running to stop.
    public func interrupt(_ session: String) async throws -> Bool {
        struct Result: Decodable { let interrupted: Bool }
        let data = try await call("POST", "/api/session/\(session)/interrupt", Data("{}".utf8))
        return try JSONDecoder().decode(Result.self, from: data).interrupted
    }

    /// True when OpenCode is showing a question form, which only OpenCode itself can answer.
    public func isAsking(in session: String) async throws -> Bool {
        struct Form: Decodable {}
        let reply: Envelope<[Form]> = try await get("/api/session/\(session)/form")
        return !reply.data.isEmpty
    }

    public func permissions(in session: String) async throws -> [PermissionAsk] {
        let reply: Envelope<[PermissionAsk]> = try await get("/api/session/\(session)/permission")
        return reply.data
    }

    /// Allows one action once, or refuses it. "Always" is deliberately not offered here.
    public func answer(_ ask: PermissionAsk, allow: Bool) async throws {
        try await post("/api/session/\(ask.sessionID)/permission/\(ask.id)/reply", ["decision": allow ? "once" : "reject"])
    }

    // MARK: Plumbing

    private struct Envelope<T: Decodable>: Decodable { let data: T }
    private struct Page: Decodable {
        struct Cursor: Decodable { let next: String? }
        let data: [Message]
        let cursor: Cursor
    }
    private struct Provider: Decodable { let id: String; let name: String? }
    private struct Message: Decodable {
        struct Part: Decodable {
            struct State: Decodable { let status: String? }
            let type: String
            let text: String?, name: String?
            let state: State?
        }
        struct Problem: Decodable { let message: String }
        let id: String, type: String
        let content: [Part]?
        let error: Problem?
        let outcome: String?
    }
    private struct Service: Decodable { let url: URL; let password: String }

    private static func reference(_ model: ModelChoice) throws -> [String: String] {
        guard case .openCode(let provider) = model.route else { throw EngineError(message: "That is not an OpenCode model.") }
        return ["id": model.model, "providerID": provider]
    }

    private func service() throws -> Service {
        let file = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/state/opencode/service.json")
        guard let data = try? Data(contentsOf: file), let service = try? JSONDecoder().decode(Service.self, from: data),
              ["127.0.0.1", "localhost"].contains(service.url.host() ?? "") else {
            throw EngineError(message: Self.missing)
        }
        return service
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: await call("GET", path, nil))
    }

    private func send<T: Decodable>(_ method: String, _ path: String, _ body: [String: Any]) async throws -> T {
        try JSONDecoder().decode(T.self, from: await call(method, path, JSONSerialization.data(withJSONObject: body)))
    }

    private func post(_ path: String, _ body: [String: Any]) async throws {
        _ = try await call("POST", path, JSONSerialization.data(withJSONObject: body))
    }

    private func call(_ method: String, _ path: String, _ body: Data?) async throws -> Data {
        let service = try service()
        guard let url = URL(string: path, relativeTo: service.url) else { throw EngineError(message: "Bad OpenCode address.") }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let login = Data("opencode:\(service.password)".utf8).base64EncodedString()
        request.setValue("Basic \(login)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await HTTP.session.data(for: request, delegate: NoRedirects())
            try HTTP.check(response, body: data)
            return data
        } catch let error as URLError where error.code == .cannotConnectToHost {
            throw EngineError(message: Self.missing)
        }
    }

    private static let missing = "OpenCode was not found or is not running. Local model servers still work; the README says how to add one."
}
