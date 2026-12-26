// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks connecting an assistant: what each one's command is given, what is made of its answers, and that taking
//          our entry out of OpenCode's settings leaves every other byte alone. Uses small stand-in programs and made-up
//          settings in folders of their own; no real assistant is started and no real settings are read.
// SRP/DRY check: Pass - AssistantClients and SettingsText only.
import Foundation
import Testing
@testable import SwanCore

private let path = ["mcp", "servers", "swan-singer"]
private func without(_ text: String) throws -> String { String(decoding: try SettingsText.removing(path, from: Data(text.utf8)), as: UTF8.self) }

private func folder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "swan clients \(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}
private func program(_ name: String, _ body: String, in folder: URL) throws -> URL {
    let file = folder.appending(path: name)
    try Data("#!/bin/sh\n\(body)\n".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    return file
}

// MARK: The text of a settings file

@Test func ourEntryLeavesAndEveryOtherByteStays() throws {
    let ours = #""swan-singer": { "type": "local", /* a } brace */ "command": ["/A B/Swan, \"x\"}", "--assistant",], }"#
    func file(_ entries: String) -> String {
        "// top, with a \" and a {\n{\n\t\"theme\": \"é e\u{301} 🦢 \\\" // no comment\", // yes\n\t\"mcp\": {\n\t\t\"servers\": {\n\(entries)\t\t},\n\t},\n\t/* \"swan-singer\": {} */\n\t\"url\": \"http://x/*y\",\n}\n// end"
    }
    func check(_ before: String, _ after: String, _ line: Int = #line) throws {
        #expect(try without(before).utf8.elementsEqual(after.utf8), "line \(line)")
        #expect(try without(after).utf8.elementsEqual(after.utf8), "line \(line)")   // and nothing the second time
    }
    let (a, b) = ("\t\t\t// about a\n\t\t\t\"a\": {\"n\": -1.5e3}", "\t\t\t\"b\": [1, true, null, {\"swan-singer\": 1}]")
    // First, middle, last with and without a comma after it, and the only one.
    try check(file("\t\t\t\(ours),\n\(a),\n\(b)\n"), file("\(a),\n\(b)\n"))
    try check(file("\(a),\n\t\t\t\(ours),\n\(b)\n"), file("\(a),\n\(b)\n"))
    try check(file("\(a),\n\(b),\n\t\t\t\(ours),\n"), file("\(a),\n\(b),\n"))
    try check(file("\(a),\n\(b), // about b\n\t\t\t\(ours)\n"), file("\(a),\n\(b) // about b\n"))
    try check(file("\t\t\t\(ours)\n"), file(""))
    try check(file("\t\t\t\(ours),\n"), file(""))
    // Missing altogether, or with nowhere to be.
    for text in [file("\(a)\n"), file(""), "{}", "", "{\"mcp\": {}}", "{\"mcp\": [\"swan-singer\"]}", "{\"swan-singer\": 1}"] { try check(text, text) }

    // On one line, as line ends from Windows, written by hand with the commas in front, and behind a byte order mark.
    func short(_ entries: String) -> String { "{\"mcp\":{\"servers\":{\(entries)}}}" }
    try check(short("\"a\": 1, \(ours), \"b\": 2"), short("\"a\": 1, \"b\": 2"))
    try check(short("\(ours), \"b\": 2"), short(" \"b\": 2"))
    try check(short("\"a\": 1, \(ours)"), short("\"a\": 1"))
    try check(short(ours), short(""))
    try check(short("\r\n  \"a\": 1,\r\n  \(ours)\r\n"), short("\r\n  \"a\": 1\r\n"))
    try check(short("\n    \"a\": 1\n  , \(ours)\n  , \"b\": 2\n"), short("\n    \"a\": 1\n  ,\n  , \"b\": 2\n").replacing("  ,\n  ,", with: "  ,"))
    try check("\u{FEFF}" + short("\"a\": 1,\n\(ours)"), "\u{FEFF}" + short("\"a\": 1\n"))
    // Comments right beside it stay, and the name may be written with an escape.
    try check(short("\n  // before\n  \(ours) /* between */, // after\n  \"b\": 2\n"), short("\n  // before\n  /* between */ // after\n  \"b\": 2\n"))
    try check(short("\"swan\\u002dsinger\": 1, \"b\": 2"), short(" \"b\": 2"))
}

@Test func settingsThatAreNotAsExpectedAreRefused() {
    for text in [#"{"mcp":{"servers":{"swan-singer":{}}}"#, "[]", "nonsense", #"{"mcp":{"servers":{"swan-singer":{} "b":1}}}"#, #"{"mcp":{"servers":{"swan-singer":1,,}}}"#,
                 #"{mcp:{servers:{"swan-singer":1}}}"#, #"{"mcp":{"servers":{"swan-singer":1}}} /* open"#, #"{"mcp":{"servers":{"swan-singer":"open}}}"#] {
        #expect(throws: (any Error).self, "\(text)") { try without(text) }
    }
}

// MARK: The assistants

@Test func eachAssistantIsToldItsOwnWay() throws {
    for kind in AssistantClient.Kind.allCases {
        let adding = AssistantClient.adding(kind, program: "/A B/Swan")
        #expect(adding.contains("/A B/Swan") && adding.contains("swan-singer") && adding.last == "--assistant")
        #expect(AssistantClient.removing(kind)?.last == (kind == .opencode ? nil : "swan-singer"))
    }
    #expect(AssistantClient.adding(.opencode, program: "x").contains("--global"))
    // Connecting to OpenCode does not make it a subscription to chat through.
    #expect(!SubscriptionTool.Kind.allCases.map(\.rawValue).contains("opencode"))

    let place = try folder()
    defer { try? FileManager.default.removeItem(at: place) }
    _ = try (program("opencode", "", in: place), program("codex", "", in: place))
    #expect(AssistantClient.installed(in: [place]).map(\.kind) == [.codex, .opencode])
    #expect(AssistantClient.installed(in: []).isEmpty)
}

/// The three with a command for everything. The stand-in keeps the program it was given in a file.
@Test(arguments: [AssistantClient.Kind.claude, .codex, .gemini]) func anAssistantIsConnectedAndLetGo(_ kind: AssistantClient.Kind) async throws {
    let place = try folder()
    defer { try? FileManager.default.removeItem(at: place) }
    let app = try program("Swan Singer", "", in: place), kept = place.appending(path: "kept").path
    // As the real ones answered on 26 December 2026.
    let said = switch kind {
    case .claude: #"printf 'swan-singer:\n  Scope: User config\n  Type: stdio\n  Command: %s\n  Args: --assistant\n' "$(cat "$KEPT")""#
    case .codex: #"printf 'swan-singer\n  enabled: true\n  transport: stdio\n  command: %s\n  args: --assistant\n' "$(cat "$KEPT")""#
    default: #"printf 'Configured MCP servers:\n\n○ other: x (stdio) - Disabled\n○ swan-singer: %s --assistant (stdio) - Disabled\n' "$(cat "$KEPT")""#
    }
    let tool = try program(kind.rawValue, """
        case "$2" in
        add) [ -f "$KEPT" ] && { echo 'already there'; exit 1; }; for word; do case "$word" in /*) printf %s "$word" > "$KEPT";; esac; done;;
        remove) [ -f "$KEPT" ] || { echo 'no such server'; exit 1; }; rm "$KEPT";;
        *) [ -f "$KEPT" ] || { echo 'No MCP servers configured.'; exit \(kind == .gemini ? 0 : 1); }; \(said);;
        esac
        """, in: place)
    let client = AssistantClient(kind: kind, program: tool), around = ["KEPT": kept]
    #expect(await client.state(environment: around) == .off)
    try await client.connect(to: app, environment: around)
    #expect(await client.state(environment: around) == .on)
    #expect(try String(contentsOfFile: kept, encoding: .utf8) == app.path(percentEncoded: false))
    // The copy it leads to is gone: that is no connection, and connecting again replaces it.
    let moved = place.appending(path: "Swan Singer 2")
    try FileManager.default.moveItem(at: app, to: moved)
    #expect(await client.state(environment: around) == .moved)
    try await client.connect(to: moved, environment: around)
    #expect(await client.state(environment: around) == .on)
    try await client.disconnect(environment: around)
    #expect(await client.state(environment: around) == .off)
    let failure = await #expect(throws: EngineError.self) { try await client.disconnect(environment: around) }
    #expect(failure?.message.contains("no such server") == true)
}

@Test func aConnectionSwitchedOffInCodexIsNoConnection() async throws {
    let place = try folder()
    defer { try? FileManager.default.removeItem(at: place) }
    let tool = try program("codex", "echo 'swan-singer (disabled)'", in: place)   // as Codex 0.164.0 answered
    #expect(await AssistantClient(kind: .codex, program: tool).state() == .off)
}

@Test func openCodeIsConnectedAndLetGoWithoutLosingAnything() async throws {
    let place = try folder(), files = FileManager.default
    defer { try? files.removeItem(at: place) }
    let app = try program("Swan Singer", "", in: place), settings = place.appending(path: "config/opencode/opencode.jsonc"), real = place.appending(path: "kept elsewhere.jsonc")
    try files.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
    // The stand-in adds the entry the way OpenCode 2.5.1 does. There is no command to remove it.
    let tool = try program("opencode", """
        [ "$1 $2 $3 $4 $5" = "mcp add --global swan-singer --" ] || exit 1
        awk -v app="$6" '{ print } /"servers"/ { printf "      \\"swan-singer\\": { \\"type\\": \\"local\\", \\"command\\": [\\"%s\\", \\"--assistant\\"] },\\n", app }' "$XDG_CONFIG_HOME/opencode/opencode.jsonc" > "$KEPT" && cat "$KEPT" > "$XDG_CONFIG_HOME/opencode/opencode.jsonc"
        """, in: place)
    let client = AssistantClient(kind: .opencode, program: tool)
    let around = ["XDG_CONFIG_HOME": place.appending(path: "config").path, "OPENCODE_CONFIG_DIR": "", "KEPT": place.appending(path: "scrap").path]
    let before = "{\n  // mine\n  \"mcp\": {\n    \"servers\": {\n      \"other\": { \"environment\": { \"KEY\": \"made-up\" } }, // note\n    },\n  },\n}\n"
    try Data(before.utf8).write(to: real)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path)
    try files.createSymbolicLink(at: settings, withDestinationURL: real)

    #expect(await client.state(environment: around) == .off)
    try await client.connect(to: app, environment: around)
    #expect(await client.state(environment: around) == .on)
    try await client.connect(to: app, environment: around)   // twice is still one entry
    #expect(try String(contentsOf: real, encoding: .utf8).components(separatedBy: "swan-singer").count == 2)
    let moved = place.appending(path: "Swan Singer 2")
    try files.moveItem(at: app, to: moved)
    #expect(await client.state(environment: around) == .moved)
    try await client.connect(to: moved, environment: around)
    #expect(await client.state(environment: around) == .on)
    try await client.disconnect(environment: around)
    #expect(await client.state(environment: around) == .off)
    #expect(try Data(contentsOf: real) == Data(before.utf8))
    #expect(try files.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int == 0o600)
    #expect(try files.destinationOfSymbolicLink(atPath: settings.path) == real.path)

    // The older place for an entry, in the other file as well, and one that is switched off.
    let plain = settings.deletingPathExtension().appendingPathExtension("json")
    try Data(#"{"mcp":{"swan-singer":{"command":["\#(moved.path(percentEncoded: false))","--assistant"],"enabled":true},"b":{}}}"#.utf8).write(to: plain)
    #expect(await client.state(environment: around) == .on)
    try await client.disconnect(environment: around)
    #expect(try String(contentsOf: plain, encoding: .utf8) == #"{"mcp":{"b":{}}}"#)
    try Data(#"{"mcp":{"servers":{"swan-singer":{"command":["\#(moved.path(percentEncoded: false))"],"disabled":true}}}}"#.utf8).write(to: plain)
    #expect(await client.state(environment: around) == .off)

    // One file that is broken: neither is touched, nothing is started, and what is in it is not repeated.
    let broken = Data(#"{"key":"made-up-secret","mcp":{"servers":{"swan-singer":{}}"#.utf8)
    try broken.write(to: plain)
    for change in [{ try await client.disconnect(environment: around) }, { try await client.connect(to: moved, environment: around) }] {
        let failure = await #expect(throws: EngineError.self) { try await change() }
        #expect(failure?.message.contains("nothing was changed") == true && failure?.message.contains("made-up-secret") == false)
    }
    #expect(try Data(contentsOf: plain) == broken && Data(contentsOf: real) == Data(before.utf8))
}

@Test func anOldOpenCodeSaysThatItIsTooOld() async throws {
    let place = try folder()
    defer { try? FileManager.default.removeItem(at: place) }
    let client = AssistantClient(kind: .opencode, program: try program("opencode", "echo 'Enter a name'", in: place))
    let failure = await #expect(throws: EngineError.self) {
        try await client.connect(to: place, environment: ["XDG_CONFIG_HOME": place.path(percentEncoded: false), "OPENCODE_CONFIG_DIR": ""])
    }
    #expect(failure?.message.contains("before version 2") == true)
}
