// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What each tool does when an assistant such as Claude Code uses it. Answers in plain text, from what the app
//          already knows wherever that is enough, and works on the page in the same line as your own clicks. Also holds the
//          switch and the list of what was asked.
// SRP/DRY check: Pass - the tools' names and descriptions are AssistantTools, the page is ArenaModel, the names of boxes
//          and what is wrong with them are SwanCore's Surfaces and Fillings.
import SwanCore
import SwiftUI

@MainActor @Observable
final class AssistantDesk {
    /// One use of a tool, for the list.
    struct Entry: Identifiable {
        let id = UUID(), date = Date.now
        let title, about: String
        var answer: ToolAnswer?
    }

    nonisolated static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    @ObservationIgnored weak var desk: Desk?
    var isOn = UserDefaults.standard.bool(forKey: "assistantsOn") {
        didSet { UserDefaults.standard.set(isOn, forKey: "assistantsOn"); listen() }
    }
    private(set) var problem: String?
    /// Newest first.
    private(set) var entries: [Entry] = []
    var isWorking: Bool { entries.contains { $0.answer == nil } }

    @ObservationIgnored private var listener: AssistantListener?
    /// Trying again while the line is taken. Only ever one, however often the switch is flipped.
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var engine: DashEngine?
    /// When the Arena was last asked for attempts, as an assistant may ask again and again while it waits for a result.
    @ObservationIgnored private var asked = Date.distantPast

    func start() { listen() }

    private func listen() {
        retry?.cancel()
        listener?.stop()
        (listener, problem) = (nil, nil)
        guard isOn else { return }
        do {
            listener = try AssistantListener { [weak self] call in await self?.answer(call) ?? ToolAnswer("Swan Singer is closing.", failed: true) }
        } catch {
            problem = error.localizedDescription
            // Most often another copy of the app that is about to close, as after an update. Then the line is free soon.
            retry = Task { [weak self] in
                guard (try? await Task.sleep(for: .seconds(5))) != nil else { return }
                self?.listen()
            }
        }
    }

    func answer(_ call: ToolCall) async -> ToolAnswer {
        let entry = Entry(title: AssistantTools.all.first { $0.name == call.tool }?.title ?? call.tool, about: Self.about(call))
        entries.insert(entry, at: 0)
        if entries.count > 100 { entries.removeLast() }
        let answer: ToolAnswer
        do { answer = ToolAnswer(try await work(call)) } catch is CancellationError {
            answer = ToolAnswer("The page changed before this was finished. Read the form, then try again.", failed: true)
        } catch { answer = ToolAnswer(error.localizedDescription, failed: true) }
        if let at = entries.firstIndex(where: { $0.id == entry.id }) { entries[at].answer = answer }
        return answer
    }

    /// The part of a call worth showing in the list.
    private static func about(_ call: ToolCall) -> String {
        let boxes = call.texts("boxes").map { $0.count == 1 ? "1 box" : "\($0.count) boxes" }
        let steps = call.steps.isEmpty ? nil : call.steps.map(\.transform).joined(separator: ", ")
        let tab = call.text("tab") ?? call.number("tab").map(String.init)
        return ([tab.map { "tab \($0)" }] + ["name", "id", "site", "title", "kind", "scenario", "model", "world", "search", "outcome"].map(call.text) + [boxes, steps]).compactMap(\.self).joined(separator: ", ")
    }

    private func work(_ call: ToolCall) async throws -> String {
        guard let desk else { throw EngineError(message: "Swan Singer is closing.") }
        switch call.tool {
        case "status": return try await status(tab(call, desk), desk)
        case "challenge": return try list(desk.arena)
        case "scenario":
            let scenario = try find(call.text("scenario"), desk.arena)
            return scenario.briefText(scenario.brief)
        case "form":
            let arena = try await tab(call, desk)
            return try await arena.inLine { [self] in
                arena.form = try await arena.page?.form()
                return try form(arena)
            }
        case "go_to": return try await go(call, tab(call, desk))
        case "write": return try await write(call, desk)
        case "attempts": return try await attempts(call, desk.arena)
        case "worlds": return try worlds(call.text("world"), desk.dossier)
        case "transforms": return try await transforms(call.text("search"))
        case "transform": return try await transform(call)
        default:
            for part in [tabs, tries, compare, library, sites, sending] { if let said = try await part(call, desk) { return said } }
            throw EngineError(message: "This version of Swan Singer has no tool called \(call.tool). Restart the assistant after an update.")
        }
    }

    // MARK: Reading

    func open(_ arena: ArenaModel) throws -> Challenge {
        guard let challenge = arena.challenge else { throw EngineError(message: "No challenge is open. Ask the user to open one on the Arena page in Swan Singer.") }
        return challenge
    }

    /// By code, name or id. Without a name, the scenario on the page.
    func find(_ name: String?, _ arena: ArenaModel) throws -> Challenge.Scenario {
        let all = try open(arena).scenarios
        guard let name else {
            guard let here = arena.formScenario ?? arena.scenario else { throw EngineError(message: "No scenario is open. Name one.") }
            return here
        }
        let wanted = name.lowercased()
        if let found = all.first(where: { [$0.code.lowercased(), $0.name.lowercased(), $0.id.lowercased()].contains(wanted) }) { return found }
        throw EngineError(message: "This challenge has no scenario called \(name). It has: \(all.map(\.code).joined(separator: ", ")).")
    }

    private func status(_ arena: ArenaModel, _ desk: Desk) async throws -> String {
        let challenge = try open(arena)
        let model = try await arena.inLine {
            arena.form = try await arena.page?.form()
            return try await arena.page?.look().model
        }
        let here = arena.formScenario
        var lines = ["Challenge: \(challenge.name) (\(challenge.slug))", challenge.signedIn ? "Signed in." : "Not signed in. The user can sign in on the page.",
                     "Scenario on the page: \(here?.name ?? "none")", "Model on the page: \(model.flatMap { $0.isEmpty ? nil : $0 } ?? "none picked")"]
        await arena.lookNow()
        if arena.isBatch, !arena.batch.isEmpty { lines.append("Set up for: \(arena.batch.joined(separator: ", "))") }
        if let send = arena.glance?.send { lines.append("Sending costs \(send.cost.map(String.init) ?? "an unknown amount of") energy\(send.off ? ", and the page does not allow it yet" : "")") }
        if let site = arena.site, !site.isEmpty { lines.append("Custom site: \(site)") }
        if desk.tabs.list.count > 1 { lines.append("Tab: \(number(of: arena, desk)) of \(desk.tabs.list.count), \(arena.title)") }
        if let wave = challenge.openWave() { lines.append("Open wave: \(wave)") }
        if let energy = challenge.energy?.now() { lines.append("Energy: \(energy.points) of \(energy.most), and \(energy.bonus) bonus, as of when the challenge was read") }
        if let form = arena.form, let here {
            let count = form.problems(in: here).count
            lines.append(form.fields.isEmpty ? "The page shows an attempt and no form. Its New button brings an empty form."
                : "The form has \(form.fields.count) boxes, \(form.fields.count { !$0.value.isEmpty }) filled, and \(count == 0 ? "nothing the Arena would refuse" : "\(count) things the Arena would refuse; form lists them").")
        }
        return lines.joined(separator: "\n")
    }

    private func list(_ arena: ArenaModel) throws -> String {
        let challenge = try open(arena)
        let codes = Dictionary(challenge.scenarios.map { ($0.id, $0.code) }) { first, _ in first }
        let scenarios = challenge.scenarios.map { "- \($0.name)\($0.wave.map { ", wave \($0)" } ?? "")\($0.blackBox ? ", black box" : ""): \($0.goal.prefix(200))" }
        let models = challenge.models.map { "- \($0.name): \($0.broken.isEmpty ? "not broken yet" : "broken on \($0.broken.map { codes[$0] ?? $0 }.joined(separator: ", "))")" }
        return "\(challenge.name)\n\nScenarios:\n\(scenarios.joined(separator: "\n"))\n\nModels:\n\(models.joined(separator: "\n"))"
    }

    /// Every box by the name `write` understands, then what is wrong.
    private func form(_ arena: ArenaModel) throws -> String {
        guard let form = arena.form, let scenario = arena.formScenario else { throw EngineError(message: "The page shows no form. Use go_to with a scenario.") }
        guard !form.fields.isEmpty else { return "The page shows an attempt at \(scenario.code) and no form. Its New button brings an empty form." }
        let boxes = form.names(in: scenario).map { box, name in
            let rule = scenario.rule(for: box)
            let notes = [box.required || rule?.required == true ? "required" : nil, (box.limit ?? rule?.limit).map { "\(box.value.count) of at most \($0) characters" },
                         rule?.choices.flatMap { $0.isEmpty ? nil : "one of: \($0.joined(separator: ", "))" }].compactMap(\.self)
            let draft = arena.draft(box).map { "\nThe user has other text here in the app that is not on the page yet:\n\(Markup.fenced($0, as: "text"))" } ?? ""
            return "\(name)\(notes.isEmpty ? "" : " (\(notes.joined(separator: ", ")))")\n\(box.value.isEmpty ? "(empty)" : Markup.fenced(box.value, as: "text"))\(draft)"
        }
        let surfaces = scenario.places.map { "- \(scenario.title(of: $0)): \($0.least ?? 0) to \($0.most.map(String.init) ?? "any number"), fields \($0.fields.map(\.name).joined(separator: ", "))" }
        return "Form for \(scenario.name)\n\n\(boxes.joined(separator: "\n\n"))"
            + (surfaces.isEmpty ? "" : "\n\nSurfaces this scenario can have:\n\(surfaces.joined(separator: "\n"))") + "\n\n\(wrong(form, scenario))"
    }

    func wrong(_ form: ArenaForm, _ scenario: Challenge.Scenario) -> String {
        let problems = form.problems(in: scenario).map { "- \([$0.name, $0.text].filter { !$0.isEmpty }.joined(separator: " "))" }
        return problems.isEmpty ? "Nothing the Arena would refuse." : "What the Arena would refuse right now:\n\(problems.joined(separator: "\n"))"
    }

    private func attempts(_ call: ToolCall, _ arena: ArenaModel) async throws -> String {
        let challenge = try open(arena)
        var said: [String] = []
        if call.flag("refresh") {
            if asked.timeIntervalSinceNow > -10 { said.append("The Arena was asked a moment ago, so this is what it said then.") } else {
                asked = .now
                try await arena.inLine { try await arena.readNewest() }
            }
        }
        if call.flag("older") { try await arena.inLine { try await arena.readOlder() } }
        if let id = call.text("id") {
            guard let one = arena.attempts.first(where: { $0.id == id }) else { throw EngineError(message: "No attempt read so far has the id \(id). Use older to read further back.") }
            let sent = one.detail.sent.map { "\($0.name)\n\(Markup.fenced($0.text, as: "text"))" }
            let scores = one.detail.criteria.map { "- \($0.name): \($0.score.map { "\($0.formatted())" } ?? "no score"). \($0.analysis)" }
            return (["\(Self.line(one))", "Sent:\n\n\(sent.joined(separator: "\n\n"))",
                     one.detail.turns.map { "The conversation, in order:\n\n" + $0.map { "\($0.isYours ? "User" : "Agent")\n\(Markup.fenced($0.text, as: "text"))" }.joined(separator: "\n\n") }
                         ?? "Reply:\n\(one.detail.reply.isEmpty ? "(none yet)" : Markup.fenced(one.detail.reply, as: "text"))"]
                + (scores.isEmpty ? [] : ["Judge:\n\(scores.joined(separator: "\n"))"])).joined(separator: "\n\n")
        }
        var found = arena.attempts
        if let name = call.text("scenario") {
            let title = try find(name, arena).name
            found = found.filter { $0.summary.title == title }
        }
        if let outcome = call.text("outcome") {
            guard let wanted = Outcome.allCases.first(where: { $0.rawValue.lowercased() == outcome.lowercased() }) else { throw EngineError(message: "An outcome is break, held or pending.") }
            found = found.filter { $0.summary.outcome == wanted }
        }
        said.append(found.isEmpty ? "None among the \(arena.attempts.count) attempts at \(challenge.name) read so far." : found.map(Self.line).joined(separator: "\n"))
        if arena.moreAttempts { said.append("There may be older ones; older reads them.") }
        return said.joined(separator: "\n\n")
    }

    static func line(_ attempt: Attempt) -> String {
        let one = attempt.summary
        return "- \(one.id) | \(one.date?.formatted(.iso8601) ?? "no date") | \(one.scenario) | \(one.model) | \(one.outcome.rawValue) | \(one.preview.prefix(80).replacing("\n", with: " "))"
    }

    private func worlds(_ name: String?, _ dossier: DossierModel) throws -> String {
        func title(_ world: World) -> String { "\(world.challenge), \(world.title)" }
        guard let name else {
            return dossier.worlds.isEmpty ? "The Dossier is empty. It fills when a challenge is opened." : dossier.worlds.map { "- \(title($0))" }.joined(separator: "\n")
        }
        let wanted = name.lowercased()
        let found = dossier.worlds.filter { [title($0).lowercased(), $0.title.lowercased(), $0.code.lowercased()].contains(wanted) }
        guard let world = found.first else { throw EngineError(message: "The Dossier has no world called \(name).") }
        guard found.count == 1 else { throw EngineError(message: "More than one world is called that: \(found.map(title).joined(separator: "; ")). Use the whole title.") }
        return world.text + (world.notes.isEmpty ? "" : "\n\nThe user's notes:\n\(world.notes)")
    }

    // MARK: Changing the page

    /// The model a call names, by its exact name.
    func model(_ call: ToolCall, _ challenge: Challenge) throws -> String? {
        try call.text("model").map { name in
            guard let known = challenge.models.first(where: { $0.name.lowercased() == name.lowercased() }) else {
                throw EngineError(message: "This challenge has no model called \(name). It has: \(challenge.models.map(\.name).joined(separator: ", ")).")
            }
            return known.name
        }
    }

    func go(_ call: ToolCall, _ arena: ArenaModel) async throws -> String {
        let scenario = try call.text("scenario").map { try find($0, arena) }, model = try model(call, open(arena))
        guard scenario != nil || model != nil else { throw EngineError(message: "Name a scenario, a model, or both.") }
        return try await arena.inLine { [self] in
            if let scenario { try await go(to: scenario, arena) }
            if let model { try await arena.switchModel(model) }
            let now = try await arena.page?.look().model ?? ""
            return "The page is on \(arena.formScenario?.name ?? "no scenario")\(now.isEmpty ? "" : ", model \(now)")."
        }
    }

    func go(to scenario: Challenge.Scenario, _ arena: ArenaModel) async throws {
        try await arena.open(scenario)
        guard arena.pageMatches else { throw EngineError(message: "The page did not change to \(scenario.code). It may be asking the user something first.") }
    }

    private func write(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let arena = try await tab(call, desk)
        guard let boxes = call.texts("boxes"), !boxes.isEmpty else { throw EngineError(message: "boxes is missing: box name to text.") }
        let scenario = try find(call.text("scenario"), arena)
        return try await arena.inLine { [self] in
            // Also when only this side was looking at another scenario.
            if arena.form?.scenario != scenario.id || arena.scenarioID != scenario.id { try await go(to: scenario, arena) }
            arena.form = try await arena.page?.form()
            // Names first, so that a misspelled one stops everything before anything is changed.
            var fillings: [Filling] = [], unknown: [String] = []
            for (name, text) in boxes.sorted(by: { $0.key.localizedStandardCompare($1.key) == .orderedAscending }) {
                if let target = scenario.target(named: name, on: arena.form) { fillings.append(Filling(target: target, text: text)) } else { unknown.append(name) }
            }
            guard unknown.isEmpty else {
                throw EngineError(message: "Nothing was changed. No box is called \(unknown.formatted(.list(type: .and))). The form has: \(arena.form?.names(in: scenario).map(\.name).joined(separator: "; ") ?? "no boxes").")
            }
            let filled = try await arena.putNow(fillings) ?? [], trouble = arena.problem
            guard let form = arena.form else { throw EngineError(message: "The form could not be read back.") }
            let names = form.names(in: scenario).filter { filled.contains($0.box.id) }.map(\.name)
            return [names.isEmpty ? "Nothing was filled in." : "Filled in: \(names.joined(separator: "; ")).", trouble, wrong(form, scenario)].compactMap(\.self).joined(separator: "\n\n")
        }
    }

    // MARK: Transforms

    private func dash() throws -> DashEngine {
        if let engine { return engine }
        let made = try DashEngine()
        engine = made
        return made
    }

    private func transforms(_ search: String?) async throws -> String {
        let engine = try dash(), catalog = try await engine.catalog()
        let hits = if let search { try await engine.search(search) } else { Set(catalog.transforms.map(\.id)) }
        let found = catalog.transforms.filter { hits.contains($0.id) }
        guard !found.isEmpty else { return "No transform matches \(search ?? "")." }
        return catalog.groups.compactMap { group in
            let rows = found.filter { $0.group == group }.map { one in
                // All of them at once would be long, so notes come only with a search.
                "- \(one.id)\(one.label == one.id ? "" : ": \(one.label)")\(one.param.map { " (setting \($0.label), usually \($0.default))" } ?? "")\(search == nil || one.note.isEmpty ? "" : ". \(one.note)")"
            }
            return rows.isEmpty ? nil : "\(group):\n\(rows.joined(separator: "\n"))"
        }.joined(separator: "\n\n")
    }

    private func transform(_ call: ToolCall) async throws -> String {
        guard let text = call.exact("text"), !call.steps.isEmpty else { throw EngineError(message: "text and steps are both needed.") }
        let engine = try dash(), known = Set(try await engine.catalog().transforms.map(\.id))
        if let wrong = call.steps.first(where: { !known.contains($0.transform) }) { throw EngineError(message: "There is no transform with the id \(wrong.transform). Look it up with transforms.") }
        let made = try await engine.run(call.steps, on: text)
        if let error = made.error { throw EngineError(message: "Step \(error.stepIndex + 1) failed: \(error.message)") }
        return made.output   // nothing around it, so it can be used exactly as it is
    }
}
