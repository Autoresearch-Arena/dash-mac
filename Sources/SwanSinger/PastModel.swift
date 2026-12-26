// Author: Claude Opus 5.6 (Max, later High); Tone wired in by Claude Opus 5.6 Low
// Date: 25-December-2026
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
    /// The fields of the attempt in hand that hold your own text in place of what was sent.
    @ObservationIgnored private var changed: Set<NamedText.ID> = []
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

    /// Both by the screen's name.
    private struct Memory: Codable {
        /// Never pulled in there by itself: what was brought in before, and what was already there when you chose another one.
        var passed: [String: Set<PastAttempt.ID>] = [:]
        /// What each screen was given last.
        var brought: [String: Brought] = [:]
    }
    private struct Brought: Codable {
        let attempt: PastAttempt
        /// The field that went into the screen's one box. Nil where a chip never replaces what is there.
        var field: NamedText?
        let since: Date
        /// True when that text was already changed by you, so nothing may replace it by itself.
        var isYours: Bool
    }

    func start() {
        // These screens still hold their text after a restart. The others are empty and may take any.
        let kept = [Section.transform, .mix, .tone, .scripts, .tags].map(\.rawValue)
        memory.brought = memory.brought.filter { kept.contains($0.key) }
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
            // What was sent is the same as ever, so the texts stay as you may have changed them.
            let detail = RunDetail(sent: hand.detail.sent, reply: now.detail.reply, criteria: now.detail.criteria)
            inHand = PastInHand(summary: now.summary, challenge: hand.challenge, detail: detail, field: hand.field)
        }
        let store = store
        Task {
            let kept = await Task.detached { Result { try store.remember(found, of: challenge) } }.value
            switch kept {
            case .success(let aside?): problem = "Your earlier attempts could not be read. They were kept as \(aside), and a new list was started."
            case .success(nil): break
            case .failure(let error): problem = "Your attempts could not be kept: \(error.localizedDescription)"
            }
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
        if !byItself { problem = nil }
        pulling = Task {
            let detail = await detail(of: attempt)
            guard !Task.isCancelled else { return }
            pulling = nil
            // You may have typed or gone elsewhere while it was being read. Then another screen may want one.
            if byItself, desk?.screen != screen || wanted?.id != attempt.id { return offer() }
            if let detail {
                bring(attempt, detail, to: screen, byItself: byItself)
            } else if !byItself {
                problem = "The text of this attempt could not be found."
            }
        }
    }

    /// The same with the text already read. On the longest text unless a field is named.
    func bring(_ attempt: PastAttempt, _ detail: RunDetail, on field: NamedText? = nil, to screen: Section) {
        pulling?.cancel()
        pulling = nil
        problem = nil
        bring(attempt, detail, on: field, to: screen, byItself: false)
    }

    private func bring(_ attempt: PastAttempt, _ detail: RunDetail, on field: NamedText? = nil, to screen: Section, byItself: Bool) {
        let hand = PastInHand(summary: attempt.summary, challenge: attempt.challenge, detail: detail, field: field ?? PastLayout.longest(detail))
        // Only Chat has a use for an attempt without text: it also takes the outcome and the judge's notes.
        guard hand.field != nil || screen == .chat else {
            if !byItself {
                problem = "This attempt holds no text."
                desk?.screen = screen   // its strip says so
            }
            return
        }
        (inHand, fields, changed) = (hand, PastLayout.fields(detail), [])
        give(hand, to: screen, byItself: byItself)
    }

    private func give(_ hand: PastInHand, to screen: Section, byItself: Bool) {
        let attempt = PastAttempt(summary: hand.summary, challenge: hand.challenge)
        pass(attempt, on: screen, byItself: byItself)
        // A screen without a single box gets all the fields.
        let field = box(of: screen) == nil ? nil : hand.field
        memory.brought[screen.rawValue] = Brought(attempt: attempt, field: field, since: .now, isYours: field.map { changed.contains($0.id) } ?? !changed.isEmpty)
        desk?.bring(hand, to: screen, show: !byItself)
    }

    /// Another field of the attempt in hand.
    func work(on field: NamedText, in screen: Section) {
        keepChanges(last: screen)
        guard var hand = inHand else { return }
        let field = fields.first { $0.id == field.id } ?? field
        hand.field = field
        inHand = hand
        switch screen {
        case .arena:
            // A box with a text in it is only shown. Filling it again would undo what you or a chain changed there.
            if desk?.arena.show(field, of: hand) != true { desk?.putBack([(field, field.text)], of: hand) }
        case .transform, .mix, .tone, .scripts, .tape:
            // Pressing the chip of what is there already must not undo your changes to it.
            if heldField(on: screen)?.id == field.id, box(of: screen)?.isEmpty == false { return }
            give(hand, to: screen, byItself: false)
        default:
            // These lay out a whole attempt when it is brought in, so here only the one text is added.
            // Beside other blocks in Tags it is part of a whole that has no single box to go back to.
            desk?.send(field.text, to: screen, from: screen == .tags && !isEmpty(.tags) ? nil : Desk.origin(of: field, in: hand))
        }
    }

    func letGo() {
        // Closing a message is not letting go of the attempt behind it.
        if problem != nil { problem = nil } else { (inHand, fields, changed) = (nil, [], []) }
    }

    // MARK: What the screens hold

    /// The text a chip would replace on this screen. Nil where nothing is replaced.
    private func box(of screen: Section) -> String? {
        guard let desk else { return nil }
        return switch screen {
        case .transform: desk.transform.input
        case .mix: desk.mix.input
        case .tone: desk.tone.input
        case .scripts: desk.scripts.input
        case .tape: desk.tape.place == .closing ? desk.tape.config?.finalPrompt ?? "" : nil
        default: nil
        }
    }

    private func isEmpty(_ screen: Section) -> Bool {
        guard let desk else { return true }
        return switch screen {
        case .tags: desk.tags.rows.allSatisfy(\.block.text.isEmpty)
        case .chat: desk.chat.draft.isEmpty
        default: box(of: screen)?.isEmpty ?? true
        }
    }

    /// True while a newer attempt may replace what the screen holds.
    private func isUntouched(_ screen: Section) -> Bool {
        guard let desk, let view = desk.textScreen(screen) else { return false }
        if isEmpty(screen) { return view.isUntouched }
        // You sent this there from the Arena on purpose, even if it is the same text as an attempt that was pulled in.
        if case .field = desk.origin(for: screen)?.box { return false }
        if memory.brought[screen.rawValue]?.isYours == true { return false }
        // The message is as it came, but the words you picked in it are your work.
        if screen == .mix, !desk.mix.byHand.isEmpty { return false }
        if view.isUntouched { return true }
        // After a restart the screen no longer knows that its text was pulled in.
        guard let text = box(of: screen), let given = memory.brought[screen.rawValue]?.field else { return false }
        return text.utf8.elementsEqual(given.text.utf8)
    }

    /// The field of the attempt in hand that this screen's box holds, with the text it was given or that was last kept.
    private func heldField(on screen: Section) -> NamedText? {
        guard box(of: screen) != nil, let hand = inHand, let brought = memory.brought[screen.rawValue], brought.attempt.id == hand.summary.id,
              let field = brought.field else { return nil }
        // Another text may have been sent there since.
        let (now, then) = (desk?.origin(for: screen), Desk.origin(of: field, in: hand))
        return now?.box == then?.box && now?.attempt == then?.attempt ? field : nil
    }

    /// Keeps your changes to its fields with the attempt in hand, so they are there when you come back to a field.
    /// The screen you are on goes last, so its text wins when two hold the same field.
    private func keepChanges(last screen: Section) {
        for other in [Section.transform, .mix, .tone, .scripts, .tape] where other != screen { keepChanges(from: other) }
        keepChanges(from: screen)
    }

    private func keepChanges(from screen: Section) {
        guard var hand = inHand, let field = heldField(on: screen), let text = box(of: screen), !text.isEmpty,
              !text.utf8.elementsEqual(field.text.utf8) else { return }
        let new = NamedText(name: field.name, text: text, spot: field.spot)
        hand.detail = PastLayout.changed(hand.detail, [(field, text)])
        if hand.field?.id == field.id { hand.field = new }
        inHand = hand
        fields = fields.map { $0.id == field.id ? new : $0 }
        changed.insert(field.id)
        // So a later change on another screen is not undone by this one.
        memory.brought[screen.rawValue]?.field = new
        memory.brought[screen.rawValue]?.isYours = true
    }

    // MARK: By itself

    /// Pulls in the newest attempt at the scenario open in the Arena, if you ticked that and nothing of yours is lost by it.
    /// Called when the list was read and when a screen opens.
    func offer() {
        guard pulling == nil, let desk, let newest = wanted else { return }
        if inHand?.summary.id == newest.id {
            // The one you are working from goes along to the next screen with your changes.
            keepChanges(last: desk.screen)
            if let hand = inHand { give(hand, to: desk.screen, byItself: true) }
            return
        }
        load(newest, for: desk.screen, byItself: true)
    }

    /// The attempt the screen you are on should get by itself.
    private var wanted: PastAttempt? {
        guard byItself, let desk, desk.textScreen(desk.screen)?.pullsByItself != false, isUntouched(desk.screen), let challenge = desk.arena.challenge, let scenario = desk.arena.scenario,
              let newest = attempts.first(where: { $0.isAt(scenario, of: challenge) }),
              memory.passed[desk.screen.rawValue]?.contains(newest.id) != true else { return nil }
        // A scenario you only opened to look at must not push out the attempt you are working from. A new attempt there may.
        if !isEmpty(desk.screen), let last = memory.brought[desk.screen.rawValue], !last.attempt.isAt(scenario, of: challenge),
           (newest.summary.date ?? .distantPast) <= last.since { return nil }
        // All screens share the one in hand, so it cannot be swapped while there is work on it, here or on another screen.
        if inHand != nil, inHand?.summary.id != newest.id, !changed.isEmpty || Desk.takers.contains(where: isInUse) { return nil }
        return newest
    }

    /// True while a screen holds the attempt in hand with changes of yours. Notes, and what was added to a tape, are finished.
    private func isInUse(_ screen: Section) -> Bool {
        guard screen != .notes, screen != .tape || box(of: .tape) != nil,
              memory.brought[screen.rawValue]?.attempt.id == inHand?.summary.id else { return false }
        // Since then you sent it a text from the Arena, which has nothing to do with the attempt.
        if case .field = desk?.origin(for: screen)?.box { return false }
        return !isUntouched(screen)
    }

    /// After you brought in an older one, only an attempt made later may come in by itself, on any screen.
    private func pass(_ attempt: PastAttempt, on screen: Section, byItself: Bool) {
        var passed = memory.passed
        passed[screen.rawValue, default: []].insert(attempt.id)
        let newest = attempts.first { $0.challenge == attempt.challenge && $0.summary.scenario == attempt.summary.scenario }
        if !byItself, let newest, newest.id != attempt.id {
            for screen in Desk.takers { passed[screen.rawValue, default: []].insert(newest.id) }
        }
        memory.passed = passed
    }

    // MARK: The menu command

    /// The screens with a Past button.
    var canOpenList: Bool { desk.map { $0.screen == .arena || $0.textScreen($0.screen) != nil } ?? false }

    func openList() {
        guard canOpenList, let desk else { return }
        if desk.screen == .arena { desk.arena.pane = .write }   // its Past button is there
        asked = desk.screen
        // If no button took it up, for example with no challenge open, it must not open the list much later.
        Task { try? await Task.sleep(for: .milliseconds(500)); asked = nil }
    }
}
