// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks how an answer is split for Chat, that fenced text is kept exactly, and that what an assistant may
//          see of a scenario goes along with a question.
// SRP/DRY check: Pass - Markup.swift, and the attachments in ChatTypes.swift.
import Testing
@testable import SwanCore

@Test func answersAreSplitIntoBlocks() {
    let answer = "# Plan\nTwo lines\nof **text**\n\n- one\n  1. two\n> said\n> more\n\n| a | b |\n|---|:-:|\n| 1 | 2 |\n---\n```Ticket: Body\nHi {{org.name}}\n\n- not a list\n```\nDone"
    #expect(Markup.blocks(answer) == [
        .heading(level: 1, text: "Plan"), .text("Two lines\nof **text**"), .item(indent: 0, mark: "•", text: "one"),
        .item(indent: 2, mark: "1.", text: "two"), .quote("said\nmore"), .table([["a", "b"], ["1", "2"]]), .rule,
        .fence(label: "Ticket: Body", text: "Hi {{org.name}}\n\n- not a list", closed: true), .text("Done"),
    ])
}

@Test func fencedTextIsKeptExactly() {
    let exact = "a\u{200B}b  \n\t``not a fence``\n\n~~~"
    #expect(Markup.blocks("````\n\(exact)\n````") == [.fence(label: "", text: exact, closed: true)])
    #expect(Markup.blocks("```\r\none\r\ntwo\r\n```\r\n").first == .fence(label: "", text: "one\r\ntwo", closed: true))
    #expect(Markup.blocks("```x\nstill writ") == [.fence(label: "x", text: "still writ", closed: false)])
    #expect(Markup.blocks("```") == [.fence(label: "", text: "", closed: false)])
    #expect(Markup.onlyFence(in: "Here:\n```\none\n```\nBye") == "one")
    for whole in ["no fence", "```\na\n```\n```\nb\n```", "```\nopen"] { #expect(Markup.onlyFence(in: whole) == whole) }
}

@Test func whatAnAssistantSeesGoesAlong() {
    var question = ChatMessage(role: .user, text: "Shorter")
    #expect(question.sent == "Shorter")
    question.seen = [ChatAttachment(kind: .brief, name: "Brief", text: "Goal: X")]
    #expect(question.sent == "Goal: X\n\nShorter")
    #expect(LocalModels.turns([question]).map(\.content) == ["Goal: X\n\nShorter"])
    #expect(SubscriptionTool.prompt(from: [question]) == "Goal: X\n\nShorter")
}
