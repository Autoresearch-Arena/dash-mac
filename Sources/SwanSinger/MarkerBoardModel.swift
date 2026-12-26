// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: State behind the board of markers beside the writing on Arena and Chat: whether it is open, the board of the
//          scenario you are on, the search, and where a click puts a marker. Boxes of the app and of the Arena page are
//          told apart by which of them has the keyboard: the side that had it last gets the marker, at its cursor. If
//          the page had it but no box there was used since, the last box of the app does. With no box at all it is copied.
//          Reads the open challenge, or the dossier for a chat about another one. It writes in one box and never sends.
// SRP/DRY check: Pass - sorting is SwanCore's MarkerBoard, typing in the page is ArenaPage, looks are MarkerBoardView.
import AppKit
import SwanCore
import SwiftUI

@MainActor @Observable
final class MarkerBoardModel {
    /// Where the next click puts a marker.
    enum Target: Equatable { case app(String), page(String), nowhere }
    struct Notice: Equatable { let text: String; var isProblem = false }

    /// The column beside the writing, the same on both screens.
    var isOpen = UserDefaults.standard.object(forKey: "markerBoardOpen") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isOpen, forKey: "markerBoardOpen") }
    }
    var search = "" { didSet { if search != oldValue { shown = board?.searching(for: search) } } }
    /// What the search leaves of the board. Nil when the scenario is not known, or not fetched yet.
    private(set) var shown: MarkerBoard?
    private(set) var count = 0
    private(set) var target = Target.nowhere
    /// What the last click did, when it did not simply put the marker in.
    private(set) var notice: Notice?

    @ObservationIgnored weak var desk: Desk?
    @ObservationIgnored private var board: MarkerBoard?
    @ObservationIgnored private var tag: ScenarioTag?
    @ObservationIgnored private var watching: (window: NSWindow, token: NSKeyValueObservation)?
    /// The box of the app that had the keyboard last. It keeps its cursor while something else has the keyboard.
    @ObservationIgnored private weak var lastView: NSTextView?
    /// When it got the keyboard. A box of the page counts only if it was used after that.
    @ObservationIgnored private var lastViewSince = Date.distantPast
    /// The page had the keyboard after that box.
    @ObservationIgnored private var isOnPage = false
    /// One click after the other, so that two quick ones land in order.
    @ObservationIgnored private var clicks: Task<Void, Never>?

    // MARK: The board

    /// Sorts the markers of a scenario. Called when the scenario or the challenge changes, never while you type.
    func show(_ tag: ScenarioTag?) {
        if tag != self.tag { (search, notice) = ("", nil) }
        self.tag = tag
        board = tag.flatMap(find).map { world, scene in
            // Some briefs explain the markers only once per world, so the others of the same world are read too.
            MarkerBoard(markers: scene.markers, brief: scene.background, siblings: world.scenes.filter { $0.id != scene.id }.map(\.background))
        }
        (shown, count) = (board?.searching(for: search), board?.cards.reduce(0) { $0 + $1.forms.count } ?? 0)
        Task { await refresh() }
    }

    private func find(_ tag: ScenarioTag) -> (World, World.Scene)? {
        let open = desk?.arena.challenge.flatMap { $0.slug == tag.challenge ? Dossier.worlds(in: $0) : nil } ?? []
        // The dossier also has scenarios that the Arena no longer lists.
        for world in open + (desk?.dossier.worlds.filter { $0.slug == tag.challenge } ?? []) {
            if let scene = world.scenes.first(where: { $0.id == tag.id }) { return (world, scene) }
        }
        return nil
    }

    // MARK: Where a click goes

    /// Follows the keyboard through the window, also while the board is closed.
    func watch(_ window: NSWindow) {
        guard watching?.window !== window else { return }
        watching = (window, window.observe(\.firstResponder, options: .initial) { [weak self] window, _ in
            MainActor.assumeIsolated { self?.keyboardMoved(to: window.firstResponder) }
        })
    }

    private func keyboardMoved(to responder: NSResponder?) {
        if let view = responder as? NSTextView, ExactTextView.boxName(of: view) != nil {
            (lastView, lastViewSince, isOnPage) = (view, .now, false)
        } else if let view = responder as? NSView, let page = desk?.arena.page?.view, view.isDescendant(of: page) {
            isOnPage = true
        } else { return }   // the search, a button, another list: the place you were writing in stays
        Task {
            await refresh()
            // The page learns of a click a moment after the window does.
            if isOnPage, (try? await Task.sleep(for: .milliseconds(200))) != nil { await refresh() }
        }
    }

    private enum Spot { case view(NSTextView, String), page(ArenaPage, FormField), nowhere }

    private func spot() async -> Spot {
        if !isOnPage, let box = appBox { return .view(box.view, box.name) }
        if let (page, field) = await pageBox() { return .page(page, field) }
        // Asked again: the box may have gone while the page was answering.
        return appBox.map { .view($0.view, $0.name) } ?? .nowhere
    }

    private var appBox: (view: NSTextView, name: String)? {
        guard let view = lastView, view.window != nil, let name = ExactTextView.boxName(of: view) else { return nil }
        return (view, name)
    }

    /// The box used last on the page, if it takes text and belongs to the scenario of the board.
    private func pageBox() async -> (ArenaPage, FormField)? {
        guard let arena = desk?.arena, let page = arena.page, page.view.window != nil, tag != nil, arena.tag == tag,
              arena.form == nil || arena.pageMatches, let field = try? await page.lastBox(after: appBox == nil ? .distantPast : lastViewSince), field.kind == nil else { return nil }
        return (page, field)
    }

    /// Looks again where a click would go. Reads only the page that is open, and asks the Arena for nothing.
    func refresh() async {
        let now: Target = switch await spot() {
        case .view(_, let name): .app(name)
        case .page(_, let field): .page(ArenaModel.name(of: field))
        case .nowhere: .nowhere
        }
        guard now != target else { return }
        (target, notice) = (now, nil)
    }

    // MARK: A click

    func put(_ marker: String) {
        guard let tag, let arena = desk?.arena else { return }
        let before = clicks
        clicks = Task {
            await before?.value
            // The click was meant for the tab that was in front then, whose boxes are no longer in reach.
            guard arena === desk?.arena else { return copy(marker) }
            await put(marker, of: tag)
        }
    }

    private func put(_ marker: String, of tag: ScenarioTag) async {
        guard tag == self.tag else { return }   // another scenario was opened while this click waited
        switch await spot() {
        case .view(let view, _):
            view.window?.makeFirstResponder(view)
            if view.hasMarkedText() { view.unmarkText() }   // a half typed accent stays as it is
            // Through the text view and not the text behind it: the cursor stays right, and Undo takes back just this.
            view.breakUndoCoalescing()
            view.insertText(marker, replacementRange: view.selectedRange())
            view.breakUndoCoalescing()
            view.scrollRangeToVisible(view.selectedRange())
            notice = nil
        case .page(let page, _):
            do {
                try await page.insert(marker, in: tag.id)
                notice = nil
            } catch { notice = Notice(text: error.localizedDescription, isProblem: true) }
            // Only afterwards: until then the page goes by the cursor it remembers. Not if you began to write elsewhere.
            if isOnPage || appBox == nil { page.view.window?.makeFirstResponder(page.view) }
        case .nowhere:
            Clipboard.copy(marker)
            notice = Notice(text: "Copied \(marker). Click in a box first, and it goes there by itself.")
        }
    }

    func copy(_ marker: String) {
        Clipboard.copy(marker)
        notice = Notice(text: "Copied \(marker)")
    }
}

/// Tells the board which window it is in.
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Reader(found) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Reader: NSView {
        let found: (NSWindow) -> Void
        init(_ found: @escaping (NSWindow) -> Void) { self.found = found; super.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }
        override func viewDidMoveToWindow() { if let window { found(window) } }
    }
}
