// Author: Claude Opus 5.6 Low
// Date: 23-December-2026
// PURPOSE: LM Studio's own interface (version 0.4 and later): what is downloaded, what is loaded, load and
//          unload. Works for LM Studio on this Mac and on any other machine in the server list. Also starts the
//          server on this Mac with the small "lms" helper that LM Studio installs.
// SRP/DRY check: Pass - chatting uses the common format in LocalModels.swift, because LM Studio's own chat call
//          keeps history on the server and would send more than what is on screen.
import Foundation

public struct LMStudioModel: Sendable, Hashable, Identifiable {
    public let key, name, detail: String
    /// One id per loaded copy. Empty when the model is only on disk.
    public let loaded: [String]
    public var id: String { key }
}

public struct LMStudio: Sendable {
    public init() {}

    private static let home = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".lmstudio")
    private static let helper = home.appending(path: "bin/lms")
    public static var canStart: Bool { FileManager.default.isExecutableFile(atPath: helper.path) }

    /// The server on this Mac, at the port set in LM Studio.
    static var here: URL {
        struct Settings: Decodable { let port: Int? }
        let data = try? Data(contentsOf: home.appending(path: ".internal/http-server-config.json"))
        let port = data.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }?.port ?? 1234
        return URL(string: "http://127.0.0.1:\(port)/v1")!
    }

    public static func start() async throws {
        let result = try await Command.run(helper, ["server", "start"], seconds: 40)
        guard result.succeeded else { throw EngineError(message: "LM Studio did not start its server. \(result.text.suffix(300))") }
    }

    /// Throws when the server is off, or is not LM Studio.
    public func models(on server: LocalServer) async throws -> [LMStudioModel] {
        try Self.parse(await ask(server, "models", seconds: 5))
    }

    static func parse(_ data: Data) throws -> [LMStudioModel] {
        struct Reply: Decodable {
            struct Model: Decodable {
                struct Quantization: Decodable { let name: String? }
                struct Copy: Decodable { let id: String }
                let type: String?
                let key: String
                let display_name: String?
                let params_string: String?
                let quantization: Quantization?
                let size_bytes: Int64?
                let loaded_instances: [Copy]?
            }
            let models: [Model]
        }
        return try JSONDecoder().decode(Reply.self, from: data).models
            .filter { $0.type != "embedding" }   // these cannot chat
            .map { model in
                let size = model.size_bytes.map { $0.formatted(.byteCount(style: .file)) }
                return LMStudioModel(key: model.key, name: model.display_name ?? model.key,
                                     detail: [model.params_string, model.quantization?.name, size].compactMap(\.self).joined(separator: ", "),
                                     loaded: (model.loaded_instances ?? []).map(\.id))
            }
            .sorted { ($0.loaded.isEmpty ? 1 : 0, $0.name) < ($1.loaded.isEmpty ? 1 : 0, $1.name) }
    }

    /// Loads with the settings saved for that model in LM Studio. A big one can take minutes.
    public func load(_ model: LMStudioModel, on server: LocalServer) async throws {
        _ = try await ask(server, "models/load", ["model": model.key], seconds: 900)
    }

    public func unload(_ model: LMStudioModel, on server: LocalServer) async throws {
        for copy in model.loaded { _ = try await ask(server, "models/unload", ["instance_id": copy], seconds: 60) }
    }

    private func ask(_ server: LocalServer, _ path: String, _ body: [String: String]? = nil, seconds: TimeInterval) async throws -> Data {
        // Saved addresses end in /v1, the common chat format. LM Studio's own calls sit beside it.
        guard let url = URL(string: "/api/v1/\(path)", relativeTo: server.url) else { throw EngineError(message: "That address does not work.") }
        var request = server.request(url, timeout: seconds)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await HTTP.session.data(for: request, delegate: NoRedirects())
        try HTTP.check(response, body: data)
        return data
    }
}
