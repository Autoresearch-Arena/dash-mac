// Author: Claude Fable 5.2 Low, later Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Chat through a subscription you already pay for, by asking the maker's own command-line tool (Codex,
//          Claude Code or Gemini) that is installed and signed in on this Mac. The app never sees or stores the
//          sign-in. Each question is one run of the tool, in an empty folder, with the tool told to look only:
//          Claude gets no tools at all, Codex runs read-only, Gemini runs in its plan mode. The whole chat so far
//          is sent each time, because a run remembers nothing.
// SRP/DRY check: Pass - starting a program is Command.swift; servers on your own machines are LocalModels.swift;
//          OpenCode is OpenCodeClient.swift.
import Foundation

public struct SubscriptionTool: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case codex, claude, gemini

        /// The name in the model list.
        public var title: String {
            switch self {
            case .codex: "Codex"
            case .claude: "Claude Code"
            case .gemini: "Gemini"
            }
        }
        /// Whose subscription it uses.
        var maker: String {
            switch self {
            case .codex: "your ChatGPT sign-in"
            case .claude: "your Claude sign-in"
            case .gemini: "your Google sign-in"
            }
        }
    }

    public let kind: Kind
    public let program: URL

    /// Where these tools are usually installed. An app started from the Dock does not get the Terminal's own list.
    public static var usualFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(filePath: $0) }
            + [".local/bin", ".npm-global/bin", ".bun/bin", ".volta/bin"].map { home.appending(path: $0) }
    }

    /// What a tool gets as its list of folders. They are scripts that look for their own helpers, which an app from the Dock would not find.
    static var path: String { (usualFolders.map(\.path) + [ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":") }

    /// The tools found on this Mac. Looking does not start any of them.
    public static func installed(in folders: [URL] = usualFolders) -> [SubscriptionTool] {
        Kind.allCases.compactMap { kind in
            folders.map { $0.appending(path: kind.rawValue) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
                .map { SubscriptionTool(kind: kind, program: $0) }
        }
    }

    /// One entry in the model list. The tool picks its own model, the one your subscription is set to.
    public var choice: ModelChoice {
        ModelChoice(route: .tool(kind.rawValue), model: "default", name: "\(kind.title), your subscription",
                    source: "Through \(kind.maker)", costsMoney: false)
    }

    public static func tool(for choice: ModelChoice, in folders: [URL] = usualFolders) throws -> SubscriptionTool {
        guard case .tool(let name) = choice.route, let kind = Kind(rawValue: name) else { throw EngineError(message: "That is not a subscription tool.") }
        guard let found = installed(in: folders).first(where: { $0.kind == kind }) else {
            throw EngineError(message: "\(kind.title)'s command-line tool is no longer installed on this Mac.")
        }
        return found
    }

    /// The whole chat as one text, because each run starts from nothing. A single question goes as it is. Pictures are
    /// only named, unless this text is for someone who gets them as well, and then a single question needs no names.
    public static func prompt(from messages: [ChatMessage], besidePictures: Bool = false) -> String {
        let said = messages.filter { !$0.isBlank }
        func words(_ message: ChatMessage) -> String {
            ([message.sent].filter { !$0.isEmpty } + (message.pictures ?? []).map(\.standIn)).joined(separator: "\n\n")
        }
        if said.count == 1, said[0].role == .user { return besidePictures ? said[0].sent : words(said[0]) }
        let story = said.map { "\($0.role == .user ? "User" : "Assistant"):\n\(words($0))" }.joined(separator: "\n\n")
        return "This is a conversation so far. Write the assistant's next reply to the last user message, and nothing else.\n\n\(story)"
    }

    /// What the tool is started with, and whether the prompt goes in as text to read rather than as an argument.
    /// `answer` is a file Codex writes its last message to; the other two print it.
    func start(prompt: String, folder: URL, answer: URL) -> (arguments: [String], reads: Bool) {
        switch kind {
        case .codex:
            (["exec", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral", "--color", "never",
              "--cd", folder.path, "--output-last-message", answer.path, "-"], true)
        case .claude:
            (["--print", "--tools", "", "--strict-mcp-config", "--no-session-persistence", "--output-format", "text",
              "--system-prompt", "You are a helpful assistant in a plain chat. You have no tools here."], true)
        case .gemini:
            (["--approval-mode", "plan", "--skip-trust", "--output-format", "text", "--prompt", prompt], false)
        }
    }

    /// One answer. Stops the tool if the task is cancelled.
    public func ask(_ messages: [ChatMessage], minutes: Double = 10) async throws -> String {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "swan-singer-chat-\(UUID().uuidString)")
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        let work = folder.appending(path: "empty")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        let answer = folder.appending(path: "answer.txt")
        let prompt = Self.prompt(from: messages)
        let start = start(prompt: prompt, folder: work, answer: answer)
        let result = try await Command.run(program, start.arguments, seconds: minutes * 60, input: start.reads ? Data(prompt.utf8) : nil,
                                           folder: work, apart: true, more: ["PATH": Self.path, "NO_COLOR": "1"])
        let written = (try? String(contentsOf: answer, encoding: .utf8)) ?? ""
        let text = (written.isEmpty ? result.text : written).trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.succeeded, !text.isEmpty else {
            let said = String(decoding: result.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = said.isEmpty ? result.text.trimmingCharacters(in: .whitespacesAndNewlines) : said
            throw EngineError(message: "\(kind.title) did not answer. \(reason.isEmpty ? "It said nothing. Open it in Terminal once to check that you are signed in." : String(reason.suffix(600)))")
        }
        return text
    }
}
