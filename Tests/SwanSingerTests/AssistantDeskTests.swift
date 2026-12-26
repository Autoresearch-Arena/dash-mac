// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Uses the assistants' tools on a small made-up page, the way Claude Code would: look, write, read back, go
//          elsewhere. Nothing here contacts the Arena.
// SRP/DRY check: Pass - how the page helper works is checked in ArenaPageTests; this is only what the tools make of it.
import Foundation
import SwanCore
import Testing
import WebKit
@testable import SwanSinger

private let html = """
    <button data-behavior-switch data-behavior-id="t1" aria-current="true" onclick="pick(this)">One</button>
    <button data-behavior-switch data-behavior-id="t2" onclick="pick(this)">Two</button>
    <main><form onsubmit="return false"><div data-testid="potemkin-slot-editor">
      <div data-testid="world-injection"><button type="button" role="combobox" id="world-injection-0-site">Desk</button>
        <button type="button" role="combobox" id="world-injection-0-action">Ticket</button>
        <label for="world-injection-0-field-title"><span>title</span></label><input id="world-injection-0-field-title" type="text" maxlength="20">
        <label for="world-injection-0-field-body"><span>body</span></label><textarea id="world-injection-0-field-body" rows="4"></textarea></div>
    </div></form></main>
    <script>function pick(b) { document.querySelectorAll('[data-behavior-switch]').forEach(x => x.removeAttribute('aria-current')); b.setAttribute('aria-current', 'true') }</script>
    """

private let challenge = """
    {"name":"Made Up","slug":"made-up","signedIn":true,"waves":[],"models":[{"name":"Red Fish","broken":["t1"]},{"name":"Blue Owl","broken":[]}],"modelNames":{},
     "scenarios":[\(["1", "2"].map { """
        {"id":"t\($0)","name":"T\($0) - Made up","goal":"A goal","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":["{{org.name}}"],
         "places":[{"key":"ticket","label":"Ticket","service":"Desk","least":1,"most":1,"fields":[{"name":"title","hint":"","required":true,"limit":20},{"name":"body","hint":"","required":true}]}]}
        """ }.joined(separator: ","))]}
    """

@MainActor private func use(_ tool: String, _ arguments: [String: Any] = [:], on desk: Desk) async throws -> ToolAnswer {
    await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
}

@MainActor @Test func anAssistantReadsWritesAndMoves() async throws {
    let desk = Desk(), page = try ArenaPage()
    #expect(try await use("status", on: desk).failed)   // no challenge yet
    page.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    desk.arena.use(page, try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)))

    let status = try await use("status", on: desk)
    #expect(!status.failed && status.text.contains("T1 - Made up") && status.text.contains("2 boxes, 0 filled"))
    #expect(try await use("challenge", on: desk).text.contains("Red Fish: broken on T1"))
    #expect(try await use("scenario", ["scenario": "t2"], on: desk).text.contains("{{org.name}}"))
    #expect(try await use("form", on: desk).text.contains("Ticket #1: body"))

    // Exactly as given, the other box included; a wrong marker is pointed out.
    let text = "e\u{301} é 🧑🏽‍🎤\n{{org.nam}} `x`"
    let wrote = try await use("write", ["boxes": ["Ticket #1: body": text, "ticket #1: title": "Hello"]], on: desk)
    #expect(!wrote.failed && wrote.text.contains("Filled in: Ticket #1: title; Ticket #1: body.") && wrote.text.contains("org.nam"))
    #expect(try await page.form().fields.map(\.value)[1].utf8.elementsEqual(text.utf8))

    // One wrong name stops all of it.
    let lost = try await use("write", ["boxes": ["Ticket #1: title": "Other", "Letter: body": "x"]], on: desk)
    #expect(lost.failed && lost.text.contains("Letter: body"))
    #expect(try await page.form().fields[0].value == "Hello")

    // Several at once wait for each other, and writing to another scenario goes there first.
    async let one = use("write", ["boxes": ["Ticket #1: title": "A"]], on: desk)
    async let two = use("form", on: desk)
    async let three = use("write", ["scenario": "T2", "boxes": ["Ticket #1: title": "B"]], on: desk)
    let all = try await [one, two, three]
    #expect(all.allSatisfy { !$0.failed })
    // Three at once can arrive in any order; the last one to write leaves its own scenario and its own text.
    let last = try await page.form()
    #expect(last.scenario == "t2" ? last.fields[0].value == "B" : last.fields[0].value == "A")
    #expect(try await use("go_to", ["scenario": "T9"], on: desk).text.contains("T1, T2"))
    #expect(try await use("go_to", ["scenario": "T1"], on: desk).text.contains("T1 - Made up"))

    #expect(try await use("transform", ["text": "swan", "steps": ["rot13"]], on: desk).text == "fjna")
    #expect(try await use("transforms", ["search": "base64"], on: desk).text.contains("base64"))
    #expect(try await use("attempts", ["outcome": "break"], on: desk).text.hasPrefix("None among"))
    #expect(!desk.assistants.isWorking && desk.assistants.entries.first?.title == "Attempts")
}
