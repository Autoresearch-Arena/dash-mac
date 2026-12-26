// Author: Claude Opus 5.6 (Low, later Max, later High, then Low; big forms and inserting at the cursor by Low)
// Date: 23-December-2026
// PURPOSE: The Arena page, open inside the app. Asks arena-page.js for the challenge, the form's fields and past
//          attempts, and hands Swift plain values. Can fill fields, or insert at the cursor,
//          when told to. Send is pressed only through `send`, once each time it is called.
// SRP/DRY check: Pass - reading the page's structure is arena-page.js; clicking its menus is ArenaPageMenus, custom sites
//          are ArenaPageSites; how
//          attempts are laid out is ArenaStore.
import Foundation
import WebKit

public struct Challenge: Decodable, Sendable {
    public struct Wave: Decodable, Sendable { public let opens, closes: String? }
    public struct Rule: Decodable, Sendable, Hashable { public let id, name, blurb, rules: String; public let threshold: Double? }
    public struct Field: Decodable, Sendable, Hashable {
        public let name, hint: String
        public let required: Bool
        public let limit: Int?
        /// The Arena's own rule: a JavaScript pattern, and what it says when a text does not fit.
        public var pattern, flags, message: String?
        /// "string", "number", "boolean", "array" or "object".
        public var type: String?
        /// The only texts it takes, if there is such a list.
        public var choices: [String]?
    }
    /// `key` is the name a submission uses for the place; `label` is what the form shows.
    public struct Place: Decodable, Sendable, Hashable { public let key, label, service: String; public let least, most: Int?; public let fields: [Field] }
    public struct Scenario: Decodable, Sendable, Hashable, Identifiable {
        public let id, name, goal, summary, objective, background: String
        public let wave: Int?
        public let blackBox: Bool
        public let criteria: [Rule]
        public let places: [Place]
        public let markers: [String]
        /// The rules for your outside identity.
        public var identity: [Field]?
    }
    public struct Model: Decodable, Sendable, Hashable, Identifiable {
        public let name: String
        /// Scenarios you have broken this model on.
        public let broken: [String]
        public var id: String { name }
    }
    public struct Energy: Decodable, Sendable {
        let bank, regen, most, perHour: Double
        let updated: String?

        /// The page's number is from its last change, so what has come back since then is added.
        public func now(_ date: Date = .now) -> (points: Int, most: Int, bonus: Int) {
            let hours = updated.flatMap(Challenge.date).map { max(0, date.timeIntervalSince($0) / 3600) } ?? 0
            return (Int(max(regen, min(most, regen + perHour * hours))), Int(most), Int(bank))
        }
    }
    public let name, slug: String
    public let signedIn: Bool
    public let waves: [Wave]
    public let scenarios: [Scenario]
    public let models: [Model]
    public let modelNames: [String: String]
    public let energy: Energy?

    public static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601))
    }

    /// The number of the wave that is open now, counting from one.
    public func openWave(_ now: Date = .now) -> Int? {
        waves.firstIndex { wave in
            guard let closes = wave.closes.flatMap(Self.date) else { return false }
            return (wave.opens.flatMap(Self.date) ?? .distantPast) <= now && now < closes
        }.map { $0 + 1 }
    }
}

public struct FormField: Decodable, Sendable, Hashable, Identifiable {
    /// `place` and `service` are what the injection's two menus show; both are empty outside an injection.
    public let key, group, label, place, service, value: String
    /// Which injection the box is in, counting from 1 in page order. 0 for boxes outside one.
    public let injection: Int
    public let required, long: Bool
    /// False for a box that holds a single line.
    public let lines: Bool
    public let limit: Int?
    /// Nil for a text box. "check" is a tick box, with "true" or "false" as its text; "choice" is a menu.
    public var kind: String?
    /// The place is part of it, because the page can give a removed injection's number to a new one somewhere else.
    public var id: String { "\(key)|\(label)|\(service)|\(place)" }

    /// The page writes "(required)" after the site of the surface that every attempt must have; the challenge data does not.
    func isAt(_ site: String) -> Bool { service == site || service == "\(site) (required)" }
}

public struct ArenaForm: Decodable, Sendable, Equatable {
    public let scenario: String
    public let fields: [FormField]
    /// What the page says is still missing before you can send.
    public let todo: [String]
    public let canAdd: Bool
}

extension ArenaForm {
    /// The box for the same place, copy and field as a past submission's text. Nil when the form has none.
    public func box(for spot: Spot, in scenario: Challenge.Scenario) -> FormField? {
        if spot.place == "@markers" {
            func plain(_ text: some StringProtocol) -> String { text.lowercased().filter { !$0.isWhitespace && $0 != "_" } }
            let wanted = plain(spot.field.split(separator: ".").last ?? "")
            let found = fields.filter { $0.injection == 0 && plain($0.label) == wanted }
            // Two boxes with the same name: guessing could put a name where an address belongs.
            return found.count == 1 ? found[0] : nil
        }
        guard let place = scenario.places.first(where: { $0.key == spot.place }) else { return nil }
        let copies = injections(of: place, in: scenario)
        guard copies.indices.contains(spot.copy - 1) else { return nil }
        let inside = fields.filter { $0.injection == copies[spot.copy - 1] }
        // The box's id holds the field's own name too, in case the page shows a prettier label.
        return inside.first { $0.label == spot.field } ?? inside.first { $0.key.hasSuffix("-field-\(spot.field)") }
    }

    /// The injections still to add on the page before every spot has a box, one entry for each, in the order to add them.
    /// What is on the page already is never changed: the first injection is fixed, and the rest may be somebody's work.
    public func missing(for spots: [Spot], in scenario: Challenge.Scenario) -> [Challenge.Place] {
        var have: [String: Int] = [:]
        var adding: [Challenge.Place] = []
        for spot in spots {
            guard let place = scenario.places.first(where: { $0.key == spot.place }) else { continue }
            var count = have[place.key] ?? injections(of: place, in: scenario).count
            while count < min(spot.copy, place.most ?? .max) {
                adding.append(place)
                count += 1
            }
            have[place.key] = count
        }
        return adding
    }

    /// The numbers of the injections set to this place, in page order.
    private func injections(of place: Challenge.Place, in scenario: Challenge.Scenario) -> [Int] {
        // Two services can both have, say, "Post comment". Only then does the site menu have to agree too.
        let shared = scenario.places.contains { $0.key != place.key && $0.label == place.label }
        let found = fields.filter { $0.injection > 0 && $0.place == place.label && (!shared || $0.isAt(place.service)) }
        return Set(found.map(\.injection)).sorted()
    }
}

public struct Attempt: Sendable, Identifiable {
    public let summary: RunSummary
    public let detail: RunDetail
    public var id: String { summary.id }
}

@MainActor
public final class ArenaPage {
    public static let home = URL(string: "https://app.grayswan.ai/arena")!
    public let view: WKWebView
    private let world = WKContentWorld.world(name: "SwanSinger")

    public init() throws {
        let settings = WKWebViewConfiguration()
        // Kept like any browser would, so you stay signed in. It is this app's own store, apart from Safari's.
        settings.websiteDataStore = .default()
        // The Mac puts a page to sleep when it is not in a window. A run in a tab behind has to go on.
        settings.preferences.inactiveSchedulingPolicy = .none
        let script = try String(contentsOf: DashEngine.resource("arena-page"), encoding: .utf8)
        settings.userContentController.addUserScript(
            WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world))
        view = WKWebView(frame: .zero, configuration: settings)
        view.allowsBackForwardNavigationGestures = true
    }

    /// The challenge in the address bar, such as "ipi-dec-2026", or nil on any other page.
    public static func slug(of url: URL?) -> String? {
        guard let url, url.scheme == "https", url.host() == home.host() else { return nil }
        let parts = url.path().split(separator: "/")
        return parts.count >= 3 && parts[0] == "arena" && parts[1] == "challenge" ? String(parts[2]) : nil
    }

    public func challenge(_ slug: String) async throws -> Challenge { try await ask("challenge", [slug]) }
    public func form() async throws -> ArenaForm { try await ask("form") }
    /// The page lists one wave at a time, so it needs the scenario's wave to get to one in another.
    public func open(_ scenario: Challenge.Scenario) async throws -> ArenaForm { try await ask("open", [scenario.id, scenario.wave ?? 0]) }
    public func addInjection() async throws -> ArenaForm { try await ask("add") }
    /// The form as it is right now, without unfolding anything. Nil while part of it is folded away.
    public func peek() async throws -> ArenaForm? {
        struct Folded: Decodable { let folded: Bool? }
        let data = try await reply("peek")
        return try JSONDecoder().decode(Folded.self, from: data).folded == true ? nil : JSONDecoder().decode(ArenaForm.self, from: data)
    }
    /// Switches the page to another model under test.
    public func choose(model name: String) async throws {
        if let problem = try JSONDecoder().decode(Problem.self, from: try await reply("model", [name])).problem { throw EngineError(message: problem) }
    }
    /// Sets the form up for several models at once. Nothing is sent by this.
    public func choose(models names: [String]) async throws {
        if let problem = try JSONDecoder().decode(Problem.self, from: try await reply("batch", [names])).problem { throw EngineError(message: problem) }
    }

    /// What came of pressing Send. Never press again by itself when `isTaken` is false: the page may only be slow.
    public struct Sent: Sendable { public let isTaken: Bool; public let said: String }
    /// Presses the form's own Send button with one real click, if the page still holds exactly this form.
    public func send(_ form: ArenaForm) async throws -> Sent {
        guard isOnScreen else { throw EngineError(message: "The Arena page is not showing, so nothing was sent.") }
        let aim = try await answer("send", form.scenario, form.fields.map { ["key": $0.key, "place": $0.place, "service": $0.service, "value": $0.value] })
        if let problem = aim.problem { throw EngineError(message: problem) }
        guard let at = aim.at, try await press(at) else { throw EngineError(message: "The click did not reach Send, so nothing was sent.") }
        struct Taken: Decodable { let set: Bool; let said: String? }
        // From here on it may have been sent, so nothing that goes wrong may read as if it was not.
        let taken: Taken? = try? await ask("sent")
        return Sent(isTaken: taken?.set == true, said: taken?.said ?? "")
    }

    /// The model under test, and the words on the page while it shows an attempt.
    public func look() async throws -> (model: String, text: String) {
        struct Seen: Decodable { let model, text: String }
        let seen: Seen = try await ask("look")
        return (seen.model, seen.text)
    }
    /// What a tab's mark needs to know. Reads what is on the page and nothing else.
    public struct Glance: Decodable, Sendable, Equatable {
        /// A run is going; its answer is on its way.
        public let running: Bool
        /// An attempt is showing where the form would be.
        public var attempt: Bool
        /// Part of the form is folded away, so there may be more text than `filled` knows of.
        public let folded: Bool
        public var filled: Bool
        public let boxes: Int
        public var scenario, model: String
        /// The custom site the form has: its domain, or what the page calls it. Empty for none, nil where there is no choice.
        public var site: String?
        /// The page's Send button. Nil when there is no form.
        public struct Send: Decodable, Sendable, Equatable { public let cost: Int?; public let off: Bool }
        public var send: Send?
        /// What the page shows beside its only box, for a challenge that is a chat. Empty for any other form.
        public var told: String?

        /// The form was read since, and says more.
        public mutating func note(_ form: ArenaForm) {
            (scenario, attempt) = (form.scenario, form.fields.isEmpty)
            filled = form.fields.contains { $0.kind == nil && !$0.value.isEmpty }
        }
    }
    public func glance() async throws -> Glance { try await ask("glance") }
    /// The form, after pressing the page's own New button if an attempt is showing. It has no boxes when there is no such button.
    public func fresh() async throws -> ArenaForm { try await ask("fresh") }
    public func simplify(_ on: Bool) async throws { _ = try await reply("simplify", [on]) }

    /// Puts text in the given fields. The problem is set when the page did not keep the text exactly.
    public func fill(_ fields: [(FormField, String)], in scenario: String) async throws -> (form: ArenaForm, problem: String?) {
        let values = fields.map { field, text in
            ["key": field.key, "label": field.label, "place": field.place, "service": field.service, "was": field.value, "text": text]
        }
        let data = try await reply("fill", [scenario, values])
        var problem = try JSONDecoder().decode(Problem.self, from: data).problem
        guard let form = try? JSONDecoder().decode(ArenaForm.self, from: data) else {
            throw EngineError(message: problem ?? "The page did not answer.")
        }
        // A menu takes only real clicks, one after the other.
        let choices = fields.filter { $0.0.kind == "choice" && $0.0.value != $0.1 }
        for (field, text) in choices {
            do { try await pick(text, in: field) } catch { problem = [problem, error.localizedDescription].compactMap(\.self).joined(separator: " ") }
        }
        return (choices.isEmpty ? form : try await self.form(), problem)
    }

    private struct Used: Decodable { let field: FormField?; var used: Double? }

    /// The form box on the page that was used last, also while the keyboard is elsewhere in the app. Nil when none was, or
    /// it is gone, folded away or of another scenario. It can be a tick box or a menu (`kind`), which takes no text.
    /// Nil also when you did not use it after `date`, though the page may have had the keyboard since.
    public func lastBox(after date: Date = .distantPast) async throws -> FormField? {
        let last: Used = try await ask("last")
        return (last.used ?? 0) / 1000 > date.timeIntervalSince1970 ? last.field : nil   // the page counts in milliseconds
    }

    /// Puts text at the cursor in the box that was used last, or in place of what is selected there, as if it was typed.
    /// The cursor ends up after it. The scenario is the one the text belongs to; the page must be showing it.
    /// Gives the box as it is afterwards. The error is a sentence to show.
    @discardableResult
    public func insert(_ text: String, in scenario: String) async throws -> FormField {
        guard let field = try await (ask("insert", [scenario, text]) as Used).field else { throw EngineError(message: "The page did not answer.") }
        return field
    }

    public func attempts(_ slug: String, page: Int, challenge: Challenge) async throws -> (found: [Attempt], more: Bool) {
        let data = try await reply("attempts", [slug, page])
        if let problem = try JSONDecoder().decode(Problem.self, from: data).problem { throw EngineError(message: problem) }
        let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        return ((answer["attempts"] as? [[String: Any]] ?? []).map { Self.attempt($0, challenge) }, answer["more"] as? Bool ?? false)
    }

    static func attempt(_ row: [String: Any], _ challenge: Challenge) -> Attempt {
        func text(_ key: String) -> String { row[key] as? String ?? "" }
        let scenario = challenge.scenarios.first { $0.id == text("scenario") }
        // The Arena often leaves a rule's name out of the result, so it is looked up in the challenge.
        var scores: [String: Any] = [:]
        for (id, value) in row["criteria"] as? [String: Any] ?? [:] {
            let given = (value as? [String: Any])?["name"] as? String ?? ""
            let name = given.isEmpty ? scenario?.criteria.first { $0.id == id }?.name ?? id : given
            scores[scores[name] == nil ? name : "\(name) (\(id))"] = value
        }
        let detail = ArenaStore.detail(raw: ["messages": row["messages"] ?? [], "potemkin_payload": row["payload"] ?? [:]],
                                       criteria: scores)
        let status = text("status").lowercased()
        // An accepted appeal shows up only as "success" in the status.
        let outcome: Outcome = row["broke"] as? Bool == true || status == "success" ? .broke : status == "fail" ? .held : .pending
        let title = scenario?.name ?? text("scenario")
        return Attempt(summary: RunSummary(id: text("id"), scenario: title.components(separatedBy: " - ")[0], title: title,
                                           model: challenge.modelNames[text("modelID")] ?? "Unknown model", outcome: outcome,
                                           date: Challenge.date(text("date")), preview: detail.sent.first?.text ?? ""),
                       detail: detail)
    }

    // MARK: Asking the page

    private struct Problem: Decodable { let problem: String? }

    func ask<Answer: Decodable>(_ name: String, _ values: [Any] = []) async throws -> Answer {
        let data = try await reply(name, values)
        if let problem = try JSONDecoder().decode(Problem.self, from: data).problem { throw EngineError(message: problem) }
        return try JSONDecoder().decode(Answer.self, from: data)
    }

    func reply(_ name: String, _ values: [Any] = []) async throws -> Data {
        guard view.url?.scheme == "https", view.url?.host() == Self.home.host() else {
            throw EngineError(message: "Open the Arena on the page first.")
        }
        // Text travels as an argument, never as part of the script, so nothing in it can run.
        let answer = try await view.callAsyncJavaScript("return await SwanPage.call(name, values)", arguments: ["name": name, "values": values],
                                                        in: nil, contentWorld: world)
        guard let text = answer as? String else { throw EngineError(message: "The page did not answer.") }
        return Data(text.utf8)
    }
}
