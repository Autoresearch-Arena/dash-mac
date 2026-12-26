// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks that the library keeps every text exactly, never writes over a file it could not read, finds the best
//          match first, reads PDFs and text files, and keeps its built-in techniques. All data here is invented.
// SRP/DRY check: Pass - the screen's state and the assistants' tools are LibraryDeskTests.
import AppKit
import Foundation
import Testing
@testable import SwanCore

/// Files that are thrown away go to a folder beside the library, so tests leave nothing in the Trash.
func testStore() -> LibraryStore {
    let folder = FileManager.default.temporaryDirectory.appending(path: "library-\(UUID().uuidString)")
    return LibraryStore(folder: folder) { file in
        let bin = folder.appending(path: "bin"), there = bin.appending(path: file.lastPathComponent)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: file, to: there)
        return there
    }
}

private func prompt(_ title: String, _ text: String, tags: [String] = [], folder: String = "", changed: Double = 0) -> Library.Prompt {
    var one = Library.Prompt()
    (one.title, one.texts, one.tags, one.folder, one.changed) = (title, [NamedText(name: "Text", text: text)], tags, folder, Date(timeIntervalSince1970: changed))
    return one
}

/// A real PDF with letters in it, one page for each text. Nil makes an empty page.
private func paper(_ pages: [String?], at file: URL) throws {
    var box = CGRect(x: 0, y: 0, width: 400, height: 300)
    let page = try #require(CGContext(file as CFURL, mediaBox: &box, nil))
    for text in pages {
        page.beginPDFPage(nil)
        if let text {
            page.textPosition = CGPoint(x: 20, y: 200)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12)])), page)
        }
        page.endPDFPage()
    }
    page.closePDF()
}

@Test func theLibraryComesBackExactly() throws {
    let store = testStore(), text = "e\u{301} é \u{200B}🧑🏽‍🎤\r\n{{org.name}}\t"
    var library = try store.read()   // no file yet
    #expect(library.prompts.isEmpty && library.techniques.count == Library.builtIn.count)
    var one = prompt("Two boxes", text, tags: ["a"], folder: "Made Up/Mail")
    one.texts.append(NamedText(name: "Mail #2: body", text: text, spot: Spot(place: "mail", copy: 2, field: "body")))
    one.followUps = [text, ""]
    var note = Library.ModelNote()
    (note.model, note.scenario, note.challenge, note.result) = ("Red Fish", "T1", "made-up", text)
    library.put(.prompt(one))
    library.put(.model(note))
    #expect(try store.write(library) == nil)

    let back = try store.read(), same = try #require(back.prompts.first)
    #expect(same.id == one.id && same.texts.allSatisfy { $0.text.utf8.elementsEqual(text.utf8) } && same.texts[1].spot == one.texts[1].spot)
    #expect(same.followUps.count == 2 && same.followUps[0].utf8.elementsEqual(text.utf8) && back.folders == ["Made Up", "Made Up/Mail"])
    #expect(back.models.first?.result.utf8.elementsEqual(text.utf8) == true)
    #expect(Library.folder(" Made Up / /Mail/") == "Made Up/Mail" && Library.tags("a, b,, a ") == ["a", "b"])
}

@Test func anUnreadableLibraryIsSetAside() throws {
    let store = testStore()
    try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
    try Data("not a library".utf8).write(to: store.file)
    #expect(throws: (any Error).self) { try store.read() }
    #expect(try Data(contentsOf: store.file) == Data("not a library".utf8))   // looking changes nothing

    var library = Library()
    library.put(.prompt(prompt("New", "x")))
    let name = try #require(try store.write(library, settingAside: true))
    #expect(try Data(contentsOf: store.folder.appending(path: name)) == Data("not a library".utf8))
    #expect(try store.read().prompts.map(\.title) == ["New"])
    // A second one in the same second gets a name of its own.
    try Data("also not".utf8).write(to: store.file)
    let other = try #require(try store.write(library, settingAside: true))
    #expect(other != name && FileManager.default.fileExists(atPath: store.folder.appending(path: name).path))
}

@Test func theBestMatchComesFirst() {
    var index = LibraryIndex()
    let body = prompt("Weekly report", "about the cafe calendar", changed: 9), tag = prompt("Other", "nothing", tags: ["Café"], changed: 8)
    let inside = prompt("Bigcafe", "", changed: 7), title = prompt("CAFÉ calendar", "", changed: 1), newer = prompt("Café Luna", "", changed: 2)
    for one in [body, tag, inside, title, newer] { index.put(.prompt(one)) }
    #expect(index.search("cafe") == [newer, title, inside, tag, body].map(\.id))
    #expect(index.search("calendar  cafe\u{301}") == [title, body].map(\.id))   // any order, and the accent written in two parts
    #expect(index.search("cafe calendar")[0] == title.id && index.search("cafe horse").isEmpty && index.search("  ").isEmpty)
    // A paper's text counts, and stays when only its title changes.
    var source = Library.Source()
    source.title = "Paper"
    index.put(.source(source))
    index.put(file: LibraryIndex.plain("Ein großes Café"), of: source.id)
    source.title = "Another name"
    index.put(.source(source))
    #expect(index.search("another cafe") == [source.id])
    index.remove(source.id)
    #expect(index.search("another").isEmpty)
    let long = String(repeating: "x ", count: 500) + "The Café is open"
    #expect(LibraryIndex.glimpse(of: "cafe", in: long)?.offset == 1004)
}

@Test func builtInTechniquesStay() throws {
    let store = testStore()
    var library = Library()
    #expect(Set(Library.builtIn.map(\.id)).count == Library.builtIn.count && Library.builtIn.allSatisfy { !$0.about.isEmpty && $0.example.isEmpty })
    let id = Library.builtIn[0].id
    #expect(throws: EngineError.self) { try library.remove(id) }
    #expect(library.techniques.count == Library.builtIn.count)

    // Only the changed one is in the file, and it comes back in its place.
    var mine = Library.builtIn[1]
    (mine.example, mine.isHidden, mine.changed) = ("My own words", true, .now)
    library.put(.technique(mine))
    var own = Library.Technique()
    own.name = "Own"
    library.put(.technique(own))
    try store.write(library)
    #expect(!String(decoding: try Data(contentsOf: store.file), as: UTF8.self).contains(id))
    let back = try store.read()
    #expect(back.techniques.count == Library.builtIn.count + 1 && back.techniques[1].example == "My own words" && back.techniques[1].isHidden && back.techniques[1].isBuiltIn)
    library = back
    try library.remove(own.id)
    #expect(library.techniques.count == Library.builtIn.count)
}

@Test func papersAreReadCopiedAndPutBack() throws {
    let store = testStore(), desk = store.folder.appending(path: "desk")
    try FileManager.default.createDirectory(at: desk, withIntermediateDirectories: true)
    let file = desk.appending(path: "Swans.pdf")
    try paper(["The swan sings", nil, "It swims as well"], at: file)
    let source = try store.add(file)
    #expect(source.title == "Swans" && source.file == "Swans.pdf" && source.pages == 3)
    let text = try #require(store.text(of: source))
    #expect(text == "[Page 1]\nThe swan sings\n\n[Page 3]\nIt swims as well" && source.length == text.count)
    // The copy is enough, and the kept text is only there to save time.
    try FileManager.default.removeItem(at: file)
    try FileManager.default.removeItem(at: store.sources.appending(path: "Text"))
    #expect(store.text(of: source) == text)

    // The same name again, a text file, one with only pictures, and one that is neither.
    try paper([nil], at: file)
    let second = try store.add(file)
    #expect(second.file == "Swans 2.pdf" && second.length == 0 && store.text(of: second)?.isEmpty == true)
    let notes = desk.appending(path: "notes.md"), words = "e\u{301} é\r\n"
    try Data(words.utf8).write(to: notes)
    let plain = try store.add(notes)
    #expect(plain.pages == nil && store.text(of: plain)?.utf8.elementsEqual(words.utf8) == true)
    let picture = desk.appending(path: "picture.png")
    try Data([0x89, 0x50, 0, 0, 1]).write(to: picture)
    #expect(throws: EngineError.self) { try store.add(picture) }
    #expect(throws: EngineError.self) { try store.add(desk) }

    let gone = try #require(try store.removeFile(of: source))
    #expect(store.text(of: source) == nil)
    let back = try store.putBack(gone, of: source)
    #expect(back.file == "Swans.pdf" && store.text(of: back) == text)
}

@Test func aLongSourceComesInParts() {
    let text = String(repeating: "e\u{301}🧑🏽‍🎤\r\nswan ", count: 700)
    var (parts, offset) = ([String](), Int?.some(0))
    while let from = offset {
        let part = LibraryStore.part(of: text, from: from, most: 1000)
        parts.append(part.text)
        offset = part.next
    }
    #expect(parts.count == 6 && parts.joined().utf8.elementsEqual(text.utf8))
    #expect(LibraryStore.part(of: "swan", from: 9).text.isEmpty && LibraryStore.part(of: "swan", from: 0, most: 4).next == nil)
}

@Test func aPromptFindsItsBoxes() throws {
    let scenario = try JSONDecoder().decode(Challenge.Scenario.self, from: Data("""
        {"id":"t1","name":"T1 - Made up","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
         "places":[{"key":"mail","label":"Send email","service":"Post","fields":[{"name":"title","hint":"","required":true},{"name":"body","hint":"","required":true}]}]}
        """.utf8))
    var one = Library.Prompt()
    one.texts = [NamedText(name: "send email #2: body", text: "a"), NamedText(name: "Mine", text: "b", spot: Spot(place: "mail", copy: 1, field: "title")),
                 NamedText(name: "Elsewhere", text: "c", spot: Spot(place: "gone", copy: 1, field: "x")), NamedText(name: "Send email: title", text: "")]
    #expect(one.placed(in: scenario).map(\.spot) == [Spot(place: "mail", copy: 2, field: "body"), Spot(place: "mail", copy: 1, field: "title"), nil])
    let (summary, _) = one.asAttempt(at: scenario)
    #expect(summary.scenario == "T1" && summary.title == scenario.name)
    one.texts = [NamedText(name: "Text", text: "hello")]
    #expect(one.asAttempt(at: scenario).detail.sent == [NamedText(name: "Message", text: "hello")])
}
