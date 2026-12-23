// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: State behind past submissions: the joined list, the one you have in hand, pulling one into a screen when you
//          ask, and pulling the newest in by itself when you ticked that. Files are always read off the main thread.
// SRP/DRY check: Pass - reading and layout are SwanCore's PastAttempts and PastLayout; the list and strip are PastPicker.
import SwanCore
import Foundation

/// A past submission you are working from, and the field you are on.
struct PastInHand: Equatable, Sendable {
    let summary: RunSummary
    /// The challenge's short name.
    let challenge: String
    var detail: RunDetail
    /// Nil only when the attempt holds no text at all.
    var field: NamedText?
    /// Set by Put Every Box Back: the boxes you ticked. In the Arena the other fields then leave what you typed alone.
    var ticked: Set<Spot>?
}

@MainActor @Observable
final class PastModel {
    /// Stays with you from screen to screen until you let go of it.
    private(set) var inHand: PastInHand?
    /// The fields of the attempt in hand, each once.
    private(set) var fields: [NamedText] = []
    /// Newest first.
    private(set) var attempts: [PastAttempt] = []
    /// What the search looks through, one for each of `attempts`, already without capitals and accents.
    @ObservationIgnored private(set) var searchTexts: [String] = []
    /// False until the list has been read once, so "nothing yet" is not said too early.
    private(set) var hasRead = false
    private(set) var problem: String?
    /// "Pull in my newest by itself".
    var byItself = UserDefaults.standard.bool(forKey: "pastByItself") {
        didSet { UserDefaults.standard.set(byItself, forKey: "pastByItself"); offer() }
    }
    /// The screen whose list the menu command wants open. Its Past button takes this up.
    var asked: Section?
    @ObservationIgnored weak var desk: Desk?

    private let store = PastAttempts(folder: URL.applicationSupportDirectory.appending(path: "Swan Singer"))
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var pulling: Task<Void, Never>?
    /// Kept between launches.
    @ObservationIgnored private var memory = UserDefaults.standard.data(forKey: "pastMemory")
        .flatMap { try? JSONDecoder().decode(Memory.self, from: $0) } ?? Memory() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(memory), forKey: "pastMemory") }
    }

    private struct Memory: Codable {
        /// Never pulled in by itself: what was brought in before, and what was already there when you chose another one.
        var passed: Set<PastAttempt.ID> = []
        /// The last attempt each screen was given, by the screen's name.
        var brought: [String: PastAttempt] = [:]
    }

    func start() {
        // Of all screens only Tags still holds its text after a restart. The others are empty and may take any.
        memory.brought = memory.brought.filter { $0.key == Section.tags.rawValue }
        // Results calls this when it opens, when another folder is chosen and when the app comes forward there.
        desk?.results.refreshed = { [weak self] in self?.refresh() }
        refresh()
    }

    // MARK: The list

    /// Reads the whole list again. A newer reading replaces one that is still under way.
    func refresh() {
        reading?.cancel()
        let store = store, folder = ResultsModel.savedFolder
        reading = Task {
            let (found, texts) = await Task.detached {
                let found = store.list(savedIn: folder)
                return (found, found.map { Self.plain([$0.summary.scenario, $0.summary.title, $0.summary.model, $0.summary.preview].joined(separator: "\n")) })
            }.value
            guard !Task.isCancelled else { return }
            searchTexts = texts   // before the list, because a new list makes the open popover search at once
            attempts = found
            hasRead = true
            offer()
        }
    }

    /// Without capitals and accents, for searching.
    nonisolated static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The Arena screen has just read these from the page.
    func learned(_ found: [Attempt], of challenge: String) {
        // The one in hand may have been judged since you brought it in.
        if let hand = inHand, hand.summary.outcome == .pending, let now = found.first(where: { $0.id == hand.summary.id }) {
            inHand = PastInHand(summary: now.summary, challenge: hand.challenge, detail: now.detail, field: hand.field)
        }
        let store = store
        Task {
            let kept = await Task.detached { Result { try store.remember(found, of: challenge) } }.value
            if case .failure(let error) = kept { problem = "Your attempts could not be kept: \(error.localizedDescription)" }
            refresh()
        }
    }

    func detail(of attempt: PastAttempt) async -> RunDetail? {
        let store = store, folder = ResultsModel.savedFolder
        return await Task.detached { store.detail(of: attempt, savedIn: folder) }.value
    }

    // MARK: Bringing one in

    /// Reads an attempt's text and brings it to a screen, on its longest text.
    func pull(_ attempt: PastAttempt, to screen: Section) { load(attempt, for: screen, byItself: false) }

    private func load(_ attempt: PastAttempt, for screen: Section, byItself: Bool) {
        pulling?.cancel()
        problem = nil
        pass(attempt)
        pulling = Task {
            let detail = await detail(of: attempt)
            guard !Task.isCancelled else { return }
            pulling = nil
            // You may have typed or gone elsewhere while it was being read.
            if byItself, desk?.screen != screen || desk?.textScreen(screen)?.isUntouched != true { return }
            if let detail {
                bring(attempt, detail, to: screen, show: !byItself)
            } else if !byItself {
                problem = "The text of this attempt could not be found."
            }
        }
    }

    /// The same with the text already read. On the longest text unless a field is named.
    func bring(_ attempt: PastAttempt, _ detail: RunDetail, on field: NamedText? = nil, to screen: Section, show: Bool = true) {
        pulling?.cancel()
        pulling = nil
        problem = nil
        pass(attempt)
        let hand = PastInHand(summary: attempt.summary, challenge: attempt.challenge, detail: detail, field: field ?? PastLayout.longest(detail))
        (inHand, fields, memory.brought[screen.rawValue]) = (hand, PastLayout.fields(detail), attempt)
        desk?.bring(hand, to: screen, show: show)
    }

    /// Another field of the attempt in hand.
    func work(on field: NamedText, in screen: Section) {
        guard var hand = inHand else { return }
        hand.field = field
        inHand = hand
        switch screen {
        case .arena: desk?.putBack([(field, field.text)], of: hand)
        case .transform, .scripts, .tape:
            memory.brought[screen.rawValue] = PastAttempt(summary: hand.summary, challenge: hand.challenge)
            desk?.bring(hand, to: screen)
        default:
            // These lay out a whole attempt when it is brought in, so here only the one text is added.
            desk?.send(field.text, to: screen, from: field.spot.map { spot in
                Origin(challenge: hand.challenge, scenario: hand.summary.scenario, box: .spot(spot), name: field.name,
                       twins: PastLayout.twins(of: field, in: hand.detail).filter { $0 != spot })
            })
        }
    }

    func letGo() { (inHand, fields, problem) = (nil, [], nil) }

    // MARK: By itself

    /// Pulls in the newest attempt at the scenario open in the Arena, if you ticked that and nothing of yours is lost by it.
    /// Called when the list was read and when a screen opens.
    func offer() {
        guard byItself, pulling == nil, let desk, desk.textScreen(desk.screen)?.isUntouched == true,
              let challenge = desk.arena.challenge, let scenario = desk.arena.scenario,
              let newest = attempts.first(where: { $0.isAt(scenario, of: challenge) }), !memory.passed.contains(newest.id) else { return }
        // A challenge you only opened to look at must not push out the attempt you are working from.
        if let last = memory.brought[desk.screen.rawValue], !last.isAt(scenario, of: challenge) { return }
        load(newest, for: desk.screen, byItself: true)
    }

    /// After you brought in an older one, only an attempt made later may come in by itself.
    private func pass(_ attempt: PastAttempt) {
        let newest = attempts.first { $0.challenge == attempt.challenge && $0.summary.scenario == attempt.summary.scenario }
        memory.passed.formUnion([attempt.id, newest?.id ?? attempt.id])
    }

    // MARK: The menu command

    /// The screens with a Past button.
    var canOpenList: Bool { desk.map { $0.screen == .arena || $0.textScreen($0.screen) != nil } ?? false }

    func openList() {
        guard canOpenList, let desk else { return }
        if desk.screen == .arena { desk.arena.tab = .write }   // its Past button is there
        asked = desk.screen
        // If no button took it up, for example with no challenge open, it must not open the list much later.
        Task { try? await Task.sleep(for: .milliseconds(500)); asked = nil }
    }
}
