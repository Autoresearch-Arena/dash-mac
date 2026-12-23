// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Checks that somebody's own names and numbers go into a Tape example's fields and mentions and nowhere else,
//          that text typed since is left alone, and that they survive saving.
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
