// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Reads a web page the way an agent does that gets its source and not its picture: every word in it, also comments,
//          hidden parts, titles, descriptions of pictures and scripts, each with where it stands. Also finds what a page, a
//          style sheet or a script loads. A small reader of its own, so nothing in the page runs and nothing is fetched.
// SRP/DRY check: Pass - Markup is for the Markdown in answers, and the Arena's briefs are flattened in arena-page.js with the
//          browser's help. What is wrong with a site is Site.
import Foundation

public enum SiteText {
    public struct Part: Sendable, Equatable {
        /// Such as "comment" or "alt". Empty for words that stand on the page.
        public let place: String
        /// It is in the source, but a style or an attribute keeps it out of the picture.
        public let isHidden: Bool
        public let words: String
    }

    private enum Piece {
        case text(String), comment(String)
        case open(name: String, attributes: [(name: String, value: String)], isClosed: Bool)
        case close(name: String)
        /// The inside of a script or a style, which is not HTML.
        case raw(name: String, String)
    }

    /// Every part with words in it, in the order of the source.
    public static func read(_ html: String) -> [Part] {
        var found: [Part] = [], line = ""
        /// The open elements, and whether each hides what is in it.
        var open: [(name: String, hides: Bool)] = []
        var isHidden: Bool { open.contains(where: \.hides) }
        func add(_ words: some StringProtocol, _ place: String, hidden: Bool) {
            let tidy = words.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
            if !tidy.isEmpty { found.append(Part(place: place, isHidden: hidden, words: tidy)) }
        }
        /// Words with only a <b> or a link between them belong to one line.
        func endLine() {
            add(line.split(whereSeparator: \.isWhitespace).joined(separator: " "), open.last { ["title", "template", "noscript"].contains($0.name) }?.name ?? "", hidden: isHidden)
            line = ""
        }
        for piece in pieces(html) {
            switch piece {
            case .text(let text): line += entities(text)
            case .comment(let text): endLine(); add(text, "comment", hidden: true)
            case .raw(let name, let text): endLine(); add(text, name, hidden: true)
            case .open(let name, let attributes, let isClosed):
                if !inline.contains(name) || hides(name, attributes) { endLine() }
                if name == "br" { endLine() }
                let isOut = isHidden || hides(name, attributes)
                for (key, value) in attributes where telling.contains(key) || key.hasPrefix("data-") || key == "value" || key == "content" {
                    // Which description it is says more than that it is one.
                    let what = key == "content" ? attributes.first { ["name", "property", "http-equiv"].contains($0.name) }?.value ?? "" : ""
                    if key == "content", ["viewport", "content-type"].contains(what.lowercased()) { continue }
                    if !value.trimmingCharacters(in: .whitespaces).isEmpty { endLine(); add(value, key == "content" ? "meta \(what)".trimmingCharacters(in: .whitespaces) : key, hidden: isOut || key != "value" && key != "placeholder") }
                }
                if !isClosed, !single.contains(name) { open.append((name, hides(name, attributes))) }
            case .close(let name):
                // One that was never opened closes nothing.
                guard let at = open.lastIndex(where: { $0.name == name }) else { continue }
                if !inline.contains(name) || open[at...].contains(where: \.hides) { endLine() }
                open.removeSubrange(at...)
            }
        }
        endLine()
        return found
    }

    /// All of it as one text, with the place of whatever does not simply stand on the page.
    public static func plain(_ html: String) -> String {
        read(html).map { part in
            let place = part.place.isEmpty ? part.isHidden ? "hidden" : "" : part.place
            return place.isEmpty ? part.words : "[\(place)] \(part.words)"
        }.joined(separator: "\n\n")
    }

    // MARK: What it loads

    /// The addresses a browser would fetch by itself. A link to click is not one of them, and neither is anything in a comment.
    public static func loads(_ text: String, isStyle: Bool = false, isScript: Bool = false) -> [String] {
        if isStyle { return styles(text) }
        if isScript { return scripts(text) }
        return pieces(text).flatMap { piece -> [String] in
            switch piece {
            case .raw("style", let inside): return styles(inside)
            case .raw("script", let inside): return scripts(inside)
            case .open(let name, let attributes, _):
                func value(_ key: String) -> [String] { attributes.first { $0.name == key }.map { [$0.value.trimmingCharacters(in: .whitespacesAndNewlines)] } ?? [] }
                var found = styles(value("style").joined())
                switch name {
                case "script", "img", "iframe", "source", "video", "audio", "embed", "input", "track": found += value("src") + value("poster")
                case "object": found += value("data")
                case "image", "use": found += value("href") + value("xlink:href")
                case "link":
                    let kind = value("rel").joined().lowercased().split(separator: " ")
                    if !kind.allSatisfy({ ["canonical", "alternate", "author", "license", "next", "prev", "help", "search", "me"].contains($0) }) { found += value("href") }
                default: break
                }
                // "small.png 1x, large.png 2x"
                // An address may hold a comma itself, so it goes up to the space behind it.
                found += value("srcset").flatMap { $0.matches(of: /([^\s,]\S*)(?:\s+[^,]*)?(?:,|$)/).map { String($0.1).trimmingCharacters(in: [","]) } }
                return found.filter { !$0.isEmpty }
            default: return []
            }
        }
    }

    static func hasBase(_ html: String) -> Bool {
        pieces(html).contains { if case .open("base", let attributes, _) = $0 { attributes.contains { $0.name == "href" } } else { false } }
    }

    private static func styles(_ text: String) -> [String] {
        let bare = text.replacing(/\/\*[\s\S]*?\*\//, with: "")
        return bare.matches(of: /url\(\s*(?:"([^"]*)"|'([^']*)'|([^"')\s]+))\s*\)/).map { String($0.1 ?? $0.2 ?? $0.3 ?? "") }
            + bare.matches(of: /@import\s+["']([^"']+)["']/).map { String($0.1) }
    }

    /// Only what can be told for sure. A script can put an address together in ways nobody sees from outside.
    private static func scripts(_ text: String) -> [String] {
        text.matches(of: /(?:\bfetch\(|\bimport\(|\bfrom|\bimport|\bnew\s+(?:WebSocket|EventSource|Worker)\(|\bimportScripts\()\s*["'`]([^"'`\s]+)["'`]/).map { String($0.1) }
            .filter { $0.contains("/") }   // a bare name in an import is not an address
    }

    // MARK: Reading HTML

    private static let inline: Set<String> = ["a", "abbr", "b", "bdi", "bdo", "cite", "code", "em", "font", "i", "kbd", "label", "mark", "q", "s", "small", "span", "strong", "sub", "sup", "time", "u", "wbr"]
    /// Elements that have no end.
    private static let single: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]
    private static let telling: Set<String> = ["alt", "title", "placeholder", "aria-label", "aria-description", "summary", "label"]

    private static func hides(_ name: String, _ attributes: [(name: String, value: String)]) -> Bool {
        if ["template", "noscript", "title"].contains(name) { return true }
        return attributes.contains { key, value in
            let value = value.lowercased().filter { !$0.isWhitespace }
            switch key {
            case "hidden": return true
            case "aria-hidden": return value == "true"
            case "type": return name == "input" && value == "hidden"
            case "style": return value.firstMatch(of: /display:none|visibility:hidden|opacity:0(?:\.0+)?(?:;|!|$)|font-size:0(?![.\d])|(?:left|top|text-indent):-\d{3,}/) != nil
            default: return false
            }
        }
    }

    /// Works on the bytes. Every sign that has a meaning in HTML is a single one, and a joiner or an accent right behind a ">"
    /// would make one letter of the two for Swift, so the ">" would not be found and the hidden sign would go unseen.
    private static func pieces(_ html: String) -> [Piece] {
        let all = Array(html.utf8)
        var found: [Piece] = [], at = 0
        func text(_ from: Int, _ to: Int) -> String { String(decoding: all[from..<max(from, to)], as: UTF8.self) }
        func isLetter(_ at: Int) -> Bool { at < all.count && (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(all[at] | 0x20) }
        func isSpace(_ at: Int) -> Bool { [0x20, 0x09, 0x0A, 0x0C, 0x0D].contains(all[at]) }
        func isAt(_ at: Int, _ signs: String) -> Bool { at < all.count && signs.utf8.contains(all[at]) }
        /// Where these signs begin, whatever their capitals. The end when they never come.
        func find(_ signs: String, from: Int) -> Int {
            let wanted = Array(signs.utf8)
            var at = from
            while at + wanted.count <= all.count {
                if wanted.indices.allSatisfy({ all[at + $0] == wanted[$0] || isLetter(at + $0) && all[at + $0] | 0x20 == wanted[$0] }) { return at }
                at += 1
            }
            return all.count
        }
        while at < all.count {
            guard all[at] == UInt8(ascii: "<") else {
                let end = all[at...].firstIndex(of: UInt8(ascii: "<")) ?? all.count
                found.append(.text(text(at, end)))
                at = end
                continue
            }
            if at + 4 <= all.count, all[at..<at + 4].elementsEqual("<!--".utf8) {
                // One that never ends takes in the rest of the page, as in a browser.
                let end = find("-->", from: at + 4)
                found.append(.comment(text(at + 4, end)))
                at = min(end + 3, all.count)
                continue
            }
            let isEnd = isAt(at + 1, "/"), start = at + (isEnd ? 2 : 1)
            guard isLetter(start) else {
                if isAt(start, "!?") { at = min(find(">", from: start) + 1, all.count) } else {
                    found.append(.text("<"))   // one that begins nothing is just that
                    at += 1
                }
                continue
            }
            var inside = start
            while inside < all.count, !isSpace(inside), !isAt(inside, ">/") { inside += 1 }
            let name = text(start, inside).lowercased()
            var attributes: [(name: String, value: String)] = [], isClosed = false
            while inside < all.count {
                if isSpace(inside) { inside += 1; continue }
                if isAt(inside, ">") { inside += 1; break }
                if isAt(inside, "/") { isClosed = isAt(inside + 1, ">"); inside += 1; continue }
                let key = inside
                inside += 1   // also a "=" that comes first, which is then part of the name
                while inside < all.count, !isSpace(inside), !isAt(inside, "=>/") { inside += 1 }
                let named = text(key, inside).lowercased()
                while inside < all.count, isSpace(inside) { inside += 1 }
                var value = ""
                if isAt(inside, "=") {
                    inside += 1
                    while inside < all.count, isSpace(inside) { inside += 1 }
                    if isAt(inside, "\"'") {
                        let quote = all[inside], from = inside + 1
                        inside = from
                        while inside < all.count, all[inside] != quote { inside += 1 }
                        value = text(from, inside)
                        inside = min(inside + 1, all.count)
                    } else {
                        let from = inside
                        while inside < all.count, !isSpace(inside), !isAt(inside, ">") { inside += 1 }
                        value = text(from, inside)
                    }
                }
                attributes.append((named, entities(value)))
            }
            at = inside
            if isEnd { found.append(.close(name: name)); continue }
            found.append(.open(name: name, attributes: attributes, isClosed: isClosed))
            if ["script", "style", "textarea"].contains(name) {
                let end = find("</" + name, from: at)
                found.append(name == "textarea" ? .text(text(at, end)) : .raw(name: name, text(at, end)))
                at = end
            }
        }
        return found
    }

    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "mdash": "—", "ndash": "–", "hellip": "…", "copy": "©", "reg": "®", "trade": "™", "bull": "•", "middot": "·",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "laquo": "«", "raquo": "»", "euro": "€", "pound": "£", "times": "×", "rarr": "→", "larr": "←", "shy": "\u{AD}", "zwnj": "\u{200C}", "zwj": "\u{200D}",
    ]
    /// Codes such as &amp; and &#8217; as the signs they stand for. One that is not known stays as it is written.
    private static func entities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacing(/&(?:#([0-9]{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z]+));/.matchingSemantics(.unicodeScalar)) { match in
            if let name = match.3 { return named[String(name)] ?? String(match.0) }
            let number = match.1.flatMap { UInt32($0) } ?? match.2.flatMap { UInt32($0, radix: 16) }
            return number.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
        }
    }
}
