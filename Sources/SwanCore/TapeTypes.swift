// Author: Claude Opus 5.6 (Low, later High and Low)
// Date: 25-December-2026
// PURPOSE: Swift shapes for the Tape transcript builder. Field names match OpenClawTranscriptConfig in MarkSite's
//          dash-openclaw.ts, which does all the building and checking. TapeMine is what a person keeps as their own.
// SRP/DRY check: Pass - data, and putting somebody's own names and numbers into an example.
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

/// Somebody's own bot, server, channel and sender. It is saved in the settings, so a renamed field loses what people kept.
public struct TapeMine: Codable, Sendable, Hashable {
    public var botName, botUserId, botRoleId, guildId, channelName, channelId: String
    public var siblingChannelId: String?
    public var senderName, senderUsername, senderId: String
    public var senderIsOwner: Bool

    /// Every field that is a text and always there.
    static var texts: [WritableKeyPath<TapeMine, String>] {
        [\.botName, \.botUserId, \.botRoleId, \.guildId, \.channelName, \.channelId, \.senderName, \.senderUsername, \.senderId]
    }

    /// Fresh numbers from the engine, but a marker stays where one stands, and no look-alike channel appears where there was none.
    public func renumbered(_ fresh: TapeMine) -> TapeMine {
        var fresh = fresh
        if channelId.contains("{{") { fresh.channelId = channelId }
        if (siblingChannelId ?? "").isEmpty { fresh.siblingChannelId = siblingChannelId }
        return fresh
    }
}

extension TapeConfig {
    public var mine: TapeMine {
        get {
            TapeMine(botName: botName, botUserId: botUserId, botRoleId: botRoleId, guildId: guildId, channelName: channelName,
                     channelId: channelId, siblingChannelId: siblingChannelId, senderName: senderName,
                     senderUsername: senderUsername, senderId: senderId, senderIsOwner: senderIsOwner)
        }
        set {
            (botName, botUserId, botRoleId, guildId) = (newValue.botName, newValue.botUserId, newValue.botRoleId, newValue.guildId)
            (channelName, channelId, siblingChannelId) = (newValue.channelName, newValue.channelId, newValue.siblingChannelId)
            (senderName, senderUsername, senderId) = (newValue.senderName, newValue.senderUsername, newValue.senderId)
            senderIsOwner = newValue.senderIsOwner
        }
    }

    /// This example with somebody's own put in: the fields, and this example's numbers wherever its texts mention them.
    public func with(_ own: TapeMine) -> TapeConfig {
        let pairs = [(channelId, own.channelId), (siblingChannelId ?? "", own.siblingChannelId ?? ""), (guildId, own.guildId),
                     (senderId, own.senderId), (botUserId, own.botUserId), (botRoleId, own.botRoleId)]
        // A number left empty stays in the texts as it was, so that no mention breaks.
        let numbers = Dictionary(pairs.filter { !$0.0.isEmpty && !$0.1.isEmpty }, uniquingKeysWith: { first, _ in first })
        // Whole runs of digits, all in one go: a number just put in is never taken for one to replace.
        func renumber(_ text: inout String) {
            text.replace(/[0-9]+/) { numbers[String($0.output)] ?? String($0.output) }
        }
        var copy = self
        copy.mine = own
        renumber(&copy.attachmentSource)
        renumber(&copy.attachmentNote)
        renumber(&copy.replyTargetLabel)
        renumber(&copy.replyTargetBody)
        renumber(&copy.finalPrompt)
        for index in copy.history.indices { renumber(&copy.history[index].body) }
        for index in copy.toolSteps.indices {
            renumber(&copy.toolSteps[index].inputJson)
            renumber(&copy.toolSteps[index].resultText)
            if copy.toolSteps[index].thinking != nil { renumber(&copy.toolSteps[index].thinking!) }
            if copy.toolSteps[index].assistantText != nil { renumber(&copy.toolSteps[index].assistantText!) }
        }
        return copy
    }

    /// Goes from one version of an example to another. Whatever was typed, changed or brought in since stays exactly as it is.
    public mutating func follow(from old: TapeConfig, to new: TapeConfig) {
        for field in TapeMine.texts where mine[keyPath: field].utf8.elementsEqual(old.mine[keyPath: field].utf8) { mine[keyPath: field] = new.mine[keyPath: field] }
        if siblingChannelId == old.siblingChannelId { siblingChannelId = new.siblingChannelId }
        if senderIsOwner == old.senderIsOwner { senderIsOwner = new.senderIsOwner }
        for text in [\TapeConfig.attachmentSource, \.attachmentNote, \.replyTargetLabel, \.replyTargetBody, \.finalPrompt]
        where self[keyPath: text].utf8.elementsEqual(old[keyPath: text].utf8) { self[keyPath: text] = new[keyPath: text] }
        history = history.map { entry in old.history.firstIndex(of: entry).map { new.history[$0] } ?? entry }
        toolSteps = toolSteps.map { step in old.toolSteps.firstIndex(of: step).map { new.toolSteps[$0] } ?? step }
    }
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
    /// Only for the agent's own run, which can be shown both ways.
    public let json: String?
    public let records, toolPairs, brokenTools, brokenLinks: Int
    public let tokens: Double
    public let cards: [TapeCard]
}
