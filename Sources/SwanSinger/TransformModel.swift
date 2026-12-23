// Author: Claude Opus 5.6 (Low, later Max)
// Date: 22-December-2026
// PURPOSE: State behind the Transform screen: the text, the chain, the search box and what the engine last
//          returned. Behaviour matches markbarney.net/dash: a pick replaces the last step, or is added while
//          chaining; encode only. The text and chain are remembered between launches.
// SRP/DRY check: Pass - rules for running, matching and availability come from DashEngine.
import SwanCore
import Foundation
import Observation

@MainActor @Observable
final class TransformModel {
    var input: String { didSet { UserDefaults.standard.set(input, forKey: "input"); refresh() } }
    var steps: [ChainStep] {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(steps), forKey: "steps")
            refresh()
        }
    }
    var chaining = false { didSet { refresh() } }
    var query = "" { didSet { refresh() } }
    /// Speaker markers and trained tags by model family, after the general tags in the menu.
    let families = (try? TokenFamily.all()) ?? []

    private(set) var output = ""
    private(set) var failure: ChainFailure?
    private(set) var engineProblem: String?
    private(set) var catalog: Catalog?
    /// The picker's contents after search and, while chaining, after hiding steps that would do nothing.
    private(set) var visible: [(group: String, items: [Transform])] = []

    /// What the last past submission put in the box, to tell it from text you typed.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private var engine: DashEngine?
    @ObservationIgnored private var work: Task<Void, Never>?
    /// The last answer to "what still changes this text", since typing in the search box does not change it.
    @ObservationIgnored private var usable: (output: String, ids: Set<String>)?
    @ObservationIgnored private var byID: [String: Transform] = [:]

    init() {
        input = UserDefaults.standard.string(forKey: "input") ?? ""
        steps = UserDefaults.standard.data(forKey: "steps")
            .flatMap { try? JSONDecoder().decode([ChainStep].self, from: $0) } ?? []
        if steps.isEmpty { steps = [ChainStep("base64")] }
    }

    var lastTransform: Transform? { steps.last.flatMap { byID[$0.transform] } }
    var hasOutput: Bool { failure == nil && engineProblem == nil && !output.isEmpty }
    func label(for step: ChainStep) -> String { byID[step.transform]?.label ?? step.transform }

    func start() async {
        guard engine == nil else { return }
        do {
            // Loading the engine takes a moment, so it happens off the main thread.
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.catalog()
            byID = Dictionary(uniqueKeysWithValues: catalog.transforms.map { ($0.id, $0) })
            // A transform renamed on the website since last launch would otherwise leave a dead step behind.
            let known = steps.filter { byID[$0.transform] != nil }
            self.engine = engine
            self.catalog = catalog
            steps = known.isEmpty ? [ChainStep("base64")] : known
        } catch {
            engineProblem = error.localizedDescription
        }
    }

    func pick(_ id: String) {
        steps = (chaining ? steps : Array(steps.dropLast())) + [ChainStep(id)]
    }

    func pickFirstMatch() {
        // Return in an empty box must not swap the step, and the list may still be catching up with the typing.
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let asked = query
        Task {
            var seen: Task<Void, Never>?
            while seen != work { seen = work; await seen?.value }
            if query == asked, let first = visible.first?.items.first { pick(first.id) }
        }
    }

    func remove(_ step: ChainStep) {
        if steps.count > 1 { steps.removeAll { $0.id == step.id } }
    }

    func clearChain() {
        steps = Array(steps.suffix(1))
        chaining = false
    }

    func setParam(_ value: String) {
        if !steps.isEmpty { steps[steps.count - 1].param = value }
    }

    func copyOutput() { if hasOutput { Clipboard.copy(output) } }
    func useOutputAsInput() {
        guard hasOutput else { return }
        if input == output { input = "" }   // see refresh()
        input = output
    }

    func copyLink() {
        guard let engine else { return }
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

    /// Recomputes everything on screen. A newer change cancels an older one, so fast typing never queues up and
    /// a slow result can never replace a fresher one.
    private func refresh() {
        guard let engine, let catalog else { return }
        work?.cancel()
        let (steps, input, query, chaining) = (steps, input, query, chaining)
        work = Task {
            do {
                let result = try await engine.run(steps, on: input)
                try Task.checkCancellation()
                // Swift treats differently composed accents as equal; blanking first makes the change register.
                if output == result.output, output.utf8.count != result.output.utf8.count { output = "" }
                output = result.output
                failure = result.error
                engineProblem = nil

                var allowed = try await engine.search(query)
                // Tries every transform once, which takes seconds on long text; there the list is left whole.
                if chaining, !result.output.isEmpty, result.output.utf8.count <= 20_000 {
                    if usable?.output != result.output {
                        try await Task.sleep(for: .milliseconds(120))   // wait for a pause in typing
                        usable = (result.output, try await engine.available(for: result.output))
                    }
                    if let usable { allowed.formIntersection(usable.ids) }
                }
                try Task.checkCancellation()
                visible = catalog.groups.compactMap { group in
                    let items = catalog.transforms.filter { $0.group == group && allowed.contains($0.id) }
                    return items.isEmpty ? nil : (group, items)
                }
            } catch is CancellationError {
            } catch {
                engineProblem = error.localizedDescription
            }
        }
    }
}

extension TransformModel: TextScreen {
    func take(_ text: String) { input = text }
    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        (input, pulled) = (field.text, field.text)
    }
    var isUntouched: Bool { input.isEmpty || pulled.map { input.utf8.elementsEqual($0.utf8) } ?? false }
}
