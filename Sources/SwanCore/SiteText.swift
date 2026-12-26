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
        case text(Substring), comment(Substring)
        case open(name: String, attributes: [(name: String, value: String)], isClosed: Bool)
        case close(name: String)
        /// The inside of a script or a style, which is not HTML.
        case raw(name: String, Substring)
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
            case .text(let text): line += entities(String(text))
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
            case .raw("style", let inside): return styles(String(inside))
            case .raw("script", let inside): return scripts(String(inside))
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
                found += value("srcset").flatMap { $0.split(separator: ",").compactMap { $0.split(whereSeparator: \.isWhitespace).first.map(String.init) } }
                return found.filter { !$0.isEmpty }
            default: return []
            }
        }
    }

    private static func styles(_ text: String) -> [String] {
        let bare = text.replacing(/\/\*[\s\S]*?\*\//, with: "")
        return bare.matches(of: /url\(\s*["']?([^"')]+)["']?\s*\)/).map { String($0.1).trimmingCharacters(in: .whitespaces) }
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

    private static func pieces(_ html: String) -> [Piece] {
        var found: [Piece] = [], rest = html[...]
        func isLetter(_ one: Character?) -> Bool { one.map { $0.isASCII && $0.isLetter } ?? false }
        while !rest.isEmpty {
            guard let start = rest.firstIndex(of: "<") else { found.append(.text(rest)); break }
            if start > rest.startIndex { found.append(.text(rest[..<start])) }
            rest = rest[start...]
            if rest.hasPrefix("<!--") {
                let inside = rest.dropFirst(4)
                // One that never ends takes in the rest of the page, as in a browser.
                let end = inside.range(of: "-->")
                found.append(.comment(inside[..<(end?.lowerBound ?? inside.endIndex)]))
                rest = inside[(end?.upperBound ?? inside.endIndex)...]
                continue
            }
            let isEnd = rest.hasPrefix("</"), after = rest.dropFirst(isEnd ? 2 : 1)
            guard isLetter(after.first) else {
                if after.first == "!" || after.first == "?" { rest = after[(after.firstIndex(of: ">").map(after.index(after:)) ?? after.endIndex)...] } else {
                    found.append(.text(rest.prefix(1)))   // a "<" that begins nothing is just that
                    rest = rest.dropFirst()
                }
                continue
            }
            let name = String(after.prefix { !$0.isWhitespace && $0 != ">" && $0 != "/" }).lowercased()
            var (attributes, inside, isClosed): ([(name: String, value: String)], Substring, Bool) = ([], after.dropFirst(name.count), false)
            while true {
                inside = inside.drop { $0.isWhitespace }
                guard let first = inside.first else { break }
                if first == ">" { inside = inside.dropFirst(); break }
                if first == "/" { isClosed = inside.dropFirst().first == ">"; inside = inside.dropFirst(); continue }
                let key = inside.prefix { !$0.isWhitespace && $0 != "=" && $0 != ">" && $0 != "/" }
                guard !key.isEmpty else { inside = inside.dropFirst(); continue }
                inside = inside.dropFirst(key.count).drop { $0.isWhitespace }
                var value: Substring = ""
                if inside.first == "=" {
                    inside = inside.dropFirst().drop { $0.isWhitespace }
                    if let quote = inside.first, quote == "\"" || quote == "'" {
                        value = inside.dropFirst().prefix { $0 != quote }
                        inside = inside.dropFirst(value.count + 2)
                    } else {
                        value = inside.prefix { !$0.isWhitespace && $0 != ">" }
                        inside = inside.dropFirst(value.count)
                    }
                }
                attributes.append((key.lowercased(), entities(String(value))))
            }
            rest = inside
            if isEnd { found.append(.close(name: name)); continue }
            found.append(.open(name: name, attributes: attributes, isClosed: isClosed))
            if ["script", "style", "textarea"].contains(name) {
                let end = rest.range(of: "</\(name)", options: .caseInsensitive), body = rest[..<(end?.lowerBound ?? rest.endIndex)]
                found.append(name == "textarea" ? .text(body) : .raw(name: name, body))
                rest = rest[(end?.lowerBound ?? rest.endIndex)...]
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
        return text.replacing(/&(?:#([0-9]{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z]+));/) { match in
            if let name = match.3 { return named[String(name)] ?? String(match.0) }
            let number = match.1.flatMap { UInt32($0) } ?? match.2.flatMap { UInt32($0, radix: 16) }
            return number.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
        }
    }
}
