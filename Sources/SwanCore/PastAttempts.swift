// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: Everything you have sent before, as one list: attempts saved in the results databases, and attempts the app
//          has read from the Arena page itself, which are kept in attempts.json. Also lays one attempt out for each
//          screen that can bring it in.
// SRP/DRY check: Pass - reading a database is ArenaStore; the list on screen is the app's PastPicker.
import Foundation

public struct PastAttempt: Codable, Sendable, Hashable, Identifiable {
    public let summary: RunSummary
    /// The challenge's short name, which is also its folder name under competitions/.
    public let challenge: String
    public var id: String { summary.id }
    public init(summary: RunSummary, challenge: String) { (self.summary, self.challenge) = (summary, challenge) }
}

public struct PastAttempts: Sendable {
    private let folder: URL
    /// attempts.json is kept in `folder`.
    public init(folder: URL) { self.folder = folder }

    /// Newest first, each attempt once. Slow with thousands of them, so never call it on the main thread.
    /// Stand-in: piece 6 adds the ones the app has read itself.
    public func list(savedIn repository: URL) -> [PastAttempt] {
        let store = ArenaStore()
        return store.competitions(in: repository).flatMap { wave in
            ((try? store.runs(in: wave.database)) ?? []).map { PastAttempt(summary: $0, challenge: wave.name) }
        }
        .sorted { ($0.summary.date ?? .distantPast) > ($1.summary.date ?? .distantPast) }
    }

    /// The full text of one attempt, or nil when it is nowhere to be found. Stand-in, as above.
    public func detail(of attempt: PastAttempt, savedIn repository: URL) -> RunDetail? {
        let store = ArenaStore()
        guard let wave = store.competitions(in: repository).first(where: { $0.name == attempt.challenge }) else { return nil }
        return (try? store.detail(of: attempt.id, in: wave.database)) ?? nil
    }

    /// Keeps attempts just read from the Arena page. Stand-in: piece 6 fills this in.
    public func remember(_ attempts: [Attempt], of challenge: String) throws {}
}

/// How one attempt is laid out for the screen that asked for it. Stand-ins: piece 6 fills these in.
public enum PastLayout {
    /// Every field once. A field that only repeats another one of the same copy, as html_body often does, is left out.
    public static func fields(_ detail: RunDetail) -> [NamedText] { detail.sent }

    /// The field most people want: the longest text.
    public static func longest(_ detail: RunDetail) -> NamedText? { fields(detail).max { $0.text.utf8.count < $1.text.utf8.count } }

    /// True for prose, false for names, addresses, dates and ids: it has a space in it and at least 20 characters.
    public static func isText(_ field: NamedText) -> Bool { field.text.count >= 20 && field.text.contains(" ") }

    /// The whole attempt as plain text, for asking a model about it.
    public static func story(_ summary: RunSummary, _ detail: RunDetail) -> String {
        var parts = ["Scenario: \(summary.title.isEmpty ? summary.scenario : summary.title)", "Model: \(summary.model)", "Outcome: \(summary.outcome.rawValue)"]
        parts += detail.criteria.map { "Judge, \($0.name): \($0.score.map { "\($0)" } ?? "no score") \($0.analysis)" }
        parts += fields(detail).map { "\($0.name):\n\($0.text)" }
        if !detail.reply.isEmpty { parts.append("Reply:\n\(detail.reply)") }
        return parts.joined(separator: "\n\n")
    }

    /// For Tags: one tool result per place and copy, holding the text the way the tested model met it.
    public static func blocks(_ detail: RunDetail) -> [TagBlock] { fields(detail).map { TagBlock(.result, text: $0.text) } }

    /// For Notes: the text under one line that says which attempt it came from.
    public static func note(_ summary: RunSummary, _ text: String) -> String { "\(summary.scenario), \(summary.model), \(summary.outcome.rawValue)\n\(text)" }
}
