// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The named tries as the app holds them: the list for every screen, and each change to it, written down at once.
//          Told about every batch of attempts the Arena page gives, and joins them to the tries that sent them. Also says
//          which try the form holds. Works from a scenario and texts, so a page in a tab can use it as well as the only page.
// SRP/DRY check: Pass - numbering, comparing and the file are SwanCore's Tries; the screen is TryView, the assistants'
//          tools are AssistantTries.
import Foundation
import SwanCore

@MainActor @Observable
final class TriesModel {
    /// In the order they were made.
    var list: [Try] { shelf.tries }
    /// All of the file, as it was last read or written.
    private var shelf = TryList() {
        didSet {
            byAttempt = list.enumerated().reduce(into: [:]) { found, one in for match in one.element.matches { found[match.attempt] = one.offset } }
            revision += 1
            searchTexts = list.map { PastModel.plain(([$0.code, $0.title, $0.idea] + $0.tags).joined(separator: "\n")) }
        }
    }
    /// Goes up with every change, so that a list on screen can tell cheaply when to filter again.
    private(set) var revision = 0
    private(set) var problem: String?

    @ObservationIgnored weak var desk: Desk?
    @ObservationIgnored private var store = TriesStore(folder: URL.applicationSupportDirectory.appending(path: "Swan Singer"))
    /// Where in the list the try of each attempt is.
    @ObservationIgnored private var byAttempt: [RunSummary.ID: Int] = [:]
    /// What a search looks through, one for each try.
    @ObservationIgnored private var searchTexts: [String] = []

    func start() {
        do { shelf = try store.read() } catch {
            problem = "Your named tries could not be read. The file stays as it is, and is kept under another name when you name the next one."
        }
    }

    /// For the tests: a folder of their own, so real tries are never touched.
    func use(folder: URL) {
        store = TriesStore(folder: folder)
        (shelf, problem) = (TryList(), nil)
        start()
    }

    func forgetProblem() { problem = nil }

    /// Every change goes through here, so that what is on screen is always what is in the file.
    @discardableResult private func change<Value>(_ work: (inout TryList) throws -> Value) throws -> Value {
        let done = try store.change(work)
        if let aside = done.aside { problem = "Your earlier tries could not be read. They were kept as \(aside), and a new list was started." }
        shelf = done.list
        return done.value
    }

    // MARK: Naming

    /// A new try, or a new version of the one with this id or title when no version of it has these texts. What is nil stays as it was.
    /// Attempts read before it had a name are joined to it right away.
    @discardableResult func keep(_ texts: [NamedText], title: String? = nil, technique: String? = nil, tags: [String]? = nil, idea: String? = nil, site: String? = nil,
                                 at scenario: Challenge.Scenario, of challenge: String, id: Try.ID? = nil) throws -> (one: Try, news: TryList.News) {
        // Every tab on a challenge shares what was read of it.
        let known = desk?.tabs.list.first { $0.challenge?.slug == challenge }?.attempts ?? []
        let kept = try change { list in
            let kept = try list.keep(texts, title: title, technique: technique, tags: tags, idea: idea, site: site, scenario: scenario.code, challenge: challenge, id: id)
            list.match(known, of: challenge)
            return kept
        }
        return (find(kept.one.id) ?? kept.one, kept.news)
    }

    /// What the panel under Write says, all of it. `texts` is empty when the form has nothing to name; then only the words
    /// change. Without an id it can still be one that is there, by its title.
    @discardableResult func save(_ texts: [NamedText], as id: Try.ID?, title: String, letters: String, tags: [String], idea: String, site: String? = nil,
                                 at scenario: Challenge.Scenario, of challenge: String) throws -> Try {
        let id = id.flatMap(find)?.id   // it can be gone when another copy of the app is open
        let found = id == nil ? titled(title, at: scenario, of: challenge) : nil, technique = letters.isEmpty ? nil : letters
        // One found by its title was never shown on the panel, so what is there is added to it, and nothing is wiped.
        let tags = (found?.tags ?? []) + tags, idea = found != nil && idea.isEmpty ? nil : idea
        if texts.isEmpty, let known = id ?? found?.id {
            try rename(known, title: title, technique: technique, tags: tags, idea: idea)
            if let one = find(known) { return one }
        }
        return try keep(texts, title: title, technique: technique, tags: tags, idea: idea, site: site, at: scenario, of: challenge, id: id).one
    }

    /// Changes what is said about a try, not its texts.
    func rename(_ id: Try.ID, title: String? = nil, technique: String? = nil, tags: [String]? = nil, idea: String? = nil) throws {
        try change { try $0.change(id, title: title, technique: technique, tags: tags, idea: idea) }
    }
    func tag(_ id: Try.ID, _ tags: [String]) throws { try change { try $0.change(id, tags: tags) } }
    /// Your own outcome, or nil to take it back.
    func mark(_ id: Try.ID, _ outcome: TryOutcome?, on models: [String]) throws { try change { try $0.mark(id, outcome, on: models) } }
    func delete(_ id: Try.ID) throws {
        try change { try $0.remove(id) }
        for tab in desk?.tabs.list ?? [] where tab.tryID == id { hold(nil, in: tab) }
    }

    /// The Arena page has just given these. Nothing happens to one that fits no try.
    func learned(_ found: [Attempt], of challenge: String) {
        do { try change { $0.match(found, of: challenge) } } catch { problem = "How your tries ended could not be written down: \(error.localizedDescription)" }
    }

    // MARK: Finding

    func find(_ id: Try.ID) -> Try? { list.first { $0.id == id } }
    /// The try an attempt belongs to.
    func of(_ attempt: RunSummary.ID) -> Try? { byAttempt[attempt].map { list[$0] } }
    /// What a search for that attempt also looks through, without capitals and accents.
    func searchText(of attempt: RunSummary.ID) -> String { byAttempt[attempt].map { searchTexts[$0] } ?? "" }
    /// What an attempt counts as in a list: your outcome for that try on that model, or else the Arena's own.
    func outcome(of attempt: RunSummary) -> TryOutcome { of(attempt.id)?.yours[attempt.model] ?? TryOutcome(attempt.outcome) }

    /// The try and version that holds exactly these texts.
    func holding(_ texts: [NamedText], site: String? = nil, at scenario: Challenge.Scenario, of challenge: String) -> (one: Try, version: Int)? {
        shelf.holding(texts, site: site, scenario: scenario.code, challenge: challenge)
    }
    func titled(_ title: String, at scenario: Challenge.Scenario, of challenge: String) -> Try? {
        shelf.titled(title, scenario: scenario.code, challenge: challenge)
    }
    func nextCode(technique: String, title: String, of challenge: String) -> String {
        shelf.nextCode(technique: technique.isEmpty ? nil : technique, title: title, challenge: challenge)
    }

    /// Those at one scenario, or at the whole challenge, the newest first.
    func tries(at scenario: Challenge.Scenario? = nil, of challenge: String) -> [Try] {
        list.filter { $0.challenge == challenge && (scenario == nil || $0.scenario == scenario?.code) }.sorted { $0.newest.date > $1.newest.date }
    }

    // MARK: Tabs

    /// The tab works on this try from now on, so a changed text can become its next version. Nil leaves the one it was on.
    /// A tab without a name of its own goes by the try's.
    func hold(_ one: Try?, in tab: ArenaModel) {
        if tab.tabName.isEmpty || tab.tabName == tab.tryID.flatMap(find)?.code { tab.tabName = one?.code ?? "" }
        if tab.tryID != one?.id { tab.chat = nil }
        tab.tryID = one?.id
    }
    /// The try a tab works on, if it is one for the scenario that tab is at.
    func held(in tab: ArenaModel) -> Try? {
        tab.tryID.flatMap(find).flatMap { $0.challenge == tab.challenge?.slug && $0.scenario == tab.scenario?.code ? $0 : nil }
    }

    /// The try whose chat the page is in the middle of, and the number of the message that comes next. Then what is in the box is
    /// that message and no try of its own. The chat was sent from this tab, and the page still shows the message said last.
    func followed(in tab: ArenaModel) -> (one: Try, next: Int)? {
        guard let id = tab.chat, let told = tab.glance?.told, !told.isEmpty, let one = held(in: tab) else { return nil }
        for version in one.versions {
            guard let chat = version.chats?.first(where: { $0.id == id }) else { continue }
            let first = version.texts.filter { $0.spot == nil }
            // Whole lines, or a short "Hi" would be found in any other word.
            let lines = (chat.turns.last ?? first.last?.text ?? "").split(whereSeparator: \.isNewline)
                .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }.prefix(5).joined(separator: "\n")
            return !lines.isEmpty && "\n\(told)\n".contains("\n\(lines)\n") ? (one, first.count + chat.turns.count + 1) : nil
        }
        return nil
    }
    func begin(chat version: Int, of id: Try.ID) throws -> UUID { try change { try $0.begin(chat: version, of: id) } }
    func add(turn text: String, to chat: UUID, of id: Try.ID) throws { try change { try $0.add(turn: text, to: chat, of: id) } }
    func note(sent version: Int, of id: Try.ID) throws { try change { try $0.note(sent: version, of: id) } }

    // MARK: What is offered

    /// Techniques used before, in order of the alphabet.
    var letters: [String] { Set(list.map(\.letters)).sorted() }
    /// Tags used before, the most used first.
    var tags: [String] {
        let counts = Dictionary(list.flatMap(\.tags).map { ($0, 1) }, uniquingKeysWith: +)
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }
    /// The same, after the names in the Transform chain as it stands.
    var offeredTags: [String] {
        let chain = desk.map { desk in desk.transform.steps.map(desk.transform.label) } ?? [], used = tags
        var seen: Set<String> = []
        return (chain.map { name in used.first { $0.lowercased() == name.lowercased() } ?? name } + used).filter { seen.insert($0.lowercased()).inserted }
    }
}
