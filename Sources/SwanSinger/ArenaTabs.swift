// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The tabs on the Arena screen, one for each try: their order, which one is in front, making, copying, moving and
//          closing them, and keeping them between launches. Also whose page is on the screen, because the page's menus take
//          only real clicks: a tab behind that needs those shows its page for that moment, while you stay in your own tab.
//          A page is opened when its tab is first shown or used, never all of them at the start.
// SRP/DRY check: Pass - one tab is ArenaModel and ArenaTab, what tabs share is ArenaShared, the row of tabs is ArenaTabRow.
import AppKit
import SwanCore

@MainActor @Observable
final class ArenaTabs {
    static let most = 8

    /// Closing a tab that still holds something of yours.
    struct Question: Identifiable { let id: UUID; let title, reason: String }

    let shared: ArenaShared
    /// Never empty.
    private(set) var list: [ArenaModel]
    private(set) var frontTab: UUID
    var front: ArenaModel { list.first { $0.tab == frontTab } ?? list[0] }
    var room: Int { max(0, Self.most - list.count) }
    var question: Question?
    /// The tab whose name is being changed.
    var renaming: UUID?
    /// True while copies are being made, one after the other.
    private(set) var isCopying = false

    /// The tab whose page is being clicked, and so has to be on the screen, whichever is in front.
    private(set) var clicking: ArenaModel?
    /// The tab whose page is on the screen.
    var shown: ArenaModel { clicking ?? front }
    @ObservationIgnored private var loan = 0
    @ObservationIgnored private var afterLoan: () -> Void = {}
    /// Makes sure that a page can be seen at all. What it returns puts things back as they were.
    @ObservationIgnored var showPage: () -> (() -> Void) = { {} }
    /// Told when another tab comes to the front.
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private var hasStarted = false

    private struct Kept: Codable, Equatable { var front: UUID?; var tabs: [KeptTab] }
    private static let key = "arenaTabs"
    @ObservationIgnored private var saved: Kept?

    init(settings: UserDefaults = .standard) {
        shared = ArenaShared(settings: settings)
        let (shared, data) = (shared, settings.data(forKey: Self.key))
        saved = data.flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        var tabs = saved?.tabs ?? []
        if let data, saved == nil {
            // A list that cannot be read is set aside, and the tabs that had unsent text are found by that.
            settings.set(data, forKey: Self.key + "Unreadable")
            tabs = settings.dictionaryRepresentation().compactMap { name, texts in
                guard name.hasPrefix("arenaDrafts."), let id = UUID(uuidString: String(name.dropFirst(12))), let key = (texts as? [String: String])?.first(where: { !$0.value.isEmpty })?.key else { return nil }
                // A text's key begins with its challenge and its scenario, so the tab can open there.
                let parts = key.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                return KeptTab(id: id, slug: parts[0].isEmpty ? nil : parts[0], scenario: parts.count > 1 ? parts[1] : nil)
            }
        }
        // As it was before there were tabs: one, at the challenge you had open last.
        if saved == nil { tabs.insert(KeptTab(slug: ArenaPage.slug(of: settings.url(forKey: "arenaChallenge")), isFirst: true), at: 0) }
        if tabs.isEmpty { tabs = [KeptTab()] }
        list = tabs.map { ArenaModel(shared: shared, kept: $0) }
        let front = saved?.front
        frontTab = tabs.first { $0.id == front }?.id ?? tabs[0].id
        shared.tabs = self
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        front.start()
        keep()
    }

    /// Called whenever something changes that is kept.
    func keep() {
        let now = Kept(front: front.tab, tabs: list.map(\.kept))
        guard now != saved else { return }
        saved = now
        shared.settings.set(try? JSONEncoder().encode(now), forKey: Self.key)
    }

    // MARK: Making and moving

    func show(_ model: ArenaModel) {
        guard list.contains(where: { $0 === model }) else { return }
        let isNew = frontTab != model.tab
        frontTab = model.tab
        if hasStarted { model.start() }
        // You signed in on another tab since this page was opened.
        if model.isSignedOut, model.challenge?.signedIn == true { model.loadAgain() }
        keep()
        if isNew { changed() }
    }

    /// The one that many places to the right, going round at the end.
    func step(_ by: Int) {
        guard let at = list.firstIndex(where: { $0 === front }) else { return }
        show(list[(at + by + list.count) % list.count])
    }

    func move(_ model: ArenaModel, by: Int) {
        guard let at = list.firstIndex(where: { $0 === model }), list.indices.contains(at + by) else { return }
        list.swapAt(at, at + by)
        keep()
    }

    /// Another tab at the end, at the same challenge as the one in front. Nil when there are eight already.
    @discardableResult
    func add(named name: String = "", at scenario: String? = nil, inFront: Bool = true) -> ArenaModel? {
        let now = front
        return add(KeptTab(name: name.isEmpty ? nil : name, slug: now.challengeSlug, scenario: scenario ?? (now.scenarioID.isEmpty ? nil : now.scenarioID), model: now.modelName),
                   pane: now.pane, at: list.count, inFront: inFront)
    }

    private func add(_ kept: KeptTab, pane: ArenaModel.Tab, at place: Int, inFront: Bool) -> ArenaModel? {
        guard room > 0 else { return nil }
        let model = ArenaModel(shared: shared, kept: kept)
        model.pane = pane
        list.insert(model, at: min(place, list.count))
        if inFront { show(model) } else { keep() }
        return model
    }

    // MARK: Copies

    /// The same try in more tabs, right after this one: scenario, model and the text of every box. They are filled one after
    /// the other. Gives the new tabs; what went wrong in one is its own `problem`.
    @discardableResult
    func copy(_ source: ArenaModel, times: Int = 1) async throws -> [ArenaModel] {
        guard room > 0 else { throw EngineError(message: "There are \(Self.most) tabs already. Close one first.") }
        try await ready(source)
        // You may have typed on the page itself since it was read.
        if source.page != nil { try await source.inLine { source.form = try await source.page?.form() } }
        await source.lookNow()
        guard let start = list.firstIndex(where: { $0 === source }) else { throw Self.gone }
        let scenario = source.pageMatches ? source.scenarioID : source.form?.scenario ?? source.scenarioID
        var arrival = Arrival(model: source.modelName ?? "", models: source.batch, scenario: scenario, texts: source.texts)
        if let waiting = source.arrival, waiting.needsForm, waiting.scenario == scenario, arrival.texts.isEmpty { arrival.texts = waiting.texts }   // a copy of a copy
        let copies = (1...min(max(times, 1), room)).compactMap { number -> ArenaModel? in
            let name = source.tabName.isEmpty ? nil : unused(source.tabName)
            let copy = add(KeptTab(name: name, slug: source.challengeSlug, scenario: scenario.isEmpty ? nil : scenario, model: source.modelName,
                                   models: source.batch.isEmpty ? nil : source.batch, site: source.lastSite.isEmpty ? nil : source.lastSite), pane: source.pane, at: start + number, inFront: false)
            copy?.arrival = source.challengeSlug == nil ? nil : arrival
            return copy
        }
        while isCopying { try await Task.sleep(for: .milliseconds(50)) }
        isCopying = true
        defer { isCopying = false }
        for copy in copies {
            // What went wrong is said in that tab. The others still get theirs.
            try? await ready(copy)
        }
        return copies
    }

    /// The name with a number behind it that no other tab has.
    private func unused(_ name: String) -> String {
        let stem = name.replacing(/\s\d+$/, with: "")
        return (2...).lazy.map { "\(stem) \($0)" }.first { name in !list.contains { $0.tabName == name } } ?? name
    }

    private static let gone = EngineError(message: "That tab was closed.")

    /// Opens a tab's page if it is not open yet, and waits until it is where it should be.
    func ready(_ model: ArenaModel) async throws {
        if hasStarted { model.start() }
        guard model.page != nil else {
            if model.arrival == nil || !hasStarted { return }   // nothing to open it for
            throw EngineError(message: model.problem ?? "The page of this tab did not open.")
        }
        var quiet = 0
        for _ in 0..<900 {
            guard !model.isClosed else { throw Self.gone }
            guard let arrival = model.arrival, !arrival.needsForm else { return }
            if let problem = model.pageProblem { throw EngineError(message: "The Arena did not load: \(problem)") }
            if !model.busy, let problem = model.problem { throw EngineError(message: problem) }
            // Nothing more will come, for example because the Arena shows its sign-in first.
            quiet = !model.busy && model.slug == nil && model.page?.view.isLoading == false ? quiet + 1 : 0
            if quiet > 30 { throw EngineError(message: "The page of tab \(model.title) does not show its challenge. Ask the user to look at that tab in Swan Singer; it may want a sign-in.") }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw EngineError(message: "The page of tab \(model.title) did not finish loading. Look at it, then try again.")
    }

    // MARK: Closing

    /// Asks first when something of yours would be lost.
    func close(_ model: ArenaModel) {
        guard list.count > 1 else { return }
        Task {
            if let reason = await model.unsent() { question = Question(id: model.tab, title: model.title, reason: reason) } else { drop(model.tab) }
        }
    }

    /// Closes it whatever it holds. The last one stays.
    func drop(_ tab: UUID) {
        guard list.count > 1, let at = list.firstIndex(where: { $0.tab == tab }) else { return }
        let model = list[at]
        list.remove(at: at)
        model.end()
        if frontTab == tab { show(list[min(at, list.count - 1)]) } else { keep() }
    }

    // MARK: The screen

    /// Puts a tab's page on the screen for real clicks, one tab at a time. Nil when it has the screen already, and so must
    /// not give it back.
    func lend(to model: ArenaModel) async -> Int? {
        if clicking === model { return nil }
        let turn = model.turn
        while clicking != nil { try? await Task.sleep(for: .milliseconds(50)) }
        guard turn == model.turn, !model.isClosed else { return nil }   // its page was replaced while it waited
        // The keyboard leaves a page that is taken off the screen, so it is given back afterwards.
        let yours = front.page?.view, window = yours?.window
        let hadKeyboard = if let yours, let view = window?.firstResponder as? NSView { view.isDescendant(of: yours) } else { false }
        let putBack = showPage()
        clicking = model
        loan += 1
        afterLoan = { [weak self] in
            putBack()
            guard hadKeyboard, let yours, model.page?.view !== yours else { return }
            Task {
                for _ in 0..<20 where yours.window == nil { try? await Task.sleep(for: .milliseconds(25)) }
                // Not if you began to write somewhere else.
                if self?.front.page?.view === yours, let window = yours.window, window.firstResponder === window { window.makeFirstResponder(yours) }
            }
        }
        return loan
    }
    func takeBack(_ loan: Int) {
        guard loan == self.loan, clicking != nil else { return }
        clicking = nil
        afterLoan()
        afterLoan = {}
    }
    /// Its page was replaced or closed, so the work that borrowed the screen never ends.
    func takeBack(from model: ArenaModel) { if clicking === model { takeBack(loan) } }

    /// Looks at the pages that are open, for the marks, for as long as the row of tabs is showing.
    func watch() async {
        while !Task.isCancelled {
            for tab in list { Task { await tab.look() } }
            try? await Task.sleep(for: .seconds(3))
        }
    }
}
