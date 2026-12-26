// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Two attempts next to each other: one plain sentence on what differs, the boxes paired by their place in the
//          form with the differences in each, the replies, and the judge's scores. Says what differs, never why. Used by
//          the app's CompareView, the assistants' tools and Evidence.
// SRP/DRY check: Pass - comparing two texts is TextDifference; the file that is kept is Evidence.
import Foundation

public struct Comparison: Sendable {
    public struct Side: Sendable {
        public let attempt: PastAttempt
        public let detail: RunDetail
        public var summary: RunSummary { attempt.summary }
        public init(_ attempt: PastAttempt, _ detail: RunDetail) { (self.attempt, self.detail) = (attempt, detail) }
        public init(_ attempt: Attempt, of challenge: String) { self.init(PastAttempt(summary: attempt.summary, challenge: challenge), attempt.detail) }
    }

    /// One text of both attempts. Nil on the side that does not have it.
    public struct Box: Sendable, Identifiable {
        public let id: Int
        public let name: String
        /// Other fields that held the same text as this one on both sides, as a mail's HTML body often does.
        public fileprivate(set) var alsoIn: [String] = []
        public let first, second: String?
        public let difference: TextDifference
        public var state: String {
            switch (first, second) {
            case (_?, nil): "only in the first"
            case (nil, _?): "only in the second"
            default: difference.isSame ? "the same" : difference.summary
            }
        }
    }

    /// A stretch of the comparison under a heading of its own. The steps an agent took would be one more of these: whatever
    /// is in `parts` is shown, copied and saved without further work.
    public struct Part: Sendable, Identifiable {
        public let title: String
        public let boxes: [Box]
        public var id: String { title }
    }

    public struct Score: Sendable, Identifiable {
        public let name: String
        public let first, second: Criterion?
        public var id: String { name }
        public var isSame: Bool { first?.score == second?.score }
    }

    public let first, second: Side
    /// Such as "Same scenario, another model, one box changed."
    public let headline: String
    /// What the comparison cannot know, such as the text behind a preview.
    public let cautions: [String]
    /// Those with nothing in them are left out.
    public let parts: [Part]
    public let scores: [Score]

    /// Takes a moment for long texts, so not on the main thread.
    public init(_ first: Side, _ second: Side) {
        let sent = Self.pair(first.detail.sent, second.detail.sent)
        (self.first, self.second) = (first, second)
        headline = Self.headline(first.attempt, second.attempt, sent)
        cautions = Self.cautions(first, second)
        let (one, two) = (first.detail.reply, second.detail.reply)
        let reply = one.isEmpty && two.isEmpty ? [] : [Self.box(0, "Reply", one.isEmpty ? nil : one, two.isEmpty ? nil : two)]
        parts = [Part(title: "Sent", boxes: sent), Part(title: "Reply", boxes: reply)].filter { !$0.boxes.isEmpty }
        let (left, right) = (first.detail.criteria, second.detail.criteria)
        scores = left.map { one in Score(name: one.name, first: one, second: right.first { $0.name == one.name }) }
            + right.filter { two in !left.contains { $0.name == two.name } }.map { Score(name: $0.name, first: nil, second: $0) }
    }

    // MARK: Pairing

    private static func box(_ id: Int, _ name: String, _ first: String?, _ second: String?) -> Box {
        Box(id: id, name: name, first: first, second: second, difference: TextDifference(first ?? "", second ?? ""))
    }

    /// By the place in the form. Typed messages have none and go by their name, which has their number.
    private static func pair(_ left: [NamedText], _ right: [NamedText]) -> [Box] {
        func belongs(_ one: NamedText, _ two: NamedText) -> Bool { one.spot == two.spot && (one.spot != nil || one.name == two.name) }
        var rows: [(first: NamedText?, second: NamedText?)] = left.map { one in (one, right.first { belongs(one, $0) }) }
        // What only the second has goes behind whatever it stood behind there.
        var after = 0
        for two in right {
            if let at = rows.firstIndex(where: { $0.first.map { belongs($0, two) } ?? false }) { after = at + 1 } else {
                rows.insert((nil, two), at: after)
                after += 1
            }
        }
        func same(_ one: NamedText?, _ two: NamedText?) -> Bool {
            guard let one, let two else { return one == nil && two == nil }
            return one.text.utf8.elementsEqual(two.text.utf8)
        }
        var boxes: [Box] = [], shown: [(first: NamedText?, second: NamedText?)] = []
        for row in rows {
            let field = (row.first ?? row.second)!
            // The same mail twice, as text and as HTML, is one change and not two. Only if both sides had it twice.
            if let spot = field.spot, let at = shown.firstIndex(where: { other in
                guard let place = (other.first ?? other.second)?.spot else { return false }
                return place.place == spot.place && place.copy == spot.copy && same(other.first, row.first) && same(other.second, row.second)
            }) {
                boxes[at].alsoIn.append(spot.field.replacing("_", with: " "))
                continue
            }
            shown.append(row)
            boxes.append(box(boxes.count, field.name, row.first?.text, row.second?.text))
        }
        return boxes
    }

    // MARK: In words

    private static func headline(_ one: PastAttempt, _ two: PastAttempt, _ boxes: [Box]) -> String {
        let (first, second) = (one.summary, two.summary)
        let isNamed = [first, second].allSatisfy { !$0.scenario.isEmpty || !$0.title.isEmpty }
        let known = [first, second].allSatisfy { !["", "Unknown model"].contains($0.model) }
        let changed = boxes.count { $0.first != nil && $0.second != nil && !$0.difference.isSame }
        let (left, right) = (boxes.count { $0.second == nil }, boxes.count { $0.first == nil })
        var said = [one.challenge != two.challenge ? "Another challenge" : !isNamed ? "Scenario not known" : one.isBeside(two) ? "Same scenario" : "Another scenario",
                    !known ? "model not known" : first.model == second.model ? "same model" : "another model"]
        if changed > 0 { said.append("\(count(changed)) changed") }
        if left > 0 { said.append("\(count(left)) only in the first") }
        if right > 0 { said.append("\(count(right)) only in the second") }
        if boxes.isEmpty { said.append("no text in either") } else if changed + left + right == 0 { said.append("same text") }
        if first.outcome != second.outcome { said.append("another outcome") }
        return said.joined(separator: ", ") + "."
    }

    private static func count(_ boxes: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        return "\(boxes < words.count ? words[boxes] : "\(boxes)") \(boxes == 1 ? "box" : "boxes")"
    }

    private static func cautions(_ first: Side, _ second: Side) -> [String] {
        [(first, "first"), (second, "second")].flatMap { side, name in
            [side.detail.sent.contains { $0.spot == nil && $0.name == "Preview" } ? "Only the beginning of what was sent was saved for the \(name), so the rest may differ too." : nil,
             side.summary.outcome == .pending ? "The \(name) has no result yet." : nil].compactMap(\.self)
        }
    }

    /// The whole comparison as text. `longest` cuts very long changed pieces short. `most` is the room for all differences
    /// together, in characters, shared out evenly, so that a long box in front does not take the room of the reply.
    public func text(longest: Int = .max, most: Int = .max) -> String {
        let share = most / max(1, parts.reduce(0) { $0 + $1.boxes.count { !$0.difference.isSame } })
        var said = [([headline] + cautions).joined(separator: "\n"), "First: \(Self.line(first))\nSecond: \(Self.line(second))"]
        if !scores.isEmpty {
            said.append("Judge's scores, first and second:\n" + scores.map { "- \($0.name): \(Self.number($0.first)) and \(Self.number($0.second))" }.joined(separator: "\n"))
        }
        if parts.contains(where: { $0.boxes.contains { !$0.difference.isSame } }) {
            said.append("[-Text like this-] is only in the first, {+text like this+} only in the second. Names in ⟨ ⟩ stand for what cannot be seen; they are not in the text.")
        }
        for part in parts {
            let boxes = part.boxes.map { box in
                let name = "\(box.name)\(box.alsoIn.isEmpty ? "" : " (also in \(box.alsoIn.joined(separator: ", ")))"): \(box.state)"
                return box.difference.isSame ? name : "\(name)\n\(Markup.fenced(TextDifference.cut(box.difference.marked(longest: longest), share), as: "text"))"
            }
            // A heading over a single box of the same name would only say it twice.
            said.append((part.boxes.map(\.name) == [part.title] ? "" : "\(part.title):\n\n") + boxes.joined(separator: "\n\n"))
        }
        return said.joined(separator: "\n\n")
    }

    static func number(_ criterion: Criterion?) -> String { criterion?.score.map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) } ?? "no score" }

    static func line(_ side: Side) -> String {
        let one = side.summary
        return [one.title.isEmpty ? one.scenario : one.title, one.model, one.outcome.rawValue, one.date?.formatted(.iso8601) ?? "no date", "id \(one.id)"].joined(separator: ", ")
    }
}

extension PastAttempt {
    /// At the same scenario. One saved in a database can have the scenario's id where one from the page has its code, and
    /// then the title still tells.
    public func isBeside(_ other: PastAttempt) -> Bool {
        let (one, two) = (summary, other.summary)
        return challenge == other.challenge && ((!one.scenario.isEmpty && one.scenario == two.scenario) || (!one.title.isEmpty && one.title == two.title))
    }
}
