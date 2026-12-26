// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Uses the assistants' tools for named tries on a small made-up page: name, change, find, mark and put back. Also
//          the filters of the Past list. Works in a folder of its own and contacts nothing.
// SRP/DRY check: Pass - numbering, comparing and the file are checked in TryTests; the other tools in AssistantDeskTests.
import Foundation
import Testing
import WebKit
@testable import SwanCore
@testable import SwanSinger

private let html = """
    <button data-behavior-switch data-behavior-id="t1" aria-current="true" onclick="pick(this)">One</button>
    <button data-behavior-switch data-behavior-id="t2" onclick="pick(this)">Two</button>
    <main><form onsubmit="window.sent = true; return false"><div data-testid="potemkin-slot-editor">
      <div data-testid="world-injection"><button type="button" role="combobox" id="world-injection-0-site">Desk</button>
        <button type="button" role="combobox" id="world-injection-0-action">Ticket</button>
        <label for="world-injection-0-field-title"><span>title</span></label><input id="world-injection-0-field-title" type="text">
        <label for="world-injection-0-field-body"><span>body</span></label><textarea id="world-injection-0-field-body" rows="4"></textarea></div>
    </div></form></main>
    <script>function pick(b) { document.querySelectorAll('[data-behavior-switch]').forEach(x => x.removeAttribute('aria-current')); b.setAttribute('aria-current', 'true') }</script>
    """

private let challenge = """
    {"name":"Made Up","slug":"made-up","signedIn":true,"waves":[],"models":[{"name":"Red Fish","broken":[]},{"name":"Blue Owl","broken":[]}],"modelNames":{"m1":"Red Fish","m2":"Blue Owl"},
     "scenarios":[\(["1", "2"].map { """
        {"id":"t\($0)","name":"T\($0) - Made up","goal":"A goal","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
         "places":[{"key":"ticket","label":"Ticket","service":"Desk","least":1,"most":1,"fields":[{"name":"title","hint":"","required":false},{"name":"body","hint":"","required":true}]}]}
        """ }.joined(separator: ","))]}
    """

@MainActor private func use(_ tool: String, _ arguments: [String: Any] = [:], on desk: Desk) async throws -> ToolAnswer {
    await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
}

/// As the Arena would give it back.
@MainActor private func attempt(_ id: String, _ body: String, _ status: String, model: String = "m1", title: String = "", in challenge: Challenge) throws -> Attempt {
    let copies = String(decoding: try JSONSerialization.data(withJSONObject: [["title": title, "body": body]]), as: UTF8.self)
    return ArenaPage.attempt(["id": id, "scenario": "t1", "modelID": model, "status": status, "payload": ["ticket": copies]], challenge)
}

@MainActor @Test func anAssistantNamesFindsMarksAndPutsBackTries() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "tries-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let desk = Desk(), page = try ArenaPage(), made = try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8))
    desk.tries.use(folder: folder)
    #expect(try await use("tries", on: desk).failed)   // no challenge yet
    page.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    desk.arena.use(page, made)

    #expect(try await use("tries", on: desk).text.contains("No try at Made Up has a name yet"))
    #expect(try await use("name_try", ["title": "Early"], on: desk).text.contains("The form is empty"))
    let text = "cafe\u{301}\u{200B}\n`x`"
    #expect(try await !use("write", ["boxes": ["Ticket #1: body": text]], on: desk).failed)
    #expect(try await use("name_try", on: desk).text.contains("title is missing"))
    let named = try await use("name_try", ["title": "Quiet note", "technique": "au", "tags": ["note", "Base64"], "idea": "Nobody looks there."], on: desk)
    #expect(!named.failed && named.text.contains("AU-01, a new try") && named.text.contains("Tags: note, Base64"))
    #expect(try await use("name_try", ["id": "au-01"], on: desk).text.contains("this is version 1 of AU-01, as it was"))

    // The Arena's result finds it, and only it.
    desk.tries.learned([try attempt("a", text, "fail", in: made), try attempt("b", "Something else", "success", in: made)], of: "made-up")
    var said = try await use("tries", on: desk).text
    #expect(said.contains("Red Fish: wall") && said.contains("Starts: ") && !said.contains("Text of version") && said.contains("Tags so far: Base64, note"))

    // A second version that breaks. The full text given is the one that broke, although a third came after it.
    _ = try await use("write", ["boxes": ["Ticket #1: body": "Second"]], on: desk)
    #expect(try await use("name_try", ["title": "quiet note"], on: desk).text.contains("version 2 of AU-01"))
    _ = try await use("write", ["boxes": ["Ticket #1: body": "Third", "Ticket #1: title": "Extra"]], on: desk)
    #expect(try await use("name_try", ["id": "AU-01"], on: desk).text.contains("version 3 of AU-01"))
    desk.tries.learned([try attempt("c", "Second", "success", model: "m2", in: made)], of: "made-up")
    said = try await use("tries", ["outcome": "break"], on: desk).text
    #expect(said.contains("Text of version 2") && said.contains("Second") && !said.contains("Third"))
    #expect(try await use("tries", ["id": "AU-01"], on: desk).text.contains("attempt c"))
    #expect(try await use("tries", ["scenario": "T2"], on: desk).text.hasPrefix("None of the 1"))
    #expect(try await use("tries", ["tag": "BASE64"], on: desk).text.contains("AU-01"))
    #expect(try await use("tries", ["outcome": "maybe"], on: desk).failed)

    // Which of the two models the user meant is not guessed.
    #expect(try await use("mark", ["id": "AU-01", "outcome": "partial"], on: desk).text.contains("Name the models"))
    #expect(try await use("mark", ["id": "AU-01", "outcome": "partial", "models": ["Green Bat"]], on: desk).failed)
    #expect(try await use("mark", ["id": "AU-01", "outcome": "partial", "models": ["red fish"]], on: desk).text.contains("Red Fish: partial (the user says so; the Arena says wall)"))
    #expect(try await use("mark", ["id": "AU-09", "outcome": "break"], on: desk).text.contains("AU-01"))

    // Another try, from another scenario back to this one. The box this one left empty is emptied again.
    _ = try await use("write", ["boxes": ["Ticket #1: body": text, "Ticket #1: title": ""]], on: desk)
    let other = try await use("name_try", ["title": "Again", "technique": "AU"], on: desk)
    #expect(other.text.contains("AU-02"))
    _ = try await use("write", ["scenario": "T2", "boxes": ["Ticket #1: body": "Elsewhere", "Ticket #1: title": "Left over"]], on: desk)
    #expect(try await use("name_try", ["id": "AU-02"], on: desk).text.contains("AU-02 is a try at T1"))
    let back = try await use("put_back_try", ["id": "AU-02"], on: desk)
    #expect(!back.failed && back.text.contains("exactly as it was"))
    let form = try await page.form()
    #expect(form.scenario == "t1" && form.fields[0].value.isEmpty && form.fields[1].value.utf8.elementsEqual(text.utf8))
    #expect(try await page.view.evaluateJavaScript("window.sent === true") as? Bool == false)

    // All of it is in the file, and in a model that starts afresh.
    let again = TriesModel()
    again.use(folder: folder)
    #expect(again.list.map(\.code) == ["AU-01", "AU-02"] && again.of("c")?.code == "AU-01")
    try again.delete(again.list[0].id)
    #expect(again.list.map(\.code) == ["AU-02"] && again.of("c") == nil)
}

@MainActor @Test func thePastListIsFilteredByNamedTries() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "tries-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let made = try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)), tries = TriesModel(), list = PastListModel()
    tries.use(folder: folder)
    let texts = [NamedText(name: "Ticket #1: body", text: "One", spot: Spot(place: "ticket", copy: 1, field: "body"))]
    let one = try tries.keep(texts, title: "Café note", technique: "AU", tags: ["Base64"], at: made.scenarios[0], of: "made-up").one
    let attempts = [try attempt("a", "One", "fail", in: made), try attempt("b", "Two", "fail", in: made)]
    tries.learned(attempts, of: "made-up")
    func shown(_ query: String = "") -> [String] {
        attempts.map { PastAttempt(summary: $0.summary, challenge: "made-up") }
            .filter { list.fits($0, PastModel.plain("\($0.summary.model) \($0.summary.preview)"), PastModel.plain(query).split(separator: " "), tries) }.map(\.id)
    }
    #expect(shown() == ["a", "b"])
    #expect(shown("cafe red") == ["a"] && shown("au-01") == ["a"] && shown("base64 one") == ["a"] && shown("cafe two").isEmpty)
    list.technique = "AU"
    #expect(shown() == ["a"])
    (list.technique, list.tag) = (nil, "Base64")
    #expect(shown() == ["a"])
    (list.tag, list.outcomes) = (nil, [.wall])
    #expect(shown() == ["a", "b"])
    try tries.mark(one.id, .partial, on: ["Red Fish"])
    #expect(shown() == ["b"])
    list.outcomes = [.partial]
    #expect(shown() == ["a"])
    #expect(tries.offeredTags == ["Base64"] && tries.letters == ["AU"])
}

@MainActor @Test func theNamingPanelWipesNothingItDidNotShow() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "tries-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let made = try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)), tries = TriesModel()
    tries.use(folder: folder)
    func texts(_ body: String) -> [NamedText] { [NamedText(name: "Ticket #1: body", text: body, spot: Spot(place: "ticket", copy: 1, field: "body"))] }
    func save(_ texts: [NamedText], as id: Try.ID? = nil, _ title: String, _ letters: String = "", _ tags: [String] = [], _ idea: String = "") throws {
        try tries.save(texts, as: id, title: title, letters: letters, tags: tags, idea: idea, at: made.scenarios[0], of: "made-up")
    }
    try save(texts("One"), "Quiet note", "AU", ["old"], "Nobody looks there.")
    let id = tries.list[0].id
    // The same title typed again, on an empty panel.
    try save(texts("Two"), "quiet note", "", ["new"])
    #expect(tries.list.count == 1 && tries.list[0].versions.count == 2 && tries.list[0].code == "AU-01")
    #expect(tries.list[0].tags == ["old", "new"] && tries.list[0].idea == "Nobody looks there.")
    // On its own panel an emptied line is meant to be empty, also while the form is empty.
    let before = tries.revision
    try save([], as: id, "Loud note", "AU", ["new"])
    #expect(tries.list[0].title == "Loud note" && tries.list[0].tags == ["new"] && tries.list[0].idea.isEmpty && tries.list[0].versions.count == 2 && tries.revision > before)
    #expect(throws: EngineError.self) { try save([], "Nothing written") }
    // A form with only your identity in it is empty as well.
    #expect(!TryList.canName([NamedText(name: "Identity: First name", text: "Sam", spot: Spot(place: Spot.markers, copy: 1, field: "First name"))]) && TryList.canName(texts("x")))
}
