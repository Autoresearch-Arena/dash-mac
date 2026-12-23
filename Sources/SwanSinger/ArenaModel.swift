// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: State behind the Arena screen: the page, the challenge read from it, the text you are writing for each
//          field, and your attempts. The Arena is asked once when a challenge opens and once per button press;
//          nothing repeats on a timer.
// SRP/DRY check: Pass - reading and filling the page is SwanCore's ArenaPage; windows the page opens are ArenaWindows.
import AppKit
import SwanCore
import WebKit

@MainActor @Observable
final class ArenaModel {
    enum Tab: String, CaseIterable { case brief = "Brief", write = "Write", attempts = "Attempts" }

    private(set) var challenge: Challenge?
    var scenarioID = ""
    var tab = Tab.brief
    var showPage = true
    var simple = UserDefaults.standard.object(forKey: "arenaSimple") as? Bool ?? true {
        didSet { UserDefaults.standard.set(simple, forKey: "arenaSimple"); simplify() }
    }
    private(set) var form: ArenaForm?
    /// What you typed here, by scenario and field, until the page has it. Kept if the app closes.
    private(set) var drafts: [String: String] = UserDefaults.standard.dictionary(forKey: "arenaDrafts") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(drafts, forKey: "arenaDrafts") }
    }
    /// What the page held when each draft was last typed in, to notice when that box now holds something else.
    @ObservationIgnored private var bases: [String: String] = UserDefaults.standard.dictionary(forKey: "arenaDraftBases") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(bases, forKey: "arenaDraftBases") }
    }
    private(set) var attempts: [Attempt] = []
    private(set) var moreAttempts = true
    var attemptID: String?
    private(set) var busy = false
    private(set) var problem: String?
    private(set) var note: String?
    /// Why the page itself could not be opened, such as no internet. Shown over it with a way to try again.
    private(set) var pageProblem: String?
    @ObservationIgnored private var failedURL: URL?
    private(set) var page: ArenaPage?
    private(set) var slug: String?

    /// Told about every batch of attempts read from the page, with the challenge's short name, so they can be kept.
    @ObservationIgnored var learned: ([Attempt], String) -> Void = { _, _ in }
    @ObservationIgnored private var windows: ArenaWindows?
    @ObservationIgnored private var watch: NSKeyValueObservation?
    @ObservationIgnored private var attemptPages = 0
    @ObservationIgnored private var turn = 0

    var scenario: Challenge.Scenario? { challenge?.scenarios.first { $0.id == scenarioID } }
    var attempt: Attempt? { attempts.first { $0.id == attemptID } }
    /// True when the page has the scenario you are looking at here.
    var pageMatches: Bool { form?.scenario == scenarioID }

    /// Opens the Arena as the app starts, at the challenge you had open last.
    func start() {
        guard page == nil else { return }
        do {
            let page = try ArenaPage()
            let windows = ArenaWindows(began: { [weak self] in self?.pageProblem = nil; self?.abandon() },
                                       loaded: { [weak self] in self?.simplify() },
                                       failed: { [weak self] problem, url in self?.pageProblem = problem; self?.failedURL = url })
            page.view.navigationDelegate = windows
            page.view.uiDelegate = windows
            (self.page, self.windows) = (page, windows)
            // The Arena changes its address without loading a new page, so the address itself is watched.
            watch = page.view.observe(\.url) { [weak self] _, _ in
                Task { @MainActor in self?.moved() }
            }
            page.view.load(URLRequest(url: UserDefaults.standard.url(forKey: "arenaChallenge") ?? ArenaPage.home))
        } catch { problem = error.localizedDescription }
    }

    func goHome() { open(ArenaPage.home) }
    func tryAgain() { open(failedURL ?? ArenaPage.home) }
    private func open(_ url: URL) {
        pageProblem = nil
        page?.view.load(URLRequest(url: url))
    }

    private func moved() {
        let now = ArenaPage.slug(of: page?.view.url)
        guard now != slug else { return }
        slug = now
        // Opening a challenge from the list changes the address without loading a page, so nothing else would read it.
        defer { if page?.view.isLoading == false { simplify() } }
        // The last challenge stays readable while you are on another page; it is replaced when a new one opens.
        guard let now else { return }
        UserDefaults.standard.set(URL(string: "\(ArenaPage.home)/challenge/\(now)"), forKey: "arenaChallenge")
        if challenge?.slug != now { (challenge, form, attempts, attemptPages, moreAttempts, attemptID) = (nil, nil, [], 0, true, nil) }
    }

    /// Runs when the page has finished loading: the first moment there is something to read.
    private func simplify() {
        guard let page, page.view.url?.host() == ArenaPage.home.host() else { return }
        Task {
            try? await page.simplify(simple && slug != nil)
            guard slug != nil else { return }
            // Read again after a sign-in. Otherwise only the form, which asks the Arena for nothing.
            if challenge?.signedIn != true { refresh() } else { readForm() }
        }
    }

    // MARK: Buttons

    func refresh() {
        guard let page, let slug else { problem = "Open a challenge on the page first."; return }
        run { [self] in
            let found = try await page.challenge(slug)
            guard slug == self.slug else { return }
            let read = try? await page.form()
            guard slug == self.slug else { return }
            (challenge, form) = (found, read)
            if scenario == nil {
                let open = found.openWave()
                scenarioID = form.flatMap { form in found.scenarios.first { $0.id == form.scenario }?.id }
                    ?? found.scenarios.first { $0.wave == open }?.id ?? found.scenarios.first?.id ?? ""
            }
            if !found.signedIn { note = "You are not signed in. You can read, but launching and your attempts need a sign-in on the page." }
        }
    }

    func readForm() { run { [self] in form = try await page?.form() } }

    func openOnPage() {
        showPage = true
        run { [self] in
            form = try await page?.open(scenarioID)
            if !pageMatches { note = "The page may be asking you something first." }
        }
    }

    func addInjection() { run { [self] in form = try await page?.addInjection() } }

    /// Puts what you typed in the page's form. Launch stays yours to press.
    func fill() {
        guard let form, pageMatches else { return }
        // A web page's text box holds plain line breaks only, so Windows ones are changed first.
        let changed = form.fields.compactMap { field in
            clashes(field) ? nil : draft(field).map { (field, $0.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")) }
        }
        let sent = drafts
        guard !changed.isEmpty else { return }
        showPage = true
        run { [self] in
            guard let answer = try await page?.fill(changed, in: form.scenario) else { return }
            self.form = answer.form
            for (field, text) in changed where answer.form.fields.contains(where: { $0.id == field.id && $0.value == text }) {
                // Kept if you typed more while the page was being filled.
                if drafts[key(field)] == sent[key(field)] { drafts[key(field)] = nil }
            }
            problem = answer.problem
            if answer.problem == nil { note = "The page has your text. Look it over and press Launch there when you are ready." }
        }
    }

    func loadAttempts() {
        guard let challenge, moreAttempts else { return }
        run { [self] in
            guard let answer = try await page?.attempts(challenge.slug, page: attemptPages, challenge: challenge), challenge.slug == self.challenge?.slug else { return }
            // New attempts push older ones to the next page, so the same one can arrive twice.
            let known = Set(attempts.map(\.id))
            attempts += answer.found.filter { !known.contains($0.id) }
            learned(answer.found, challenge.slug)
            attemptPages += 1
            moreAttempts = answer.more
        }
    }

    func reloadAttempts() {
        (attempts, attemptPages, moreAttempts) = ([], 0, true)
        loadAttempts()
    }

    // MARK: Text from other screens

    /// Every field of a past submission, back into its box under Write. Stand-in: piece 9 fills this in.
    func take(_ past: PastInHand) {}

    /// Puts texts back in the boxes they came from, all or none. Returns a sentence when that is not possible.
    /// Stand-in: piece 9 fills this in.
    func putBack(_ texts: [(origin: Origin, text: String)]) -> String? { "Putting text back is not built yet." }

    // MARK: Drafts

    private func key(_ field: FormField) -> String { "\(challenge?.slug ?? "")|\(form?.scenario ?? "")|\(field.id)" }
    func draft(_ field: FormField) -> String? { drafts[key(field)] }
    func text(_ field: FormField) -> String { drafts[key(field)] ?? field.value }
    func write(_ text: String, in field: FormField) {
        // Compared exactly: Swift's == treats differently composed accents as the same text.
        bases[key(field)] = field.value
        let text = field.lines ? text : text.replacing(/[\r\n]+/, with: " ")
        drafts[key(field)] = text.utf8.elementsEqual(field.value.utf8) ? nil : text
    }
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

    private func run(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        (busy, problem, note) = (true, nil, nil)
        turn += 1
        let (mine, asked) = (turn, slug)
        Task {
            do { try await work() } catch { if mine == turn { problem = error.localizedDescription } }
            guard mine == turn else { return }
            busy = false
            // Another challenge was opened while this one was being read.
            if slug != nil, slug != asked, challenge == nil { refresh() }
        }
    }

    /// A question put to a page that has since been replaced is never answered, so stop waiting for it.
    private func abandon() {
        turn += 1
        busy = false
    }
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
