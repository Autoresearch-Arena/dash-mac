// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for web pages the agent can visit do: list, upload and choose for a tab. An assistant
//          can never take a site off the Arena or replace one there; that is asked of the user in the app.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsSites in SwanCore; taking calls is AssistantDesk; the work is
//          SitesModel's.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func sites(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "sites":
            if call.flag("refresh") || desk.sites.onArena == nil {
                // What is in the library can be told all the same.
                do { try await desk.sites.readNow() } catch { return "\(list(desk))\n\nThe Arena's own list could not be read: \(error.localizedDescription)" }
            }
            return list(desk)
        case "upload_site":
            let site = try own(call.text("id"), desk)
            if let problem = site.problems.first { throw EngineError(message: "Nothing was uploaded. \(problem)") }
            if desk.sites.onArena == nil { try await desk.sites.readNow() }
            if desk.sites.isThere(site) { throw EngineError(message: "Nothing was uploaded. \(Self.there(site, desk) ?? "")") }
            let domain = try await desk.sites.uploadNow(site.id)
            let warnings = site.warnings.isEmpty ? "" : "\n\nWorth a look:\n\(site.warnings.map { "- \($0)" }.joined(separator: "\n"))"
            return "\(site.title) is on the Arena at \(domain). use_site chooses it for a tab.\(warnings)"
        case "use_site":
            guard let name = call.text("site") else { throw EngineError(message: "site is missing: a domain, a name, a library id, or none.") }
            let arena = try await tab(call, desk)
            if name.lowercased() == "none" { try await desk.sites.useNow(nil, in: arena) } else {
                try await desk.sites.useNow((try? own(name, desk)).map { Library.Site.domain($0.domain) } ?? name, in: arena)
            }
            let old = (try? own(name, desk)).flatMap(desk.sites.difference).map { " \($0) Only the user can replace it, with Upload Again in the Library." } ?? ""
            return "Tab \(number(of: arena, desk)) has \(arena.site.map { $0.isEmpty ? "no site" : "the site \($0)" } ?? "no form that shows a site").\(old)"
        default: return nil
        }
    }

    /// What an assistant has to know about a site that is on the Arena already. Nil when it is not.
    static func there(_ site: Library.Site, _ desk: Desk) -> String? {
        guard desk.sites.isThere(site) else { return nil }
        return desk.sites.difference(site).map { "\($0) Only the user can replace it, with Upload Again in the Library." } ?? "It is on the Arena as it is here; use_site chooses it."
    }

    /// One from the library, by id, domain or name.
    private func own(_ name: String?, _ desk: Desk) throws -> Library.Site {
        guard let name = name?.lowercased() else { throw EngineError(message: "id is missing. sites lists what there is.") }
        let found = desk.library.library.sites.filter { [$0.id.lowercased(), Library.Site.domain($0.domain), $0.title.lowercased()].contains(name) }
        guard found.count < 2 else { throw EngineError(message: "More than one site is called \(name). Use the id: \(found.map(\.id).joined(separator: ", ")).") }
        guard let site = found.first else { throw EngineError(message: "The library has no site called \(name). library_save with kind site makes one.") }
        return site
    }

    private func list(_ desk: Desk) -> String {
        let own = desk.library.library.sites.map { site in
            let state = !desk.sites.isThere(site) ? "not on the Arena" : desk.sites.difference(site) ?? "on the Arena"
            return "- \(site.id) | \(Library.Item.site(site).title) | \(site.domain.isEmpty ? "no domain" : site.domain) | \(state)"
        }
        let all = desk.sites.onArena?.map { "- \($0.name) | \($0.domain)\($0.state.isEmpty ? "" : " | \($0.state)")" }
        let tabs = desk.tabs.list.compactMap { tab in tab.site.flatMap { $0.isEmpty ? nil : "- tab \(number(of: tab, desk)): \($0)" } }
        return ["In the library:\n\(own.isEmpty ? "none" : own.joined(separator: "\n"))",
                all.map { "On the Arena, \($0.count) of \(ArenaSite.most):\n\($0.isEmpty ? "none" : $0.joined(separator: "\n"))" },
                tabs.isEmpty ? nil : "Chosen:\n\(tabs.joined(separator: "\n"))"].compactMap(\.self).joined(separator: "\n\n")
    }
}
