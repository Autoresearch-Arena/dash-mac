// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: Your main model and the one that steps in for it, picked once and used by Chat, the Arena and Scripts, and
//          the translator: a small fast model that Scripts asks first, run hotter than a server's own settings. All
//          are models on your own machines, and are kept in this app's settings on this Mac.
// CHANGELOG: 23-December-2026, Claude Fable 5.2 Low - the translator role, with its temperature and top p.
// SRP/DRY check: Pass - asking and falling back is SwanCore's Answering.
import SwanCore
import Foundation

@MainActor @Observable
final class ModelRoles {
    var main: ModelChoice? { didSet { Self.keep(main, "mainModel") } }
    /// Asked only if the main model fails before its first word.
    var fallback: ModelChoice? { didSet { Self.keep(fallback, "fallbackModel") } }
    var thinking: Thinking { didSet { UserDefaults.standard.set(thinking.rawValue, forKey: "thinking") } }
    /// The model Scripts translates with: the smallest, fastest one you have. Nil means the main model.
    var translator: ModelChoice? { didSet { Self.keep(translator, "translatorModel") } }
    /// Higher than most servers' own setting on purpose: odd word choices are wanted here, at the price of a slip now and then.
    var translateTemperature: Double { didSet { UserDefaults.standard.set(translateTemperature, forKey: "translateTemperature") } }
    var translateTopP: Double { didSet { UserDefaults.standard.set(translateTopP, forKey: "translateTopP") } }
    static let usualTemperature = 1.2, usualTopP = 1.0

    init() {
        translator = Self.kept("translatorModel")
        let saved = UserDefaults.standard
        translateTemperature = saved.object(forKey: "translateTemperature") as? Double ?? Self.usualTemperature
        translateTopP = saved.object(forKey: "translateTopP") as? Double ?? Self.usualTopP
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

    /// Who translates, in order: the model picked for this one job, else the translator, then the main model and the fallback.
    func translateLine(first: ModelChoice? = nil) -> [ModelChoice] {
        [first ?? translator, main, fallback].compactMap(\.self).reduce(into: []) { line, model in
            if !line.contains(where: { $0.id == model.id }) { line.append(model) }
        }
    }

    /// One translation. Thinking is off, because speed matters more here than care. The numbers are kept inside what
    /// servers accept, so a slip of the hand cannot make every request fail.
    func askTranslator(_ messages: [ChatMessage], first: ModelChoice? = nil) -> AsyncThrowingStream<Answer, Error> {
        let sampling = Sampling(temperature: min(max(translateTemperature, 0), 2), topP: min(max(translateTopP, 0.01), 1))
        return LocalModels().answer(from: translateLine(first: first), to: messages, thinking: .off, sampling: sampling)
    }

    /// The smallest model that says how big it is, as a first guess at a translator. Nil when none says.
    static func smallest(of models: [(choice: ModelChoice, detail: String)]) -> ModelChoice? {
        models.compactMap { model -> (ModelChoice, Double)? in
            guard let found = model.detail.firstMatch(of: /([0-9]+(?:[.,][0-9]+)?)\s*(KB|MB|GB|TB)/) else { return nil }
            let scales: [String: Double] = ["KB": 1e3, "MB": 1e6, "GB": 1e9, "TB": 1e12]
            guard let size = Double(String(found.1).replacing(",", with: ".")), size > 0, let scale = scales[String(found.2)] else { return nil }
            return (model.choice, size * scale)
        }.min { $0.1 < $1.1 }?.0
    }

    private static func keep(_ model: ModelChoice?, _ key: String) {
        UserDefaults.standard.set(model.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
    private static func kept(_ key: String) -> ModelChoice? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ModelChoice.self, from: $0) }
    }
}
