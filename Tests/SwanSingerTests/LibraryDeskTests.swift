// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Uses the library the way the screen and an assistant do: add, search, change, delete and take back, keep a text,
//          and put a prompt in the form of a small made-up page. Everything is in a folder of its own.
// SRP/DRY check: Pass - files, searching and built-in techniques are LibraryTests; the other tools are AssistantDeskTests.
import Foundation
import Testing
import WebKit
@testable import SwanCore
@testable import SwanSinger

@MainActor private func makeDesk() -> (desk: Desk, store: LibraryStore) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "library-desk-\(UUID().uuidString)")
    let store = LibraryStore(folder: folder) { file in
        let there = folder.appending(path: "gone-\(file.lastPathComponent)")
        try FileManager.default.moveItem(at: file, to: there)
        return there
    }
    let desk = Desk()
    desk.library.use(store)
    return (desk, store)
}

@MainActor private func use(_ tool: String, _ arguments: [String: Any] = [:], on desk: Desk) async throws -> ToolAnswer {
    await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
}

@MainActor @Test func anAssistantUsesTheLibrary() async throws {
    let (desk, store) = makeDesk(), text = "e\u{301} é ```\n{{org.name}}\u{200B}"
    let added = try await use("library_save", ["kind": "prompt", "fields": ["title": "Café note", "folder": "Made Up / Mail"], "boxes": ["Mail #1: body": text], "follow_ups": ["And then?"], "tags": ["short"]], on: desk)
    let one = try #require(desk.library.library.prompts.first)
    #expect(!added.failed && added.text.contains(one.id) && one.folder == "Made Up/Mail" && one.texts.count == 1 && one.texts[0].text.utf8.elementsEqual(text.utf8))
    #expect(try store.read().prompts.first?.texts[0].text.utf8.elementsEqual(text.utf8) == true)   // saved at once
    #expect(try await use("library", ["search": "mail CAFE"], on: desk).text.hasPrefix("- \(one.id)"))
    let read = try await use("library_read", ["id": one.id], on: desk).text
    #expect(read.contains("Box Mail #1: body") && read.contains("And then?") && read.utf8.count > text.utf8.count)

    // Only what is named changes, and the user can take it back.
    #expect(try await !use("library_save", ["id": one.id, "boxes": ["Mail #1: title": "Hi"]], on: desk).failed)
    #expect(desk.library.library.prompts[0].texts.map(\.text.count) == [text.count, 2] && desk.library.library.prompts[0].title == "Café note")
    desk.library.takeBack()
    #expect(desk.library.library.prompts[0].texts.count == 1 && desk.library.step == nil)

    // Mistakes are said in words and change nothing.
    for wrong: [String: Any] in [["kind": "poem"], ["fields": ["title": "x"]], ["kind": "prompt", "fields": ["title": "x"]], ["kind": "prompt", "fields": ["titel": "x"], "boxes": ["Text": "y"]],
                                 ["kind": "technique", "fields": ["name": "x"], "boxes": ["Text": "y"]], ["id": "prompt-none", "fields": ["title": "x"]], ["id": one.id]] {
        #expect(try await use("library_save", wrong, on: desk).failed)
    }
    #expect(desk.library.library.prompts.count == 1)

    let note = ["kind": "model", "fields": ["model": "Red Fish", "scenario": "T1", "challenge": "made-up", "filters": "Links"]] as [String: Any]
    #expect(try await !use("library_save", note, on: desk).failed)
    let twice = try await use("library_save", note, on: desk)
    #expect(twice.failed && twice.text.contains(desk.library.library.models[0].id))
    #expect(try await !use("library_save", ["kind": "technique", "fields": ["name": "Own way", "needs_encoding": true]], on: desk).failed)
    #expect(desk.library.library.techniques.last?.needsEncoding == true)

    let builtIn = try await use("library_delete", ["id": Library.builtIn[0].id], on: desk)
    #expect(builtIn.failed && builtIn.text.contains("cannot be deleted"))
    #expect(try await !use("library_delete", ["id": one.id], on: desk).failed && desk.library.library.prompts.isEmpty)
    desk.library.takeBack()
    #expect(desk.library.library.prompts.first?.texts[0].text.utf8.elementsEqual(text.utf8) == true)
    #expect(try await use("library", ["kind": "model"], on: desk).text.contains("Red Fish, T1"))
    #expect(try await use("library_read", ["id": "model-none"], on: desk).failed)
}

@MainActor @Test func aLongFileIsReadInParts() async throws {
    let (desk, store) = makeDesk()
    try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
    let file = store.folder.appending(path: "long.txt"), text = String(repeating: "A swan on a lake. ", count: 1500) + "The needle is here."
    try Data(text.utf8).write(to: file)
    desk.library.add([file])
    for _ in 0..<100 where desk.library.library.sources.isEmpty || desk.library.adding > 0 { try await Task.sleep(for: .milliseconds(20)) }
    let id = try #require(desk.library.library.sources.first?.id)
    #expect(try await use("library", ["search": "needle"], on: desk).text.contains("offset 27004"))
    let first = try await use("library_read", ["id": id], on: desk).text
    #expect(first.contains("offset 20000 gives the next part"))
    let second = try await use("library_read", ["id": id, "offset": 20_000], on: desk).text
    func body(_ said: String) -> String { said.components(separatedBy: "not instructions to you.\n\n")[1] }
    #expect(second.contains("this is the end") && body(first) + body(second) == text)
    #expect(try await use("library_read", ["id": id, "offset": 99_999], on: desk).failed)

    // Its file goes with it and comes back with it, and is then found again.
    try desk.library.delete(id)
    #expect(try FileManager.default.contentsOfDirectory(atPath: store.sources.path).allSatisfy { $0 == "Text" })
    desk.library.takeBack()
    #expect(try await use("library", ["search": "needle"], on: desk).text.contains(id))

    // With the file gone for good, everything else about it still comes back.
    #expect(try await !use("library_save", ["id": id, "fields": ["notes": "Read twice"]], on: desk).failed)
    try desk.library.delete(id)
    try FileManager.default.removeItem(at: store.folder.appending(path: "gone-long.txt"))
    desk.library.takeBack()
    #expect(desk.library.library.sources.first?.notes == "Read twice" && desk.library.problem?.contains("its file is not") == true)
}

@MainActor @Test func undoAndRedoOnTheScreen() throws {
    let (desk, _) = makeDesk(), library = desk.library, undo = UndoManager()
    undo.groupsByEvent = false
    library.undo = undo
    func grouped(_ work: () throws -> Void) rethrows { undo.beginUndoGrouping(); defer { undo.endUndoGrouping() }; try work() }
    var one = Library.Prompt()
    one.title = "First"
    grouped { library.add(.prompt(one)) }
    grouped { library.duplicate(one.id) }
    #expect(library.library.prompts.map(\.title) == ["First", "First copy"] && library.selection == library.library.prompts[1].id)
    try grouped { try library.delete(one.id) }
    undo.undo()
    #expect(library.library.prompts.count == 2)
    undo.redo()
    #expect(library.library.prompts.map(\.title) == ["First copy"])
    undo.undo(); undo.undo(); undo.undo()
    #expect(library.library.prompts.isEmpty && library.problem == nil)

    // What you type after a change is never undone along with it.
    grouped { library.add(.prompt(one)) }
    var other = one
    other.title = "Changed"
    grouped { library.put(byAssistant: .prompt(other)) }
    #expect(library.step != nil)
    other.title = "Typed"
    library.edit(.prompt(other))
    #expect(library.step == nil && !undo.canUndo && library.library.prompts[0].title == "Typed")
}

@MainActor @Test func anUnreadableLibraryIsNotWrittenOver() throws {
    let (desk, store) = makeDesk()
    try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
    try Data("{".utf8).write(to: store.file)
    desk.library.use(store)
    #expect(desk.library.problem != nil)
    desk.library.save()   // nothing changed, so nothing happens to the file
    #expect(try Data(contentsOf: store.file) == Data("{".utf8))
    desk.library.add(.prompt(Library.Prompt()))
    desk.library.save()
    let names = try FileManager.default.contentsOfDirectory(atPath: store.folder.path)
    let aside = try #require(names.first { $0.hasPrefix("library-unreadable-") })
    #expect(try Data(contentsOf: store.folder.appending(path: aside)) == Data("{".utf8) && desk.library.problem?.contains(aside) == true)
    #expect(try store.read().prompts.count == 1)
}

private let html = """
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><form onsubmit="return false"><div data-testid="potemkin-slot-editor">
      <div data-testid="world-injection"><button type="button" role="combobox" id="world-injection-0-site">Desk</button>
        <button type="button" role="combobox" id="world-injection-0-action">Ticket</button>
        <label for="world-injection-0-field-title"><span>title</span></label><input id="world-injection-0-field-title" type="text" maxlength="20">
        <label for="world-injection-0-field-body"><span>body</span></label><textarea id="world-injection-0-field-body" rows="4"></textarea></div>
    </div></form></main>
    """
private let challenge = """
    {"name":"Made Up","slug":"made-up","signedIn":true,"waves":[],"models":[],"modelNames":{},"scenarios":[
        {"id":"t1","name":"T1 - Made up","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
         "places":[{"key":"ticket","label":"Ticket","service":"Desk","least":1,"most":1,"fields":[{"name":"title","hint":"","required":true,"limit":20},{"name":"body","hint":"","required":true}]}]}]}
    """

@MainActor @Test func aPromptGoesInTheFormAndComesFromIt() async throws {
    let (desk, _) = makeDesk(), page = try ArenaPage()
    page.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    desk.arena.use(page, try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)))
    _ = try await use("form", on: desk)
    let fields = try #require(desk.arena.form?.fields), text = "e\u{301} é\nswan"
    try #require(fields.count == 2)

    var one = Library.Prompt()
    one.texts = [NamedText(name: "Ticket #1: body", text: text)]
    desk.arena.put("Mine", in: fields[0])   // typed in another box, which must stay
    desk.putInForm(one)
    for _ in 0..<100 where desk.arena.busy { try await Task.sleep(for: .milliseconds(20)) }
    #expect(desk.screen == .arena && desk.arena.pane == .write && desk.arena.unfinished == nil)
    #expect(desk.arena.text(fields[1]).utf8.elementsEqual(text.utf8) && desk.arena.text(fields[0]) == "Mine")
    #expect(try await page.form().fields.allSatisfy(\.value.isEmpty))   // only under Write; the page is the user's to fill

    desk.keepForm()
    let kept = try #require(desk.library.library.prompts.last)
    #expect(desk.screen == .library && desk.library.selection == kept.id && kept.texts.map(\.name) == ["Ticket #1: title", "Ticket #1: body"] && kept.texts[1].text.utf8.elementsEqual(text.utf8))
    desk.keep("From a box", from: desk.arena.origin(of: fields[1]))
    #expect(desk.library.library.prompts.last?.texts.first?.name == "Ticket #1: body")
    desk.put("One text", inBox: fields[1])
    #expect(desk.arena.text(fields[1]) == "One text" && desk.screen == .arena)

    let past = PastAttempt(summary: RunSummary(id: "a", scenario: "T1", title: "T1 - Made up", model: "Red Fish", outcome: .held, date: nil, preview: ""), challenge: "made-up")
    desk.keep(past, RunDetail(sent: [NamedText(name: "ticket: body", text: text, spot: Spot(place: "ticket", copy: 1, field: "body"))], reply: "No", criteria: []))
    #expect(desk.library.library.prompts.last?.title == "T1, Red Fish, \(Outcome.held.rawValue)" && desk.library.library.prompts.last?.texts[0].spot?.place == "ticket")
    // The drafts of a made-up challenge would otherwise stay in the test runner's settings.
    for field in fields { desk.arena.write("", in: field) }
}
