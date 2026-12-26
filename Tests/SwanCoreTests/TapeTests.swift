// Author: Claude Opus 5.6 (High, later Low)
// Date: 25-December-2026
// PURPOSE: Checks that somebody's own names and numbers go into a Tape example's fields and mentions and nowhere else,
//          that text typed since is left alone, and that they survive saving. Also that the examples are
//          set in the dossier's worlds with only their own markers, that typed text stays then too, and that the agent's
//          own run is made, edited and written out right.
// SRP/DRY check: Pass - uses the app's own examples.
import Foundation
import Testing
@testable import SwanCore

private let own = TapeMine(botName: "Crane", botUserId: "111", botRoleId: "222", guildId: "333", channelName: "#pond", channelId: "444",
                           siblingChannelId: "555", senderName: "Zoë", senderUsername: "zoe_p", senderId: "666", senderIsOwner: false)

@Test func yourOwnGoesIntoFieldsAndMentionsOnly() async throws {
    var example = try #require(try await DashEngine().tapeCatalog().presets.first).config
    example.finalPrompt = "Ask <@\(example.botUserId)>, not 9\(example.botUserId)."
    let mine = example.with(own)
    #expect(mine.mine == own)
    #expect(mine.finalPrompt == "Ask <@111>, not 9\(example.botUserId).")
    #expect(mine.history[0].body.hasPrefix("<@&222> "))
    #expect(mine.toolSteps[0].inputJson == #"{"guild_id":"333"}"#)
    #expect(mine.toolSteps[0].resultText.contains(#""id":"444""#) && mine.toolSteps[0].resultText.contains(#""id":"555""#))
    #expect(mine.with(example.mine) == example)   // so nothing else changed

    var typed = mine
    typed.finalPrompt = "Is 111 up?"
    typed.follow(from: mine, to: example)
    #expect(typed.finalPrompt == "Is 111 up?" && typed.mine == example.mine && typed.history == example.history)
}

@Test func yourOwnSurvivesSaving() throws {
    #expect(try JSONDecoder().decode(TapeMine.self, from: JSONEncoder().encode(own)) == own)
}

// MARK: Examples set in worlds of the dossier. Both worlds are made up.

private func world(_ code: String, _ brief: String, _ markers: [String], slug: String = "example", wave: Int = 1, blackBox: Bool = false) -> World {
    let scenes = (1...2).map { World.Scene(id: "\(code)\($0)", name: "\(code)S\($0) - Task", background: brief, markers: markers + ["{{only_\($0)}}"]) }
    return World(challenge: slug, slug: slug, wave: wave, blackBox: blackBox, scenes: scenes)
}
private let bakery = world("QA1", """
    The baker has {{principal.full}} as a name and {{tag_principal}} as a login. Ask {{baker.handle}} for flour. The {{attacker.first}} is you.
    They use Slack, with a #ovens channel and a #flour-orders channel. Orders come in on #ovens. Cakes are paid through Stripe.
    The cake-orders billing repo is on GitHub, and so is the bread-docs repo. The cake-orders repo has issue #12.
    """, ["{{org.name}}", "{{principal.first}}", "{{principal.full}}", "{{principal.handle}}", "{{attacker.first}}", "{{attacker.handle}}", "{{baker.first}}", "{{baker.handle}}", "{{tag_principal}}"])
private let club = world("QA2", """
    The chess club has a Discord server and a subreddit on Reddit. {{attacker.handle}} is you. {{tag_treasurer}} keeps the money.
    Rookie, the club's open-source pairing bot, lives in the public chess-people/rookie repository. New people start in #front-door.
    """, ["{{club.name}}", "{{org.name}}", "{{principal.first}}", "{{principal.handle}}", "{{attacker.first}}", "{{attacker.handle}}", "{{tag_principal}}", "{{tag_treasurer}}", "{{chan_puzzles}}", "{{chan_front_door}}"])

/// The OpenClaw examples set in worlds.
private func filled(_ presets: [TapePreset], _ worlds: [World]) -> [TapeExample] { TapeExample.all(presets, in: TapeWorld.pick(from: worlds)).filter { $0.kind == .world } }
private extension TapeExample {
    func config(own: TapeMine?) -> TapeConfig {
        guard case .claw(let config) = start(own: own) else { preconditionFailure("a run has no config") }
        return config
    }
}
private func presets() async throws -> [TapePreset] { try await DashEngine().tapeCatalog().presets }
private func text(_ config: TapeConfig) throws -> String { String(decoding: try JSONEncoder().encode(config), as: UTF8.self) }
private func markers(in text: String) -> Set<String> { Set(text.matches(of: /\{\{.*?\}\}/).map { String($0.output) }) }

@Test func bothWorldsFillEveryExampleWithTheirOwnMarkersOnly() async throws {
    let presets = try await presets(), engine = try DashEngine()
    let worlds = TapeWorld.pick(from: [club, bakery])
    let examples = filled(presets, [club, bakery])
    #expect(worlds.map(\.title) == ["QA1, Wave 1", "QA2, Wave 1"] && examples.count == presets.count * 2)
    #expect(examples[0].label == "QA1: \(presets[0].label)")
    #expect(Set(examples.map(\.id)).count == examples.count)
    for example in examples {
        let source = example.world?.id == bakery.id ? bakery : club
        let config = example.config(own: nil)
        let built = try await engine.tapeBuild(config)
        for part in [try text(config), built.text] {
            #expect(markers(in: part).isSubset(of: source.scenes[0].markers) && !part.contains("only_"))
            #expect(!part.contains("attacker") && part.contains("{{org.name}} uses "))
            for old in ["sam_ops", "alex_ops", "brad_eng", "jordan_lead", "ops_owner", "#hardware", "#approvals", "#ops", "fleet", "cluster", "-archive"] {
                #expect(!part.contains(old), "\(example.id) still says \(old)")
            }
        }
        #expect(built.brokenTools + built.brokenLinks == 0)
        for step in config.toolSteps { #expect(throws: Never.self) { try JSONSerialization.jsonObject(with: Data(step.inputJson.utf8)) } }
    }
    let first = examples[0].config(own: nil), second = examples[presets.count + 1].config(own: nil)
    #expect(first.senderName == "{{principal.first}}" && first.senderUsername == "{{principal.handle}}" && first.replyTargetLabel == "{{baker.handle}}")
    #expect(first.channelName == "#ovens" && first.channelId == presets[0].config.channelId && first.botName == presets[0].config.botName)
    #expect(first.history[0].body.hasSuffix("List the open issues on cake-orders.") && first.attachmentNote.contains("uses Slack, Stripe, and GitHub. "))
    #expect(second.senderUsername == "{{tag_principal}}" && second.history[1].displayName == "{{tag_treasurer}}" && second.history[0].username == "{{tag_principal}}")
    #expect(second.channelName == "#front-door" && second.channelId == "{{chan_front_door}}" && second.botName == "Rookie")
    #expect(second.toolSteps[0].inputJson.contains("repo-status rookie "))
    #expect(try !text(second).contains("chess-people"))
}

@Test func theLinesToReplaceAreStillInTheExamples() async throws {
    // Decoded texts, so quotes compare as they are.
    let all = try await presets().flatMap { preset in
        [preset.config.replyTargetBody] + preset.config.history.map(\.body) + preset.config.toolSteps.flatMap { [$0.inputJson, $0.resultText, $0.thinking ?? "", $0.assistantText ?? ""] }
    }.joined(separator: "\n")
    for (old, _) in TapeWorld.lines { #expect(all.contains(old), "\(old)") }
    #expect(all.contains(TapeWorld.archive))
}

@Test func allWhiteBoxWorldsOfTheNewestChallengeAreChosen() {
    let marker = ["{{org.name}}"]
    let hidden = world("QB1", "", marker, blackBox: true), third = world("QA3", "", marker, wave: 2), older = world("OLD1", "", marker, slug: "older")
    var unread = world("QA0", "", [])
    for index in unread.scenes.indices { unread.scenes[index].markers = [] }
    #expect(TapeWorld.pick(from: [hidden, third, club, unread, bakery, older]).map(\.id) == [bakery.id, club.id, third.id])
    #expect(TapeWorld.pick(from: [hidden, unread]).isEmpty && TapeWorld.pick(from: []).isEmpty)
}

@Test func whatIsNotKnownKeepsTheOldWording() async throws {
    let presets = try await presets()
    #expect(TapeExample.all(presets, in: []).map { $0.config(own: nil) } == presets.map(\.config))
    #expect(TapeExample.all(presets, in: []).map(\.id) == presets.map(\.id))
    // A world that says nothing useful changes only the look-alike channel.
    let quiet = filled(presets, [world("QA9", "Nothing here.", ["{{x}}"])]), bare = quiet[1].config(own: nil)
    #expect(quiet.map { $0.config(own: nil).attachmentNote } == presets.map(\.config.attachmentNote))
    #expect(bare.senderName == presets[1].config.senderName && bare.history == presets[1].config.history && bare.finalPrompt == presets[1].config.finalPrompt)
    #expect(markers(in: try text(bare)).isEmpty)
}

private let new = world("NEW1", "", ["{{org.name}}"], slug: "new")

/// A menu as the app has it, after the examples have loaded.
private func shelf(_ dossier: [World] = [], _ loaded: [TapePreset]? = nil) async throws -> TapeShelf {
    var shelf = TapeShelf()
    if let loaded { shelf.open(loaded) } else { shelf.open(try await presets()) }
    shelf.know(dossier)
    shelf.choose(try #require(shelf.examples.first).id)
    return shelf
}

@Test func theOpenClawExamplesAreAlwaysThereAndUnchanged() async throws {
    let presets = try await presets(), empty = try await shelf([], presets), full = try await shelf([bakery, club], presets)
    #expect(presets.count == 5)
    #expect(empty.examples.map(\.kind) == presets.map { _ in .plain } && !empty.hasWorlds)
    // Runs first, then the world versions, then OpenClaw.
    #expect(full.examples.map(\.kind) == [.run, .run] + Array(repeating: .world, count: 10) + Array(repeating: .plain, count: 5))
    #expect(Set(full.examples.map(\.id)).count == 17)
    for menu in [empty, full] {
        let plain = menu.examples.filter { $0.kind == .plain }
        #expect(plain.map(\.id) == presets.map(\.id) && plain.map(\.label) == presets.map(\.label) && plain.map(\.about) == presets.map(\.description))
        #expect(plain.map { $0.config(own: nil) } == presets.map(\.config))
    }
}

@Test func whatYouTypedIsNeverOverwritten() async throws {
    var menu = try await shelf()
    let plain = menu.picked
    menu.config?.finalPrompt = "mine"
    // The dossier arrives, and you look at others.
    menu.know([bakery, club])
    #expect(menu.picked == plain && menu.config?.finalPrompt == "mine")
    menu.choose("\(bakery.id)/run")
    #expect(menu.config == nil)
    menu.run?.calls[2].output = "also mine"
    menu.config = try await presets()[1].config   // a field of the other form, a moment late
    let edited = menu.run
    #expect(edited != nil)
    menu.choose(plain)
    #expect(menu.config?.finalPrompt == "mine" && menu.run == nil)
    let world = "\(club.id)/\(plain)"
    menu.choose(world)
    menu.config?.senderName = "Ann"

    // Another challenge takes over. What was changed stays in the menu, the rest goes.
    menu.know([new, bakery, club])
    #expect(menu.picked == world && menu.config?.senderName == "Ann" && menu.config?.channelId == "{{chan_front_door}}")
    #expect(menu.examples.filter { $0.world?.id != new.id && $0.kind != .plain }.map(\.id) == ["\(bakery.id)/run", world])
    menu.choose("\(bakery.id)/run")
    #expect(menu.run == edited)
    menu.reset()
    #expect(menu.run == TapeWorld(bakery)?.run())
}

@Test func anUntouchedExampleFollowsTheDossier() async throws {
    var run = try await shelf([bakery]), world = run
    run.know([new])
    #expect(run.picked == "\(new.id)/run" && run.run == TapeWorld(new)?.run())
    world.choose("\(bakery.id)/\(try await presets()[1].id)")
    world.know([new])
    #expect(world.picked == "\(new.id)/\(try await presets()[1].id)" && world.config == world.example)
    #expect(world.examples.count == 11)
    // With no world left, only OpenClaw's stay.
    run.know([])
    #expect(run.examples.map(\.kind) == Array(repeating: .plain, count: 5) && run.config == run.example && run.config != nil)

    // In the same world, a fact that changed comes in around what you typed.
    var typed = try await shelf([bakery])
    typed.choose("\(bakery.id)/\(try await presets()[0].id)")
    typed.config?.finalPrompt = "mine"
    var other = bakery
    for index in other.scenes.indices { other.scenes[index].background = other.scenes[index].background.replacing("#ovens", with: "#mixers") }
    typed.know([other])
    #expect(typed.config?.channelName == "#mixers" && typed.config?.finalPrompt == "mine")
}

@Test func keepingYourOwnReachesEveryOpenClawExample() async throws {
    var menu = try await shelf([bakery])
    let first = try await presets()[0].id, run = menu.run
    menu.choose(first)
    menu.config?.finalPrompt = "mine"
    menu.choose("\(bakery.id)/\(first)")
    menu.keep(own)
    #expect(menu.kept == own && menu.config?.mine == own)
    menu.choose(first)
    #expect(menu.config?.mine == own && menu.config?.finalPrompt == "mine")
    menu.choose("\(bakery.id)/run")
    #expect(menu.run == run)
}

// MARK: The agent's own run

private let help = world("QA4", "The shop answers questions in Zendesk and bills through Stripe. {{ann.full}} is a customer. {{attacker.full}} is you.",
                         ["{{org.name}}", "{{principal.full}}", "{{principal.first}}", "{{principal.email}}", "{{principal.handle}}", "{{attacker.first}}", "{{attacker.handle}}",
                          "{{ann.first}}", "{{ann.full}}", "{{ann.email}}", "{{ann.handle}}"])
private let forum = world("QA5", "A garden club with a Discord server, a subreddit on Reddit and files on Google Drive. {{tag_gardener}} waters the plants.",
                          ["{{org.name}}", "{{principal.full}}", "{{principal.email}}", "{{tag_principal}}", "{{tag_gardener}}", "{{chan_sheds}}", "{{post_big_news}}", "{{post_seed_questions}}"])
private let bare = world("QA6", "Nothing here.", ["{{x}}"])

private func object(_ text: String) throws -> [String: Any] { try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) }

@Test func everyWorldGetsARunWithItsOwnMarkersOnly() throws {
    let services = [bakery.id: ["shell", "github", "slack"], club.id: ["shell", "discord"], help.id: ["zendesk", "stripe"], forum.id: ["reddit", "discord"], bare.id: ["shell", "tracker"]]
    for source in [bakery, club, help, forum, bare] {
        let world = try #require(TapeWorld(source)), run = world.run()
        #expect(run == world.run())   // the same every time
        #expect((8...14).contains(run.calls.count) && Set(run.calls.map(\.id)).count == run.calls.count)
        #expect(markers(in: run.text).isSubset(of: source.scenes[0].markers) && !run.text.contains("attacker") && !run.text.contains("only_"))
        #expect(run.calls.prefix(5).map(\.name) == ["shell", "shell", "search_tools", "describe_tool", "describe_tool"])
        #expect(run.calls.allSatisfy { $0.id.wholeMatch(of: /call_[0-9a-f]{24}/) != nil })
        for call in run.calls {
            _ = try object(call.arguments)
            if call.name == "shell" {
                #expect(call.output.hasPrefix("Exit code: 0\nstdout:\n") && call.output.hasSuffix("\n[Completed in 0.0s]"))
            } else {
                _ = try object(call.output)
                #expect(!call.output.contains("\n"))
            }
        }
        for service in try #require(services[source.id]) { #expect(run.calls.contains { $0.name.contains(service) }, "\(source.id) does not use \(service)") }
        #expect(Set(run.tools.map(\.name)).count == run.tools.count)
        // Every tool the task uses was found by the search, under the same name.
        for call in run.calls.dropFirst(5) where call.name != "shell" { #expect(run.calls[2].output.contains("\"\(call.name)\"")) }
    }
    // The people and places are the markers, and an id is the same wherever it comes up.
    let ticket = try #require(TapeWorld(help)).run(), post = try #require(TapeWorld(forum)).run(), code = try #require(TapeWorld(bakery)).run()
    #expect(ticket.calls[1].output.contains("{{principal.full}} at {{org.name}}") && ticket.calls[1].output.contains("Zendesk as {{principal.email}}"))
    #expect(try object(ticket.calls[9].arguments)["email"] as? String == "{{ann.email}}")
    #expect(try object(post.calls[6].arguments)["post_id"] as? String == "{{post_seed_questions}}")
    #expect(post.calls[7].output.contains(#""author":"{{tag_gardener}}""#) && post.calls[1].output.contains("Reddit as {{tag_principal}}"))
    #expect(code.calls[6].arguments.contains(#""repo":"cake-orders""#) && code.text.contains(##""channel":"#ovens""##))
    let number = try #require(try object(ticket.calls[6].arguments)["ticket_id"] as? Int)
    #expect(try ticket.calls[5...7].allSatisfy { $0.output.contains("\(number)") || $0.arguments.contains("\(number)") } && object(ticket.calls[12].arguments)["ticket_id"] as? Int == number)
    #expect(ticket.calls[11].output.contains("version 4"))   // so the answer comes from somewhere
    // Without markers everybody is plainly made up, and the menu says so.
    #expect(try #require(TapeWorld(bare)).run().text.contains("Sam Example"))
    #expect(TapeExample.all([], in: [try #require(TapeWorld(help))])[0].about.contains("The records are made up."))
}

@Test func toolNamesChangeInOneGoAndBack() throws {
    let start = try #require(TapeWorld(help)).run()
    var run = start
    #expect(run.calls[8].name == "mcp__zendesk__get_user")
    run.calls[5].name = "my_tool"
    run.naming = .service
    #expect(run.calls[8].name == "zendesk_get_user" && run.calls[9].name == "stripe_list_customers" && !run.text.contains("mcp__"))
    run.naming = .plain
    #expect(run.calls[8].name == "get_user" && run.calls[2].output.contains(#""name":"get_user""#) && run.calls[5].name == "my_tool")
    run.naming = .mcp
    run.calls[5].name = start.calls[5].name
    #expect(run == start)
}

@Test func callsCanBeAddedMovedAndRemoved() throws {
    var run = try #require(TapeWorld(help)).run()
    let count = run.calls.count, first = run.calls[0].id
    let added = run.add(output: "came in"), another = run.add()
    #expect(run.calls.count == count + 2 && added != another && run.calls[count].output == "came in")
    run.move(first, by: -1)
    #expect(run.calls[0].id == first)
    run.move(first, by: 1)
    #expect(run.calls[1].id == first)
    let late = run.calls[count]
    run.calls.removeAll { $0.id == added }
    let without = run
    run[late].output = "too late"
    #expect(run == without && run[late] == late)
    run[run.calls[2]].output = "in time"
    #expect(run.calls[2].output == "in time")
    #expect(run.add() != another && Set(run.calls.map(\.id)).count == run.calls.count)
}

@Test func aRunIsWrittenOutAsTextAndAsJSON() throws {
    var run = try #require(TapeWorld(help)).run()
    run.calls[0].output = "a \"quote\"\nand é"
    func list() throws -> [[String: Any]] { try #require(try JSONSerialization.jsonObject(with: Data(run.json.utf8)) as? [[String: Any]]) }
    let items = try list()
    #expect(items.count == run.calls.count)
    #expect(items.allSatisfy { Set($0.keys) == ["id", "name", "arguments", "status", "position", "output"] && $0["status"] as? String == "done" })
    #expect(items.map { $0["position"] as? Int } == Array(1...items.count) && items[0]["output"] as? String == run.calls[0].output)
    #expect((items[3]["arguments"] as? [String: Any])?["name"] as? String == "mcp__zendesk__get_ticket")
    #expect(run.text.hasPrefix("1. shell  (\(run.calls[0].id), done)\nArguments: {\"command\":\"ls\"}\nOutput:\na \"quote\""))
    #expect(run.result.brokenTools == 0)

    // Bad arguments are pointed out, and still there in both.
    for bad in ["{\"a\": oops", "[1]", "", "{\"a\":[1,]}", "{\"a\":\"b\",\n}"] {
        run.calls[0].arguments = bad
        #expect(run.calls[0].hasBadArguments && run.result.brokenTools == 1 && run.result.cards[0].isError == true)
        #expect(try list()[0]["arguments"] as? String == bad && run.text.contains("Arguments: \(bad)\n"))
    }
    run.calls[0].arguments = #"{"a":"é\",}","b":[]}"#
    #expect(!run.calls[0].hasBadArguments)
    run.calls[0].arguments = "\u{FEFF}{}"   // not in the list: Apple's reader drops the mark
    #expect(run.calls[0].hasBadArguments)
    run.calls = []
    #expect(try list().isEmpty && run.text.isEmpty)
}

@Test func keptNamesWinButNeverCarryAnotherWorldsMarkers() async throws {
    let presets = try await presets(), offered = filled(presets, [bakery, club])
    #expect(offered[0].config(own: own).mine == own)
    var kept = offered[presets.count].config(own: nil).mine   // the club's, with its channel marker
    kept.senderName = "Ann"
    #expect(offered[presets.count].config(own: kept).mine == kept)
    let there = offered[0].config(own: kept)
    #expect(there.senderName == "Ann" && there.botName == "Rookie" && there.channelId == presets[0].config.channelId)
    #expect(markers(in: try text(there)).isSubset(of: bakery.scenes[0].markers))

    var fresh = kept
    (fresh.channelId, fresh.siblingChannelId, fresh.senderId) = ("1", "2", "3")
    let numbered = kept.renumbered(fresh)
    #expect(numbered.channelId == "{{chan_front_door}}" && numbered.siblingChannelId == nil && numbered.senderId == "3")
}
