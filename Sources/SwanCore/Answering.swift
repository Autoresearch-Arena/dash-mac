// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: One answer from a line of models on your own machines: the main one first, and the fallback only if the main
//          one fails before its first word. Says who is answering and how fast. Used by Chat, the Arena and Scripts.
// SRP/DRY check: Pass - talking to a server is LocalModels.swift; which models are in line is the app's ModelRoles.
import Foundation

/// How much a model may think before it answers. Automatic sends nothing, because some servers refuse fields they do not know.
public enum Thinking: String, Codable, Sendable, CaseIterable { case automatic, off, low, medium, high }

public enum Answer: Sendable {
    /// Who is being asked. Comes before anything else, and again if the fallback takes over.
    case speaker(ModelChoice, fallback: Bool)
    case piece(text: String, reasoning: String)
    /// Tokens a second, once the answer is complete.
    case speed(Double)
}

extension LocalModels {
    public func answer(from line: [ModelChoice], to messages: [ChatMessage], thinking: Thinking = .automatic) -> AsyncThrowingStream<Answer, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !line.isEmpty else { throw EngineError(message: "Pick a model under Models first.") }
                    for (index, choice) in line.enumerated() {
                        let last = index == line.count - 1
                        // A machine that is off would otherwise hold everything up for minutes before the fallback is asked.
                        if !last, !(await isThere(choice)) { continue }
                        continuation.yield(.speaker(choice, fallback: index > 0))
                        var (first, count) = (ContinuousClock.Instant?.none, 0)
                        do {
                            for try await piece in reply(from: choice, to: messages) where !piece.text.isEmpty || !piece.reasoning.isEmpty {
                                if first == nil { first = .now }
                                count += 1   // servers send about one token at a time
                                continuation.yield(.piece(text: piece.text, reasoning: piece.reasoning))
                            }
                            try Task.checkCancellation()   // a stopped stream just ends, without an error of its own
                            if let first, count > 1 {
                                let time = first.duration(to: .now) / .seconds(1)
                                if time > 0 { continuation.yield(.speed(Double(count - 1) / time)) }
                            }
                            continuation.finish()
                            return
                        } catch {
                            // Once a model has started, nobody takes over: two models must never mix in one answer.
                            if first != nil || last || Task.isCancelled { throw error }
                        }
                    }
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Whether the model's server answers at all, within a few seconds.
    public func isThere(_ choice: ModelChoice) async -> Bool {
        guard case .local(let url) = choice.route, let server = servers().first(where: { $0.url == url }) else { return false }
        return await answers(server)
    }
}
