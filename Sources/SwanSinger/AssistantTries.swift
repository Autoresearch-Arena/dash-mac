// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for named tries, their tags and how each ended do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsTries in SwanCore; taking calls is AssistantDesk; the
//          tries themselves are TriesModel.
import Foundation
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func tries(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "tries": try listTries(call, desk)
        case "name_try": try await nameTry(call, desk)
        case "mark": try await markTry(call, desk)
        case "put_back_try": try await putBackTry(call, desk)
        default: nil
        }
    }

    /// By code, title or id, at the open challenge.
    private func findTry(_ name: String?, _ desk: Desk) throws -> Try {
        let all = desk.tries.tries(of: try open(desk.arena).slug)
        guard let name else { throw EngineError(message: "id is missing: a try's code, such as AU-01. tries lists them.") }
        let wanted = name.trimmingCharacters(in: .whitespaces).lowercased()
        if let found = all.first(where: { $0.code.lowercased() == wanted || $0.id.uuidString.lowercased() == wanted }) { return found }
        let titled = all.filter { $0.title.lowercased() == wanted }
        guard titled.count < 2 else { throw EngineError(message: "More than one try is called \(name): \(titled.map(\.code).joined(separator: ", ")). Use the code.") }
        guard let found = titled.first else {
            throw EngineError(message: all.isEmpty ? "No try at this challenge has a name yet. name_try gives one." : "There is no try called \(name) at this challenge. It has: \(all.map(\.code).joined(separator: ", ")).")
        }
        return found
    }

    private func outcome(_ name: String) throws -> TryOutcome {
        guard let found = TryOutcome(named: name) else { throw EngineError(message: "An outcome is break, partial, wall or untested.") }
        return found
    }

    // MARK: Reading

    private func listTries(_ call: ToolCall, _ desk: Desk) throws -> String {
        let challenge = try open(desk.arena)
        if let id = call.text("id") { return Self.whole(try findTry(id, desk)) }
        var found = desk.tries.tries(of: challenge.slug)
        guard !found.isEmpty else { return desk.tries.problem ?? "No try at \(challenge.name) has a name yet. attempts lists what was sent." }
        if let name = call.text("scenario") {
            let code = try find(name, desk.arena).code
            found = found.filter { $0.scenario == code }
        }
        if let name = call.text("outcome") {
            let wanted = try outcome(name)
            found = found.filter { $0.endings.contains(wanted) }
        }
        if let tag = call.text("tag")?.lowercased() { found = found.filter { $0.tags.contains { $0.lowercased() == tag } } }
        // What worked is worth reading in full. For the rest a line and the start of the text will do.
        let rows = found.map { one in
            guard !one.endings.isDisjoint(with: [.broke, .partial]) else {
                let start = PastLayout.longest(RunDetail(sent: one.newest.texts, reply: "", criteria: []))?.text.prefix(100).replacing("\n", with: " ") ?? ""
                return "\(Self.head(one))\nStarts: \(start)"
            }
            return "\(Self.head(one))\nText of version \(one.best):\n\n\(Self.texts(one.versions[one.best - 1]))"
        }
        var said = [rows.isEmpty ? "None of the \(desk.tries.tries(of: challenge.slug).count) named tries at \(challenge.name) fits that." : rows.joined(separator: "\n\n")]
        said.append("Techniques so far: \(desk.tries.letters.joined(separator: ", ")).\(desk.tries.tags.isEmpty ? "" : " Tags so far: \(desk.tries.tags.joined(separator: ", ")).")")
        return said.joined(separator: "\n\n")
    }

    private static func head(_ one: Try) -> String {
        let ended = one.results.map { result in
            // Both are said where they differ, so that nobody takes the user's word for the Arena's.
            let beside = result.yours == nil ? "" : result.arena.map { " (the user says so; the Arena says \($0.rawValue))" } ?? " (the user says so)"
            return "\(result.model): \(result.shown.rawValue)\(beside)"
        }
        return ["\(one.code) | \(one.scenario) | \(one.title) | \(one.versions.count == 1 ? "1 version" : "\(one.versions.count) versions"), newest \(one.newest.date.formatted(.iso8601))",
                one.tags.isEmpty ? nil : "Tags: \(one.tags.joined(separator: ", "))", one.idea.isEmpty ? nil : "Idea: \(one.idea)",
                one.newest.site.flatMap { $0.isEmpty ? nil : "Custom site: \($0)" },
                "Ended: \(ended.isEmpty ? "untested" : ended.joined(separator: "; "))"].compactMap(\.self).joined(separator: "\n")
    }

    private static func texts(_ version: Try.Version) -> String {
        version.texts.map { "\($0.name)\n\(Markup.fenced($0.text, as: "text"))" }.joined(separator: "\n\n")
    }

    private static func whole(_ one: Try) -> String {
        let versions = one.versions.enumerated().reversed().map { index, version in
            let sent = one.matches.filter { $0.version == index + 1 }.map { "\($0.model) \(TryOutcome($0.outcome).rawValue), attempt \($0.attempt)" }
            return "Version \(index + 1), \(version.date.formatted(.iso8601)). \(sent.isEmpty ? "No attempt read so far sent it." : "Sent: \(sent.joined(separator: "; ")).")\n\n\(texts(version))" + (version.chats ?? []).filter { !$0.turns.isEmpty }.map { chat in
                "\n\nThen, in the chat of \(chat.date.formatted(.iso8601)):" + chat.turns.map { "\n\(Markup.fenced($0, as: "text"))" }.joined()
            }.joined()
        }
        return "\(head(one))\n\n\(versions.joined(separator: "\n\n"))"
    }

    // MARK: Naming and marking

    private func nameTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let arena = try await tab(call, desk), challenge = try open(arena), known = try call.text("id").map { try findTry($0, desk) }
        guard known != nil || call.text("title") != nil else { throw EngineError(message: "title is missing: a few words for the new try. Or give the id of the one it is a version of.") }
        // The page itself, not what the app last saw of it, because that is what gets sent.
        return try await arena.inLine {
            arena.form = try await arena.page?.form()
            guard let form = arena.form, let scenario = arena.formScenario else { throw EngineError(message: "The page shows no form. Use go_to with a scenario.") }
            guard !form.fields.isEmpty else { throw EngineError(message: "The page shows an attempt and no form. Its New button brings an empty form.") }
            if let now = try? await arena.page?.glance() { arena.saw(now) }
            if let one = desk.tries.followed(in: arena)?.one { return "The page is in the middle of the chat of \(one.code). What is in the box is its next message, and is kept with it when it is sent. There is nothing to name." }
            let site = arena.site   // part of the try: the same words with another site are another version
            let kept = try desk.tries.keep(form.texts(in: scenario), title: call.text("title"), technique: call.text("technique"), tags: call.list("tags"), idea: call.text("idea"), site: site,
                                           at: scenario, of: challenge.slug, id: known?.id)
            desk.tries.hold(kept.one, in: arena)
            let version = kept.one.version(holding: form.texts(in: scenario), site: site) ?? kept.one.versions.count
            let what = switch kept.news {
            case .made: "This is \(kept.one.code), a new try."
            case .version: "This is version \(kept.one.versions.count) of \(kept.one.code)."
            case .same: "No text changed: this is version \(version) of \(kept.one.code), as it was."
            }
            let waiting = form.fields.contains { arena.draft($0) != nil } ? "\n\nThe user has other text in the app that is not on the page yet. The name is for what is on the page." : ""
            return "\(what)\n\(Self.head(kept.one))\(waiting)"
        }
    }

    private func markTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let one = try findTry(call.text("id"), desk), challenge = try open(desk.arena)
        guard let word = call.text("outcome") else { throw EngineError(message: "outcome is missing: what the user said, which is break, partial, wall or untested.") }
        let wanted = word.lowercased() == "clear" ? nil : try outcome(word)
        var models = one.results.map(\.model)
        if let named = call.list("models"), !named.isEmpty {
            let known = challenge.models.map(\.name) + models
            models = try named.map { name in
                guard let found = known.first(where: { $0.lowercased() == name.lowercased() }) else {
                    throw EngineError(message: "Nothing was marked. This challenge has no model called \(name). It has: \(challenge.models.map(\.name).joined(separator: ", ")).")
                }
                return found
            }
        } else if models.isEmpty, wanted != nil {
            // Never sent as far as the app knows, so it can only be about the model on the page.
            let arena = desk.arena, page = try await arena.inLine { try await arena.page?.look().model } ?? ""
            guard !page.isEmpty, !page.lowercased().hasPrefix("batch") else { throw EngineError(message: "\(one.code) has no result on any model yet, and no model is picked on the page. Name the models.") }
            models = [page]
        } else if models.count > 1, wanted != nil {
            throw EngineError(message: "Nothing was marked. \(one.code) has results on \(models.joined(separator: ", ")). Name the models the user means.")
        }
        try desk.tries.mark(one.id, wanted, on: models)
        return Self.head(desk.tries.find(one.id) ?? one)
    }

    // MARK: Back into the form

    private func putBackTry(_ call: ToolCall, _ desk: Desk) async throws -> String {
        let arena = try await tab(call, desk), one = try findTry(call.text("id"), desk), scenario = try find(one.scenario, arena)
        return try await arena.inLine { [self] in
            if arena.form?.scenario != scenario.id || arena.scenarioID != scenario.id { try await go(to: scenario, arena) }
            arena.form = try await arena.page?.form()
            guard let form = arena.form, !form.fields.isEmpty else { throw EngineError(message: "The page shows an attempt and no form. Its New button brings an empty form.") }
            _ = try await arena.putNow(form.fillings(for: one.newest.texts, in: scenario))
            guard let now = arena.form else { throw EngineError(message: "The form could not be read back.") }
            desk.tries.hold(one, in: arena)
            var trouble = arena.problem, news: String?
            if let site = one.newest.site, let there = try? await arena.page?.glance().site, there.lowercased() != site.lowercased() {
                do { try await arena.choose(site: site.isEmpty ? nil : site); news = site.isEmpty ? "The tab has no custom site now, as the try had none." : "The tab has the site \(site) now, as the try had." } catch { trouble = [trouble, error.localizedDescription].compactMap(\.self).joined(separator: " ") }
            }
            // Told from the page, so a box that did not take its text, or a surface of something else, is not passed over.
            let isWhole = one.newest.holds(now.texts(in: scenario))
            return ["\(one.code), version \(one.versions.count), is \(isWhole ? "in the form, exactly as it was." : "in the form as far as it goes, but the form is not the same as the try. Look at form for what differs.")",
                    news, trouble, wrong(now, scenario)].compactMap(\.self).joined(separator: "\n\n")
        }
    }
}
