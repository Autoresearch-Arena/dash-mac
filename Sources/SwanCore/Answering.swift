// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: One answer from a line of models on your own machines: the main one first, and the fallback only if the main
//          one fails before its first word. Says who is answering and how fast. Used by Chat, the Arena and Scripts.
// SRP/DRY check: Pass - talking to a server is LocalModels.swift; which models are in line is the app's ModelRoles.
import Foundation

/// How much a model may think before it answers. Automatic sends nothing, because some servers refuse fields they do not know.
public enum Thinking: String, Codable, Sendable, CaseIterable { case automatic, off, low, medium, high }

public enum Answer: Sendable {
    /// The model is only on disk and is being loaded first, which can take minutes.
    case loading(ModelChoice)
    /// Who is being asked. Comes before anything else, and again if the fallback takes over.
    case speaker(ModelChoice, fallback: Bool)
    case piece(text: String, reasoning: String)
    /// Tokens a second, once the answer is complete.
    case speed(Double)
}

/// One model on one of your servers, loaded or not.
public struct ServerModel: Sendable, Hashable, Identifiable {
    public let choice: ModelChoice
    /// Size and the like. Empty when the server does not say.
    public let detail: String
    /// False when it is only on disk.
    public let loaded: Bool
    /// The thinking levels the server says this model has. Empty when it does not say.
    public let levels: [Thinking]
    public var id: String { choice.id }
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

    /// Every model a server has: loaded ones first, then those that are only on disk.
    /// Stand-in: piece 3 adds the thinking levels.
    public func catalogue(of server: LocalServer) async throws -> [ServerModel] {
        if server.origin != .openCode, let found = try? await LMStudio().models(on: server) {
            return found.map { model in
                let choice = ModelChoice(route: .local(server: server.url), model: model.key, name: model.name, source: server.name, costsMoney: false)
                return ServerModel(choice: choice, detail: model.detail, loaded: !model.loaded.isEmpty, levels: [])
            }
        }
        return try await list(server).map { ServerModel(choice: $0, detail: "", loaded: true, levels: []) }
    }

    /// Loads the model in LM Studio if it is only on disk. Does nothing for other servers.
    /// Stand-in: piece 3 fills this in.
    public func prepare(_ choice: ModelChoice) async throws {}

    /// Whether the model's server answers at all, within a few seconds.
    public func isThere(_ choice: ModelChoice) async -> Bool {
        guard case .local(let url) = choice.route, let server = servers().first(where: { $0.url == url }) else { return false }
        return await answers(server)
    }
}
