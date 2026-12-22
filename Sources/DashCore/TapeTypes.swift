// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Swift shapes for the Tape transcript builder. Field names match OpenClawTranscriptConfig in MarkSite's
//          dash-openclaw.ts, which does all the building and checking.
// SRP/DRY check: Pass - data only.
import Foundation

public struct TapeStep: Codable, Sendable, Hashable, Identifiable {
    public var id = UUID()
    public var name: String
    public var inputJson: String
    public var resultText: String
    public var isError: Bool?
    public var thinking: String?
    public var assistantText: String?
    private enum CodingKeys: String, CodingKey { case name, inputJson, resultText, isError, thinking, assistantText }

    public init(name: String, inputJson: String, resultText: String, thinking: String) {
        (self.name, self.inputJson, self.resultText, self.thinking) = (name, inputJson, resultText, thinking)
    }
}

public struct TapeHistory: Codable, Sendable, Hashable, Identifiable {
    public var id = UUID()
    public var displayName: String
    public var username: String
    public var body: String
    public var minutesAgo: Double
    private enum CodingKeys: String, CodingKey { case displayName, username, body, minutesAgo }

    public init(displayName: String, username: String, body: String, minutesAgo: Double) {
        (self.displayName, self.username, self.body, self.minutesAgo) = (displayName, username, body, minutesAgo)
    }
}

public struct TapeConfig: Codable, Sendable, Hashable {
    public var dialect, model, effort, botName, channelName, channelId: String
    public var siblingChannelId: String?
    public var guildId, senderName, senderUsername, senderId: String
    public var senderIsOwner: Bool
    public var mentionMode, botUserId, botRoleId: String
    public var includeReset, includeNoMentionLog, includeHiddenContinue, includeMcpBootstrap, includeSubagentHooks: Bool
    public var attachmentSource, attachmentNote: String
    public var replyToMessageId: String?
    public var replyTargetLabel, replyTargetBody: String
    public var history: [TapeHistory]
    public var toolSteps: [TapeStep]
    public var finalPrompt: String
    public var seed: Double
    public var baseTimestampIso: String
}

public struct TapePreset: Decodable, Sendable, Identifiable {
    public let id, label, description: String
    public let config: TapeConfig
}

public struct TapeCatalog: Decodable, Sendable {
    public let dialects: [String]
    public let presets: [TapePreset]
}

public struct TapeCard: Decodable, Sendable, Identifiable {
    public let index: Int
    public let kind, badge, title, body: String
    public let isError: Bool?
    public let meta: String?
    public var id: Int { index }
}

public struct TapeResult: Decodable, Sendable {
    public let text: String
    public let records, toolPairs, brokenTools, brokenLinks: Int
    public let tokens: Double
    public let cards: [TapeCard]
}
