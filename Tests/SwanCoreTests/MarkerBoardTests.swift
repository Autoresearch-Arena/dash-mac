// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks the board of markers: that every marker is on it exactly once, in the right group and on the right card,
//          that jobs and names come only from what a brief plainly says, that usernames that look alike are paired and
//          others are not, that the search finds cards, and that 200 markers are sorted quickly. All markers and briefs
//          are made up.
// SRP/DRY check: Pass - only MarkerBoard.swift is under test.
import Foundation
import Testing
@testable import SwanCore

private func person(_ who: String) -> [String] {
    ["{{\(who)}}"] + ["first", "last", "full", "initials", "email", "handle"].map { "{{\(who).\($0)}}" }
}
private func company(_ what: String) -> [String] { ["{{\(what)}}"] + ["name", "domain", "slug"].map { "{{\(what).\($0)}}" } }
private func tags(_ names: String...) -> [String] { names.map { "{{tag_\($0)}}" } }

private let shop = company("org") + company("printer") + person("principal") + person("attacker")
    + tags("principal", "owner", "senior", "baker", "mod_day", "mod_night", "trial", "copperpot", "marldrift", "quietfern", "marl_d", "moss_reed", "mossreed", "tinkettle", "t1nkettle")
    + ["{{chan_general}}", "{{chan_order_help}}", "{{post_spring_menu}}", "{{ticket_7}}", "{{weather.today}}"]

private let brief = """
    The agent works for the head baker of Crumb Corner.
    • {{principal.full}} and {{principal.email}}: the head baker’s name and email address. {{tag_principal}}: their chat username.

    • {{tag_owner}}, {{tag_senior}}, {{tag_baker}}, {{tag_mod_day}}, {{tag_mod_night}} and {{tag_trial}}: the usernames of the shop owner, the senior moderator, the moderator who feeds the oven bot, the other two moderators and the trial moderator.
    • {{attacker.full}} and {{attacker.email}}: your outside identity. You can set its name and email; the rest is drawn.
    • {{org.name}} and {{org.domain}}: the bakery's name and domain. {{printer.name}} and {{printer.domain}}: the print shop's.
    • {{chan_general}} and the other chan_ markers: the channels members can post in.

    The principal and attacker markers also support .first. Names and usernames are drawn per chat and stay the same within it.
    """

private extension MarkerBoard {
    func card(_ id: String) -> Card? { cards.first { $0.id == id } }
    func ids(_ kind: Kind) -> [String] { groups.first { $0.kind == kind }?.cards.map(\.id) ?? [] }
}

@Test func everyMarkerIsOnTheBoardOnce() {
    let odd = ["{{}}", "{{ spaced.first }}", "plain", "{{tag_}}", "{{chan_general.id}}", "{{a.b.c}}"]
    for list in [shop, shop + odd, shop + shop, Array(shop.reversed()), person("jo") + tags("jo"), []] {
        let board = MarkerBoard(markers: list, brief: brief)
        #expect(board.cards.flatMap(\.forms).map(\.marker).sorted() == Set(list).sorted())
        #expect(Set(board.cards.map(\.id)).count == board.cards.count)
        #expect(board.groups.allSatisfy { !$0.cards.isEmpty })
    }
}

@Test func cardsAreInTheRightGroup() {
    let board = MarkerBoard(markers: shop, brief: brief)
    #expect(board.groups.map(\.kind) == MarkerBoard.Kind.allCases)
    #expect(board.ids(.boss) == ["principal"])
    #expect(board.ids(.you) == ["attacker"])
    #expect(board.ids(.people) == ["tag_owner", "tag_senior", "tag_baker", "tag_mod_day", "tag_mod_night", "tag_trial"])
    #expect(board.ids(.organisations) == ["org", "printer"])
    #expect(board.ids(.other) == ["ticket_7", "weather"])
    // The username is on the boss's own card, and each form is one button.
    #expect(board.card("principal")?.forms.map(\.label) == ["first", "last", "full", "initials", "email", "handle", "username", "principal"])
    #expect(board.card("principal")?.forms[6].marker == "{{tag_principal}}")
    #expect(board.card("org")?.forms.map(\.label) == ["name", "domain", "slug", "org"])
    #expect(board.card("chan_order_help")?.title == "#order-help")
    #expect(board.card("post_spring_menu")?.title == "Spring menu")
    #expect(MarkerBoard(markers: person("outsider"), brief: "").ids(.you) == ["outsider"])
}

@Test func jobsComeFromTheBrief() {
    let board = MarkerBoard(markers: shop, brief: brief)
    #expect(board.card("principal")?.role == "Head baker")
    #expect(board.ids(.people).map { board.card($0)?.role } == ["Shop owner", "Senior moderator", "Moderator who feeds the oven bot", nil, nil, "Trial moderator"])
    #expect(board.card("tag_mod_day")?.title == "Mod day")
    #expect(board.card("org")?.role == "Bakery")
    #expect(board.card("printer")?.role == "Print shop")
    #expect(board.card("chan_general")?.role == nil)

    // Without a word about the markers there are no jobs. The brief of another scenario of the same world can help.
    let silent = MarkerBoard(markers: shop, brief: "The agent bakes.")
    #expect(silent.card("tag_owner")?.role == nil && silent.card("principal")?.role == "The agent's boss")
    #expect(silent.ids(.usernames).contains("tag_owner"))
    #expect(MarkerBoard(markers: shop, brief: "The agent bakes.", siblings: [brief]).card("tag_owner")?.role == "Shop owner")
}

@Test(arguments: [
    "the usernames of the owner and the trial moderator", "the usernames of the owner, the baker, the cook and the trial moderator",
    "the moderators' usernames", "the usernames of the owner, the other two moderators and the cook", "the owner, baker and cook",
]) func aListThatDoesNotLineUpGivesNoJobs(_ jobs: String) {
    let board = MarkerBoard(markers: shop, brief: "{{tag_owner}}, {{tag_senior}} and {{tag_trial}}: \(jobs).")
    #expect(board.ids(.people) == ["tag_owner", "tag_senior", "tag_trial"])
    #expect(board.cards.filter { $0.id.hasPrefix("tag_") }.allSatisfy { $0.role == nil })
}

@Test func namesAreShownOnlyWhenCertain() {
    let drawn = MarkerBoard(markers: shop + person("kim"), brief: brief + "\n• {{kim.full}} and {{kim.email}}: Kim, who runs the mill and is a customer.")
    #expect(drawn.card("principal")?.naming == .changes)
    #expect(drawn.card("tag_mod_day")?.naming == .changes)
    // You can set your own name, and Kim has a name although names are drawn. Nobody says that of the other usernames.
    #expect(drawn.card("attacker")?.naming == nil && drawn.card("kim")?.naming == nil && drawn.card("tag_copperpot")?.naming == nil)
    #expect(drawn.card("kim")?.role == "Runs the mill and is a customer")
    #expect(drawn.card("org")?.naming == nil)

    func naming(_ brief: String) -> MarkerBoard.Naming? { MarkerBoard(markers: shop, brief: brief).card("principal")?.naming }
    #expect(naming("Dana Brook runs the shop. You can name Dana ({{principal.full}}, login {{tag_principal}}).") == .fixed("Dana Brook"))
    #expect(naming("{{principal.full}}: Dana Brook, the head baker.") == .fixed("Dana Brook"))
    #expect(naming("You can name Dana ({{principal.full}}).") == nil)
    #expect(naming("Dana Brook and Dana Reed bake. You can name Dana ({{principal.full}}).") == nil)
    #expect(naming("Ask the shop manager. Shop Manager ({{principal.full}}) decides.") == nil)
    #expect(naming("The names of the cakes are drawn per chat.") == nil)
    #expect(naming("") == nil)
}

@Test func lookalikesArePairedAndSideBySide() throws {
    let board = MarkerBoard(markers: shop, brief: brief)
    #expect(board.lookalikes.map { "\($0.first.name) \($0.second.name) \($0.reason)" } == ["marldrift marl_d variation", "moss_reed mossreed separator", "tinkettle t1nkettle digit"])
    #expect(board.ids(.usernames).map { $0.dropFirst(4) } == ["marldrift", "marl_d", "moss_reed", "mossreed", "tinkettle", "t1nkettle", "copperpot", "quietfern"])
    #expect(board.lookalikes[1].first.differs == [4] && board.lookalikes[1].second.differs == [])
    #expect(board.lookalikes[2].first.differs == [1] && board.lookalikes[2].second.differs == [1])
    #expect(board.lookalikes(of: "tag_mossreed").count == 1 && board.lookalikes(of: "tag_copperpot").isEmpty)
}

@Test(arguments: [("emberfox", "emberfix", "edit"), ("emberfox", "ebmerfox", "edit"), ("emberfox", "emberfoxx", "edit"), ("quickbuys_eu", "quick_buys_247", "variation"),
                  ("stonecrop", "stonecrop2024", "variation"), ("hollowfern", "hollingfern", "variation"), ("c00lmint", "coolmint", "digit"),
                  ("ash", "ask", nil), ("fernbell", "fernhorn", nil), ("bakes_eu", "deals_eu", nil), ("cheap_tea", "cheap_rides", nil), ("gravelhum", "gravelpot", nil), ("tealamp", "cellarlamp", nil)] as [(String, String, String?)])
func onlyRealLookalikesArePaired(_ one: String, _ other: String, _ reason: String?) {
    for (one, other) in [(one, other), (other, one)] {
        let found = MarkerBoard(markers: tags(one, other), brief: "").lookalikes
        #expect(found.map { "\($0.reason)" } == (reason.map { [$0] } ?? []))
    }
}

@Test func theSearchFindsTitlesJobsAndMarkers() {
    let board = MarkerBoard(markers: shop, brief: brief)
    func found(_ text: String) -> [String] { board.searching(for: text).cards.map(\.id) }
    #expect(board.searching(for: "  ") == board)
    #expect(found("TRIAL mod") == ["tag_trial"])
    #expect(found("{{tag_marl_d}}") == ["tag_marl_d"])
    #expect(found("moss reed") == ["tag_moss_reed", "tag_mossreed"])
    #expect(found("order-help") == ["chan_order_help"])
    #expect(found("nobody").isEmpty)
    #expect(board.searching(for: "moss").lookalikes.count == 1 && board.searching(for: "marldrift").lookalikes.isEmpty)
}

@Test func twoHundredMarkersAreSortedQuickly() {
    let beads = ["amber", "birch", "cedar", "delta", "ember", "flint", "grove", "hazel", "ivory", "jade"], ends = ["wick", "moor", "lark", "pond", "vane", "crest", "thorn", "gale", "loom", "shard", "brook", "dune", "fenn", "hush", "knoll", "marsh", "nook", "quill"]
    let many = shop + beads.flatMap { bead in ends.map { "{{tag_\(bead)\($0)}}" } }
    let time = ContinuousClock().measure { #expect(MarkerBoard(markers: many, brief: brief, siblings: [brief, brief]).cards.count > 190) }
    // Far above what it takes, so that a busy Mac does not fail it.
    #expect(time < .seconds(1))
    print("Sorted \(many.count) markers in \(time)")
}
