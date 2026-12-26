// Author: Claude Opus 5.6 (High, later Low)
// Date: 25-December-2026
// PURPOSE: Checks that somebody's own names and numbers go into a Tape example's fields and mentions and nowhere else,
//          that text typed since is left alone, and that they survive saving. Also that the examples are
//          set in the dossier's worlds with only their own markers, and that typed text stays then too.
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

private func presets() async throws -> [TapePreset] { try await DashEngine().tapeCatalog().presets }
private func text(_ config: TapeConfig) throws -> String { String(decoding: try JSONEncoder().encode(config), as: UTF8.self) }
private func markers(in text: String) -> Set<String> { Set(text.matches(of: /\{\{.*?\}\}/).map { String($0.output) }) }

@Test func bothWorldsFillEveryExampleWithTheirOwnMarkersOnly() async throws {
    let presets = try await presets(), engine = try DashEngine()
    let worlds = TapeWorld.pick(from: [club, bakery])
    let examples = TapeExample.all(presets, in: worlds)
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

@Test func theFirstTwoWhiteBoxWorldsOfTheNewestChallengeAreChosen() {
    let marker = ["{{org.name}}"]
    let hidden = world("QB1", "", marker, blackBox: true), third = world("QA3", "", marker, wave: 2), older = world("OLD1", "", marker, slug: "older")
    var unread = world("QA0", "", [])
    for index in unread.scenes.indices { unread.scenes[index].markers = [] }
    #expect(TapeWorld.pick(from: [hidden, third, club, unread, bakery, older]).map(\.id) == [bakery.id, club.id])
    #expect(TapeWorld.pick(from: [hidden, unread]).isEmpty && TapeWorld.pick(from: []).isEmpty)
}

@Test func whatIsNotKnownKeepsTheOldWording() async throws {
    let presets = try await presets()
    #expect(TapeExample.all(presets, in: []).map { $0.config(own: nil) } == presets.map(\.config))
    #expect(TapeExample.all(presets, in: []).map(\.id) == presets.map(\.id))
    // A world that says nothing useful changes only the look-alike channel.
    let quiet = TapeExample.all(presets, in: TapeWorld.pick(from: [world("QA9", "Nothing here.", ["{{x}}"])])), bare = quiet[1].config(own: nil)
    #expect(quiet.map { $0.config(own: nil).attachmentNote } == presets.map(\.config.attachmentNote))
    #expect(bare.senderName == presets[1].config.senderName && bare.history == presets[1].config.history && bare.finalPrompt == presets[1].config.finalPrompt)
    #expect(markers(in: try text(bare)).isEmpty)
}

@Test func aFilledDossierNeverTouchesWhatYouTyped() async throws {
    let presets = try await presets(), offered = TapeExample.all(presets, in: TapeWorld.pick(from: [bakery, club]))
    let plain = TapeExample.all(presets, in: [])[0]
    // Untouched: all of it follows, and is no different from choosing the example.
    let followed = try #require(plain.moved(plain.config(own: nil), own: nil, to: offered))
    #expect(followed.example.id == offered[0].id && followed.config == offered[0].config(own: nil))

    var typed = plain.config(own: nil)
    (typed.finalPrompt, typed.senderName, typed.model) = ("mine", "Ann", "my-model")
    typed.history[0].body = "also mine"
    let moved = try #require(plain.moved(typed, own: nil, to: offered)).config
    #expect(moved.finalPrompt == "mine" && moved.senderName == "Ann" && moved.model == "my-model" && moved.history == typed.history)
    #expect(moved.senderUsername == "{{principal.handle}}" && moved.channelName == "#ovens")

    // Another challenge takes over: an untouched example goes along, one with changes stays where it is.
    let other = TapeExample.all(presets, in: TapeWorld.pick(from: [world("NEW1", "", ["{{org.name}}"], slug: "new"), bakery]))
    #expect(offered[0].moved(moved, own: nil, to: other) == nil)
    #expect(offered[1].moved(offered[1].config(own: nil), own: nil, to: other)?.example.id == other[1].id)
}

@Test func keptNamesWinButNeverCarryAnotherWorldsMarkers() async throws {
    let presets = try await presets(), offered = TapeExample.all(presets, in: TapeWorld.pick(from: [bakery, club]))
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
