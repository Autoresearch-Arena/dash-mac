// Author: Claude Opus 5.6 (Low, later High)
// Date: 23-December-2026
// PURPOSE: Checks how LM Studio's and Tailscale's answers are read, which addresses may be added, what is asked of each
//          kind of server, and when the fallback takes over. Uses made-up answers and tiny servers inside the test itself,
//          on 127.0.0.1; no real server is contacted.
// SRP/DRY check: Pass - chat streaming is tested in SwanCoreTests.swift.
import Foundation
import Network
import Synchronization
import Testing
@testable import SwanCore

@Test func studioModelsAreListedLoadedFirst() throws {
    let models = try LMStudio.parse(Data(#"""
        {"models":[{"type":"embedding","key":"e"},{"type":"llm","key":"a","display_name":"A","loaded_instances":[]},
        {"type":"llm","key":"z","display_name":"Z","params_string":"8B","quantization":{"name":"Q4"},"loaded_instances":[{"id":"z:1"}]}]}
        """#.utf8))
    #expect(models.map(\.key) == ["z", "a"] && models[0].loaded == ["z:1"] && models[0].detail == "8B, Q4")
}

@Test func twoDownloadsWithOneKeyAreOneModel() throws {
    let models = try LMStudio.parse(Data(#"""
        {"models":[{"type":"llm","key":"m","display_name":"M","quantization":{"name":"Q4"},"loaded_instances":[]},
        {"type":"llm","key":"m","display_name":"M","quantization":{"name":"4bit"},"loaded_instances":[{"id":"m"}],
        "capabilities":{"reasoning":{"allowed_options":["off","on"]}}}]}
        """#.utf8))
    #expect(models.map(\.key) == ["m"] && models[0].loaded == ["m"] && models[0].detail == "4bit" && models[0].levels == [.off, .high])
}

@Test func tailscaleDevicesAreSorted() throws {
    let devices = try Tailscale.parse(Data(#"""
        # a warning line
        {"BackendState":"Running","Self":{"ID":"0","HostName":"me","UserID":1},"Peer":{
        "k1":{"ID":"1","HostName":"localhost","DNSName":"box.example.ts.net.","OS":"linux","UserID":1,"TailscaleIPs":["fd7a::1","100.64.0.1"],"Online":true},
        "k2":{"ID":"2","HostName":"phone","DNSName":"phone.example.ts.net.","OS":"iOS","UserID":2,"TailscaleIPs":["100.64.0.2"],"Online":true},
        "k3":{"ID":"3","HostName":"exit","DNSName":"se-1.mullvad.ts.net.","OS":"linux","UserID":3,"TailscaleIPs":["100.64.0.3"],"Online":true}}}
        """#.utf8))
    #expect(devices.map(\.name) == ["box", "phone"] && devices[0].address == "100.64.0.1")
    #expect(devices[0].own && devices[0].canServe && !devices[1].own && !devices[1].canServe)
    #expect(devices.map(\.isWorthAsking) == [true, false])
    #expect(throws: EngineError.self) { try Tailscale.parse(Data(#"{"BackendState":"Stopped"}"#.utf8)) }
}

@Test func onlyPrivateAddressesCanBeAdded() throws {
    #expect(try SavedServer(name: "", typed: " 192.168.1.5:1234/ ").url.absoluteString == "http://192.168.1.5:1234/v1")
    #expect(try SavedServer(name: "", typed: "https://box.example.ts.net/v1").name == "box.example.ts.net")
    #expect(try SavedServer(name: "", typed: "box:1234").url.host() == "box")
    #expect(try SavedServer(name: "", typed: "localhost:1234").url.host() == "127.0.0.1")
    for bad in ["example.com", "134744072", "http://user:pass@192.168.1.5", "file:///etc", "", "http://192.168.1.5.example.com"] {
        #expect(throws: EngineError.self, "\(bad)") { try SavedServer(name: "", typed: bad) }
    }
}

@Test func oneEntryPerAddress() throws {
    func server(_ name: String, _ url: String, _ origin: LocalServer.Origin, key: String? = nil, _ named: String...) -> LocalServer {
        LocalServer(name: name, url: URL(string: url)!, key: key, origin: origin, named: named.map { .init(id: $0, name: $0) })
    }
    let merged = LocalModels.merged([
        server("Mine", "http://127.0.0.1:1234/v1", .saved), server("Theirs", "http://localhost:1234/v1/", .openCode, key: "k", "a"),
        server("B", "http://box:1/v1", .openCode, "a"), server("C", "http://box:1/v1", .openCode, "b")])
    #expect(merged.map(\.name) == ["Mine", "B"])
    #expect(merged[0].named.isEmpty && merged[0].key == "k")   // the app's own entry shows everything
    #expect(merged[1].named.map(\.id) == ["a", "b"])
    #expect(LocalModels.merged([server("D", "http://box:2/v1", .openCode, "a", "a")])[0].named.count == 1)
}

@Test func aModelKeepsItsStarHoweverItsAddressIsWritten() throws {
    func id(_ address: String) throws -> String {
        LocalServer(name: "Mine", url: try #require(URL(string: address)), key: nil, origin: .saved).choice("maker/model").id
    }
    let now = try id("http://127.0.0.1:1234/v1")
    #expect(try id("http://localhost:1234/v1/") == now)
    #expect(ModelChoice.renewed("local|http://localhost:1234/v1|maker/model") == now && ModelChoice.renewed(now) == now)
    #expect(ModelChoice.renewed("opencode|maker|model") == "opencode|maker|model" && ModelChoice.renewed("") == "")
}

@Test func thinkingIsSentOnlyWhenChosen() throws {
    #expect(Thinking.levels(from: ["off", "on"]) == [.off, .high] && Thinking.levels(from: ["on"]).isEmpty)
    #expect(Thinking.levels(from: ["low", "medium", "high"]) == [.low, .medium, .high])
    #expect(Thinking.low.fitted(to: [.off, .high]) == .high && Thinking.off.fitted(to: [.low, .high]) == .automatic)
    #expect(Thinking.low.fitted(to: []) == .low)
    func sent(_ thinking: Thinking) throws -> String {
        String(decoding: try JSONEncoder().encode(LocalModels.Ask(model: "m", messages: [], reasoning_effort: thinking.effort)), as: UTF8.self)
    }
    #expect(try !sent(.automatic).contains("reasoning") && sent(.off).contains(#""reasoning_effort":"none""#))
}

// MARK: With tiny servers

@Test(.timeLimit(.minutes(1))) func studioLoadsFirstAndAsksTheLoadedCopy() async throws {
    let loaded = Mutex(false)
    let server = try await TinyServer { path, body in
        switch path {
        case "/api/v1/models":
            let copies = loaded.withLock { $0 } ? #"[{"id":"calendar"}]"# : "[]"
            return .whole(200, #"{"models":[{"type":"llm","key":"big","display_name":"Big","loaded_instances":\#(copies),"capabilities":{"reasoning":{"allowed_options":["off","on"],"default":"on"}}}]}"#)
        case "/api/v1/models/load": loaded.withLock { $0 = true }; return .whole(200, #"{"instance_id":"calendar"}"#)
        default: return .stream([TinyServer.word("Hi"), TinyServer.end, #"data: {"choices":[],"timings":{"predicted_per_second":52.5}}"#])
        }
    }
    let models = LocalModels(servers: [server.local("Box")])
    let before = try await models.catalogue(of: server.local("Box"))
    #expect(before.map(\.loaded) == [false] && before[0].levels == [.off, .high])
    #expect(await collect(models.answer(from: [before[0].choice], to: hello, thinking: .low)) == ["ask Big", "loading", "Hi", "speed 52.5"])
    let asked = try #require(server.asked.last)
    #expect(asked.contains(#""model":"calendar""#) && asked.contains(#""reasoning_effort":"high""#))
    let after = try await models.catalogue(of: server.local("Box"))
    #expect(after.map(\.loaded) == [true] && after[0].id == before[0].id)
    #expect(await models.models() == [after[0].choice])
}

@Test(.timeLimit(.minutes(1))) func ollamaTellsWhatIsLoaded() async throws {
    let server = try await TinyServer { path, _ in
        switch path {
        case "/v1/models": .whole(200, #"{"data":[{"id":"a","owned_by":"library"},{"id":"b","owned_by":"library"}]}"#)
        case "/api/ps": .whole(200, #"{"models":[{"name":"b"}]}"#)
        case "/api/tags": .whole(200, #"{"models":[{"name":"b","details":{"parameter_size":"7.6B","quantization_level":"Q4"}}]}"#)
        case "/api/show": .whole(200, #"{"thinking":{"values":[true,false],"default":true}}"#)
        default: .whole(404, "not found")
        }
    }
    var local = server.local("Box")
    let all = try await LocalModels().catalogue(of: local)
    #expect(all.map(\.choice.model) == ["b", "a"] && all.map(\.loaded) == [true, false])
    #expect(all[0].detail == "7.6B, Q4" && all[0].levels == [.off, .high])
    local.named = [.init(id: "a", name: "Small one")]   // OpenCode's settings name only this one
    #expect(try await LocalModels().catalogue(of: local).map(\.choice.name) == ["Small one"])
}

@Test(.timeLimit(.minutes(1))) func theFallbackTakesOverOnlyBeforeTheFirstWord() async throws {
    let good = try await TinyServer { _, _ in .stream([TinyServer.word("Good"), TinyServer.end]) }
    let refuses = try await TinyServer { _, _ in .whole(500, "out of memory") }
    let breaks = try await TinyServer { _, _ in .stream([TinyServer.word("Half")]) }
    let hangs = try await TinyServer { path, _ in
        path.hasSuffix("chat/completions") ? .stream([TinyServer.word("Slow")], closes: false) : .whole(404, "not found")
    }
    let off = LocalServer(name: "Off", url: URL(string: "http://127.0.0.1:9/v1")!, key: nil, origin: .saved)   // nothing listens there
    let models = LocalModels(servers: [good.local("Good"), refuses.local("Refuses"), breaks.local("Breaks"), hangs.local("Hangs"), off])
    func ask(_ line: LocalServer...) -> AsyncThrowingStream<Answer, Error> { models.answer(from: line.map { $0.choice($0.name) }, to: hello) }

    #expect(await collect(ask(good.local("Good"), refuses.local("Refuses"))) == ["ask Good", "Good"])
    #expect(refuses.asked.isEmpty)
    #expect(await collect(ask(refuses.local("Refuses"), good.local("Good"))) == ["ask Refuses", "fallback Good", "Good"])
    #expect(await collect(ask(off, good.local("Good"))) == ["ask Off", "fallback Good", "Good"])
    var why = ""
    for try await case .speaker(_, let reason?) in ask(off, good.local("Good")) { why = reason }
    #expect(why.hasPrefix("Off (Off): "))

    let before = good.asked.count
    #expect(await collect(ask(breaks.local("Breaks"), good.local("Good")))
        == ["ask Breaks", "Half", "error The connection closed before the reply was finished."])
    for try await answer in ask(hangs.local("Hangs"), good.local("Good")) { if case .piece = answer { break } }   // Stop was pressed
    #expect(hangs.asked.count == 1)
    try await Task.sleep(for: .milliseconds(200))
    #expect(good.asked.count == before)

    let both = try #require(await collect(ask(refuses.local("Refuses"), off)).last)
    #expect(both.contains("Refuses (Refuses): The server answered with error 500. out of memory") && both.contains("Off (Off): "))
}

@Test(.timeLimit(.minutes(1))) func aRefusedThinkingSettingIsLeftOut() async throws {
    let server = try await TinyServer { path, body in
        if !path.hasSuffix("chat/completions") { return .whole(404, "not found") }
        return body.contains("reasoning_effort") ? .whole(400, "unknown field") : .stream([TinyServer.word("Hi"), TinyServer.end])
    }
    let models = LocalModels(servers: [server.local("Box")])
    #expect(await collect(models.answer(from: [server.local("Box").choice("m")], to: hello, thinking: .off)) == ["ask m", "Hi"])
    #expect(server.asked.count == 2)
}

@Test(.timeLimit(.minutes(1))) func aModelIsLoadedOnlyOnce() async throws {
    let loads = Mutex(0)
    let loaded = Mutex(false)
    let server = try await TinyServer { path, _ in
        switch path {
        case "/api/v1/models":
            return .whole(200, #"{"models":[{"type":"llm","key":"m","loaded_instances":\#(loaded.withLock { $0 } ? #"[{"id":"m"}]"# : "[]")}]}"#)
        case "/api/v1/models/load":
            loads.withLock { $0 += 1 }
            Thread.sleep(forTimeInterval: 0.5)
            loaded.withLock { $0 = true }
            return .whole(200, "{}")
        default: return .stream([TinyServer.word("Hi"), TinyServer.end])
        }
    }
    let (models, choice) = (LocalModels(servers: [server.local("Box")]), server.local("Box").choice("m"))
    async let button: Void = models.prepare(choice)   // the Load button under Models
    let answer = await collect(models.answer(from: [choice], to: hello))
    try await button
    #expect(answer.last == "Hi" && loads.withLock { $0 } == 1)
}

@Test(.timeLimit(.minutes(1))) func aKeyIsNeverRepeated() async throws {
    let refuses = try await TinyServer { _, _ in .whole(401, "Malformed token: open-sesame") }
    let streams = try await TinyServer { path, _ in
        path.hasSuffix("chat/completions") ? .stream([#"data: {"error":"Bad token open-sesame"}"#]) : .whole(404, "not found")
    }
    for server in [refuses, streams] {
        let locked = LocalServer(name: "Box", url: server.local("Box").url, key: "open-sesame", origin: .saved)
        let said = await collect(LocalModels(servers: [locked]).answer(from: [locked.choice("m")], to: hello)).last
        #expect(said?.contains("(your key)") == true && said?.contains("sesame") == false)
    }
    let locked = LocalServer(name: "Box", url: refuses.local("Box").url, key: "open-sesame", origin: .saved)
    let listed = await #expect(throws: EngineError.self) { try await LocalModels().catalogue(of: locked) }
    #expect(listed?.message.contains("sesame") == false)
}

private let hello = [ChatMessage(role: .user, text: "Why did Sam Porter's calendar stop syncing?")]

/// An answer as plain lines, with an error as the last one. Speeds the app worked out itself are left out.
private func collect(_ answers: AsyncThrowingStream<Answer, Error>) async -> [String] {
    var lines: [String] = []
    do {
        for try await answer in answers {
            switch answer {
            case .speaker(let choice, let reason): lines.append((reason.map { _ in "fallback " } ?? "ask ") + choice.name)
            case .loading: lines.append("loading")
            case .piece(let text, _): lines.append(text)
            case .speed(let speed): lines.append("speed \(speed)")
            case .plain: lines.append("plain")
            }
        }
    } catch { lines.append("error \(error.localizedDescription)") }
    return lines
}

/// Answers each request with something made up, and remembers what was asked in chat.
private final class TinyServer: Sendable {
    enum Reply { case whole(Int, String), stream([String], closes: Bool = true) }
    static func word(_ text: String) -> String { #"data: {"choices":[{"delta":{"content":"\#(text)"}}]}"# }
    static let end = #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"#

    private let listener: NWListener
    private let chats = Mutex<[String]>([])
    var asked: [String] { chats.withLock { $0 } }
    func local(_ name: String) -> LocalServer {
        LocalServer(name: name, url: URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/v1")!, key: nil, origin: .saved)
    }

    init(_ answer: @escaping @Sendable (_ path: String, _ body: String) -> Reply) async throws {
        let settings = NWParameters.tcp
        settings.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: settings)
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global())
            self?.read(connection, Data(), answer)
        }
        await withCheckedContinuation { ready in
            listener.stateUpdateHandler = { if case .ready = $0 { ready.resume() } }
            listener.start(queue: .global())
        }
    }
    deinit { listener.cancel() }

    private func read(_ connection: NWConnection, _ sofar: Data, _ answer: @escaping @Sendable (String, String) -> Reply) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, ended, _ in
            let request = String(decoding: sofar + (data ?? Data()), as: UTF8.self)
            let parts = request.split(separator: "\r\n\r\n", maxSplits: 1, omittingEmptySubsequences: false)
            let length = parts[0].split(separator: "\r\n").first { $0.lowercased().hasPrefix("content-length:") }
                .flatMap { Int($0.split(separator: ":")[1].trimmingCharacters(in: .whitespaces)) } ?? 0
            guard parts.count == 2, parts[1].utf8.count >= length else {
                if !ended, data != nil { self.read(connection, sofar + data!, answer) }
                return
            }
            let path = String(request.split(separator: " ")[1]), body = String(parts[1])
            if path.hasSuffix("chat/completions") { self.chats.withLock { $0.append(body) } }
            let (text, closes) = switch answer(path, body) {
            case .whole(let code, let text): ("HTTP/1.1 \(code) X\r\nContent-Length: \(text.utf8.count)\r\nConnection: close\r\n\r\n\(text)", true)
            // Without a type, macOS holds the first 512 bytes back to guess one, and a short answer never arrives.
            case .stream(let lines, let closes):
                ("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n\(lines.joined(separator: "\n\n"))\n\n", closes)
            }
            connection.send(content: Data(text.utf8), contentContext: closes ? .finalMessage : .defaultMessage, isComplete: closes,
                            completion: .contentProcessed { _ in })
        }
    }
}

@Test func temperatureIsSentOnlyWhenChosen() throws {
    let turns = [LocalModels.Ask.Message(role: "user", content: "Hi")]
    let plain = try JSONEncoder().encode(LocalModels.Ask(model: "m", messages: turns))
    #expect(!String(decoding: plain, as: UTF8.self).contains("temperature") && !String(decoding: plain, as: UTF8.self).contains("top_p"))
    let hot = try JSONSerialization.jsonObject(with: JSONEncoder().encode(LocalModels.Ask(model: "m", messages: turns, temperature: 1.2, top_p: 1))) as? [String: Any]
    #expect(hot?["temperature"] as? Double == 1.2 && hot?["top_p"] as? Double == 1)
}
