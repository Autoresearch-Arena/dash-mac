// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Splits an answer into the pieces Chat draws: paragraphs, headings, list items, quotes, tables and fenced
//          blocks. What is inside a fence is kept character for character, because it goes into the Arena's boxes.
//          Fillings and the Arena's drawer use the same fences to find the text for a box.
// SRP/DRY check: Pass - the only reader of Markdown blocks. Bold, links and the like inside a line are left to the view.
import Foundation

public enum Markup: Hashable, Sendable {
    case text(String)
    case heading(level: Int, text: String)
    /// `mark` is what stands before the text: a bullet, or the number as it was written.
    case item(indent: Int, mark: String, text: String)
    case quote(String)
    case rule
    case table([[String]])
    /// `label` is what follows the opening fence. Not closed while it is still being written.
    case fence(label: String, text: String, closed: Bool)

    public static func blocks(_ source: String) -> [Markup] {
        // Split at the line feed itself: to Swift a Windows line break is one character and would not match.
        let lines = source.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        var blocks: [Markup] = [], paragraph: [String] = [], at = 0
        func finish() {
            if !paragraph.isEmpty { blocks.append(.text(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }
        while at < lines.count {
            let line = lines[at], trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if let begun = opening(line) {
                finish()
                let end = end(of: begun, in: lines, after: at)
                // A fence below a list item stands further in, and so does its text. That much is not part of the text.
                let indent = line.prefix { $0 == " " || $0 == "\t" }.count
                let inside = lines[(at + 1)..<(end ?? lines.count)].map { line in
                    line.unicodeScalars.dropFirst(line.unicodeScalars.prefix(indent).prefix { $0 == " " || $0 == "\t" }.count)
                }.map { String($0) }.joined(separator: "\n").unicodeScalars
                blocks.append(.fence(label: begun.rest.trimmingCharacters(in: .whitespaces),
                                     text: String(inside.last == "\r" ? inside.dropLast() : inside[...]), closed: end != nil))
                at = (end ?? lines.count) + 1
                continue
            }
            if trimmed.hasPrefix("|"), lines.indices.contains(at + 1), isTableRule(lines[at + 1]) {
                finish()
                var rows = [cells(trimmed)]
                at += 2
                while at < lines.count, case let row = lines[at].trimmingCharacters(in: .whitespacesAndNewlines), row.hasPrefix("|") {
                    rows.append(cells(row))
                    at += 1
                }
                blocks.append(.table(rows))
                continue
            }
            if trimmed.isEmpty { finish() } else if let single = single(trimmed, indent: line.prefix { $0 == " " || $0 == "\t" }.count) {
                finish()
                if case .quote(let more) = single, case .quote(let before)? = blocks.last, at > 0, lines[at - 1].contains(">") {
                    blocks[blocks.count - 1] = .quote(before + "\n" + more)
                } else { blocks.append(single) }
            } else { paragraph.append(line) }
            at += 1
        }
        finish()
        return blocks
    }

    /// What is inside the fence when there is exactly one, and it is closed. Otherwise the whole text.
    public static func onlyFence(in source: String) -> String {
        let fences = blocks(source).compactMap { block -> (String, Bool)? in
            if case .fence(_, let text, let closed) = block { (text, closed) } else { nil }
        }
        return fences.count == 1 && fences[0].1 ? fences[0].0 : source
    }

    private static func fence(_ line: String) -> (mark: Character, length: Int, rest: String)? {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let mark = line.first, mark == "`" || mark == "~" else { return nil }
        let length = line.prefix { $0 == mark }.count
        return length >= 3 ? (mark, length, String(line.dropFirst(length))) : nil
    }

    /// The start of a fenced block. After backticks, a name may stand in single ones; more would be code inside a line.
    private static func opening(_ line: String) -> (mark: Character, length: Int, rest: String)? {
        guard let found = fence(line) else { return nil }
        return found.mark == "~" || !found.rest.contains("`") || found.rest.wholeMatch(of: /[^`]*`[^`]+`[^`]*/) != nil ? found : nil
    }

    /// The line that closes a fence. Small models put fenced blocks inside a fence that is no longer than they are, so
    /// a line that opens one is matched with its own end first.
    private static func end(of begun: (mark: Character, length: Int, rest: String), in lines: [String], after at: Int) -> Int? {
        var open = [begun.length]
        for index in lines.indices[(at + 1)...] {
            guard let found = fence(lines[index]), found.mark == begun.mark, found.length >= begun.length else { continue }
            if !found.rest.isEmpty { if opening(lines[index]) != nil { open.append(found.length) } }
            else if found.length >= open[open.count - 1] {
                open.removeLast()
                if open.isEmpty { return index }
            }
        }
        return nil
    }

    /// A block that is one line by itself.
    private static func single(_ line: String, indent: Int) -> Markup? {
        if let found = line.wholeMatch(of: /(#{1,6})\s+(.+)/) { return .heading(level: found.1.count, text: String(found.2)) }
        if line.wholeMatch(of: /-{3,}|\*{3,}|_{3,}/) != nil { return .rule }
        if let found = line.wholeMatch(of: /[-*+•]\s+(.+)/) { return .item(indent: indent, mark: "•", text: String(found.1)) }
        if let found = line.wholeMatch(of: /(\d{1,3}[.)])\s+(.+)/) { return .item(indent: indent, mark: String(found.1), text: String(found.2)) }
        if let found = line.wholeMatch(of: />\s?(.*)/) { return .quote(String(found.1)) }
        return nil
    }

    private static func isTableRule(_ line: String) -> Bool {
        let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
        return line.contains("-") && line.contains("|") && line.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ row: String) -> [String] {
        var row = Substring(row)
        if row.hasPrefix("|") { row.removeFirst() }
        if row.hasSuffix("|") { row.removeLast() }
        return row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
