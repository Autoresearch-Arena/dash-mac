// Author: Claude Opus 5.6 (Low, later Max and High)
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

    /// One of the server's own calls. Saved addresses end in /v1, the common chat format; these sit beside it.
    func ask(_ path: String, _ body: [String: String]? = nil, seconds: TimeInterval) async throws -> Data {
        guard let url = URL(string: path, relativeTo: url) else { throw EngineError(message: "That address does not work.") }
        var request = request(url, timeout: seconds)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await HTTP.session.data(for: request, delegate: NoRedirects())
        try check(response, body: data)
        return data
    }

    /// Some servers repeat the key in a refusal. Keys are never shown.
    func withoutKey(_ text: String) -> String {
        guard let key, !key.isEmpty else { return text }
        return text.replacing(key, with: "(your key)")
    }

    func check(_ response: URLResponse, body: Data) throws {
        try HTTP.check(response, body: Data(withoutKey(String(decoding: body, as: UTF8.self)).utf8))
    }

    /// The same server can be written two ways, such as localhost and 127.0.0.1, or with a slash at the end.
    static func address(_ url: URL) -> String {
        var text = url.absoluteString.lowercased().replacing("//localhost", with: "//127.0.0.1", maxReplacements: 1)
        while text.hasSuffix("/") { text.removeLast() }
        return text
    }
}

extension LocalServer {
    public func choice(_ model: String, name: String? = nil) -> ModelChoice {
        ModelChoice(route: .local(server: url), model: model, name: name ?? model, source: self.name, costsMoney: false)
    }
}

public struct LocalModels: Sendable {
    /// Set only by tests, which bring a server of their own.
    private let given: [LocalServer]?
    public init() { given = nil }
    init(servers: [LocalServer]) { given = servers }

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
        if let given { return given }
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
        return Self.merged(found)
    }

    /// One entry per address. The app's own entries come first and win, and show everything the server has. A key given
    /// only in OpenCode's settings still counts, and two OpenCode entries for one address share their models. OpenCode can
    /// name one model twice with different settings of its own; here that is the same model, so it is listed once.
    static func merged(_ found: [LocalServer]) -> [LocalServer] {
        func once(_ named: [LocalServer.Named]) -> [LocalServer.Named] {
            named.reduce(into: []) { list, model in if !list.contains(where: { $0.id == model.id }) { list.append(model) } }
        }
        return found.reduce(into: []) { list, server in
            var server = server
            server.named = once(server.named)
            guard let index = list.firstIndex(where: { LocalServer.address($0.url) == LocalServer.address(server.url) }) else {
                return list.append(server)
            }
            let first = list[index]
            let named = first.origin == .openCode ? once(first.named + server.named) : []
            list[index] = LocalServer(name: first.name, url: first.url, key: first.key ?? server.key, origin: first.origin, named: named)
        }
    }

    func server(for choice: ModelChoice) throws -> LocalServer {
        guard case .local(let url) = choice.route,
              let server = servers().first(where: { LocalServer.address($0.url) == LocalServer.address(url) }) else {
            throw EngineError(message: "That model's server is no longer in your list. Look under Models.")
        }
        return server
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

    /// Asks every server at once; one that is switched off is simply left out. The ids are the ones `catalogue` gives,
    /// without the extra questions about size and thinking.
    public func models() async -> [ModelChoice] {
        await withTaskGroup(of: [ModelChoice].self) { group in
            for server in servers() { group.addTask { (try? await choices(on: server)) ?? [] } }
            return await group.reduce(into: []) { $0 += $1 }
        }
        .sorted { ($0.source, $0.name) < ($1.source, $1.name) }
    }

    private func choices(on server: LocalServer) async throws -> [ModelChoice] {
        guard server.named.isEmpty else { return try await list(server) }
        do { return try await LMStudio().models(on: server).map { server.choice($0.key, name: $0.name) } }
        catch let off as URLError { throw off } catch { return try await list(server) }
    }

    /// The common list every server has.
    private struct Listing: Decodable {
        struct Item: Decodable {
            /// Only llama.cpp sends this, when it looks after several models.
            struct Status: Decodable { let value: String }
            let id: String
            let owned_by: String?
            let status: Status?
        }
        let data: [Item]?   // Ollama sends null when empty
    }

    /// True when a model server is there, even if it wants a key first.
    func answers(_ server: LocalServer) async -> Bool {
        let ask = request(server, "models", timeout: 3)
        guard let (data, response) = try? await HTTP.session.data(for: ask, delegate: NoRedirects()) else { return false }
        let code = (response as? HTTPURLResponse)?.statusCode
        func has<Reply: Decodable>(_ reply: Reply.Type) -> Bool { (try? JSONDecoder().decode(reply, from: data)) != nil }
        return code == 401 ? has(Failure.self) || has(PlainFailure.self) : code == 200 && has(Listing.self)
    }

    public func list(_ server: LocalServer) async throws -> [ModelChoice] {
        let items = try await listing(server)
        guard server.named.isEmpty else { return server.named.map { server.choice($0.id, name: $0.name) } }
        return items.map { server.choice($0.id) }
    }

    private func listing(_ server: LocalServer) async throws -> [Listing.Item] {
        let (data, response) = try await HTTP.session.data(for: request(server, "models", timeout: 5), delegate: NoRedirects())
        try server.check(response, body: data)
        return (try JSONDecoder().decode(Listing.self, from: data).data ?? [])
            .filter { !$0.id.localizedCaseInsensitiveContains("embed") }   // these cannot chat
    }

    /// Everything a server says it has, with what each kind of server tells about its models beyond the common list.
    func everything(on server: LocalServer) async throws -> [ServerModel] {
        do {
            return try await LMStudio().models(on: server).map {
                ServerModel(choice: server.choice($0.key, name: $0.name), detail: $0.detail, loaded: !$0.loaded.isEmpty, levels: $0.levels)
            }
        } catch let off as URLError { throw off } catch {}   // any other error means it is not LM Studio
        let items = try await listing(server)
        if let running: OllamaList = await tell(server, "/api/ps") { return await ollama(server, items.map(\.id), running) }
        return await withTaskGroup(of: (Int, ServerModel).self) { group in
            for (index, item) in items.enumerated() {
                group.addTask {
                    let loaded = item.status.map { ["loaded", "sleeping"].contains($0.value) } ?? true
                    let levels = loaded && item.owned_by == "llamacpp" ? await llamaLevels(server, item.id, several: item.status != nil) : []
                    return (index, ServerModel(choice: server.choice(item.id), detail: "", loaded: loaded, levels: levels))
                }
            }
            return await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    // MARK: Ollama and llama.cpp

    private struct OllamaList: Decodable {
        struct Model: Decodable {
            struct Details: Decodable { let parameter_size, quantization_level: String? }
            let name: String
            let size: Int64?
            let details: Details?
        }
        let models: [Model]
    }

    /// The common list has everything on disk, so what is loaded, sizes and thinking levels come from Ollama's own calls.
    private func ollama(_ server: LocalServer, _ names: [String], _ running: OllamaList) async -> [ServerModel] {
        struct Shown: Decodable {
            struct Thinking: Decodable { let values: [Value]? }
            /// Ollama mixes true and false with level names.
            struct Value: Decodable {
                let text: String
                init(from decoder: Decoder) throws {
                    let value = try decoder.singleValueContainer()
                    text = try (try? value.decode(Bool.self)).map { $0 ? "on" : "off" } ?? value.decode(String.self)
                }
            }
            let thinking: Thinking?
        }
        let disk: OllamaList? = await tell(server, "/api/tags")
        let loaded = Set(running.models.map(\.name))
        return await withTaskGroup(of: (Int, ServerModel).self) { group in
            for (index, name) in names.enumerated() {
                group.addTask {
                    let shown: Shown? = await tell(server, "/api/show", ["model": name])
                    let facts = disk?.models.first { $0.name == name }
                    let detail = LMStudio.detail(facts?.details?.parameter_size, facts?.details?.quantization_level, facts?.size)
                    return (index, ServerModel(choice: server.choice(name), detail: detail, loaded: loaded.contains(name),
                                               levels: Thinking.levels(from: shown?.thinking?.values?.map(\.text) ?? [])))
                }
            }
            return await group.reduce(into: []) { $0.append($1) }.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    private func llamaLevels(_ server: LocalServer, _ model: String, several: Bool) async -> [Thinking] {
        struct Properties: Decodable {
            struct Template: Decodable { let reasoning_effort_levels: [String]? }
            let chat_template_caps: Template?
        }
        // Asking about a model would otherwise load it.
        let query = several ? "?autoload=false&model=" + (model.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? model) : ""
        let found: Properties? = await tell(server, "/props" + query)
        let levels = found?.chat_template_caps?.reasoning_effort_levels ?? []
        return levels.isEmpty ? [] : Thinking.levels(from: ["none"] + levels)   // llama.cpp can always turn thinking off
    }

    /// Extra facts are worth one small question, never an error.
    private func tell<Reply: Decodable>(_ server: LocalServer, _ path: String, _ body: [String: String]? = nil) async -> Reply? {
        guard let data = try? await server.ask(path, body, seconds: 5) else { return nil }
        return try? JSONDecoder().decode(Reply.self, from: data)
    }

    // MARK: Asking

    public struct Piece: Sendable {
        public let text: String
        public let reasoning: String
        /// True when the server says the reply is complete.
        let last: Bool
        /// The server's own tokens a second, which LM Studio and llama.cpp send near the end.
        var speed: Double?
        /// True on the one piece that says the server refused the temperature and top p.
        var plain = false
    }

    /// Sends the whole conversation and yields the reply as it is written.
    public func reply(from model: ModelChoice, to messages: [ChatMessage], thinking: Thinking = .automatic,
                      sampling: Sampling? = nil) -> AsyncThrowingStream<Piece, Error> {
        reply(from: model, to: messages, thinking: thinking, sampling: sampling, copy: model.model)
    }

    /// `copy` is what the server calls the model right now, which for a loaded copy in LM Studio can be a name of its own.
    func reply(from model: ModelChoice, to messages: [ChatMessage], thinking: Thinking, sampling: Sampling? = nil, copy: String) -> AsyncThrowingStream<Piece, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let server = try server(for: model)
                    // Large models on a cold server can think for minutes before the first word.
                    var request = request(server, "chat/completions", timeout: 600)
                    request.httpMethod = "POST"
                    let sampling = sampling.flatMap { $0.isEmpty ? nil : $0 }
                    func send(_ effort: String?, _ sampling: Sampling?) async throws -> (URLSession.AsyncBytes, URLResponse) {
                        request.httpBody = try JSONEncoder().encode(Ask(model: copy, messages: Self.turns(messages), reasoning_effort: effort,
                                                                        temperature: sampling?.temperature, top_p: sampling?.topP))
                        return try await HTTP.session.bytes(for: request, delegate: NoRedirects())
                    }
                    // A server or model that does not take a setting still gets the question, without it. Thinking is
                    // dropped first, because more servers refuse it; the answer says so if the sampling had to go.
                    var tries: [(effort: String?, sampling: Sampling?)] = [(thinking.effort, sampling)]
                    if thinking.effort != nil { tries.append((nil, sampling)) }
                    if sampling != nil {
                        if thinking.effort != nil { tries.append((thinking.effort, nil)) }
                        tries.append((nil, nil))
                    }
                    var (bytes, response) = try await send(tries[0].effort, tries[0].sampling)
                    var kept = tries[0].sampling
                    for next in tries.dropFirst() {
                        guard let code = (response as? HTTPURLResponse)?.statusCode, [400, 422].contains(code) else { break }
                        (bytes, response) = try await send(next.effort, next.sampling)
                        kept = next.sampling
                    }
                    if let code = (response as? HTTPURLResponse)?.statusCode, code >= 300 {
                        var body = Data()
                        // More than is shown, so a key in it is whole and can be taken out.
                        for try await byte in bytes { body.append(byte); if body.count > 4000 { break } }
                        try server.check(response, body: body)
                    }
                    if sampling != nil, kept == nil { continuation.yield(Piece(text: "", reasoning: "", last: false, plain: true)) }
                    var lines = LineCollector()
                    var (answered, complete) = (false, false)
                    func take(_ line: Data?) throws {
                        let found: Piece?
                        do { found = try line.flatMap(Self.piece) } catch let error as EngineError {
                            throw EngineError(message: server.withoutKey(error.message))
                        }
                        guard let piece = found else { return }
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

    /// One line of the stream; nil for blank lines, keep-alives and token counts.
    static func piece(_ line: Data) throws -> Piece? {
        let marker = Data("data:".utf8)
        guard line.starts(with: marker) else { return nil }
        let payload = Data(line.dropFirst(marker.count))
        if let failed = try? JSONDecoder().decode(Failure.self, from: payload) { throw EngineError(message: failed.error.message) }
        if let failed = try? JSONDecoder().decode(PlainFailure.self, from: payload) { throw EngineError(message: failed.error) }
        if String(decoding: payload, as: UTF8.self).trimmingCharacters(in: .whitespaces) == "[DONE]" {
            return Piece(text: "", reasoning: "", last: true)
        }
        guard let chunk = try? JSONDecoder().decode(Chunk.self, from: payload) else { return nil }
        let (choice, speed) = (chunk.choices?.first, chunk.timings?.predicted_per_second ?? chunk.stats?.tokens_per_second)
        guard choice != nil || speed != nil else { return nil }   // the speed can come after the last word, on its own
        return Piece(text: choice?.delta?.content ?? "",
                     reasoning: choice?.delta?.reasoning_content ?? choice?.delta?.reasoning ?? "",
                     last: choice?.finish_reason != nil, speed: speed)
    }

    /// The conversation as alternating turns. Some models refuse two messages in a row from the same side, which
    /// is what a stopped or failed reply leaves behind.
    static func turns(_ messages: [ChatMessage], pictures folder: URL = ChatPicture.folder) -> [Ask.Message] {
        messages.filter { !$0.isBlank }.reduce(into: []) { turns, message in
            var (words, addresses) = ([message.sent].filter { !$0.isEmpty }, [String]())
            for picture in message.pictures ?? [] {
                if let address = picture.address(in: folder) { addresses.append(address) } else { words.append(picture.standIn) }
            }
            if let last = turns.last, last.role == message.role.rawValue {
                turns[turns.count - 1] = .init(role: last.role, content: ([last.content].filter { !$0.isEmpty } + words).joined(separator: "\n\n"),
                                               pictures: last.pictures + addresses)
            } else {
                turns.append(.init(role: message.role.rawValue, content: words.joined(separator: "\n\n"), pictures: addresses))
            }
        }
    }

    struct Ask: Encodable {
        struct Message: Encodable, Equatable {
            let role: String
            let content: String
            /// Each as a data address.
            var pictures: [String] = []

            private enum Key: CodingKey { case role, content }
            private struct Part: Encodable {
                struct Address: Encodable { let url: String }
                let type: String
                var text: String?
                var image_url: Address?
            }
            /// Plain text stays plain text, because some servers take nothing else. Only pictures need the list of parts.
            func encode(to encoder: Encoder) throws {
                var box = encoder.container(keyedBy: Key.self)
                try box.encode(role, forKey: .role)
                guard !pictures.isEmpty else { return try box.encode(content, forKey: .content) }
                try box.encode((content.isEmpty ? [] : [Part(type: "text", text: content)])
                    + pictures.map { Part(type: "image_url", image_url: .init(url: $0)) }, forKey: .content)
            }
        }
        let model: String
        let messages: [Message]
        /// The one field LM Studio, llama.cpp, vLLM and Ollama all document. Left out of the request when nil.
        var reasoning_effort: String?
        /// Left out of the request when nil, so the server's own setting stands.
        var temperature: Double?
        var top_p: Double?
        let stream = true
    }
    private struct Chunk: Decodable {
        struct Choice: Decodable { let delta: Delta?; let finish_reason: String? }
        // Servers disagree on the name of the thinking field, so both are read.
        struct Delta: Decodable { let content: String?; let reasoning_content: String?; let reasoning: String? }
        struct Timings: Decodable { let predicted_per_second: Double? }   // llama.cpp
        struct Stats: Decodable { let tokens_per_second: Double? }         // LM Studio
        let choices: [Choice]?
        let timings: Timings?
        let stats: Stats?
    }
    private struct Failure: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
    private struct PlainFailure: Decodable { let error: String }

    private func request(_ server: LocalServer, _ path: String, timeout: TimeInterval) -> URLRequest {
        server.request(server.url.appending(path: path), timeout: timeout)
    }
}
