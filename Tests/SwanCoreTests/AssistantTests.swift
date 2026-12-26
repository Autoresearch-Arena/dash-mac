// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks the connection for assistants: what is said in the protocol, that a call reaches the app's end and comes
//          back exactly, and how each assistant is told about it. No real assistant is started.
// SRP/DRY check: Pass - only the three Assistant files in SwanCore are under test.
import Foundation
import Testing
@testable import SwanCore

private func say(_ message: String) throws -> [String: Any] {
    let said = AssistantProtocol.answer(message, version: "1") { _ in ToolAnswer("") }
    let answer = try #require(said)
    #expect(!answer.contains("\n"))
    return try #require(try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])
}

@Test func assistantsAreAnsweredInOldAndNewProtocol() throws {
    let old = try say(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
    #expect((old["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18")
    let unknown = try say(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2031-01-01"}}"#)
    #expect((unknown["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25")
    let new = try say(#"{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#)
    #expect(((new["result"] as? [String: Any])?["supportedVersions"] as? [String])?.first == "2026-07-28" && new["id"] as? String == "a")
    let refused = try say(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01"}}}"#)
    #expect((refused["error"] as? [String: Any])?["code"] as? Int == -32022)
    let news = AssistantProtocol.answer(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, version: "1") { _ in ToolAnswer("") }
    #expect(news == nil)
    #expect((try say("not json")["error"] as? [String: Any])?["code"] as? Int == -32700)
    #expect((try say(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"nope"}}"#)["error"] as? [String: Any])?["code"] as? Int == -32602)

    let tools = try #require((try say(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)["result"] as? [String: Any])?["tools"] as? [[String: Any]])
    #expect(tools.count == AssistantTools.all.count && Set(tools.compactMap { $0["name"] as? String }).count == tools.count)
    #expect(tools.allSatisfy { ($0["inputSchema"] as? [String: Any])?["type"] as? String == "object" })
}

@Test func aCallReachesTheAppExactly() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "swan-\(UUID().uuidString.prefix(8)).sock")
    func ask(_ call: ToolCall) async -> ToolAnswer {
        await withCheckedContinuation { done in DispatchQueue.global().async { done.resume(returning: AssistantSocket.ask(call, at: file)) } }
    }
    let call = ToolCall(tool: "write", arguments: Data(#"{"boxes":{"Mail #1: body":"e\u0301 é {{org.name}}\n\u200b🧑🏽‍🎤","urgent":true,"n":3},"steps":["rot13",{"id":"caesar","param":5}],"scenario":" "}"#.utf8))
    #expect(await ask(call).failed)   // nobody there yet
    try Data().write(to: file)        // left over from a crash
    let listener = try AssistantListener(at: file) { call in ToolAnswer((call.texts("boxes") ?? [:]).sorted { $0.key < $1.key }.map(\.value).joined(separator: "|")) }
    #expect(await ask(call).text.utf8.elementsEqual("e\u{301} é {{org.name}}\n\u{200b}🧑🏽‍🎤|3|true".utf8))
    #expect(call.steps.map(\.transform) == ["rot13", "caesar"] && call.steps[1].param == "5" && call.text("scenario") == nil)
    #expect((try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int) == 0o600)
    #expect(throws: EngineError.self) { _ = try AssistantListener(at: file) { _ in ToolAnswer("") } }
    // A long text, and several at once.
    let long = String(repeating: "swan 🦢 ", count: 40_000)
    let big = ToolCall(tool: "write", arguments: try JSONSerialization.data(withJSONObject: ["boxes": ["a": long]]))
    await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<8 { group.addTask { await ask(big).text == long } }
        for await same in group { #expect(same) }
    }
    listener.stop()
    #expect(await ask(call).failed)
}

@Test func eachAssistantIsToldItsOwnWay() {
    for kind in SubscriptionTool.Kind.allCases {
        #expect(SubscriptionTool.adding(kind, program: "/A B/Swan").contains("/A B/Swan") && SubscriptionTool.adding(kind, program: "x").last == "--assistant")
        #expect(SubscriptionTool.removing(kind).last == "swan-singer")
    }
}
