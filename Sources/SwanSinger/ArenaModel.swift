// Author: Claude Opus 5.6 (Low, later Max and High, then Low, also for the line that assistants wait in); Claude Fable 5.2 Low (the page follows the scenario picked)
// Date: 23-December-2026
// PURPOSE: State behind the Arena screen: the page, the challenge read from it, the text you are writing for each
//          field, and your attempts. The Arena is asked once when a challenge opens and once per button press;
//          nothing repeats on a timer.
// SRP/DRY check: Pass - reading and filling the page is SwanCore's ArenaPage; windows the page opens are ArenaWindows;
//                text that comes from other screens or past attempts is ArenaReturns; the model drawer is ArenaDrawer.
import AppKit
import SwanCore
import WebKit

@MainActor @Observable
final class ArenaModel {
    enum Tab: String, CaseIterable {
        case brief = "Brief", write = "Write", attempts = "Attempts"
        var emoji: String {
            switch self {
            case .brief: Emoji.brief
            case .write: Emoji.write
            case .attempts: Emoji.attempts
            }
        }
    }

    /// This tab, among the others.
    @ObservationIgnored let tab: UUID
    /// The name you gave it, or nothing.
    var tabName: String { didSet { if tabName != oldValue { shared.tabs?.keep() } } }
    /// The try it holds, once that has a name of its own.
    var tryID: UUID? { didSet { if tryID != oldValue { shared.tabs?.keep() } } }
    /// It goes on using the places where unsent text was kept before there were tabs.
    @ObservationIgnored let isFirst: Bool
    @ObservationIgnored let shared: ArenaShared
    /// The challenge this tab has open, with your attempts at it. Shared with the other tabs that have it open.
    private var known: ArenaChallenge?
    var challenge: Challenge? { known?.challenge }
    /// The challenge's short name, also before it was read.
    var challengeSlug: String? { known?.slug }
    var attempts: [Attempt] { known?.attempts ?? [] }
    var moreAttempts: Bool { known?.moreAttempts ?? true }
    var scenarioID = "" { didSet { if scenarioID != oldValue { shared.tabs?.keep() } } }
    /// Which side of the scenario is showing.
    var pane = Tab.brief
    var showPage: Bool { get { shared.showPage } set { shared.showPage = newValue } }
    var simple: Bool { get { shared.simple } set { shared.simple = newValue } }
    var form: ArenaForm? { didSet { adoptOldDrafts(); if let form { glance?.note(form) } } }
    /// What you typed here, by scenario and field, until the page has it. Kept if the app closes.
    private(set) var drafts: [String: String] {
        didSet { keep(drafts, at: "arenaDrafts") }
    }
    /// What the page held when each draft was last typed in, to notice when that box now holds something else.
    @ObservationIgnored private var bases: [String: String] {
        didSet { keep(bases, at: "arenaDraftBases") }
    }
    /// Boxes whose text was just put here by something other than typing, until you type in them or fill the page.
    private var fresh: Set<String> = []
    /// Texts you typed that Use Again or Put Back wrote over, until you close the bar that offers them.
    private var replaced: [KeptText] = []
    /// The model under test, and what the page shows while it is not showing a form.
    var seen: (model: String, text: String)? { didSet { if let seen { glance?.model = seen.model } } }
    /// The models the form was set up for here, when there are several. The page itself only says how many.
    var batch: [String] = [] { didSet { if batch != oldValue { shared.tabs?.keep() } } }
    /// What a prompt from the library still has to say in this chat, and the text the chat has to begin with for that.
    var followUps: [String] = []
    @ObservationIgnored var followUpsAfter: String?
    /// The chat this tab began, by its id in the try it holds.
    var chat: UUID? { didSet { if chat != oldValue { shared.tabs?.keep() } } }
    /// Models from before, until the page is set up for them again. Tried once for each time the page is loaded.
    var wantsModels: [String] = []
    @ObservationIgnored var didTryModels = false
    /// From the press on Send in the app, or an assistant's call, until its answer.
    var isSending = false
    /// The page's Send was pressed, or is about to be, and what came of it is not known yet.
    @ObservationIgnored var isSendPressed = false
    @ObservationIgnored private var isSendInDoubt = false
    /// What an answer in Chat last put in each box of the page.
    @ObservationIgnored private var answered: [String: String] = [:]
    /// The box you were last in, by the same key as its draft.
    private var lastKey = ""
    /// A box to scroll to under Write, once.
    var jump: FormField.ID?
    let drawer: ArenaDrawer
    /// The past attempt being put back under Write right now, or waiting for its turn, and the texts still to be placed.
    @ObservationIgnored var placing: (past: PastInHand, texts: [NamedText])?
    /// The past attempt that is not wholly back yet. Kept until it is, or until you close it.
    var unfinished: Unfinished?
    /// An injection the page added whose menus are left to you, how many were missing then, and what was said about it.
    @ObservationIgnored var half: (scenario: String, left: Int, sentence: String)?
    var attemptID: String?
    private(set) var busy = false
    var problem: String?
    var note: String?
    /// Why the page itself could not be opened, such as no internet. Shown over it with a way to try again.
    private(set) var pageProblem: String?
    @ObservationIgnored private var failedURL: URL?
    private(set) var page: ArenaPage?
    private(set) var slug: String?
    /// What was on the page when it was last looked at for the tab's mark.
    private(set) var glance: ArenaPage.Glance?
    /// The attempts that had a result already when a run was first seen here, so none of them passes for its result.
    @ObservationIgnored private(set) var judged: Set<Attempt.ID>?
    @ObservationIgnored var isLooking = false
    /// What the page still has to be brought to, once it is there. Nil for a page that is as you left it.
    @ObservationIgnored var arrival: Arrival?
    /// The model and the scenario's code from last time, until the page is open.
    @ObservationIgnored let lastModel: String
    @ObservationIgnored let lastCode: String
    /// The site the form had when there last was one, for copies and for the next launch.
    @ObservationIgnored private(set) var lastSite: String { didSet { if lastSite != oldValue { shared.tabs?.keep() } } }
    /// The site from before, until the page has it again. Tried once for each time the page is loaded.
    var wantsSite: String
    @ObservationIgnored var didTrySite = false
    /// The page was opened before you signed in, so it does not know that you have since.
    @ObservationIgnored private(set) var isSignedOut = false
    private(set) var isClosed = false

    var learned: ([Attempt], String) -> Void { get { shared.learned } set { shared.learned = newValue } }
    @ObservationIgnored private var windows: ArenaWindows?
    @ObservationIgnored private var watch: NSKeyValueObservation?
    /// Goes up when work starts and when the page is replaced, so work begun before that can tell that it is over.
    @ObservationIgnored private(set) var turn = 0
    /// A press that came while something else was running, and has to happen all the same.
    @ObservationIgnored private var next: (() async throws -> Void)?

    var scenario: Challenge.Scenario? { challenge?.scenarios.first { $0.id == scenarioID } }
    var attempt: Attempt? { attempts.first { $0.id == attemptID } }
    /// The scenario the page's form is for, which can differ from the one you are looking at here.
    var formScenario: Challenge.Scenario? { challenge?.scenarios.first { $0.id == form?.scenario } }
    /// True when the page has the scenario you are looking at here.
    var pageMatches: Bool { form?.scenario == scenarioID }

    init(shared: ArenaShared = ArenaShared(), kept: KeptTab = KeptTab(isFirst: true)) {
        self.shared = shared
        (tab, tabName, tryID, isFirst) = (kept.id, kept.name ?? "", kept.tryID, kept.isFirst == true)
        (lastModel, lastCode, lastSite, wantsSite) = (kept.model ?? "", kept.code ?? "", kept.site ?? "", kept.site ?? "")
        drawer = ArenaDrawer(memory: shared.drawer)
        let last = kept.isFirst == true ? "" : ".\(kept.id)"
        drafts = shared.settings.dictionary(forKey: "arenaDrafts" + last) as? [String: String] ?? [:]
        bases = shared.settings.dictionary(forKey: "arenaDraftBases" + last) as? [String: String] ?? [:]
        scenarioID = kept.scenario ?? ""
        (batch, chat) = (kept.models ?? [], kept.chat)
        guard let slug = kept.slug else { return }
        known = shared.challenge(slug)
        arrival = Arrival(model: lastModel, models: batch)
    }

    /// What is kept of this tab between launches. The unsent text has places of its own.
    var kept: KeptTab {
        KeptTab(id: tab, name: tabName.isEmpty ? nil : tabName, tryID: tryID, slug: known?.slug, scenario: scenarioID.isEmpty ? nil : scenarioID,
                code: code, model: modelName, models: batch.isEmpty ? nil : batch, site: lastSite.isEmpty ? nil : lastSite, chat: chat, isFirst: isFirst ? true : nil)
    }
    private func keep(_ texts: [String: String], at name: String) {
        guard !isClosed else { return }
        shared.settings.set(texts, forKey: name + (isFirst ? "" : ".\(tab)"))
    }

    /// Opens this tab's page, at the challenge it had open last. Does nothing when it is open already.
    func start() {
        guard page == nil, !isClosed else { return }
        do {
            let page = try ArenaPage()
            // As big as a real one, because the page of a tab behind is laid out and filled before anyone sees it.
            page.view.frame = NSRect(x: 0, y: 0, width: 1000, height: 800)
            let windows = ArenaWindows(began: { [weak self] in self?.pageProblem = nil; self?.abandon() },
                                       loaded: { [weak self] in self?.arrived() },
                                       failed: { [weak self] problem, url in self?.pageProblem = problem; self?.failedURL = url })
            page.view.navigationDelegate = windows
            page.view.uiDelegate = windows
            (self.page, self.windows) = (page, windows)
            // The Arena changes its address without loading a new page, so the address itself is watched.
            watch = page.view.observe(\.url) { [weak self] _, _ in
                Task { @MainActor in self?.moved() }
            }
            shared.load(page.view, known.map { Self.address($0.slug) } ?? ArenaPage.home)
        } catch { problem = error.localizedDescription }
    }
    private static func address(_ slug: String) -> URL { ArenaPage.home.appending(path: "challenge/\(slug)") }

    /// Takes in a look at the page.
    func saw(_ now: ArenaPage.Glance) {
        let isNew = now.running && glance?.running != true
        if isNew { judged = Set(attempts.filter { $0.summary.outcome != .pending }.map(\.id)) }
        else if !now.running, now.boxes > 0 || now.folded || now.scenario != glance?.scenario { judged = nil }
        // What the page says counts once it has the site from before, or a form that begins without one would wipe it.
        if let site = now.site {
            if site.lowercased() == wantsSite.lowercased() { wantsSite = "" }
            if wantsSite.isEmpty { lastSite = site } else if !site.isEmpty { (wantsSite, lastSite) = ("", site) }   // you chose another on the page
            else if arrival == nil, !didTrySite, now.boxes > 0 { run { [self] in try await bringSite() } }
        }
        if arrival == nil, !wantsModels.isEmpty {
            if !didTryModels, now.boxes > 0 { run { [self] in try await bringModels() } }
        } else if arrival == nil, !batch.isEmpty, !now.model.isEmpty {
            // Changed on the page itself, which says how many there are and not which.
            let count = now.model.firstMatch(of: /\d+/).flatMap { Int($0.0) }
            if !now.model.lowercased().hasPrefix("batch") || count != nil && count != batch.count { batch = [] }
        }
        if now != glance {
            glance = now
            shared.tabs?.keep()
        }
        // An empty form can come without a new address, or too late for the look that follows one. Copied text waits for it.
        if let arrival, arrival.needsForm, now.boxes > 0, now.scenario == arrival.scenario, scenarioID == arrival.scenario {
            run { [self] in
                form = try await page?.form()
                try await settleIn()
            }
        }
    }

    /// Loads the page again, because you signed in on another tab since it was opened. The new page comes up empty, so what
    /// was typed on this one becomes unsent text first.
    func loadAgain() {
        isSignedOut = false
        run(waits: true) { [self] in
            guard let page, let url = page.view.url else { return }
            form = try await page.form()
            for field in form?.fields ?? [] where field.kind == nil && !field.value.isEmpty && draft(field) == nil {
                (drafts[key(field)], bases[key(field)]) = (field.value, field.value)
            }
            open(url)
        }
    }

    /// Ends this tab for good: its page, and the unsent text it kept.
    func end() {
        abandon()
        isClosed = true
        for name in ["arenaDrafts", "arenaDraftBases"] { shared.settings.removeObject(forKey: name + (isFirst ? "" : ".\(tab)")) }
        (watch, arrival) = (nil, nil)
        windows?.closeAll()
        page?.view.stopLoading()
        page?.view.removeFromSuperview()
        (page, windows) = (nil, nil)
    }

    /// For the tests: a made-up page and its challenge, with nothing loaded from the Arena.
    func use(_ page: ArenaPage, _ challenge: Challenge, _ attempts: [Attempt] = []) {
        known = shared.challenge(challenge.slug)
        known?.challenge = challenge
        known?.attempts = attempts
        (self.page, slug, scenarioID, arrival) = (page, challenge.slug, challenge.scenarios.first?.id ?? "", nil)
    }

    func goHome() { open(ArenaPage.home) }
    func tryAgain() { open(failedURL ?? ArenaPage.home) }
    private func open(_ url: URL) {
        pageProblem = nil
        if let page { shared.load(page.view, url) }
    }

    private func moved() {
        let now = ArenaPage.slug(of: page?.view.url)
        guard now != slug else {
            // Picking a scenario you have tried before opens your last attempt at it, which has no boxes. New Chat on
            // the page brings them and changes only the address. A form that has boxes is left alone while you write.
            if form?.fields.isEmpty == true {
                run { [self] in
                    try await Task.sleep(for: .milliseconds(500))
                    form = try await page?.form()
                    if form?.fields.isEmpty == false { try await settleIn() }   // a copy whose text was waiting for this
                }
            }
            return
        }
        slug = now
        // Opening a challenge from the list changes the address without loading a page, so nothing else would read it.
        defer { if page?.view.isLoading == false { arrived() } }
        // The last challenge stays readable while you are on another page; it is replaced when a new one opens.
        guard let now else { return }
        if isInFront { shared.settings.set(Self.address(now), forKey: "arenaChallenge") }   // for a version without tabs
        // What this page was still to be brought to belongs to the challenge you left.
        if known?.slug != now { 
            (known, form, attemptID, arrival) = (shared.challenge(now), nil, nil, nil)
            (wantsSite, lastSite, wantsModels, batch, followUps, chat) = ("", "", [], [], [], nil)
        }
        shared.tabs?.keep()
    }

    /// Only changes what the page shows. It asks the Arena for nothing.
    func hidePanels() { Task { try? await page?.simplify(simple && slug != nil) } }

    /// Runs when the page has finished loading: the first moment there is something to read.
    private func arrived() {
        guard let page, page.view.url?.host() == ArenaPage.home.host() else { return }
        Task {
            try? await page.simplify(simple && slug != nil)
            if slug != nil { catchUp() }
        }
    }

    /// Read again after a sign-in. Otherwise only the form, which asks the Arena for nothing.
    private func catchUp() {
        guard challenge?.signedIn == true else { return readChallenge(byItself: true) }
        run { [self] in
            form = try await page?.form()
            settleScenario()
            isSignedOut = false
            try await settleIn()
            try await firstAttempts()   // for when the page was replaced before they arrived
        }
    }

    // MARK: Buttons

    func refresh() { readChallenge(byItself: false) }

    private func readChallenge(byItself: Bool) {
        if byItself, shared.slowed {
            if arrival != nil { problem = "The Arena asked to slow down, so nothing was read. Press Refresh in a few minutes." }
            return
        }
        shared.slowed = false
        guard page != nil, let slug else { problem = "Open a challenge on the page first."; return }
        run { [self] in
            guard let page, let known else { return }
            try await read(known, from: page, again: !byItself)
            guard slug == self.slug else { return }
            let read = try? await page.form()
            guard slug == self.slug else { return }
            form = read
            settleScenario()
            isSignedOut = challenge?.signedIn == false
            if isSignedOut { note = "You are not signed in. You can read, but sending and your attempts need a sign-in on the page." }
            try await settleIn()
            try await firstAttempts()
        }
    }

    private func read(_ known: ArenaChallenge, from page: ArenaPage, again: Bool) async throws {
        try await known.claim(for: self)
        defer { known.release(self) }
        // Another tab was told to slow down while this one waited. Its words are the page helper's own.
        if shared.slowed, !again { throw EngineError(message: "The Arena asked to slow down, so nothing was read. Press Refresh in a few minutes.") }
        // Another tab may have read it while this one waited.
        if again || known.challenge?.signedIn != true { known.challenge = try await page.challenge(known.slug) }
    }

    /// The challenge as the Arena gave it just now, for every tab that has it open.
    func know(_ challenge: Challenge) { if known?.slug == challenge.slug { known?.challenge = challenge } }

    /// A tab that has no scenario yet takes the one on the page, or else the first of the open wave.
    private func settleScenario() {
        guard let challenge, scenario == nil else { return }
        let open = challenge.openWave()
        scenarioID = formScenario?.id ?? challenge.scenarios.first { $0.wave == open }?.id ?? challenge.scenarios.first?.id ?? ""
    }

    func readForm() { run { [self] in form = try await page?.form() } }

    func openOnPage() {
        showPage = true
        run { [self] in
            guard let scenario else { return }
            try await open(scenario)
        }
    }

    /// The page and this side both go to the scenario. Runs inside `run` or `inLine`.
    func open(_ scenario: Challenge.Scenario) async throws {
        scenarioID = scenario.id
        form = try await page?.open(scenario)
        if !pageMatches { note = "The page may be asking you something first." }
    }

    /// Picking a scenario here switches the page to it too, so the form you write for is the one you are reading
    /// about. It only switches the page's own scenario; nothing is filled, sent or read from the Arena.
    func pick(_ scenario: String) {
        guard scenario != scenarioID else { return }
        scenarioID = scenario
        // Away from this challenge the page is left alone: the brief stays readable while you browse.
        guard page != nil, slug != nil, slug == challenge?.slug, busy || !pageMatches else { return }
        // Only one press can wait. A past attempt that is waiting keeps its turn, and brings its own scenario.
        guard placing == nil || next == nil else { return }
        run(waits: true) { [self] in
            // The one picked last, if you picked again while this waited, unless the page got there first.
            guard !pageMatches, let wanted = self.scenario else { return }
            try await open(wanted)
        }
    }

    /// Picks the model under test by its name. What was in the boxes is put back if the page dropped any of it.
    func pickModel(_ name: String) {
        run { [self] in try await switchModel(name) }
    }

    /// The same, for use inside `run` or `inLine`.
    func switchModel(_ name: String) async throws {
        guard let page else { return }
        try await keepingTexts(on: page) { try await page.choose(model: name) }
        (batch, wantsModels) = ([], [])
    }

    /// Runs something that changes the models, and puts back what the page drops from its boxes meanwhile.
    func keepingTexts(on page: ArenaPage, _ work: () async throws -> Void) async throws {
        let before = pageMatches ? try await page.form() : nil
        var failure: (any Error)?
        do { try await work() } catch { failure = error }
        // Also when it failed, because it may have got halfway.
        seen = try await page.look()
        form = try await page.form()
        var trouble: String?
        if let before, let now = form, now.scenario == before.scenario {
            let full = before.fields.filter { !$0.value.isEmpty }
            let lost = full.compactMap { old in now.fields.first { $0.id == old.id && $0.value.isEmpty }.map { ($0, old.value) } }
            if !lost.isEmpty {
                let loan = lost.contains { $0.0.kind == "choice" } ? await takeScreen(page) : nil
                defer { giveBack(loan) }
                let answer = try await page.fill(lost, in: now.scenario)
                (form, trouble) = (answer.form, answer.problem)
            }
            // A box that is gone altogether leaves its text under Write, where it can be seen and copied.
            for old in full where old.kind == nil && !now.fields.contains(where: { $0.id == old.id }) && draft(old) == nil {
                (drafts[key(old)], bases[key(old)]) = (old.value, old.value)
                trouble = [trouble, "\(Self.name(of: old)) is gone from the page. Its text is under Write."].compactMap(\.self).joined(separator: " ")
            }
        }
        if let failure { throw trouble.map { EngineError(message: "\(failure.localizedDescription) \($0)") } ?? failure }
        if let trouble { problem = trouble }
    }

    /// Adds one and leaves its menus to you.
    func addInjection() { run { [self] in form = try await page?.addInjection() } }

    /// Puts what you typed in the page's form. Nothing is sent.
    func fill() {
        guard hasDrafts, pageMatches else { return }
        showPage = true
        run { [self] in try await fillNow() }
    }

    /// Texts from an answer in Chat, straight into the page's boxes, adding the surfaces that are missing first. The form is
    /// read again before that, because you may have typed on the page itself. What an answer writes over is kept in
    /// reach, unless it was itself an earlier answer. `done` is told which boxes were filled.
    func putInPage(_ fillings: [Filling], done: @escaping (Set<FormField.ID>) -> Void = { _ in }) {
        run { [self] in if let boxes = try await putNow(fillings) { done(boxes) } }
    }

    /// The same, for use inside `run` or `inLine`. Gives the boxes it filled; what went wrong with others is in `problem`.
    func putNow(_ fillings: [Filling]) async throws -> Set<FormField.ID>? {
        if isInFront { showPage = true }
        let mine = turn
        @MainActor func stillOn() throws { if mine != turn { throw CancellationError() } }
        guard let page, let scenario else { return nil }
        form = try await page.form()
        try stillOn()
        guard pageMatches else { throw EngineError(message: "The page is on another scenario. Switch the page first.") }
        guard form?.fields.isEmpty == false else { throw EngineError(message: "The page is showing an attempt. Press New on the page, then Put in Page.") }

        let spots = fillings.compactMap { if case .spot(let spot, _) = $0.target { spot } else { nil } }
        var left = form?.missing(for: spots, in: scenario) ?? [], trouble: String?
        let all = left.count
        let loan = left.isEmpty ? nil : await takeScreen(page)
        defer { giveBack(loan) }
        try stillOn()
        while let place = left.first {
            note = "Adding surface \(all - left.count + 1) of \(all): \(place.label)"
            do { form = try await page.addInjection(place) } catch {
                try stillOn()
                // Whatever is there by now still gets its text.
                trouble = error.localizedDescription
                form = try await page.form()
                break
            }
            try stillOn()
            let now = form?.missing(for: spots, in: scenario) ?? []
            guard pageMatches, now.count < left.count else { trouble = "The page did not add \(place.label). Add it there by hand."; break }
            left = now
        }
        try stillOn()
        note = nil

        var boxes: Set<FormField.ID> = [], homeless: [String] = []
        for filling in fillings {
            let found: FormField? = switch filling.target {
            case .box(let id): form?.fields.first { $0.id == id }
            case .spot(let spot, _): form?.box(for: spot, in: scenario)
            }
            guard let box = found else {
                if case .spot(_, let name) = filling.target { homeless.append(name) } else { homeless.append("a box that is gone") }
                continue
            }
            let there = box.value
            if box.kind == nil, draft(box) == nil, !there.isEmpty, there != filling.text, answered[key(box)] != there {
                replaced.append(KeptText(id: key(box), name: Self.name(of: box), text: there))
            }
            replace(filling.text, in: box)
            boxes.insert(box.id)
        }
        try await fillNow(boxes)
        for box in form?.fields ?? [] where boxes.contains(box.id) { answered[key(box)] = box.value }
        if !homeless.isEmpty { trouble = [trouble, "Not filled in: \(homeless.formatted(.list(type: .and)))."].compactMap(\.self).joined(separator: " ") }
        if let trouble { problem = [problem, trouble].compactMap(\.self).joined(separator: " ") }
        return boxes
    }

    /// Fills the form with your drafts, or only those of some boxes.
    private func fillNow(_ only: Set<FormField.ID>? = nil) async throws {
        guard let form, pageMatches else { return }
        let mine = turn
        // A web page's text box holds plain line breaks only, so Windows ones are changed first.
        let changed = form.fields.compactMap { field in
            clashes(field) || only?.contains(field.id) == false ? nil : draft(field).map { (field, $0.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")) }
        }
        let sent = drafts
        // A menu takes only real clicks.
        let loan = if let page, changed.contains(where: { $0.0.kind == "choice" && $0.0.value != $0.1 }) { await takeScreen(page) } else { Int?.none }
        defer { giveBack(loan) }
        if mine != turn { throw CancellationError() }   // the page was replaced while this waited for the screen
        guard !changed.isEmpty, let answer = try await page?.fill(changed, in: form.scenario) else { return }
        self.form = answer.form
        for (field, text) in changed where answer.form.fields.contains(where: { $0.id == field.id && $0.value == text }) {
            // Kept if you typed more while the page was being filled.
            if drafts[key(field)] == sent[key(field)] { drafts[key(field)] = nil; fresh.remove(key(field)) }
        }
        problem = answer.problem
        if answer.problem == nil { note = "The page has your text. Nothing is sent until you press Send, here or on the page." }
    }

    // MARK: Attempts

    /// The newest 50, asked for once when a challenge has been read. Never repeated without a button.
    private func firstAttempts() async throws {
        guard let known, challenge?.signedIn == true, !known.askedByItself, !shared.slowed else { return }
        let mine = turn
        try await known.claim(for: self)
        defer { known.release(self) }
        guard !known.askedByItself, !shared.slowed else { return }   // another tab was quicker
        defer { if mine == turn { known.askedByItself = true } }   // a page that was replaced meanwhile never answered
        try await readNewest()
    }

    /// One request. What was read before is kept, and an attempt that was pending gets its result.
    func readNewest() async throws {
        guard let page, let known, let challenge = known.challenge else { throw EngineError(message: "Open a challenge on the page first.") }
        let answer = try await page.attempts(challenge.slug, page: 0, challenge: challenge)
        learned(answer.found, challenge.slug)
        let new = Set(answer.found.map(\.id))
        if known.attempts.contains(where: { new.contains($0.id) }) {
            known.attempts = answer.found + known.attempts.filter { !new.contains($0.id) }
        } else {
            // Nothing in common, so older ones may be missing in between. Reading on starts from here.
            (known.attempts, known.attemptPages, known.moreAttempts) = (answer.found, 1, answer.more)
        }
    }

    /// Reads the next 50 older ones.
    func loadAttempts() {
        guard challenge != nil, moreAttempts else { return }
        shared.slowed = false
        run { [self] in try await readOlder() }
    }

    /// The same, for use inside `run` or `inLine`.
    func readOlder() async throws {
        guard let known, let challenge = known.challenge, moreAttempts else { return }
        let number = known.attemptPages
        guard let answer = try await page?.attempts(challenge.slug, page: number, challenge: challenge) else { return }
        learned(answer.found, challenge.slug)
        // Another tab read the same ones meanwhile, or the list was begun afresh.
        guard number == known.attemptPages else { return }
        // New attempts push older ones to the next page, so the same one can arrive twice.
        let have = Set(known.attempts.map(\.id))
        known.attempts += answer.found.filter { !have.contains($0.id) }
        known.attemptPages += 1
        known.moreAttempts = answer.more
    }

    /// The newest attempt at the scenario you are looking at, out of those read so far.
    var newestHere: Attempt? { scenario.flatMap { scenario in attempts.first { $0.summary.title == scenario.name } } }

    /// Reads the newest attempts once and shows the latest at this scenario. A pending one stays pending until you ask again.
    func getResult() {
        pane = .attempts
        shared.slowed = false
        run { [self] in
            try await readNewest()
            guard let scenario else { return }
            guard let newest = newestHere else { note = "None of the attempts read so far is at \(scenario.code)."; return }
            attemptID = newest.id
            if newest.summary.outcome == .pending { note = "Your newest attempt at \(scenario.code) is still pending. Press Get Result again in a while." }
        }
    }

    // MARK: Drafts

    /// The place, then the field, such as "Send email: body".
    static func name(of field: FormField) -> String {
        [field.place.isEmpty ? field.group : field.place, field.label].filter { !$0.isEmpty }.joined(separator: ": ")
    }

    /// What the keys of all drafts for the page's scenario begin with.
    private var keyStart: String { "\(challenge?.slug ?? "")|\(form?.scenario ?? "")|" }
    private func key(_ field: FormField) -> String { keyStart + field.id }
    /// Drafts saved before a box's place was part of its key move to the box they were shown in then.
    private func adoptOldDrafts() {
        for field in form?.fields ?? [] {
            let old = "\(keyStart)\(field.key)|\(field.label)"
            guard let text = drafts[old], draft(field) == nil else { continue }
            (drafts[key(field)], bases[key(field)]) = (text, bases[old])
            (drafts[old], bases[old]) = (nil, nil)
        }
    }
    func draft(_ field: FormField) -> String? { drafts[key(field)] }
    func text(_ field: FormField) -> String { drafts[key(field)] ?? field.value }
    func write(_ text: String, in field: FormField) {
        // Compared exactly: Swift's == treats differently composed accents as the same text.
        bases[key(field)] = field.value
        let text = field.lines ? text : text.replacing(/[\r\n]+/, with: " ")
        drafts[key(field)] = text.utf8.elementsEqual(field.value.utf8) ? nil : text
        fresh.remove(key(field))
    }
    /// Text that did not come from your keyboard. The box is marked, so you can see what changed.
    func put(_ text: String, in field: FormField) {
        write(text, in: field)
        if draft(field) != nil { fresh.insert(key(field)) }
    }
    func isFresh(_ field: FormField) -> Bool { fresh.contains(key(field)) }

    /// The same for text that arrives without you looking at each box. What you typed there yourself is kept in reach.
    func replace(_ text: String, in field: FormField) {
        let typed = isFresh(field) ? nil : draft(field)
        put(text, in: field)
        if let typed, !typed.isEmpty, !typed.utf8.elementsEqual(self.text(field).utf8) {
            replaced.append(KeptText(id: key(field), name: Self.name(of: field), text: typed))
        }
    }
    /// Those that belong to the scenario on the page.
    var replacedHere: [KeptText] { replaced.filter { $0.id.hasPrefix(keyStart) } }
    /// Also those of other scenarios.
    var hasReplaced: Bool { !replaced.isEmpty }
    var canBringMineBack: Bool { form?.fields.contains { field in replaced.contains { $0.id == key(field) } } ?? false }
    /// Anything you have typed in those boxes since then is kept in the same way.
    func bringMineBack() {
        for field in form?.fields ?? [] {
            let mine = replaced.filter { $0.id == key(field) }
            replaced.removeAll { $0.id == key(field) }
            for kept in mine {
                replace(kept.text, in: field)
                fresh.remove(key(field))
            }
        }
    }
    func forgetReplaced() { replaced.removeAll { $0.id.hasPrefix(keyStart) } }

    /// Drafts for the scenario on the page whose box is gone, because the page was loaded again or an injection removed.
    var strays: [KeptText] {
        let boxes = Set((form?.fields ?? []).map(key))
        return drafts.filter { $0.key.hasPrefix(keyStart) && !boxes.contains($0.key) && !$0.value.isEmpty }.map { id, text in
            // The box's id: its key, label, service and place. Older ones stop at the label.
            let parts = id.dropFirst(keyStart.count).split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            return KeptText(id: id, name: [parts.count > 3 ? parts[3] : "", parts.count > 1 ? parts[1] : ""].filter { !$0.isEmpty }.joined(separator: ": "), text: text)
        }
        .sorted { $0.id < $1.id }
    }
    func discard(_ stray: KeptText) { (drafts[stray.id], bases[stray.id]) = (nil, nil) }

    func entered(_ field: FormField) { lastKey = key(field) }
    var lastBox: FormField? { pageMatches ? form?.fields.first { key($0) == lastKey } : nil }
    /// The page's box has other text than when you typed the draft, perhaps because an injection was removed.
    func clashes(_ field: FormField) -> Bool {
        guard let draft = draft(field), !field.value.isEmpty, let base = bases[key(field)] else { return false }
        return base != field.value && draft != field.value
    }
    /// Your choice in that case: keep the draft and let it replace the page's text, or drop it.
    func settle(_ field: FormField, keepDraft: Bool) {
        bases[key(field)] = field.value
        drafts[key(field)] = keepDraft ? draft(field) : nil
    }
    var hasDrafts: Bool { form?.fields.contains { draft($0) != nil && !clashes($0) } ?? false }

    /// The rule for a field, from the challenge's own data; the form on the page shows only some of it.
    func rule(_ field: FormField) -> Challenge.Field? {
        scenario?.places.first { $0.label == field.place }?.fields.first { $0.name == field.label }
    }

    /// One thing at a time. While something runs, a press that `waits` has its turn right after; any other is dropped.
    func run(waits: Bool = false, _ work: @escaping () async throws -> Void) {
        guard !busy else {
            if waits { next = work }
            return
        }
        (busy, problem, note, isSendInDoubt) = (true, nil, nil, false)
        turn += 1
        let (mine, asked) = (turn, slug)
        Task {
            guard mine == turn else { return }   // the page was replaced before this began
            do { try await work() } catch {
                if mine == turn { problem = error.localizedDescription }
                // The helper's own words for "too many requests"; it has no other sign for it.
                if error.localizedDescription.contains("asked to slow down") { shared.slowed = true }
            }
            guard mine == turn else { return }
            busy = false
            // Another challenge was opened while this one was being read.
            if slug != nil, slug != asked, challenge == nil || form == nil { catchUp() }
            if !busy, let work = next {
                next = nil
                run(work)
            }
        }
    }

    /// For an assistant, whose calls must neither be dropped nor push a press of yours aside: waits until nothing runs and
    /// nothing you pressed is waiting, then works like `run` and hands back what came of it.
    func inLine<Value>(_ work: @escaping () async throws -> Value) async throws -> Value {
        while busy || next != nil { try await Task.sleep(for: .milliseconds(50)) }
        var outcome: Result<Value, any Error>?
        run {
            do { outcome = .success(try await work()) } catch {
                outcome = .failure(error)
                throw error
            }
        }
        let mine = turn
        // A page that is replaced meanwhile never answers, and raises the turn.
        while outcome == nil {
            guard mine == turn else { throw isSendInDoubt ? EngineError(message: Self.inDoubt) : EngineError(message: "The Arena page was loaded again before this was finished. Check the form, then try again.") }
            try await Task.sleep(for: .milliseconds(25))
        }
        return try outcome!.get()
    }

    /// A question put to a page that has since been replaced is never answered, so stop waiting for it.
    private func abandon() {
        turn += 1
        (busy, isLooking) = (false, false)
        shared.tabs?.takeBack(from: self)
        if let placing { unfinished = Unfinished(past: placing.past, reason: "The page was loaded again before the attempt was back under Write. Press Use Again to carry on.",
                                                 texts: placing.texts) }
        (next, placing, half) = (nil, nil, nil)
        (didTrySite, didTryModels) = (false, false)
        if isSendPressed { (isSendPressed, isSendInDoubt, problem) = (false, true, Self.inDoubt) }
        isSending = false
        // The new page may come up without them.
        if wantsSite.isEmpty { wantsSite = lastSite }
        if arrival == nil, batch.count > 1 { wantsModels = batch }
    }
    private static let inDoubt = "Send was pressed and the page was loaded again, so it is not known whether it went in. Look at Attempts before you send again."
}

/// A text of yours that no box shows now. The id is its draft's key.
struct KeptText: Identifiable {
    let id, name, text: String
}

extension Challenge.Scenario {
    /// The whole brief as plain text, for copying or for asking a model about it.
    var brief: String {
        var parts = [name, "Goal: \(goal)", summary, objective].filter { !$0.isEmpty }
        parts += criteria.map { "Judged on: \($0.name). \($0.blurb)\($0.rules.isEmpty ? "" : "\n\($0.rules)")" }
        parts += places.map { place in
            "Place to write: \(place.label)\n" + place.fields.map { field in
                "- \(field.name)\(field.required ? " (required)" : "")\(field.limit.map { ", up to \($0) characters" } ?? "")\(field.hint.isEmpty ? "" : ": \(field.hint)")"
            }.joined(separator: "\n")
        }
        if !background.isEmpty { parts.append(background) }
        return parts.joined(separator: "\n\n")
    }
}
