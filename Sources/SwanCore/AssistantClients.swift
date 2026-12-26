// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants that can be connected to Swan Singer: Claude Code, Codex, Gemini and OpenCode. Finds them on this
//          Mac, says whether each has the connection and whether that still leads to a program that exists, and adds it or
//          takes it out. Each one's own command does the work. Only OpenCode has no command to remove a connection, so there
//          our entry is taken out of its settings file. That file may hold keys: nothing in it is shown, copied or logged.
// SRP/DRY check: Pass - chatting through a subscription is SubscriptionTools; editing the text of a settings file is
//          SettingsText; starting a program is Command.
import Foundation

public struct AssistantClient: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case claude, codex, gemini, opencode

        public var title: String {
            switch self {
            case .claude: "Claude Code"
            case .codex: "Codex"
            case .gemini: "Gemini"
            case .opencode: "OpenCode"
            }
        }
        /// When a fresh connection starts to work. OpenCode watches its settings, also for sessions that are open.
        public var whenItWorks: String {
            self == .opencode ? "OpenCode can use it from your next message." : "Start a new \(title) session to use it."
        }
    }
    /// `moved` means the assistant has the connection, but to a copy of Swan Singer that is no longer there.
    public enum State: Sendable { case on, moved, off }

    public let kind: Kind
    public let program: URL
    static let connection = "swan-singer"

    /// The ones on this Mac. Looking does not start any of them.
    public static func installed(in folders: [URL] = usualFolders) -> [AssistantClient] {
        Kind.allCases.compactMap { kind in
            folders.map { $0.appending(path: kind.rawValue) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
                .map { AssistantClient(kind: kind, program: $0) }
        }
    }
    /// OpenCode's own installer has a folder of its own.
    public static var usualFolders: [URL] { SubscriptionTool.usualFolders + [FileManager.default.homeDirectoryForCurrentUser.appending(path: ".opencode/bin")] }

    // MARK: What each one is told

    /// What its own command needs to add the connection, for every folder you work in.
    static func adding(_ kind: Kind, program: String) -> [String] {
        switch kind {
        case .claude: ["mcp", "add", "--scope", "user", connection, "--", program, "--assistant"]
        case .codex: ["mcp", "add", connection, "--", program, "--assistant"]
        case .gemini: ["mcp", "add", "--scope", "user", connection, program, "--", "--assistant"]
        case .opencode: ["mcp", "add", "--global", connection, "--", program, "--assistant"]
        }
    }
    /// Nil for OpenCode, which has no such command.
    static func removing(_ kind: Kind) -> [String]? {
        switch kind {
        case .claude, .gemini: ["mcp", "remove", "--scope", "user", connection]
        case .codex: ["mcp", "remove", connection]
        case .opencode: nil
        }
    }

    // MARK: Looking, connecting, disconnecting

    public func state(environment: [String: String] = [:]) async -> State {
        // Read from its settings, because asking OpenCode itself starts its background service and everything connected to it.
        if kind == .opencode { return Self.openCodeState(environment) }
        guard let answer = try? await run(kind == .gemini ? ["mcp", "list"] : ["mcp", "get", Self.connection], environment),
              answer.succeeded, answer.text.contains(Self.connection),
              !answer.text.contains("\(Self.connection) (disabled)") else { return .off }   // Codex, when it was switched off in its settings
        // A wording this app does not know counts as connected: better than offering to connect what already works.
        guard let program = Self.program(in: answer.text) else { return .on }
        return Self.state(of: program)
    }

    /// `app` is Swan Singer's own program. An older connection, perhaps to a copy that has moved, is replaced.
    public func connect(to app: URL, environment: [String: String] = [:]) async throws {
        if let removing = Self.removing(kind) { _ = try? await run(removing, environment) } else { try Self.leaveOpenCode(environment) }
        try await change(Self.adding(kind, program: app.path(percentEncoded: false)), environment)
        // Older versions of OpenCode ask questions here instead, and end without having done anything.
        if kind == .opencode, Self.openCodeState(environment) == .off {
            throw EngineError(message: "OpenCode was asked to add the connection, but it is not in its settings for all folders. OpenCode before version 2 cannot do this; update it if yours is older.")
        }
    }

    public func disconnect(environment: [String: String] = [:]) async throws {
        if let removing = Self.removing(kind) { try await change(removing, environment) } else { try Self.leaveOpenCode(environment) }
    }

    private func change(_ arguments: [String], _ environment: [String: String]) async throws {
        let answer = try await run(arguments, environment)
        guard answer.succeeded else {
            throw EngineError(message: "\(kind.title) said: \(answer.text.trimmingCharacters(in: .whitespacesAndNewlines).suffix(300))")
        }
    }

    private func run(_ arguments: [String], _ environment: [String: String]) async throws -> Command.Result {
        try await Command.run(program, arguments, seconds: 40, more: ["PATH": SubscriptionTool.path, "NO_COLOR": "1"].merging(environment) { $1 })
    }

    /// The program in an answer: on a line of its own after "Command:" (Claude Code, Codex), or between the
    /// connection's name and the word that starts the helper (Gemini). The path may have spaces.
    static func program(in answer: String) -> String? {
        for line in answer.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.lowercased().hasPrefix("command:") { return line.dropFirst(8).trimmingCharacters(in: .whitespaces) }
            if let name = line.range(of: "\(connection): "), let end = line.range(of: " --assistant", range: name.upperBound..<line.endIndex) {
                return String(line[name.upperBound..<end.lowerBound])
            }
        }
        return nil
    }

    private static func state(of program: String) -> State { FileManager.default.isExecutableFile(atPath: program) ? .on : .moved }

    // MARK: OpenCode's settings

    /// Where version 2 keeps connections, and where version 1 did, which version 2 still reads.
    private static let places = [["mcp", "servers", connection], ["mcp", connection]]

    /// The settings for all folders, by OpenCode's own rules. It reads both files when both are there.
    static func openCodeFiles(_ environment: [String: String] = [:]) -> [URL] {
        let known = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        func folder(_ name: String) -> URL? { known[name].flatMap { $0.isEmpty ? nil : URL(filePath: $0) } }
        // Only a home that was asked for: the app's own follows the account, not a variable.
        let home = environment["HOME"].map { URL(filePath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser
        let place = folder("OPENCODE_CONFIG_DIR") ?? (folder("XDG_CONFIG_HOME") ?? home.appending(path: ".config")).appending(path: "opencode")
        return ["opencode.json", "opencode.jsonc"].map { place.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func openCodeState(_ environment: [String: String]) -> State {
        let entries = openCodeFiles(environment).flatMap { file -> [[String: Any]] in
            guard let data = try? Data(contentsOf: file), let values = try? SettingsText.values(data) else { return [] }
            return places.compactMap { place in place.reduce(values as Any?) { ($0 as? [String: Any])?[$1] } as? [String: Any] }
        }.filter { $0["disabled"] as? Bool != true && $0["enabled"] as? Bool != false }
        let states = entries.map { ($0["command"] as? [String])?.first.map(state(of:)) ?? .moved }
        return states.contains(.on) ? .on : states.isEmpty ? .off : .moved
    }

    /// Takes our entry out and leaves every other byte alone. Both files are worked out before either is written.
    private static func leaveOpenCode(_ environment: [String: String]) throws {
        let changed = try openCodeFiles(environment).compactMap { file -> (URL, Data)? in
            do {
                let data = try Data(contentsOf: file)
                let made = try places.reduce(data) { try SettingsText.removing($1, from: $0) }
                return made == data ? nil : (file.resolvingSymlinksInPath(), made)   // a link stays a link
            } catch {
                throw EngineError(message: "OpenCode's settings could not be read the way Swan Singer expects, so nothing was changed. The file is \(file.path(percentEncoded: false)); its entry for this app is called \(connection).")
            }
        }
        for (file, data) in changed {
            // The file may hold keys, so whoever could not read it before cannot afterwards.
            let rights = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions]
            try data.write(to: file, options: .atomic)
            if let rights { try FileManager.default.setAttributes([.posixPermissions: rights], ofItemAtPath: file.path) }
        }
    }
}
