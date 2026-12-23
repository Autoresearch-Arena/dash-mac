// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: One answer from a line of models on your own machines: the main one first, and the fallback only if the main
//          one fails before its first word. Says who is answering and how fast. Used by Chat, the Arena and Scripts.
// SRP/DRY check: Pass - talking to a server is LocalModels.swift; which models are in line is the app's ModelRoles.
import Foundation
import Synchronization

/// How much a model may think before it answers. Automatic sends nothing, because some servers refuse fields they do not know.
public enum Thinking: String, Codable, Sendable, CaseIterable { case automatic, off, low, medium, high

    /// What to send. LM Studio, llama.cpp, vLLM and Ollama all document these words; "none" turns thinking off.
    var effort: String? {
        switch self {
        case .automatic: nil
        case .off: "none"
        case .low, .medium, .high: rawValue
        }
    }

    /// The choices a server lists for a model. A model that can only be switched on or off gets off and high, because
    /// LM Studio refuses the word "on" and takes "high" for it, and Ollama takes any level for it.
    static func levels(from names: [String]) -> [Thinking] {
        guard names.count > 1 else { return [] }   // one choice is no choice
        let named = [Thinking.low, .medium, .high].filter { names.contains($0.rawValue) }
        return (names.contains("off") || names.contains("none") ? [.off] : []) + (named.isEmpty && names.contains("on") ? [.high] : named)
    }

    /// One setting serves the main model and the fallback, which may not have the same levels. An unknown one can be refused.
    func fitted(to levels: [Thinking]) -> Thinking {
        if self == .automatic || levels.isEmpty || levels.contains(self) { return self }
        return self == .off ? .automatic : levels.first { $0 != .off } ?? .automatic
    }
}

/// How freely a model picks its words. Nil leaves a setting to the server. Sent only when someone chose it, and
/// dropped if the server refuses it.
public struct Sampling: Sendable, Equatable {
    public var temperature: Double?
    public var topP: Double?
    public init(temperature: Double? = nil, topP: Double? = nil) { (self.temperature, self.topP) = (temperature, topP) }
    var isEmpty: Bool { temperature == nil && topP == nil }
}

public enum Answer: Sendable {
    /// The model is only on disk and is being loaded first, which can take minutes.
    case loading(ModelChoice)
    /// Who is being asked. Comes before anything else, and again if the fallback takes over, then with why the model before it did not answer.
    case speaker(ModelChoice, steppingIn: String?)
    case piece(text: String, reasoning: String)
    /// Tokens a second, once the answer is complete.
    case speed(Double)
    /// The server refused the temperature and top p that were asked for, so this answer is at its own settings.
    case plain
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
    /// Asks the first model in line. The next one is asked only when a machine is off or a model fails before its first word.
    public func answer(from line: [ModelChoice], to messages: [ChatMessage], thinking: Thinking = .automatic,
                       sampling: Sampling? = nil) -> AsyncThrowingStream<Answer, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !line.isEmpty else { throw EngineError(message: "Pick a model under Models first.") }
                    var problems: [String] = []
                    for choice in line {
                        continuation.yield(.speaker(choice, steppingIn: problems.last))
                        var (first, count, speed) = (ContinuousClock.Instant?.none, 0, Double?.none)
                        do {
                            let ready = try await ready(choice) { continuation.yield(.loading(choice)) }
                            for try await piece in reply(from: choice, to: messages, thinking: thinking.fitted(to: ready.levels), sampling: sampling, copy: ready.copy) {
                                speed = piece.speed ?? speed
                                if piece.plain { continuation.yield(.plain) }
                                guard !piece.text.isEmpty || !piece.reasoning.isEmpty else { continue }
                                if first == nil { first = .now }
                                count += 1   // servers send about one token at a time
                                continuation.yield(.piece(text: piece.text, reasoning: piece.reasoning))
                            }
                            try Task.checkCancellation()   // a stopped stream just ends, without an error of its own
                            if let first, count > 1 { speed = speed ?? Double(count - 1) / (first.duration(to: .now) / .seconds(1)) }
                            if let speed, speed > 0, speed.isFinite { continuation.yield(.speed(speed)) }
                            continuation.finish()
                            return
                        } catch {
                            // Once a model has started, nobody takes over: two models must never mix in one answer.
                            if first != nil || Task.isCancelled { throw error }
                            problems.append(line.count == 1 ? error.localizedDescription
                                : "\(choice.name) (\(choice.source)): \(error.localizedDescription.prefix(200))")
                        }
                    }
                    throw EngineError(message: ((line.count == 1 ? [] : ["No model could answer."]) + problems).joined(separator: "\n"))
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Every model a server has: loaded ones first, then those that are only on disk. For a server from OpenCode's
    /// settings, only the models that file names. A model has the same id whether it is loaded or not.
    public func catalogue(of server: LocalServer) async throws -> [ServerModel] {
        var models = try await everything(on: server)
        if !server.named.isEmpty {
            models = server.named.map { named in
                let choice = server.choice(named.id, name: named.name)
                // One address can stand in front of several machines and not list every model it passes on.
                guard let known = models.first(where: { $0.choice.model == named.id }) else {
                    return ServerModel(choice: choice, detail: "", loaded: true, levels: [])
                }
                return ServerModel(choice: choice, detail: known.detail, loaded: known.loaded, levels: known.levels)
            }
        }
        return models.filter(\.loaded) + models.filter { !$0.loaded }
    }

    /// Loads the model in LM Studio if it is only on disk. Does nothing for other servers, which load a model when it is asked.
    public func prepare(_ choice: ModelChoice) async throws { _ = try await ready(choice) {} }

    /// Two questions at once, or a question and the Load button, must not load the same model twice.
    private static let loads = Mutex<Set<String>>([])

    /// Throws when nothing answers at the model's address, or it will not load. `loading` is called only if it has to be loaded.
    private func ready(_ choice: ModelChoice, loading: () -> Void) async throws -> (copy: String, levels: [Thinking]) {
        let (server, studio) = (try server(for: choice), LMStudio())
        guard let model = try await studio.model(choice.model, on: server) else { return (choice.model, []) }
        if let copy = model.copy(for: choice.model) { return (copy, model.levels) }
        loading()
        let load = "\(LocalServer.address(server.url))|\(model.key)"
        while !Self.loads.withLock({ $0.insert(load).inserted }) { try await Task.sleep(for: .milliseconds(300)) }
        defer { _ = Self.loads.withLock { $0.remove(load) } }
        if let copy = try await studio.model(choice.model, on: server)?.copy(for: choice.model) { return (copy, model.levels) }
        return (try await studio.load(model, on: server), model.levels)
    }

    /// Whether the model's server answers at all, within a few seconds.
    public func isThere(_ choice: ModelChoice) async -> Bool {
        guard let server = try? server(for: choice) else { return false }
        return await answers(server)
    }
}
