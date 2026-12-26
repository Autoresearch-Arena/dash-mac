// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: State behind the Tone screen: one message, the tone the sliders are set to, whom it began as, the result, and
//          the tones you saved by name. All of it is remembered between launches.
// SRP/DRY check: Pass - what a tone means is SwanCore's Tone, running it is ChainRunner.
import AppKit
import SwanCore
import Observation

@MainActor @Observable
final class ToneModel {
    var input: String { didSet { UserDefaults.standard.set(input, forKey: "toneText"); refresh(after: .milliseconds(60)) } }
    private(set) var draft: Draft {
        didSet {
            guard draft != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(draft), forKey: "toneDraft")
            refresh()
        }
    }
    private(set) var saved: [NamedTone] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "tones") }
    }
    private(set) var output = ""
    private(set) var problem: String?

    /// Everything a click can change, and so what Undo brings back.
    struct Draft: Codable, Equatable {
        var tone = NamedTone.people[0].tone
        /// The person picked last. The sliders may have moved since.
        var person: NamedTone? = NamedTone.people[0]
    }

    /// The window's own, so Undo in the Edit menu reaches the sliders.
    @ObservationIgnored weak var undo: UndoManager?
    /// From before a slider began to move, so the whole drag is one Undo.
    @ObservationIgnored private var beforeDrag: Draft?
    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private let transform: TransformModel
    @ObservationIgnored private var runner: ChainRunner?
    @ObservationIgnored private var running: Task<Void, Never>?

    init(transform: TransformModel) {
        func kept<Kept: Decodable>(_ key: String) -> Kept? {
            UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
        }
        let typed = UserDefaults.standard.string(forKey: "toneText")
        self.transform = transform
        input = typed ?? Example.text
        pulled = typed == nil ? Example.text : nil   // the example is not something you typed
        (draft, saved) = (kept("toneDraft") ?? Draft(), kept("tones") ?? [])
    }

    func start() async {
        await transform.start()
        guard runner == nil else { return }
        do { runner = try transform.ownRunner() } catch { problem = error.localizedDescription }
        refresh()
    }

    // MARK: Changing the tone

    var tone: Tone { draft.tone }
    /// True once a slider moved away from the person picked.
    var isChanged: Bool { draft.person.map { !$0.tone.sounds(like: tone) } ?? false }

    /// The person's habits. The language and the roll stay, because they belong to your text.
    func pick(_ person: NamedTone) {
        change("Pick Person") { draft in
            draft.person = person
            (draft.tone.strengths, draft.tone.fancy) = (person.tone.strengths, person.tone.fancy)
        }
    }
    func set(_ habit: ToneHabit, to strength: Int) { adjust("Change \(habit.name)") { $0.tone[habit] = strength } }
    func setFancy(_ fancy: Int) { adjust("Change Fancy Emojis") { $0.tone.fancy = fancy } }
    func setLanguage(_ code: String) { change("Change Language") { $0.tone.language = code } }
    func setRoll(_ roll: Int) { change("Change Roll") { $0.tone.roll = min(max(roll, 0), 999_999) } }
    func rollAgain() { setRoll(tone.roll >= 999_999 ? 0 : tone.roll + 1) }
    /// Every slider at none.
    func clear() { change("Clear Tone") { ($0.person, $0.tone.strengths, $0.tone.fancy) = (nil, [:], 0) } }

    /// A slider was picked up or let go.
    func drag(_ isMoving: Bool, _ name: String) {
        if isMoving { beforeDrag = draft } else if let before = beforeDrag {
            beforeDrag = nil
            if before != draft { remember(before, name) }
        }
    }

    /// During a drag nothing is noted for Undo; `drag` does that at its end. The arrow keys move a slider without a drag.
    private func adjust(_ name: String, _ edit: (inout Draft) -> Void) {
        if beforeDrag == nil { change(name, edit) } else { edit(&draft) }
    }

    private func change(_ name: String, _ edit: (inout Draft) -> Void) {
        var next = draft
        edit(&next)
        guard next != draft else { return }
        remember(draft, name)
        draft = next
    }

    /// Undoing registers the way forward again, which is how Redo works.
    private func remember(_ before: Draft, _ name: String) {
        // The big text box has an Undo of its own. Leaving it means the next Undo is about the sliders.
        if let box = NSApp.keyWindow?.firstResponder as? NSTextView, !box.isFieldEditor { NSApp.keyWindow?.makeFirstResponder(nil) }
        undo?.registerUndo(withTarget: self) { model in
            model.remember(model.draft, name)
            model.draft = before
        }
        undo?.setActionName(name)
    }

    /// Called when the screen goes away, so Undo elsewhere cannot change a tone you are not looking at.
    func forgetUndo() {
        beforeDrag = nil
        undo?.removeAllActions(withTarget: self)
    }

    // MARK: Saved tones

    var suggestedName: String { draft.person.map { isChanged ? "\($0.name), changed" : $0.name } ?? "My tone" }

    /// Saves the sliders under this name, over an older tone of the same name.
    func save(as name: String) {
        let person = NamedTone(name: name, tone: Tone(tone.strengths, fancy: tone.fancy))
        saved = (saved.filter { $0.name != name } + [person]).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        draft.person = person
    }
    func forget(_ person: NamedTone) { saved.removeAll { $0.id == person.id } }

    // MARK: Keeping up

    /// Runs the habits again. A newer change cancels an older one, so a slow result never replaces a fresher one.
    private func refresh(after pause: Duration = .zero) {
        guard let runner else { return }
        running?.cancel()
        let (steps, input) = (tone.steps, input)
        running = Task {
            do {
                if pause > .zero { try await Task.sleep(for: pause) }
                let run = try await runner.run(steps, on: input)
                try Task.checkCancellation()
                if output == run.output, !output.utf8.elementsEqual(run.output.utf8) { output = "" }   // see TransformModel's fill(_:)
                (output, problem) = (run.output, run.failure?.message)
            } catch is CancellationError {
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

extension ToneModel: TextScreen {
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

    /// Swift treats differently composed accents as equal; blanking first makes such a change register.
    private func fill(_ text: String) {
        if input == text { input = "" }
        input = text
    }
}
