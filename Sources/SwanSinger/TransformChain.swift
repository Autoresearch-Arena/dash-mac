// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Runs a chain one step at a time and keeps what each step made, and finds the transforms that would do
//          nothing to a text. The app's own names run here too, because the website's engine does not know them.
// SRP/DRY check: Pass - the transforms themselves are DashEngine and OwnNames; what is on screen is TransformModel.
import SwanCore
import Foundation

struct ChainRun: Sendable {
    /// What each step made, by the step's id. A failed step and those after it are missing.
    var made: [UUID: String] = [:]
    /// The last good text.
    var output: String
    var failure: StepFailure?
}

struct StepFailure: Equatable, Sendable {
    let step: UUID
    let message: String
}

actor ChainRunner {
    private struct Kept {
        let transform: String
        let param: String?
        let input, output: String
    }

    private let engine: DashEngine
    private var kept: [UUID: Kept] = [:]

    init(engine: DashEngine) { self.engine = engine }

    /// A step runs again only when it, its setting or the text going into it changed.
    func run(_ steps: [ChainStep], on input: String) async throws -> ChainRun {
        var run = ChainRun(output: input)
        for (index, step) in steps.enumerated() {
            let text = run.output
            if let old = kept[step.id], old.transform == step.transform, same(old.param, step.param), same(old.input, text) {
                run.output = old.output
            } else if OwnNames.contain(step.transform) {
                try Task.checkCancellation()
                do { run.output = try OwnNames.run(step, on: text) } catch {
                    run.failure = StepFailure(step: step.id, message: "step \(index + 1): \(error.localizedDescription)")
                    break
                }
            } else {
                let result = try await engine.run([step], on: text)
                if let error = result.error {
                    // The engine saw a chain of one, so it calls every step the first.
                    let message = error.message.replacing("step 1", with: "step \(index + 1)", maxReplacements: 1)
                    run.failure = StepFailure(step: step.id, message: message)
                    break
                }
                run.output = result.output
            }
            run.made[step.id] = run.output
            kept[step.id] = Kept(transform: step.transform, param: step.param, input: text, output: run.output)
        }
        kept = kept.filter { id, _ in steps.contains { $0.id == id } }
        return run
    }

    /// Byte for byte, because Swift's == treats differently composed accents as equal.
    private func same(_ one: String?, _ other: String?) -> Bool {
        guard let one, let other else { return one == nil && other == nil }
        return one.utf8.elementsEqual(other.utf8)
    }
}

/// Trying every transform once can take a second and cannot be stopped halfway, so this has an engine of its own and
/// never holds up the chain.
actor IdleFinder {
    private var engine: DashEngine?

    /// The names, out of all of them, that would leave this text as it is.
    func idle(for text: String, among names: Set<String>) async throws -> Set<String> {
        try Task.checkCancellation()
        let engine = try engine ?? DashEngine()
        self.engine = engine
        let working = try await engine.available(for: text)
        return names.filter { name in
            guard OwnNames.contain(name) else { return !working.contains(name) }
            // Text that does not fit a small code leaves that name with nothing to do either.
            return (try? OwnNames.run(ChainStep(name), on: text))?.utf8.elementsEqual(text.utf8) ?? true
        }
    }
}
