// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: State behind the Transform screen: the text, the chain and its lit slot, the filter box, and which names
//          on the board are faint. Encode only, like markbarney.net/dash. The text and chain are remembered between launches.
// SRP/DRY check: Pass - running a chain is TransformChain; the transforms come from DashEngine and Scripts.
import AppKit
import SwanCore
import Observation

/// One name on the board.
struct BoardName: Identifiable, Hashable {
    let id, label, note: String
    let param: TransformParam?
}

struct BoardGroup: Identifiable, Hashable {
    /// The engine's own name for it.
    let id: String
    let names: [BoardName]
}

@MainActor @Observable
final class TransformModel {
    var input: String { didSet { UserDefaults.standard.set(input, forKey: "input"); refresh() } }
    private(set) var steps: [ChainStep] {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(steps), forKey: "steps")
            refresh()
        }
    }
    /// The step the next click swaps. Nil means the + slot at the end is lit, and the next click adds a step.
    private(set) var lit: UUID? { didSet { if lit != oldValue { findIdle() } } }
    var query = "" { didSet { find() } }
    /// Goes up each time the menu asks for the filter box.
    private(set) var filterCalls = 0
    /// Speaker markers and trained tags by model family, after the general tags in the menu.
    let families = (try? TokenFamily.all()) ?? []

    private(set) var output = ""
    private(set) var failure: StepFailure?
    private(set) var engineProblem: String?
    private(set) var catalog: Catalog?
    private(set) var board: [BoardGroup] = []
    /// What the filter finds. Nil while the box is empty.
    private(set) var matches: Set<String>?
    /// Names that would leave the text going into the lit slot as it is.
    private(set) var idle: Set<String> = []

    /// The window's own, so Undo in the Edit menu reaches the chain.
    @ObservationIgnored weak var undo: UndoManager?
    /// The chain from before you began typing in a setting, so the whole edit is one Undo.
    @ObservationIgnored private var beforeSetting: Chain?
    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private var engine: DashEngine?
    @ObservationIgnored private var runner: ChainRunner?
    @ObservationIgnored private let finder = IdleFinder()
    @ObservationIgnored private var made: [UUID: String] = [:]
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var finding: Task<Void, Never>?
    @ObservationIgnored private var checking: Task<Void, Never>?
    /// The text `idle` was worked out for.
    @ObservationIgnored private var idleText = ""
    @ObservationIgnored private var byID: [String: BoardName] = [:]

    init() {
        input = UserDefaults.standard.string(forKey: "input") ?? ""
        let saved = UserDefaults.standard.data(forKey: "steps").flatMap { try? JSONDecoder().decode([ChainStep].self, from: $0) } ?? []
        steps = saved.isEmpty ? [ChainStep("base64")] : saved
        lit = steps.last?.id
    }

    func start() async {
        guard engine == nil else { return }
        do {
            // Loading the engine takes a moment, so it happens off the main thread.
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.catalog()
            let scripts = Scripts.all.filter(\.respells)
            board = catalog.groups.map { group in
                BoardGroup(id: group, names: catalog.transforms.filter { $0.group == group }
                    .map { BoardName(id: $0.id, label: $0.label, note: $0.note, param: $0.param) })
            } + [BoardGroup(id: "scripts", names: (scripts.filter { !$0.rare } + scripts.filter(\.rare)).map { script in
                BoardName(id: Scripts.prefix + script.id, label: script.name,
                          note: ["The same words in \(script.name) letters.", script.note].filter { !$0.isEmpty }.joined(separator: " "), param: nil)
            })]
            byID = Dictionary(uniqueKeysWithValues: board.flatMap(\.names).map { ($0.id, $0) })
            self.engine = engine
            self.catalog = catalog
            runner = ChainRunner(engine: engine)
            // A transform renamed on the website since last launch would otherwise leave a dead step behind.
            let known = steps.filter { byID[$0.transform] != nil }
            steps = known.isEmpty ? [ChainStep("base64")] : known
            if litIndex == nil { lit = steps.last?.id }
            find()
        } catch {
            engineProblem = error.localizedDescription
        }
    }

    // MARK: What the screen asks

    var litIndex: Int? { lit.flatMap { id in steps.firstIndex { $0.id == id } } }
    /// The step whose setting shows beside the filter: the lit one, or the newest while you are adding.
    var settingStep: ChainStep? { litIndex.map { steps[$0] } ?? steps.last }
    var hasOutput: Bool { failure == nil && engineProblem == nil && !output.isEmpty }
    var hasScripts: Bool { steps.contains { $0.transform.hasPrefix(Scripts.prefix) } }
    func name(of step: ChainStep) -> BoardName? { byID[step.transform] }
    func label(for step: ChainStep) -> String { byID[step.transform]?.label ?? step.transform }
    func group(of step: ChainStep) -> String { board.first { $0.names.contains { $0.id == step.transform } }?.id ?? "" }
    var current: Set<String> { litIndex.map { [steps[$0].transform] } ?? [] }
    func isFaint(_ id: String) -> Bool { idle.contains(id) || matches.map { !$0.contains(id) } ?? false }

    /// What Return in the filter box picks: the first match that would do something, or else the first match.
    var firstMatch: String? {
        guard let matches else { return nil }
        let found = board.lazy.flatMap(\.names).filter { matches.contains($0.id) }.map(\.id)
        return found.first { !self.idle.contains($0) } ?? found.first
    }

    // MARK: Changing the chain

    private struct Chain { let steps: [ChainStep], lit: UUID? }

    /// Swaps the lit step for this transform, or adds it: at the end while + is lit, after the lit step when `adding`.
    func pick(_ id: String, adding: Bool = false) {
        guard byID[id] != nil else { return }
        var next = steps
        if !adding, let at = litIndex {
            guard steps[at].transform != id else { return }
            (next[at].transform, next[at].param) = (id, nil)
            change("Swap Step", to: next, lit: lit)
        } else {
            let step = ChainStep(id)
            next.insert(step, at: litIndex.map { $0 + 1 } ?? steps.count)
            change("Add Step", to: next, lit: lit == nil ? nil : step.id)
        }
    }

    func pickFirstMatch(adding: Bool) {
        // Return in an empty box must not swap the step, and the board may still be catching up with the typing.
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let asked = query
        Task {
            await finding?.value
            if query == asked, let firstMatch { pick(firstMatch, adding: adding) }
        }
    }

    func light(_ step: UUID?) {
        closeSetting()   // the setting's box goes away with the step, without saying that typing is over
        lit = step
    }

    /// Lights the slot this many places along, counting + as the last one.
    func lightNext(_ by: Int) {
        let at = (litIndex ?? steps.count) + by
        if at >= 0, at <= steps.count { light(at == steps.count ? nil : steps[at].id) }
    }

    func canMove(_ step: UUID, by: Int) -> Bool {
        steps.firstIndex { $0.id == step }.map { steps.indices.contains($0 + by) } ?? false
    }

    func move(_ step: UUID, by: Int) {
        if let at = steps.firstIndex(where: { $0.id == step }) { move(step, to: at + by) }
    }

    /// Puts a step where another one is now. The others close up.
    func move(_ step: UUID, to place: Int) {
        guard let at = steps.firstIndex(where: { $0.id == step }), at != place, steps.indices.contains(place) else { return }
        var next = steps
        next.insert(next.remove(at: at), at: place)
        change("Move Step", to: next, lit: lit)
    }

    func duplicate(_ step: UUID) {
        guard let at = steps.firstIndex(where: { $0.id == step }) else { return }
        let copy = ChainStep(steps[at].transform, param: steps[at].param)
        var next = steps
        next.insert(copy, at: at + 1)
        change("Duplicate Step", to: next, lit: lit == nil ? nil : copy.id)
    }

    /// The chain is never empty, so the last step stays.
    func remove(_ step: UUID) {
        guard steps.count > 1, let at = steps.firstIndex(where: { $0.id == step }) else { return }
        var next = steps
        next.remove(at: at)
        change("Remove Step", to: next, lit: lit == step ? next[min(at, next.count - 1)].id : lit)
    }

    func clearChain() {
        if steps.count > 1 { change("Clear Chain", to: steps.suffix(1), lit: steps.last?.id) }
    }

    func setParam(_ value: String, of step: UUID) {
        guard let at = steps.firstIndex(where: { $0.id == step }) else { return }
        if beforeSetting == nil { beforeSetting = Chain(steps: steps, lit: lit) }
        steps[at].param = value
    }

    /// Typing in a setting is over: it becomes one Undo.
    func closeSetting() {
        guard let before = beforeSetting else { return }
        beforeSetting = nil
        remember(before, "Change Setting")
    }

    private func change(_ name: String, to next: [ChainStep], lit nextLit: UUID?) {
        closeSetting()
        // The big text box has an Undo of its own. Leaving it means the next Undo is about what you did last, the chain.
        if let box = NSApp.keyWindow?.firstResponder as? NSTextView, !box.isFieldEditor { NSApp.keyWindow?.makeFirstResponder(nil) }
        remember(Chain(steps: steps, lit: lit), name)
        (steps, lit) = (next, nextLit)
    }

    /// Undoing registers the way forward again, which is how Redo works.
    private func remember(_ before: Chain, _ name: String) {
        undo?.registerUndo(withTarget: self) { model in
            model.beforeSetting = nil
            model.remember(Chain(steps: model.steps, lit: model.lit), name)
            (model.steps, model.lit) = (before.steps, before.lit)
        }
        undo?.setActionName(name)
    }

    /// Called when the screen goes away, so Undo elsewhere cannot change a chain you are not looking at.
    func forgetUndo() {
        beforeSetting = nil
        undo?.removeAllActions(withTarget: self)
    }

    // MARK: Text in and out

    func askForFilter() { filterCalls += 1 }
    func copyOutput() { if hasOutput { Clipboard.copy(output) } }

    /// True when this step has run, so what it made can be copied.
    func hasRun(_ step: ChainStep) -> Bool {
        guard engineProblem == nil, let at = steps.firstIndex(where: { $0.id == step.id }) else { return false }
        return failure.flatMap { failed in steps.firstIndex { $0.id == failed.step } }.map { at < $0 } ?? true
    }
    func copyOutput(upTo step: UUID) { if let text = made[step] { Clipboard.copy(text) } }

    func useOutputAsInput() { if hasOutput { fill(output) } }

    /// Swift treats differently composed accents as equal; blanking first makes such a change register.
    private func fill(_ text: String) {
        if input == text { input = "" }
        input = text
    }

    func copyLink() {
        guard let engine, !hasScripts else { return }
        let steps = steps
        Task {
            if let list = try? await engine.link(for: steps) {
                Clipboard.copy("https://markbarney.net/dash#chain=\(list)")
            }
        }
    }

    func insert(_ tag: TagSnippet) {
        guard let engine else { return }
        let text = input
        Task {
            guard let next = try? await engine.appendTag(tag.snippet, to: text) else { return }
            // If you typed meanwhile, add the tag to what is there now instead of undoing your typing.
            if input == text { input = next } else { insert(tag) }
        }
    }

    /// The chain on each text separately. Throws at the first one that fails, naming it, so nothing goes back half done.
    func run(on fields: [NamedText]) async throws -> [(field: NamedText, text: String)] {
        let (steps, runner) = (steps, try ownRunner())
        var done: [(field: NamedText, text: String)] = []
        for field in fields {
            let run = try await runner.run(steps, on: field.text)
            if let failure = run.failure { throw EngineError(message: "\(field.name): \(failure.message)") }
            done.append((field, run.output))
        }
        return done
    }

    // MARK: Keeping up

    /// Runs the chain again. A newer change cancels an older one, so fast typing never queues up and a slow result can
    /// never replace a fresher one.
    private func refresh() {
        guard let runner else { return }
        running?.cancel()
        let (steps, input) = (steps, input)
        running = Task {
            do {
                let run = try await runner.run(steps, on: input)
                try Task.checkCancellation()
                if output == run.output, !output.utf8.elementsEqual(run.output.utf8) { output = "" }   // see fill(_:)
                (output, failure, made, engineProblem) = (run.output, run.failure, run.made, nil)
                findIdle()
            } catch is CancellationError {
            } catch {
                engineProblem = error.localizedDescription
            }
        }
    }

    private func find() {
        guard engine != nil else { return }
        finding?.cancel()
        let asked = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { matches = nil; return }
        finding = Task {
            guard let found = await names(matching: asked), !Task.isCancelled else { return }
            matches = found
        }
    }

    /// Every name on the board that fits these words. Nil when the engine is not there, or the asking task was cancelled.
    func names(matching words: String) async -> Set<String>? {
        let scripts = (board.last?.names ?? []).filter { "scripts \($0.label) \($0.note)".localizedCaseInsensitiveContains(words) }.map(\.id)
        return try? await engine?.search(words).union(scripts)
    }

    /// Runs steps apart from the ones on this screen, so the results kept for the screen stay.
    func ownRunner() throws -> ChainRunner {
        guard let engine else { throw EngineError(message: engineProblem ?? "The transforms are still loading. Try again in a moment.") }
        return ChainRunner(engine: engine)
    }

    /// The text the lit slot works on. Nil when a step before it failed.
    private var textForLitSlot: String? {
        guard let at = litIndex else { return failure == nil ? output : nil }
        return at == 0 ? input : made[steps[at - 1].id]
    }

    /// Finds the names that would do nothing. This tries every transform once, which takes seconds on long text; there
    /// everything stays at full strength.
    private func findIdle() {
        checking?.cancel()
        guard runner != nil, let text = textForLitSlot, !text.isEmpty, text.utf8.count <= 20_000 else {
            (idle, idleText) = ([], "")
            return
        }
        guard !text.utf8.elementsEqual(idleText.utf8) else { return }
        checking = Task {
            do {
                try await Task.sleep(for: .milliseconds(120))   // wait for a pause in typing
                let found = try await finder.idle(for: text, among: Set(byID.keys))
                try Task.checkCancellation()
                (idle, idleText) = (found, text)
            } catch {}   // cancelled, or no engine: the board simply stays as it is
        }
    }
}

extension TransformModel: BoardOwner {}

extension TransformModel: TextScreen {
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
