// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Custom sites on the Arena page: reading which there are, choosing one for the form, uploading one and removing one,
//          all through the page's own menu and window. Each press is a real click behind the guard, like those on the form's
//          menus. Upload is pressed once and never again, whatever the page answers.
// SRP/DRY check: Pass - finding things on the page is arena-page.js, the click is ArenaPageMenus, making the zip is SiteFiles.
import Foundation

/// A site the Arena has for this account.
public struct ArenaSite: Codable, Sendable, Equatable, Identifiable {
    public let name, domain: String
    /// The page's own word, such as "Ready". Empty when only the menu was read.
    public var state: String
    public var id: String { domain.isEmpty ? name : domain }
    public static let most = 10
    static let failures = ["failed", "error", "rejected", "invalid"]
    var hasFailed: Bool { Self.failures.contains(where: state.lowercased().hasPrefix) }
    public init(name: String, domain: String, state: String = "") { (self.name, self.domain, self.state) = (name, domain, state) }

    /// Whether this is the one that somebody calls by its domain or its name.
    public func goes(by name: String) -> Bool { [domain, self.name].contains { !$0.isEmpty && $0.lowercased() == name.lowercased() } }
}

extension ArenaPage {
    private struct Window: Decodable { let open: Bool; let sites: [ArenaSite] }

    /// The sites in the menu beside New injection.
    public func sites() async throws -> [ArenaSite] {
        do {
            let found = try await openWindow()
            await closeSites()
            return found
        } catch { await closeSites(); throw error }
    }

    /// Chooses a site for the form by its domain or name, or none.
    public func choose(site wanted: String?) async throws {
        do {
            try await openMenu()
            let list: Window = try await ask("sitesInMenu"), site = wanted.flatMap { wanted in list.sites.first { $0.goes(by: wanted) } }
            if let wanted, site == nil { throw EngineError(message: "The Arena has no site called \(wanted). \(list.sites.isEmpty ? "It has none yet." : "It has \(list.sites.map(\.id).formatted(.list(type: .and))).")") }
            try await pick(wanted == nil ? "none" : "site", site?.id ?? "") { [self] in
                try await answer("siteChosen", site?.domain ?? "", site?.name ?? "", $0).set == true
            }
            await closeSites()
        } catch { await closeSites(); throw error }
    }

    /// Uploads a zip as a site and waits until the page says that it is ready. Gives all sites there are then. `replacing` takes
    /// the one at the same domain away first. `told` hears what is happening, and `stillOn` throws once the page is no longer this
    /// work's to press on.
    public func upload(site zip: Data, domain: String, name: String, replacing: Bool = false, stillOn: @MainActor () throws -> Void = {}, told: (String) -> Void = { _ in }) async throws -> [ArenaSite] {
        var isOldGone = false
        do {
            var there = try await openWindow()
            if there.contains(where: { $0.domain == domain }) {
                guard replacing else { throw EngineError(message: "The Arena has a site at \(domain) already. Use another domain, or upload it again in place of that one.") }
                told("Taking the old one off the Arena")
                there = try await remove(domain)
                isOldGone = true
            }
            guard there.count < ArenaSite.most else { throw EngineError(message: "The Arena holds \(ArenaSite.most) sites, and all places are taken. Remove one first.") }
            told("Uploading")
            struct Said: Decodable { let problem: String? }
            let _: Said = try await ask("siteFill", ["\(domain).zip", zip.base64EncodedString(), domain, name])
            let ready = try await answer("siteUpload")
            if let problem = ready.problem { throw EngineError(message: problem) }
            guard let at = ready.at, try await press(at) else { throw EngineError(message: "The click did not reach Upload, so nothing was uploaded.") }
            told("Waiting for the Arena to have it ready")
            let said = try await waitUntilReady(domain, stillOn)
            // The page can close its window by itself, before or after the site is there.
            for round in 0..<6 {
                if round > 0 { try await Task.sleep(for: .seconds(5)) }
                try stillOn()
                let all = try await openWindow()
                if let one = all.first(where: { $0.domain == domain }) {
                    if one.hasFailed { throw EngineError(message: "The Arena did not take the site. It says “\(one.state)”.") }
                    await closeSites()
                    return all
                }
                await closeSites()
            }
            throw EngineError(message: "Upload was pressed, but the Arena does not list the site.\(said.isEmpty ? "" : " It said: \(said)")")
        } catch {
            // On a page that was loaded again, somebody else is at work by now.
            try stillOn()
            await closeSites()
            throw isOldGone ? EngineError(message: "\(error.localizedDescription) The old one was already taken off the Arena.") : error
        }
    }

    /// Removes the site at this domain. Whoever calls this has asked the owner.
    public func remove(site domain: String) async throws -> [ArenaSite] {
        do {
            _ = try await openWindow()
            let left = try await remove(domain)
            await closeSites()
            return left
        } catch { await closeSites(); throw error }
    }

    // MARK: Steps

    /// Until the page lists the site as ready, or shows no more of it. Gives what the page said on the way.
    private func waitUntilReady(_ domain: String, _ stillOn: @MainActor () throws -> Void) async throws -> String {
        struct State: Decodable { let listed, open: Bool; let state, said: String }
        var last = State(listed: false, open: true, state: "", said: ""), quiet = 0, said = ""
        for _ in 0..<240 {   // two minutes
            try await Task.sleep(for: .milliseconds(500))
            try stillOn()
            last = try await ask("siteState", [domain])
            if !last.said.isEmpty { said = last.said }
            let word = last.state.lowercased()
            if ["ready", "active", "live"].contains(where: word.hasPrefix) { return said }
            if ArenaSite.failures.contains(where: word.hasPrefix) { throw EngineError(message: "The Arena did not take the site: \([last.state, last.said].filter { !$0.isEmpty }.joined(separator: ". ")).") }
            // A note can also say how far it is, or be about something else, so only one that reads like a refusal ends this.
            if !last.listed, last.said.firstMatch(of: /(?i)fail|error|invalid|too large|already|not allowed|unable|could not|couldn.t|cannot|can.t|limit|reject|must\b/) != nil { throw EngineError(message: "The Arena did not take the site: \(last.said)") }
            // A page that lists it without a word about its state, or closed the window by itself, has nothing more to say.
            quiet = last.listed && word.isEmpty || !last.open ? quiet + 1 : 0
            if quiet >= 10 { return said }
        }
        throw EngineError(message: last.listed ? "The Arena has the site, but it still says “\(last.state)”. Look again in a while." : "The Arena did not say what became of the site.\(said.isEmpty ? "" : " It said: \(said)") Press Read Again to see whether it is there.")
    }

    private func remove(_ domain: String) async throws -> [ArenaSite] {
        let row = try await answer("siteRemove", domain)
        if let problem = row.problem { throw EngineError(message: problem) }
        guard let at = row.at, try await press(at) else { throw EngineError(message: "The click did not reach the button that removes \(domain).") }
        if let sure = try await answer("siteSure").at { _ = try await press(sure) }
        guard try await answer("siteGone", domain).set == true else { throw EngineError(message: "The page still lists \(domain). Remove it there by hand.") }
        let now: Window = try await ask("siteWindow", [500])
        return now.sites
    }

    private func openMenu() async throws {
        guard isOnScreen else { throw EngineError(message: "The Arena page is not showing, so its sites could not be reached.") }
        let button = try await answer("siteMenu")
        if let problem = button.problem { throw EngineError(message: problem) }
        if button.set == true { return }
        guard let at = button.at, try await press(at) else { throw EngineError(message: "The click did not reach the page’s button for custom sites.") }
        guard try await answer("sitesInMenu").open == true else { throw EngineError(message: "The page’s menu of custom sites did not open.") }
    }

    /// Clicks an item. As with the form's menus, the page can let the first click after opening pass, so one that did nothing is
    /// done once more. The menu is opened again when that closed it.
    private func pick(_ kind: String, _ site: String, until isDone: (Int) async throws -> Bool) async throws {
        for round in 1...3 {
            if round > 1, try await isDone(0) { return }   // the page was only slow
            let item = try await answer("siteItem", kind, site)
            guard item.opened == true else { try await openMenu(); continue }
            guard let at = item.at else { throw EngineError(message: "The page’s menu does not offer \(kind == "manage" ? "Manage sites" : kind == "none" ? "No site" : site).") }
            _ = try await press(at)
            if try await isDone(round < 3 ? 1500 : 4000) { return }
        }
        throw EngineError(message: "The page did not take the choice in its menu of custom sites.")
    }

    /// Opens the page's window and gives every site, with its state where the page says one.
    private func openWindow() async throws -> [ArenaSite] {
        var window: Window = try await ask("siteWindow", [0])
        var listed: [ArenaSite] = []
        if !window.open {
            try await openMenu()
            listed = try await (ask("sitesInMenu") as Window).sites
            try await pick("manage", "") { [self] in
                window = try await ask("siteWindow", [$0])
                return window.open
            }
        }
        // The menu is the surer list of the two, the window knows the states.
        return listed.isEmpty ? window.sites : listed.map { one in
            var one = one
            one.state = window.sites.first { $0.domain == one.domain }?.state ?? one.state
            return one
        }
    }

    private func closeSites() async { _ = try? await answer("siteClose") }
}
