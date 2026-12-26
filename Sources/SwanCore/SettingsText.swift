// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Takes one entry out of a settings file written as JSON with comments, and leaves every other byte as it was:
//          comments, order, spacing and line ends. Reading such a file and writing it anew would lose all of those. It
//          only works on bytes in memory. When the text is not what it expects, or the result would differ in anything but
//          that one entry, it gives an error and no text. Errors never quote the file, as it may hold keys.
// SRP/DRY check: Pass - which file and which entry is AssistantClients.
import Foundation

struct SettingsText {
    struct Unexpected: Error {}
    private struct Member { let key: String, start, value, end: Int, comma: Int? }

    private(set) var bytes: [UInt8]
    init(_ data: Data) { bytes = Array(data) }

    /// What the file says, comments left out. An empty file says nothing.
    static func values(_ data: Data) throws -> [String: Any] {
        if data.allSatisfy({ blanks.contains($0) }) { return [:] }
        guard let values = (try? JSONSerialization.jsonObject(with: data, options: .json5Allowed)) as? [String: Any] else { throw Unexpected() }
        return values
    }

    /// The same text without the entry at `path`, such as mcp, servers, swan-singer. Unchanged when there is none.
    static func removing(_ path: [String], from data: Data) throws -> Data {
        let before = try values(data), after = without(path[...], before)
        if NSDictionary(dictionary: before).isEqual(to: after) { return data }
        var text = SettingsText(data)
        try text.remove(path)
        let made = Data(text.bytes)
        // The proof that nothing else was touched, whatever the file looked like.
        guard NSDictionary(dictionary: try values(made)).isEqual(to: after) else { throw Unexpected() }
        return made
    }

    private static func without(_ path: ArraySlice<String>, _ values: [String: Any]) -> [String: Any] {
        guard let name = path.first, let inner = values[name] else { return values }
        var values = values
        if path.count == 1 { values[name] = nil } else if let inner = inner as? [String: Any] { values[name] = without(path.dropFirst(), inner) }
        return values
    }

    // MARK: Taking it out

    private mutating func remove(_ path: [String]) throws {
        var at = try afterBlanks(bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? 3 : 0), found: (members: [Member], index: Int)?
        for name in path {
            let members = try self.members(at).members
            guard let index = members.firstIndex(where: { $0.key == name }) else { throw Unexpected() }
            (found, at) = ((members, index), members[index].value)
        }
        guard let (members, index) = found else { throw Unexpected() }
        let ours = members[index], isLast = index == members.count - 1
        var end = ours.end
        if let comma = ours.comma {
            // A comment between the entry and its comma stays, so then the comma goes by itself.
            if bytes[ours.end..<comma].allSatisfy(Self.blanks.contains) { end = comma + 1 } else { bytes.remove(at: comma) }
        }
        var start = ours.start
        while start > 0, Self.spaces.contains(bytes[start - 1]) { start -= 1 }
        var next = end
        while next < bytes.count, Self.spaces.contains(bytes[next]) { next += 1 }
        if start == 0 || bytes[start - 1] == Self.newline {
            if next < bytes.count, bytes[next] == 0x0D { next += 1 }
            // Alone on its lines: they go. Otherwise what follows moves up to where the entry began.
            if next < bytes.count, bytes[next] == Self.newline { end = next + 1 } else { (start, end) = (ours.start, next) }
        }
        bytes.removeSubrange(start..<end)
        // The entry before it is now the last one, and plain JSON takes no comma there.
        if isLast, ours.comma == nil, index > 0, let comma = members[index - 1].comma { bytes.remove(at: comma) }
    }

    // MARK: Finding the way

    private static let newline: UInt8 = 0x0A
    private static let spaces: Set<UInt8> = [0x20, 0x09]
    private static let blanks: Set<UInt8> = [0x20, 0x09, 0x0A, 0x0D]
    /// What numbers, true, false and null are made of.
    private static let plain = Set("+-.0123456789abcdefghijklmnopqrstuvwxyzE".utf8)

    private func byte(_ at: Int) throws -> UInt8 {
        guard at < bytes.count else { throw Unexpected() }
        return bytes[at]
    }

    /// Past spaces, line ends and comments.
    private func afterBlanks(_ from: Int) throws -> Int {
        var at = from
        while at < bytes.count {
            if Self.blanks.contains(bytes[at]) { at += 1; continue }
            guard bytes[at] == UInt8(ascii: "/") else { break }
            let line = try byte(at + 1) == UInt8(ascii: "/")
            guard try line || byte(at + 1) == UInt8(ascii: "*") else { throw Unexpected() }
            at += 2
            if line { while at < bytes.count, bytes[at] != Self.newline { at += 1 } } else {
                while try byte(at) != UInt8(ascii: "*") || byte(at + 1) != UInt8(ascii: "/") { at += 1 }
                at += 2
            }
        }
        return at
    }

    /// Past a text in double quotes.
    private func afterText(_ from: Int) throws -> Int {
        guard try byte(from) == UInt8(ascii: "\"") else { throw Unexpected() }
        var at = from + 1
        while try byte(at) != UInt8(ascii: "\"") { at += bytes[at] == UInt8(ascii: "\\") ? 2 : 1 }
        return at + 1
    }

    /// Past any value. What is inside a list only matters for finding its end.
    private func afterValue(_ from: Int) throws -> Int {
        switch try byte(from) {
        case UInt8(ascii: "\""): return try afterText(from)
        case UInt8(ascii: "{"): return try members(from).end
        case UInt8(ascii: "["):
            var at = try afterBlanks(from + 1)
            while try byte(at) != UInt8(ascii: "]") {
                at = try afterBlanks(afterValue(at))
                if try byte(at) == UInt8(ascii: ",") { at = try afterBlanks(at + 1) } else if bytes[at] != UInt8(ascii: "]") { throw Unexpected() }
            }
            return at + 1
        default:   // a number, true, false or null
            var at = from
            while at < bytes.count, Self.plain.contains(bytes[at]) { at += 1 }
            guard at > from else { throw Unexpected() }
            return at
        }
    }

    private func members(_ from: Int) throws -> (members: [Member], end: Int) {
        guard try byte(from) == UInt8(ascii: "{") else { throw Unexpected() }
        var found: [Member] = [], at = try afterBlanks(from + 1)
        while try byte(at) != UInt8(ascii: "}") {
            let start = at, name = try afterText(at), colon = try afterBlanks(name)
            guard try byte(colon) == UInt8(ascii: ":"), let key = try? JSONDecoder().decode(String.self, from: Data(bytes[start..<name])) else { throw Unexpected() }
            let value = try afterBlanks(colon + 1), end = try afterValue(value)
            at = try afterBlanks(end)
            let comma = try byte(at) == UInt8(ascii: ",") ? at : nil
            found.append(Member(key: key, start: start, value: value, end: end, comma: comma))
            if comma != nil { at = try afterBlanks(at + 1) } else if bytes[at] != UInt8(ascii: "}") { throw Unexpected() }
        }
        return (found, at + 1)
    }
}
