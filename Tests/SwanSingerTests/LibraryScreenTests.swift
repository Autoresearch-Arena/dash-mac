// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What must not happen while somebody works on the Library screen: another item opening under what they type, a
//          message that goes by itself, papers a search leaves out, Undo reaching the library from another screen, and a
//          dropped paper that ends up as a file name in a prompt. Everything is made up and in a folder of its own.
// SRP/DRY check: Pass - adding, deleting, the form and the assistants' tools are LibraryDeskTests.
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import SwanCore
@testable import SwanSinger

@MainActor private func makeDesk(_ library: Library = Library()) throws -> (desk: Desk, store: LibraryStore) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "library-screen-\(UUID().uuidString)")
    let store = LibraryStore(folder: folder) { file in
        let there = folder.appending(path: "gone-\(file.lastPathComponent)")
        try FileManager.default.moveItem(at: file, to: there)
        return there
    }
    try store.write(library)
    let desk = Desk()
    desk.library.use(store)
    return (desk, store)
}

private func prompt(_ title: String) -> Library.Prompt {
    var one = Library.Prompt()
    one.title = title
    return one
}

private func file(_ name: String, _ text: String, in store: LibraryStore) throws -> URL {
    let file = store.folder.appending(path: name)
    try Data(text.utf8).write(to: file)
    return file
}

@MainActor private func settled(_ library: LibraryModel) async throws {
    for _ in 0..<200 where library.adding > 0 || library.isLooking { try await Task.sleep(for: .milliseconds(20)) }
    try #require(library.adding == 0 && !library.isLooking)
}

@MainActor @Test func whatYouTypeInStaysOpen() async throws {
    let a = prompt("Alpha"), b = prompt("Beta")
    var start = Library()
    for one in [a, b] { start.put(.prompt(one)) }
    let library = try makeDesk(start).desk.library
    #expect(library.selection == a.id)   // only because it is the first
    var typed = a
    typed.title = "Zulu"
    library.edit(.prompt(typed))
    #expect(library.selection == a.id && library.listed(.prompt).map(\.id) == [b.id, a.id])

    // The same for what an assistant adds before it, and for a search that no longer finds it.
    library.show(b.id)
    library.put(byAssistant: .prompt(prompt("Aardvark")))
    #expect(library.selection == b.id)
    library.query = "beta"
    try await settled(library)
    #expect(library.selection == b.id && library.found == [b.id])
    typed = b
    typed.title = "Bet"
    library.edit(.prompt(typed))
    try await settled(library)
    #expect(library.selection == b.id)
    library.query = "beta "
    try await settled(library)
    #expect(library.found.isEmpty && library.selection == nil)

    // After a deletion the next one that was found opens.
    library.query = "a"
    try await settled(library)
    let found = library.found
    library.selection = found[0]
    let next = try #require(found.count > 1 ? found[1] : nil)
    if library.library.item(found[0])?.kind == .prompt {
        try library.delete(found[0])
        #expect(library.selection == next)
    }
}

@MainActor @Test func everyPaperIsSearchedAndMessagesStay() async throws {
    let (desk, store) = try makeDesk(), library = desk.library
    var start = Library()
    start.put(.source(try store.add(try file("old.txt", "oldneedle", in: store))))
    try store.write(start)
    library.use(store)
    // Adding one before anything was searched for must not leave the earlier ones out.
    library.add([try file("new.txt", "newneedle", in: store), try file("picture.png", "a\0b", in: store)])
    try await settled(library)
    #expect(await library.find("oldneedle").count == 1)
    #expect(await library.find("newneedle").count == 1)
    #expect(library.problem?.contains("picture.png") == true)
    try await Task.sleep(for: .milliseconds(800))   // it has saved itself by now
    #expect(try store.read().sources.count == 2 && library.problem?.contains("picture.png") == true)
    library.forgetProblem()
    #expect(library.problem == nil)

    // A file that was read while you typed does not open over it.
    let mine = prompt("Mine")
    library.add(.prompt(mine))
    library.add([try file("late.txt", "x", in: store)])
    var typed = mine
    typed.title = "Mine, longer"
    library.edit(.prompt(typed))
    try await settled(library)
    #expect(library.selection == mine.id && library.library.sources.count == 3 && library.step?.said.contains("late") == true)
}

@MainActor @Test func undoStaysOnItsScreenAndItsItem() throws {
    let library = try makeDesk().desk.library, undo = UndoManager(), a = prompt("A"), b = prompt("B")
    undo.groupsByEvent = false
    func grouped(_ work: () throws -> Void) rethrows { undo.beginUndoGrouping(); defer { undo.endUndoGrouping() }; try work() }
    library.undo = undo
    grouped { library.add(.prompt(b)) }
    try grouped { try library.delete(b.id) }
    grouped { library.add(.prompt(a)) }
    var typed = a
    typed.notes = "Long work"
    library.edit(.prompt(typed))
    // Typing in A gives up the way back of A alone.
    while undo.canUndo, library.library.item(b.id) == nil { undo.undo() }
    #expect(library.library.prompts.map(\.id).sorted() == [a.id, b.id].sorted() && library.library.prompts.first { $0.id == a.id }?.notes == "Long work")

    library.undo = nil   // another screen shows
    #expect(!undo.canUndo)
    library.put(byAssistant: .prompt(prompt("C")))
    #expect(!undo.canUndo && library.step != nil)
}

@MainActor @Test func anAssistantIsToldWhatWasNotSaved() async throws {
    var note = Library.ModelNote()
    (note.model, note.scenario) = ("Red Fish", "all the mail ones")
    var start = Library()
    start.put(.model(note))
    let desk = try makeDesk(start).desk
    func use(_ tool: String, _ arguments: [String: Any]) async throws -> ToolAnswer {
        await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
    }
    let list = try await use("library_save", ["kind": "prompt", "fields": ["title": "x", "tags": ["a"]], "boxes": ["Text": "y"]])
    #expect(list.failed && list.text.contains("tags") && desk.library.library.prompts.isEmpty)
    #expect(try await use("library", ["search": "fish", "kind": "prompt"]).text.contains("Other kinds have 1"))
}

// MARK: Dropping files

/// A drag with files or a text, as Finder hands it over.
@MainActor private final class Drag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard(name: NSPasteboard.Name("swan-test-\(UUID().uuidString)"))
    var draggingLocation = NSPoint.zero
    weak var draggingDestinationWindow: NSWindow?
    init(_ things: [any NSPasteboardWriting]) { super.init(); draggingPasteboard.clearContents(); draggingPasteboard.writeObjects(things) }
    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggedImageLocation: NSPoint { draggingLocation }
    nonisolated var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func resetSpringLoading() {}
}

@MainActor private func views<One: NSView>(_ type: One.Type, in view: NSView) -> [One] {
    (view as? One).map { [$0] } ?? [] + view.subviews.flatMap { views(type, in: $0) }
}

@MainActor @Test func aPaperDroppedOnABoxGoesInTheLibrary() async throws {
    var one = prompt("Mine")
    one.texts = [NamedText(name: "Text", text: "Keep this")]
    var start = Library()
    start.put(.prompt(one))
    let (desk, store) = try makeDesk(start), paper = try file("Paper.txt", "words", in: store)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let host = NSHostingView(rootView: LibraryView(model: desk.library).environment(desk))
    window.contentView = host
    window.alphaValue = 0
    window.orderBack(nil)
    defer { window.close() }
    for _ in 0..<100 where views(ExactTextView.FileTextView.self, in: host).isEmpty { try await Task.sleep(for: .milliseconds(30)) }
    let box = try #require(views(ExactTextView.FileTextView.self, in: host).first { $0.string == "Keep this" })
    let drag = Drag([paper as NSURL])
    drag.draggingDestinationWindow = window
    #expect(box.draggingEntered(drag) == .copy && box.prepareForDragOperation(drag) && box.performDragOperation(drag))
    try await settled(desk.library)
    #expect(desk.library.library.sources.map(\.title) == ["Paper"])
    #expect(desk.library.library.prompts[0].texts[0].text == "Keep this" && box.string == "Keep this")
}
