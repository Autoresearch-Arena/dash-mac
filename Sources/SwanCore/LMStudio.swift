// Author: Claude Opus 5.6 (Low, later High)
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
    /// The thinking choices LM Studio lists for it. Empty when there is nothing to choose.
    public let levels: [Thinking]
    public var id: String { key }

    /// The loaded copy to ask. A copy can have a name of its own, and asking by the key would then load a second one.
    func copy(for name: String) -> String? { loaded.contains(name) ? name : loaded.first }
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
        try Self.parse(await server.ask("/api/v1/models", seconds: 5))
    }

    /// Nil when the server is not LM Studio, or does not have the model. Throws only when nothing answers there.
    func model(_ name: String, on server: LocalServer) async throws -> LMStudioModel? {
        do { return try await models(on: server).first { $0.key == name || $0.loaded.contains(name) } }
        catch let off as URLError { throw off } catch { return nil }
    }

    /// Such as "8B, Q4_K_M, 4.7 GB".
    static func detail(_ parameters: String?, _ quantization: String?, _ bytes: Int64?) -> String {
        [parameters, quantization, bytes?.formatted(.byteCount(style: .file))].compactMap(\.self).joined(separator: ", ")
    }

    static func parse(_ data: Data) throws -> [LMStudioModel] {
        struct Reply: Decodable {
            struct Model: Decodable {
                struct Quantization: Decodable { let name: String? }
                struct Copy: Decodable { let id: String }
                struct Abilities: Decodable { struct Reasoning: Decodable { let allowed_options: [String]? }; let reasoning: Reasoning? }
                let type: String?
                let key: String
                let display_name: String?
                let params_string: String?
                let quantization: Quantization?
                let size_bytes: Int64?
                let loaded_instances: [Copy]?
                let capabilities: Abilities?
            }
            let models: [Model]
        }
        return try JSONDecoder().decode(Reply.self, from: data).models
            .filter { !["embedding", "decision"].contains($0.type) }   // these cannot chat
            .map { model in
                LMStudioModel(key: model.key, name: model.display_name ?? model.key,
                                     detail: detail(model.params_string, model.quantization?.name, model.size_bytes),
                                     loaded: (model.loaded_instances ?? []).map(\.id),
                                     levels: Thinking.levels(from: model.capabilities?.reasoning?.allowed_options ?? []))
            }
            // Two downloads of one model can share a key, and everything here asks by key. The loaded one speaks for both.
            .reduce(into: [LMStudioModel]()) { list, model in
                guard let index = list.firstIndex(where: { $0.key == model.key }) else { return list.append(model) }
                let (first, other) = list[index].loaded.isEmpty && !model.loaded.isEmpty ? (model, list[index]) : (list[index], model)
                list[index] = LMStudioModel(key: first.key, name: first.name, detail: first.detail,
                                            loaded: first.loaded + other.loaded.filter { !first.loaded.contains($0) }, levels: first.levels)
            }
            .sorted { ($0.loaded.isEmpty ? 1 : 0, $0.name) < ($1.loaded.isEmpty ? 1 : 0, $1.name) }
    }

    /// Loads with the settings saved for that model in LM Studio. A big one can take minutes. Returns the name of the loaded copy.
    @discardableResult
    public func load(_ model: LMStudioModel, on server: LocalServer) async throws -> String {
        struct Reply: Decodable { let instance_id: String? }
        let data = try await server.ask("/api/v1/models/load", ["model": model.key], seconds: 900)
        return (try? JSONDecoder().decode(Reply.self, from: data))?.instance_id ?? model.key
    }

    public func unload(_ model: LMStudioModel, on server: LocalServer) async throws {
        for copy in model.loaded { _ = try await server.ask("/api/v1/models/unload", ["instance_id": copy], seconds: 60) }
    }
}
