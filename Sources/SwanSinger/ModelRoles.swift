// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: Your main model and the one that steps in for it, picked once and used by Chat, the Arena and Scripts. Both
//          are models on your own machines, and are kept in this app's settings on this Mac.
// SRP/DRY check: Pass - asking and falling back is SwanCore's Answering.
import SwanCore
import Foundation

@MainActor @Observable
final class ModelRoles {
    var main: ModelChoice? { didSet { Self.keep(main, "mainModel") } }
    /// Asked only if the main model fails before its first word.
    var fallback: ModelChoice? { didSet { Self.keep(fallback, "fallbackModel") } }
    var thinking: Thinking { didSet { UserDefaults.standard.set(thinking.rawValue, forKey: "thinking") } }

    init() {
        Self.renewIDs()
        main = Self.kept("mainModel")
        fallback = Self.kept("fallbackModel")
        thinking = UserDefaults.standard.string(forKey: "thinking").flatMap(Thinking.init) ?? .automatic
    }

    /// Who is asked, in order. `first` is a model picked for this one conversation, in place of the main one.
    func line(first: ModelChoice? = nil) -> [ModelChoice] {
        [first ?? main, fallback].compactMap(\.self).reduce(into: []) { line, model in
            if !line.contains(where: { $0.id == model.id }) { line.append(model) }
        }
    }

    /// Gets one answer. The first thing that arrives says who is answering.
    func ask(_ messages: [ChatMessage], first: ModelChoice? = nil) -> AsyncThrowingStream<Answer, Error> {
        LocalModels().answer(from: line(first: first), to: messages, thinking: thinking)
    }

    /// Chat's stars and the Scripts choice are kept as ids. This has to run before either screen reads them.
    private static func renewIDs() {
        let saved = UserDefaults.standard
        if let stars = saved.stringArray(forKey: "favorites") { saved.set(stars.map(ModelChoice.renewed), forKey: "favorites") }
        if let service = saved.string(forKey: "translateService") { saved.set(ModelChoice.renewed(service), forKey: "translateService") }
    }

    private static func keep(_ model: ModelChoice?, _ key: String) {
        UserDefaults.standard.set(model.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
    private static func kept(_ key: String) -> ModelChoice? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ModelChoice.self, from: $0) }
    }
}
