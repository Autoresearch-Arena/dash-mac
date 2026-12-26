// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the tabs on the Arena screen have in common. ArenaChallenge is what belongs to a challenge: its data and your
//          attempts, read from the Arena once however many tabs have it open. ArenaShared is what belongs to all tabs: how the
//          screen is laid out, whether the Arena asked to slow down, and who wants to hear of new attempts.
// SRP/DRY check: Pass - the list of tabs is ArenaTabs, what belongs to one page is ArenaModel. Nothing here asks the Arena.
import Foundation
import SwanCore
import WebKit

@MainActor @Observable
final class ArenaChallenge {
    /// Its short name, as in the page's address.
    let slug: String
    var challenge: Challenge?
    var attempts: [Attempt] = []
    var moreAttempts = true
    @ObservationIgnored var attemptPages = 0
    /// Set once the newest attempts have been asked for without a button, whatever the answer was.
    @ObservationIgnored var askedByItself = false

    /// The tab that is asking the Arena about this challenge right now.
    private struct Reader { weak var model: ArenaModel?; let turn: Int }
    @ObservationIgnored private var reader: Reader?

    init(_ slug: String) { self.slug = slug }

    /// Waits until no other tab is asking, then it is this one's turn. Without this, tabs that open together would all ask.
    func claim(for model: ArenaModel) async throws {
        let mine = model.turn
        // A tab whose page was replaced never gets its answer. Its turn has gone up then, so nobody waits for it.
        while let reader, let other = reader.model, other !== model, other.busy, other.turn == reader.turn { try await Task.sleep(for: .milliseconds(50)) }
        guard mine == model.turn else { throw CancellationError() }
        reader = Reader(model: model, turn: mine)
    }
    func release(_ model: ArenaModel) { if reader?.model === model { reader = nil } }
}

@MainActor @Observable
final class ArenaShared {
    /// Where tabs and unsent text are kept. The tests have one of their own.
    @ObservationIgnored let settings: UserDefaults
    var showPage = true
    var simple: Bool {
        didSet { settings.set(simple, forKey: "arenaSimple"); tabs?.list.forEach { $0.hidePanels() } }
    }
    @ObservationIgnored let drawer: DrawerMemory
    /// The Arena said there were too many requests. Only a button asks it for anything again.
    @ObservationIgnored var slowed = false
    /// Told about every batch of attempts read from the page, with the challenge's short name, so they can be kept.
    @ObservationIgnored var learned: ([Attempt], String) -> Void = { _, _ in }
    /// Opens an address in a tab's page. The tests put a made-up page there instead.
    @ObservationIgnored var load: (WKWebView, URL) -> Void = { $0.load(URLRequest(url: $1)) }
    /// The tab each chat asked its last question in. Its answer fills that one, whichever is in front by then.
    @ObservationIgnored var asked: [UUID: UUID] = [:]
    @ObservationIgnored weak var tabs: ArenaTabs?

    /// Kept only while a tab has it open, so a challenge you left and come back to is read afresh, as ever.
    private struct Known { weak var it: ArenaChallenge? }
    @ObservationIgnored private var known: [String: Known] = [:]

    init(settings: UserDefaults = .standard) {
        self.settings = settings
        simple = settings.object(forKey: "arenaSimple") as? Bool ?? true
        drawer = DrawerMemory(settings: settings)
    }

    func challenge(_ slug: String) -> ArenaChallenge {
        if let there = known[slug]?.it { return there }
        let new = ArenaChallenge(slug)
        known[slug] = Known(it: new)
        return new
    }
}
