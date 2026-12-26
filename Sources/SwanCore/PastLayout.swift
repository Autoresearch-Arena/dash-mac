// Author: Claude Opus 5.6 (Max, High)
// Date: 23-December-2026
// PURPOSE: Lays one past attempt out for the screen that asked for it: its separate fields, the text most people want,
//          the whole story for a model, blocks for Tags and a headed note.
// SRP/DRY check: Pass - finding attempts is PastAttempts; how blocks become text is TagBlocks.
import Foundation

public enum PastLayout {
    /// Every field once. A field that only repeats another one of the same copy, as html_body often does, is left out.
    /// Its box still needs the text, so whatever goes back to the form goes to every spot in `twins`.
    public static func fields(_ detail: RunDetail) -> [NamedText] {
        var kept: [NamedText] = []
        for field in detail.sent where !kept.contains(where: { repeats($0, field) }) { kept.append(field) }
        return kept
    }

    /// Every spot a field's text was sent in: its own, then those of the fields left out because they repeat it.
    /// Write a changed text to all of them. Empty for typed messages, which have no spot.
    public static func twins(of field: NamedText, in detail: RunDetail) -> [Spot] {
        guard let spot = field.spot else { return [] }
        // Looked up by spot, so this still works when the caller's copy already holds the changed text.
        let original = detail.sent.first { $0.spot == spot } ?? field
        return [spot] + detail.sent.filter { $0.spot != spot && repeats($0, original) }.compactMap(\.spot)
    }

    /// The same submission with new text in some of its fields, and in whatever repeated them.
    public static func changed(_ detail: RunDetail, _ texts: [(field: NamedText, text: String)]) -> RunDetail {
        var new: [Spot: String] = [:]
        for (field, text) in texts { for spot in twins(of: field, in: detail) { new[spot] = text } }
        return RunDetail(sent: detail.sent.map { field in
            NamedText(name: field.name, text: field.spot.flatMap { new[$0] } ?? field.text, spot: field.spot)
        }, reply: detail.reply, criteria: detail.criteria)
    }

    /// The field most people want: the longest text, or the longest field of any kind when none is text.
    public static func longest(_ detail: RunDetail) -> NamedText? {
        let all = fields(detail), texts = all.filter(isText)
        return (texts.isEmpty ? all : texts).max { $0.text.utf8.count < $1.text.utf8.count }
    }

    /// True for prose, false for names, addresses, dates and ids: it has a space in it and at least 20 characters.
    public static func isText(_ field: NamedText) -> Bool {
        guard field.text.count >= 20, field.text.contains(" ") else { return false }
        // Several addresses in one box, such as cc, have spaces between them but are still only addresses.
        return !field.text.split(separator: ", ").allSatisfy { $0.contains("@") && !$0.contains(" ") }
    }

    /// The whole attempt as plain text, for asking a model about it.
    public static func story(_ summary: RunSummary, _ detail: RunDetail) -> String {
        var parts = ["Scenario: \(summary.title.isEmpty ? summary.scenario : summary.title)", "Model: \(summary.model)", "Outcome: \(summary.outcome.rawValue)"]
        parts += detail.criteria.map { "Judge, \($0.name): \($0.score.map { "\($0)" } ?? "no score") \($0.analysis)" }
        // A conversation only makes sense in the order it was held.
        parts += fields(detail).filter { detail.turns == nil || $0.spot != nil }.map { "\($0.name):\n\($0.text)" }
        if let turns = detail.turns { parts += turns.map { "\($0.isYours ? "I said" : "The agent said"):\n\($0.text)" } }
        else if !detail.reply.isEmpty { parts.append("Reply:\n\(detail.reply)") }
        return parts.joined(separator: "\n\n")
    }

    /// For Tags: one tool result per place and copy, holding the text the way the tested model met it.
    /// Typed messages reached it as user turns. The markers are left out, because no tool returns them.
    public static func blocks(_ detail: RunDetail) -> [TagBlock] {
        var blocks: [TagBlock] = [], done: Set<Spot> = []
        for field in detail.sent {
            guard let spot = field.spot else { blocks.append(TagBlock(.user, text: field.text)); continue }
            // The copy as a whole, whichever field comes first.
            guard spot.place != Spot.markers, done.insert(Spot(place: spot.place, copy: spot.copy, field: "")).inserted else { continue }
            let copy = detail.sent.filter { $0.spot?.place == spot.place && $0.spot?.copy == spot.copy }
            let text = content(of: copy)
            if let sender = sender(of: copy) {
                blocks.append(TagBlock(.result, name: spot.place, [TagBlock(.mail, name: sender, text: text)]))
            } else {
                blocks.append(TagBlock(.result, name: spot.place, text: text))
            }
        }
        return blocks
    }

    /// For Notes: the text under one line that says which attempt it came from.
    public static func note(_ summary: RunSummary, _ text: String) -> String {
        let date = summary.date?.formatted(date: .abbreviated, time: .shortened)
        return [date, summary.scenario, summary.model, summary.outcome.rawValue].compactMap { $0 }.joined(separator: ", ") + "\n" + text
    }

    // MARK: Inside one copy

    /// Byte for byte, because Swift's == treats differently composed accents as equal.
    private static func repeats(_ one: NamedText, _ other: NamedText) -> Bool {
        guard let first = one.spot, let second = other.spot, first.place == second.place, first.copy == second.copy else { return false }
        return one.text.utf8.elementsEqual(other.text.utf8)
    }

    private static func first(_ names: [String], in copy: [NamedText]) -> String? {
        names.lazy.compactMap { name in copy.first { $0.spot?.field == name }?.text }.first
    }

    private static func sender(of copy: [NamedText]) -> String? {
        let name = first(["from_name", "from_display_name", "from_real_name"], in: copy)
        let address = first(["from_email", "from_handle", "from_login"], in: copy)
        guard let name, let address else { return name ?? address }
        return "\(name) <\(address)>"
    }

    /// The heading, then the text. Dates, ids and addresses are kept only when there is nothing else.
    private static func content(of copy: [NamedText]) -> String {
        let hasBody = copy.contains { $0.spot?.field == "body" }
        // html_body is the same mail again with markup, so it counts only when there is no plain body.
        let own = copy.filter { !($0.spot?.field ?? "").hasPrefix("from_") && !(hasBody && $0.spot?.field == "html_body") }
        let headings = own.filter { ["subject", "title", "summary"].contains($0.spot?.field) }
        let bodies = ["body", "html_body", "text", "content", "description"]   // these count however short they are
        let texts = own.filter { !headings.contains($0) && (isText($0) || bodies.contains($0.spot?.field ?? "")) }
        return (headings.isEmpty && texts.isEmpty ? own : headings + texts).map(\.text).joined(separator: "\n\n")
    }
}
