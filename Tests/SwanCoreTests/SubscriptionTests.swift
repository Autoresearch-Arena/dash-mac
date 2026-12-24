// Author: Claude Fable 5.2 Low
// Date: 24-December-2026
// PURPOSE: Checks chatting through a subscription's command-line tool, using small stand-in programs written for
//          the test. No real tool, account or model is ever started.
// SRP/DRY check: Pass - only SubscriptionTools.swift is under test.
import Foundation
import Testing
@testable import SwanCore

/// A folder holding stand-ins for the three tools. Each one records how it was started.
private func standIns() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "swan-standins-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let scripts = [
        // Codex writes its last message to the file named after --output-last-message and chatters elsewhere.
        "codex": "#!/bin/sh\nwhile [ $# -gt 1 ]; do if [ \"$1\" = \"--output-last-message\" ]; then out=\"$2\"; fi; shift; done\necho progress noise >&2\nprintf 'codex heard: %s' \"$(cat)\" > \"$out\"\n",
        "claude": "#!/bin/sh\necho warming up >&2\nprintf 'claude heard: %s in %s' \"$(cat)\" \"$(basename \"$PWD\")\"\n",
        "gemini": "#!/bin/sh\nfor last; do :; done\nprintf 'gemini heard: %s' \"$last\"\n",
    ]
    for (name, body) in scripts {
        let file = folder.appending(path: name)
        try Data(body.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }
    return folder
}

@Test func subscriptionToolsAnswerThroughStandIns() async throws {
    let folder = try standIns()
    defer { try? FileManager.default.removeItem(at: folder) }
    let tools = SubscriptionTool.installed(in: [folder])
    #expect(tools.map(\.kind) == [.codex, .claude, .gemini])
    #expect(SubscriptionTool.installed(in: [folder.appending(path: "nothing-here")]).isEmpty)
    let question = [ChatMessage(role: .user, text: "Hello \"there\"; $(date)")]
    for tool in tools {
        // The words arrive exactly as typed: nothing in them is run, and the tool's own chatter is left out.
        #expect(try await tool.ask(question) == "\(tool.kind.rawValue) heard: Hello \"there\"; $(date)" + (tool.kind == .claude ? " in empty" : ""))
        #expect(try SubscriptionTool.tool(for: tool.choice, in: [folder]) == tool)
        #expect(tool.choice.id == "tool|\(tool.kind.rawValue)|default" && !tool.choice.costsMoney)
    }
    #expect(throws: EngineError.self) { try SubscriptionTool.tool(for: tools[0].choice, in: []) }
}

@Test func subscriptionToolsLookOnlyAndSayWhyTheyFailed() async throws {
    let folder = try standIns()
    defer { try? FileManager.default.removeItem(at: folder) }
    let (work, answer) = (URL(filePath: "/tmp/w"), URL(filePath: "/tmp/a"))
    func start(_ kind: SubscriptionTool.Kind) -> [String] {
        SubscriptionTool(kind: kind, program: folder.appending(path: kind.rawValue)).start(prompt: "hi", folder: work, answer: answer).arguments
    }
    #expect(start(.codex).contains("read-only") && !start(.codex).contains { $0.contains("danger") || $0.contains("workspace-write") })
    #expect(zip(start(.claude), start(.claude).dropFirst()).contains { $0 == "--tools" && $1 == "" })
    #expect(zip(start(.gemini), start(.gemini).dropFirst()).contains { $0 == "--approval-mode" && $1 == "plan" } && !start(.gemini).contains("--yolo"))

    // A whole chat goes as one text; a single question goes as it is.
    let chat = [ChatMessage(role: .user, text: "One"), ChatMessage(role: .assistant, text: "Two"), ChatMessage(role: .user, text: "Three")]
    let story = SubscriptionTool.prompt(from: chat)
    #expect(story.contains("User:\nOne\n\nAssistant:\nTwo\n\nUser:\nThree") && SubscriptionTool.prompt(from: [chat[0]]) == "One")

    // A tool that is not signed in says so in its own words, and those reach the person.
    let broken = folder.appending(path: "claude")
    try Data("#!/bin/sh\necho 'Please sign in first' >&2\nexit 1\n".utf8).write(to: broken)
    let failure = await #expect(throws: EngineError.self) { try await SubscriptionTool(kind: .claude, program: broken).ask(chat) }
    #expect(failure?.message.contains("Please sign in first") == true)
}
