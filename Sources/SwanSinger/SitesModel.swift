// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What happens to web pages for the agent once they leave the Library: uploading one to the Arena, choosing one for a
//          tab, taking one off the Arena, and which ones the Arena has. The screens and the assistants both go through here.
// SRP/DRY check: Pass - a site itself is SwanCore's Library.Site, the clicks on the page are ArenaPageSites, the editor is
//          SiteView, the line under Write is SiteBar there.
import Foundation
import SwanCore

@MainActor @Observable
final class SitesModel {
    @ObservationIgnored weak var desk: Desk?
    /// What the Arena has, as last read. Nil before that.
    private(set) var onArena: [ArenaSite]?
    /// The site that is on its way, by its id in the library, and how far it is. The id is empty for anything else.
    private(set) var doing: (id: String, step: String)?
    var problem: String?
    private(set) var said: String?
    var room: Int? { onArena.map { max(0, ArenaSite.most - $0.count) } }

    func forget() { (problem, said) = (nil, nil) }

    /// Whether the Arena has this one, as far as is known.
    func isThere(_ site: Library.Site) -> Bool {
        let domain = Library.Site.domain(site.domain)
        return !domain.isEmpty && (onArena.map { $0.contains { $0.domain == domain } } ?? (site.uploadedDomain == domain))
    }
    /// What to know about one that is there but is not the same as here. Nil when it is the same, or not there.
    func difference(_ site: Library.Site) -> String? {
        guard isThere(site), site.uploadedMark != site.mark else { return nil }
        return site.uploadedDomain == Library.Site.domain(site.domain) ? "The Arena still has the page as it was before your last changes." : "The Arena has a site at this domain that is not known to be this one."
    }

    // MARK: Buttons

    func read() { run { try await $0.readNow() } }
    func upload(_ id: String, replacing: Bool = false) { run { _ = try await $0.uploadNow(id, replacing: replacing) } }
    func remove(_ domain: String) { run { try await $0.removeNow(domain) } }
    /// For this tab. One the Arena does not have yet is uploaded first.
    func use(_ site: Library.Site, in tab: ArenaModel) {
        run { model in
            // Only the Arena's own list tells for sure, and it is not known yet after a launch.
            if model.onArena == nil { try await model.readNow() }
            if !model.isThere(site) { _ = try await model.uploadNow(site.id) }
            try await model.useNow(Library.Site.domain(site.domain), in: tab)
            if case .site(let now) = model.desk?.library.library.item(site.id) { model.said = model.difference(now).map { "\($0) Upload Again replaces it." } }
        }
    }
    /// By domain or name, or none.
    func use(_ name: String?, in tab: ArenaModel) { run { try await $0.useNow(name, in: tab) } }

    private func run(_ work: @escaping (SitesModel) async throws -> Void) {
        forget()
        Task { do { try await work(self) } catch is CancellationError { problem = "The page was loaded again before this was finished. Try again." } catch { problem = error.localizedDescription } }
    }

    // MARK: The same for assistants

    func readNow() async throws { onArena = try await onPage("", "Reading the Arena’s list") { page, _ in try await page.sites() }; forgetGone() }

    @discardableResult func uploadNow(_ id: String, replacing: Bool = false) async throws -> String {
        guard let desk, case .site(let site) = desk.library.library.item(id) else { throw EngineError(message: "This site is not in the library any more.") }
        guard doing == nil else { throw EngineError(message: "Another site is on its way. Wait until it is there.") }
        doing = (id, "Packing the files")
        defer { doing = nil }
        let mark = site.mark, domain = Library.Site.domain(site.domain), name = site.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let zip = try await desk.library.packed(site)
        doing = nil
        do {
            onArena = try await onPage(id, "Opening the Arena’s window for sites") { [self] page, stillOn in
                try await page.upload(site: zip, domain: domain, name: name, replacing: replacing, stillOn: stillOn) { doing = (id, $0) }
            }
        } catch { await lookAgain(); throw error }
        desk.library.wasUploaded(id, mark, domain)
        said = "\(name) is on the Arena at \(domain)."
        return domain
    }

    func removeNow(_ domain: String) async throws {
        do { onArena = try await onPage("", "Taking \(domain) off the Arena") { page, _ in try await page.remove(site: domain) } } catch { await lookAgain(); throw error }
        said = "\(domain) is off the Arena."
        forgetGone()
    }

    /// After something went wrong halfway, so that nothing here says a site is there that is gone.
    private func lookAgain() async {
        onArena = nil
        try? await readNow()
    }
    private func forgetGone() {
        guard let onArena else { return }
        for site in desk?.library.library.sites ?? [] { if let there = site.uploadedDomain, !onArena.contains(where: { $0.domain == there }) { desk?.library.wasUploaded(site.id, nil, nil) } }
    }

    func useNow(_ name: String?, in tab: ArenaModel) async throws {
        try await tab.inLine { try await tab.choose(site: name) }
        said = nil
    }

    /// Works on the page of the tab in front, or, when that shows an attempt, of another that has the button for sites.
    private func onPage<Value>(_ id: String, _ step: String, _ work: @escaping (ArenaPage, @MainActor () throws -> Void) async throws -> Value) async throws -> Value {
        guard let desk else { throw CancellationError() }
        guard doing == nil else { throw EngineError(message: "Something else is being done with your sites. Wait until it is finished.") }
        doing = (id, step)
        defer { doing = nil }
        await desk.arena.lookNow()
        let tab = desk.arena.site == nil ? desk.tabs.list.first { $0.page != nil && $0.site != nil } ?? desk.arena : desk.arena
        return try await tab.inLine {
            guard let page = tab.page else { throw EngineError(message: "Open a challenge on the Arena page first.") }
            let mine = tab.turn, loan = await tab.takeScreen(page)
            defer { tab.giveBack(loan) }
            @MainActor func stillOn() throws { if mine != tab.turn { throw CancellationError() } }
            try stillOn()
            return try await work(page, stillOn)
        }
    }
}

extension ArenaModel {
    /// The custom site its form has: the domain, or what the page calls it. Empty for none, nil while there is no form to have one.
    var site: String? { glance?.site }

    /// Chooses the site this tab had before, or the tab it was copied from, once there is a form that has a choice. The page may
    /// remember it by itself. For use inside `run`.
    func bringSite() async throws {
        guard !wantsSite.isEmpty, let there = try? await page?.glance().site else { return }
        didTrySite = true
        if there.lowercased() != wantsSite.lowercased() { try await choose(site: wantsSite) } else { wantsSite = "" }
    }

    /// Chooses a site for the form, or none. For use inside `run` or `inLine`.
    func choose(site name: String?) async throws {
        guard let page else { throw EngineError(message: "The page of this tab is not open yet.") }
        let mine = turn, loan = await takeScreen(page)
        defer { giveBack(loan) }
        if mine != turn { throw CancellationError() }
        try await page.choose(site: name)
        wantsSite = ""
        if let now = try? await page.glance(), mine == turn { saw(now) }
    }
}
