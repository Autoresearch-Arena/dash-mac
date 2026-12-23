// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: Talks directly to model servers on your own machines (LM Studio, Ollama, llama.cpp, vLLM and
//          anything else that speaks the common OpenAI-style chat format). The list is LM Studio on this Mac,
//          the servers added in the app, and any in OpenCode's settings file. Only private network addresses,
//          .local names and Tailscale names are used.
// SRP/DRY check: Pass - LM Studio's loading is LMStudio.swift; OpenCode's own API is OpenCodeClient.swift.
import Foundation

public struct LocalServer: Sendable, Hashable {
    public enum Origin: Sendable, Hashable { case thisMac, saved, openCode }
    public let name: String
    public let url: URL
    /// Only ever sent back to this same server.
    let key: String?
    public let origin: Origin
    /// The models OpenCode's settings name for this server. Kept because one address can stand in front of several
    /// machines and list models it does not pass on. Empty when the server's own list is the one to use.
    var named: [Named] = []
    struct Named: Sendable, Hashable { let id, name: String }

    func request(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        return request
    }
}

public struct LocalModels: Sendable {
    public init() {}

    private struct Settings: Decodable {
        struct Provider: Decodable {
            struct Options: Decodable { let baseURL: String?; let apiKey: String? }
            struct Model: Decodable { let modelID, name: String? }
            let name: String?
            let settings: Options?
            let models: [String: Model]?
        }
        let providers: [String: Provider]?
    }

    public func servers() -> [LocalServer] {
        let here = LMStudio.here
        var found = [LocalServer(name: "LM Studio on this Mac", url: here, key: ServerList.key(for: here), origin: .thisMac)]
        found += ServerList.saved.map { LocalServer(name: $0.name, url: $0.url, key: ServerList.key(for: $0.url), origin: .saved) }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/opencode")
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true   // the file has comments in it
        for file in ["opencode.jsonc", "opencode.json"] {
            guard let data = try? Data(contentsOf: folder.appending(path: file)),
                  let settings = try? decoder.decode(Settings.self, from: data) else { continue }
            for (id, provider) in (settings.providers ?? [:]).sorted(by: { $0.key < $1.key }) {
                guard let text = provider.settings?.baseURL, let url = URL(string: text), Self.isPrivate(url) else { continue }
                let named = (provider.models ?? [:]).map { LocalServer.Named(id: $1.modelID ?? $0, name: $1.name ?? $0) }
                found.append(LocalServer(name: provider.name ?? id, url: url, key: provider.settings?.apiKey, origin: .openCode,
                                         named: named.sorted { $0.name < $1.name }))
            }
        }
        // One entry per address. The first name wins, but a key given only in OpenCode's settings still counts.
        return found.reduce(into: []) { list, server in
            guard let index = list.firstIndex(where: { $0.url == server.url }) else { return list.append(server) }
            let first = list[index]
            if first.key == nil { list[index] = LocalServer(name: first.name, url: first.url, key: server.key, origin: first.origin) }
        }
    }

    static func isPrivate(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        if host == "localhost" || host.hasSuffix(".local") || host.hasSuffix(".ts.net") { return true }
        // A name with no dot, such as "box", is looked up on your own network or Tailscale. The letter keeps out a
        // public address written as one number.
        if !host.contains("."), !host.contains(":"), host.first?.isLetter == true { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        guard parts.count == 4, host.split(separator: ".").count == 4 else { return false }
        switch (parts[0], parts[1]) {
        case (127, _), (10, _), (192, 168), (172, 16...31), (100, 64...127): return true   // the last is Tailscale
        default: return false
        }
    }

    /// Asks every server at once; one that is switched off is simply left out.
    public func models() async -> [ModelChoice] {
        await withTaskGroup(of: [ModelChoice].self) { group in
            for server in servers() { group.addTask { (try? await list(server)) ?? [] } }
            return await group.reduce(into: []) { $0 += $1 }
        }
        .sorted { ($0.source, $0.name) < ($1.source, $1.name) }
    }

    /// True when a model server is there, even if it wants a key first.
    func answers(_ server: LocalServer) async -> Bool {
        guard let (data, response) = try? await HTTP.session.data(for: request(server, "models", timeout: 3), delegate: NoRedirects()) else { return false }
        struct Reply: Decodable { struct Item: Decodable { let id: String }; let data: [Item]? }   // Ollama sends null when empty
        let code = (response as? HTTPURLResponse)?.statusCode
        return code == 401 ? (try? JSONDecoder().decode(Failure.self, from: data)) != nil || (try? JSONDecoder().decode(PlainFailure.self, from: data)) != nil
            : code == 200 && (try? JSONDecoder().decode(Reply.self, from: data)) != nil
    }


    public func list(_ server: LocalServer) async throws -> [ModelChoice] {
        struct Reply: Decodable { struct Item: Decodable { let id: String }; let data: [Item]? }   // Ollama sends null when empty
        let (data, response) = try await HTTP.session.data(for: request(server, "models", timeout: 5), delegate: NoRedirects())
        try HTTP.check(response, body: data)
        guard server.named.isEmpty else {
            return server.named.map { ModelChoice(route: .local(server: server.url), model: $0.id, name: $0.name, source: server.name, costsMoney: false) }
        }
        return (try JSONDecoder().decode(Reply.self, from: data).data ?? [])
            .filter { !$0.id.localizedCaseInsensitiveContains("embed") }   // these cannot chat
            .map { ModelChoice(route: .local(server: server.url), model: $0.id, name: $0.id,
                               source: server.name, costsMoney: false) }
    }

    public struct Piece: Sendable {
        public let text: String
        public let reasoning: String
        /// True when the server says the reply is complete.
        let last: Bool
    }

    /// Sends the whole conversation and yields the reply as it is written.
    public func reply(from model: ModelChoice, to messages: [ChatMessage]) -> AsyncThrowingStream<Piece, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard case .local(let url) = model.route, let server = servers().first(where: { $0.url == url }) else {
                        throw EngineError(message: "That model's server is no longer in your list. Look under Models.")
                    }
                    // Large models on a cold server can think for minutes before the first word.
                    var request = request(server, "chat/completions", timeout: 600)
                    request.httpMethod = "POST"
                    request.httpBody = try JSONEncoder().encode(Ask(model: model.model, messages: Self.turns(messages)))
                    let (bytes, response) = try await HTTP.session.bytes(for: request, delegate: NoRedirects())
                    if let code = (response as? HTTPURLResponse)?.statusCode, code >= 300 {
                        var body = Data()
                        for try await byte in bytes { body.append(byte); if body.count > 400 { break } }
                        try HTTP.check(response, body: body)
                    }
                    var lines = LineCollector()
                    var (answered, complete) = (false, false)
                    func take(_ line: Data?) throws {
                        guard let line, let piece = try Self.piece(line) else { return }
                        answered = answered || !piece.text.isEmpty || !piece.reasoning.isEmpty
                        complete = complete || piece.last
                        continuation.yield(piece)
                    }
                    for try await byte in bytes { try take(lines.add(byte)) }
                    try take(lines.finish())
                    guard answered else { throw EngineError(message: "The server sent an empty reply.") }
                    // A server that crashes mid-reply just closes the line, which is not an error by itself.
                    guard complete else { throw EngineError(message: "The connection closed before the reply was finished.") }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// One line of the stream; nil for blank lines, keep-alives and usage.
    static func piece(_ line: Data) throws -> Piece? {
        let marker = Data("data:".utf8)
        guard line.starts(with: marker) else { return nil }
        let payload = Data(line.dropFirst(marker.count))
        if let failed = try? JSONDecoder().decode(Failure.self, from: payload) { throw EngineError(message: failed.error.message) }
        if let failed = try? JSONDecoder().decode(PlainFailure.self, from: payload) { throw EngineError(message: failed.error) }
        if String(decoding: payload, as: UTF8.self).trimmingCharacters(in: .whitespaces) == "[DONE]" {
            return Piece(text: "", reasoning: "", last: true)
        }
        guard let choice = (try? JSONDecoder().decode(Chunk.self, from: payload))?.choices.first else { return nil }
        return Piece(text: choice.delta?.content ?? "",
                     reasoning: choice.delta?.reasoning_content ?? choice.delta?.reasoning ?? "",
                     last: choice.finish_reason != nil)
    }

    /// The conversation as alternating turns. Some models refuse two messages in a row from the same side, which
    /// is what a stopped or failed reply leaves behind.
    static func turns(_ messages: [ChatMessage]) -> [Ask.Message] {
        messages.filter { !$0.text.isEmpty }.reduce(into: []) { turns, message in
            if let last = turns.last, last.role == message.role.rawValue {
                turns[turns.count - 1] = .init(role: last.role, content: last.content + "\n\n" + message.text)
            } else {
                turns.append(.init(role: message.role.rawValue, content: message.text))
            }
        }
    }

    struct Ask: Encodable {
        struct Message: Encodable, Equatable { let role: String; let content: String }
        let model: String
        let messages: [Message]
        let stream = true
    }
    private struct Chunk: Decodable {
        struct Choice: Decodable { let delta: Delta?; let finish_reason: String? }
        // Servers disagree on the name of the thinking field, so both are read.
        struct Delta: Decodable { let content: String?; let reasoning_content: String?; let reasoning: String? }
        let choices: [Choice]
    }
    private struct Failure: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
    private struct PlainFailure: Decodable { let error: String }

    private func request(_ server: LocalServer, _ path: String, timeout: TimeInterval) -> URLRequest {
        server.request(server.url.appending(path: path), timeout: timeout)
    }
}
