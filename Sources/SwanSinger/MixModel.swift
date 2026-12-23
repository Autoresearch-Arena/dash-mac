// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: State behind the Mix screen: one message, the words you set by hand, the mix the slider deals out over the rest,
//          the mixed text, and the mixes you saved by name. All of it is remembered between launches.
// SRP/DRY check: Pass - which words change is SwanCore's Mixer, changing them is MixRunner, the names are TransformModel's.
import AppKit
import SwanCore
import Observation

/// A piece that changed: where it was in the message, and where it is in the mixed text.
struct MixChange: Hashable, Sendable {
    let before, after: NSRange
    let isByHand: Bool
}

@MainActor @Observable
final class MixModel {
    var input: String { didSet { UserDefaults.standard.set(input, forKey: "mixText"); findWords() } }
    private(set) var words: [MixWord]
    /// The words the next click on a name works on, by number. Empty while The Rest is lit.
    private(set) var lit: Set<Int> = []
    var byHand: [Int: Look] { draft.byHand }
    var mix: Mix { draft.mix }
    private(set) var saved: [SavedMix] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "mixes") }
    }

    private(set) var output = ""
    private(set) var changes: [MixChange] = []
    private(set) var problem: String?

    /// The filter box over the names, and what it finds. Nil while the box is empty.
    var query = "" { didSet { find() } }
    private(set) var matches: Set<String>?
    /// Goes up each time the menu asks for the filter box.
    private(set) var filterCalls = 0

    /// The window's own, so Undo in the Edit menu reaches the mix.
    @ObservationIgnored weak var undo: UndoManager?
    /// Has the names, and the engine that runs them.
    let transform: TransformModel

    /// Everything a click can change. What Undo brings back, and what is remembered between launches.
    private struct Draft: Codable, Equatable {
        var byHand: [Int: Look] = [:]
        var mix = Mix()
        var shuffles = 0
    }
    private struct Snapshot {
        let draft: Draft
        /// The words its numbers belong to, because you may have typed since.
        let words: [MixWord]
    }
    private var draft: Draft {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(draft), forKey: "mixDraft")
            refresh()
        }
    }
    /// What the slider gave the words that are not set by hand.
    private var dealt: [Int: Look] = [:]
    /// From before you began dragging the slider or typing in a setting, so the whole edit is one Undo.
    @ObservationIgnored private var edit: (before: Snapshot, name: String)?
    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private var runner: MixRunner?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var finding: Task<Void, Never>?
    @ObservationIgnored private var settling: Task<Void, Never>?
    /// Every name on the board. Empty until it is there.
    @ObservationIgnored private var known: Set<String> = []

    init(transform: TransformModel) {
        func kept<Kept: Decodable>(_ key: String) -> Kept? {
            UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        }
        let typed = UserDefaults.standard.string(forKey: "mixText"), text = typed ?? Example.text
        self.transform = transform
        (input, words) = (text, Mixer.words(in: text))
        // The example is not something you typed, so a past submission may replace it.
        pulled = typed == nil ? text : nil
        (draft, saved) = (kept("mixDraft") ?? Draft(), kept("mixes") ?? [])
    }

    func start() async {
        await transform.start()
        guard runner == nil else { return }
        do {
            runner = MixRunner(runner: try transform.ownRunner())
            known = Set(board.flatMap(\.names).map(\.id))
            var next = draft
            // A name that is gone since last launch would otherwise leave a dead step behind.
            next.byHand = next.byHand.filter { words.indices.contains($0.key) && isKnown($0.value) }
            next.mix.looks.removeAll { !isKnown($0) }
            draft = next
            find()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func isKnown(_ look: Look) -> Bool { known.isEmpty || look.steps.allSatisfy { known.contains($0.transform) } }

    // MARK: Lighting

    /// Lights every word these places touch. A place without length is the insertion point after a click.
    func light(_ places: [NSRange]) {
        var found = Set<Int>()
        for place in places {
            if place.length > 0 {
                found.formUnion(words.indices.filter { NSIntersectionRange(words[$0].range, place).length > 0 })
            } else if let at = words.lastIndex(where: { $0.range.location <= place.location && place.location <= NSMaxRange($0.range) }) {
                found.insert(at)   // the last one, so between two words it is the one that starts there
            }
        }
        light(found)
    }
    func lightRest() { light(Set<Int>()) }

    private func light(_ found: Set<Int>) {
        guard found != lit else { return }
        closeSetting()   // the setting's box now belongs to other words
        lit = found
    }

    // MARK: Changing the words that are lit

    private func look(of word: Int) -> Look? { byHand[word] ?? dealt[word] }

    /// The look the lit words share. Nil when they differ, have none, or no word is lit.
    var litLook: Look? {
        guard let first = lit.first, let look = look(of: first), lit.allSatisfy({ self.look(of: $0) == look }) else { return nil }
        return look
    }
    var litIsByHand: Bool { lit.contains { byHand[$0] != nil } }

    func keepPlain() { change("Keep Plain") { draft in for word in lit { draft.byHand[word] = .plain } } }
    /// Back to whatever the slider says.
    func letGo() { change("Let Go") { draft in for word in lit { draft.byHand[word] = nil } } }

    /// Gives the lit words, or The Rest, the whole chain that is on the Transform screen now.
    func useChain() {
        let chain = Look(transform.steps)
        guard isKnown(chain) else { return }
        change("Use Chain") { draft in
            for word in lit { draft.byHand[word] = chain }
            if lit.isEmpty, !draft.mix.looks.contains(chain) { draft.mix.looks.append(chain) }
        }
    }

    // MARK: The rest

    /// How many words the slider may change, and how many it does.
    var counts: (changed: Int, free: Int) {
        let free = words.indices.count { !words[$0].isKept && byHand[$0] == nil }
        return (min(dealt.count, free), free)
    }

    func setAmount(_ amount: Double) {
        guard amount != mix.amount else { return }
        adjust("Change Amount") { $0.mix.amount = min(max(amount, 0), 1) }
        // The slider does not say when you let go of it, so a drag is over once it rests.
        settling = Task {
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { closeSetting() }
        }
    }

    func setJoins(_ joins: Bool) { change("Join Neighbours") { $0.mix.joins = joins } }
    func remove(_ look: Look) { change("Remove Name") { $0.mix.looks.removeAll { $0 == look } } }

    /// Other words, same mix.
    func shuffle() {
        if !mix.looks.isEmpty { change("Shuffle") { $0.shuffles &+= 1 } }
    }

    /// Every word plain again and nothing in The Rest. The message and the saved mixes stay.
    func clear() { change("Clear Mix") { ($0.byHand, $0.mix.looks) = ([:], []) } }

    // MARK: A name's own setting

    /// The setting of the last step in the look that was picked last, if it has one.
    var setting: (param: TransformParam, value: String)? {
        guard let step = (lit.isEmpty ? mix.looks.last : litLook)?.steps.last, let param = transform.name(of: step)?.param else { return nil }
        return (param, step.param ?? param.default)
    }

    func setParam(_ value: String) {
        guard setting != nil else { return }
        if lit.isEmpty {
            adjust("Change Setting") { draft in
                let look = draft.mix.looks.count - 1, step = draft.mix.looks[look].steps.count - 1
                draft.mix.looks[look].steps[step].param = value
            }
        } else if var look = litLook {
            look.steps[look.steps.count - 1].param = value
            adjust("Change Setting") { draft in for word in lit { draft.byHand[word] = look } }
        }
    }

    // MARK: Saved mixes

    /// What Save Mix saves: The Rest, or when that is empty, the names you gave by hand and the share of the words they changed.
    private var worthSaving: Mix? {
        guard mix.looks.isEmpty else { return mix }
        let used = byHand.sorted { $0.key < $1.key }.map(\.value).filter { $0 != .plain }
        guard !used.isEmpty else { return nil }
        var made = mix
        made.looks = used.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        // Kept words count only when you changed them, because the slider will not take them in the next message either.
        let all = words.indices.count { !words[$0].isKept || byHand[$0].map { $0 != .plain } ?? false }
        made.amount = Double(used.count) / Double(max(all, used.count))
        return made
    }

    /// What Save Mix offers as a name, such as "Cyrillic + Greek, 40%".
    var suggestedName: String {
        guard let mix = worthSaving else { return "" }
        let more = mix.looks.count > 3 ? " and \(mix.looks.count - 3) more" : ""
        return "\(mix.looks.prefix(3).map(name(of:)).joined(separator: " + "))\(more), \(Int((mix.amount * 100).rounded()))%"
    }
    /// False when there is nothing to save.
    var canSave: Bool { worthSaving != nil }

    /// Saves the mix under this name, over an older one of the same name.
    func save(as name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let mix = worthSaving else { return }
        saved = (saved.filter { $0.name != name } + [SavedMix(name: name, mix: mix)])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func use(_ saved: SavedMix) {
        change("Use Mix") { draft in
            draft.mix = saved.mix
            draft.mix.looks.removeAll { !isKnown($0) }
        }
    }
    func forget(_ saved: SavedMix) { self.saved.removeAll { $0.id == saved.id } }

    /// How a look is called on screen, such as "Cyrillic" or "Greek > reverse".
    func name(of look: Look) -> String { look.steps.map(transform.label(for:)).joined(separator: " > ") }
    /// Its first name's group, for the emoji.
    func group(of look: Look) -> String { look.steps.first.map(transform.group(of:)) ?? "" }

    // MARK: Changing and Undo

    /// One click, and so one Undo. A click that changes nothing leaves no Undo behind.
    private func change(_ name: String, _ edit: (inout Draft) -> Void) {
        var next = draft
        edit(&next)
        guard next != draft else { return }
        closeSetting()
        leaveTextBox()
        remember(Snapshot(draft: draft, words: words), name)
        draft = next
    }

    /// One moment of dragging or typing. All of it together is one Undo.
    private func adjust(_ name: String, _ edit: (inout Draft) -> Void) {
        settling?.cancel()
        if self.edit?.name != name {
            closeSetting()
            leaveTextBox()
            self.edit = (Snapshot(draft: draft, words: words), name)
        }
        edit(&draft)
    }

    /// Dragging the slider or typing in a setting is over: it becomes one Undo.
    func closeSetting() {
        settling?.cancel()
        guard let (before, name) = edit else { return }
        edit = nil
        remember(before, name)
    }

    /// The big text box has an Undo of its own. Leaving it means the next Undo is about what you did last, the mix.
    private func leaveTextBox() {
        if let box = NSApp.keyWindow?.firstResponder as? NSTextView, !box.isFieldEditor { NSApp.keyWindow?.makeFirstResponder(nil) }
    }

    /// Undoing registers the way forward again, which is how Redo works.
    private func remember(_ before: Snapshot, _ name: String) {
        undo?.registerUndo(withTarget: self) { model in
            model.dropEdit()
            model.remember(Snapshot(draft: model.draft, words: model.words), name)
            var old = before.draft
            old.byHand = Mixer.carry(old.byHand, from: before.words, to: model.words)
            model.draft = old
        }
        undo?.setActionName(name)
    }

    private func dropEdit() {
        settling?.cancel()
        edit = nil
    }

    /// Called when the screen goes away, so Undo elsewhere cannot change a mix you are not looking at.
    func forgetUndo() {
        dropEdit()
        undo?.removeAllActions(withTarget: self)
    }

    // MARK: Keeping up

    /// The message changed. What belongs to its words moves along with them.
    private func findWords() {
        let old = words
        words = Mixer.words(in: input)
        if !lit.isEmpty { lit = Set(Mixer.carry(Dictionary(uniqueKeysWithValues: lit.map { ($0, .plain) }), from: old, to: words).keys) }
        dealt = Mixer.carry(dealt, from: old, to: words)
        if !byHand.isEmpty { draft.byHand = Mixer.carry(byHand, from: old, to: words) }
        refresh(after: .milliseconds(60))   // wait for a pause in typing
    }

    /// Mixes again. A newer change cancels an older one, so a slow result can never replace a fresher one.
    private func refresh(after pause: Duration = .zero) {
        guard let runner else { return }
        running?.cancel()
        let (input, words, draft) = (input, words, draft)
        running = Task {
            do {
                if pause > .zero { try await Task.sleep(for: pause) }
                try Task.checkCancellation()
                let looks = await runner.looks(for: words, byHand: draft.byHand, mix: draft.mix, shuffle: draft.shuffles)
                try Task.checkCancellation()
                dealt = looks.filter { draft.byHand[$0.key] == nil }
                let mixed = try await runner.mixed(input, words: words, looks: looks, joins: draft.mix.joins, byHand: Set(draft.byHand.keys))
                try Task.checkCancellation()
                if output == mixed.output, !output.utf8.elementsEqual(mixed.output.utf8) { output = "" }   // see TransformModel's fill(_:)
                (output, changes) = (mixed.output, mixed.changes)
                problem = mixed.reason.map { "\(mixed.failed) \(mixed.failed == 1 ? "piece" : "pieces") stayed plain: \($0)" }
            } catch is CancellationError {
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func find() {
        guard runner != nil else { return }
        finding?.cancel()
        let asked = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { matches = nil; return }
        finding = Task {
            guard let found = await transform.names(matching: asked), !Task.isCancelled else { return }
            matches = found
        }
    }

    func askForFilter() { filterCalls += 1 }

    /// Return in the filter box. The board may still be catching up with the typing, so this waits for it.
    func pickFirstMatch(adding: Bool) {
        let asked = query
        Task {
            await finding?.value
            if query == asked, let firstMatch { pick(firstMatch, adding: adding) }
        }
    }

    /// Another message. The words you picked belonged to the old one; blanking it first lets go of them.
    private func fill(_ text: String) {
        guard !input.utf8.elementsEqual(text.utf8) else { return }
        input = ""
        input = text
        lightRest()
    }
}

extension MixModel: BoardOwner {
    var board: [BoardGroup] { transform.board }

    /// The names in use by whatever is lit.
    var current: Set<String> {
        let looks = lit.isEmpty ? mix.looks : lit.compactMap(look(of:))
        return Set(looks.flatMap(\.steps).map(\.transform))
    }

    /// What Return in the filter box picks.
    var firstMatch: String? {
        guard let matches else { return nil }
        return board.lazy.flatMap(\.names).first { matches.contains($0.id) }?.id
    }

    func isFaint(_ id: String) -> Bool { matches.map { !$0.contains(id) } ?? false }

    /// Gives the lit words this name. With The Rest lit it adds the name there, or takes it out again. `adding` puts the
    /// name after what is there already, as another step.
    func pick(_ id: String, adding: Bool) {
        guard known.contains(id) else { return }
        let step = ChainStep(id)
        /// Just this name, whatever its setting.
        func isOnly(_ look: Look) -> Bool { look.steps.count == 1 && look.steps[0].transform == id }

        if !lit.isEmpty {
            change(adding ? "Add Step" : "Set Words") { draft in
                for word in lit {
                    let now = look(of: word)
                    if adding {
                        draft.byHand[word] = Look((now?.steps ?? []) + [step])
                    } else {
                        draft.byHand[word] = now.flatMap { isOnly($0) ? $0 : nil } ?? Look([step])
                    }
                }
            }
        } else if adding, let newest = mix.looks.last {
            change("Add Step") { draft in
                let longer = Look(newest.steps + [step])
                draft.mix.looks.removeLast()
                if !draft.mix.looks.contains(longer) { draft.mix.looks.append(longer) }
            }
        } else if mix.looks.contains(where: isOnly) {
            change("Remove Name") { $0.mix.looks.removeAll(where: isOnly) }
        } else {
            change("Add Name") { $0.mix.looks.append(Look([step])) }
        }
    }
}

extension MixModel: TextScreen {
    func take(_ text: String) {
        pulled = nil   // sent here on purpose, so a newer attempt must not replace it, even if the text is the same
        fill(text)
    }
    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        fill(field.text)
        pulled = field.text
    }
    var isUntouched: Bool { input.isEmpty || pulled.map { input.utf8.elementsEqual($0.utf8) } ?? false }
}
