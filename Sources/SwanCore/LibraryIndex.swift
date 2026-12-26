// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Finds things in the library: every word has to be there, in any order, whatever the capitals and accents. The
//          best come first: a word in the title counts most, then tags, folder and address, then the text. Holds its own
//          copy of every text without capitals and accents, as bytes, so a shelf of long papers is searched while you type.
// SRP/DRY check: Pass - the app's PastModel.plain folds past attempts the same way for its own list, which has no order of
//          best first; the texts themselves are LibraryStore's.
import Foundation

public struct LibraryIndex: Sendable {
    private struct Page: Sendable {
        let title, place: [UInt8]
        var words: [UInt8]
        /// The text of a source's file. Kept when only the item changes.
        var file: [UInt8] = []
        let changed: Date
    }
    private var pages: [String: Page] = [:]

    public init() {}

    /// Tags and the rest are joined so that no word can match across two of them.
    public mutating func put(_ item: Library.Item) {
        pages[item.id] = Page(title: Self.plain(item.title), place: Self.plain(([item.place] + item.tags).joined(separator: "\n")), words: Self.plain(item.words),
                              file: pages[item.id]?.file ?? [], changed: item.changed)
    }
    public mutating func put(file text: [UInt8], of id: String) { pages[id]?.file = text }
    public mutating func remove(_ id: String) { pages[id] = nil }

    /// Without capitals and accents. Letters that can be written in two ways, such as Korean ones, come out the same way.
    public static func plain(_ text: String) -> [UInt8] {
        Array(text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).precomposedStringWithCanonicalMapping.utf8)
    }

    /// The ids of what matches, best first. Nothing for a search without words.
    public func search(_ query: String) -> [String] {
        let whole = Self.plain(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let words = query.split(whereSeparator: \.isWhitespace).map { Self.plain(String($0)) }.filter { !$0.isEmpty }
        guard !words.isEmpty else { return [] }
        let found = pages.compactMap { id, page -> (id: String, points: Int, changed: Date)? in
            var points = page.title == whole ? 100 : page.title.starts(with: whole) ? 30 : 0
            for word in words {
                if let at = Self.find(word, in: page.title) { points += at == 0 || page.title[at - 1] == 0x20 ? 12 : 8 }
                else if Self.find(word, in: page.place) != nil { points += 5 }
                else if Self.find(word, in: page.words) != nil { points += 2 }
                else if Self.find(word, in: page.file) != nil { points += 1 }
                else { return nil }
            }
            return (id, points, page.changed)
        }
        // Newer first among equals, and then by id, so the order never changes by itself.
        return found.sorted { ($0.points, $0.changed, $1.id) > ($1.points, $1.changed, $0.id) }.map(\.id)
    }

    private static func find(_ word: [UInt8], in text: [UInt8]) -> Int? {
        text.withUnsafeBytes { text in
            word.withUnsafeBytes { word in
                guard let start = text.baseAddress, let wanted = word.baseAddress, let at = memmem(start, text.count, wanted, word.count) else { return nil }
                return start.distance(to: UnsafeRawPointer(at))
            }
        }
    }

    /// Where the first of the words stands in a text, counted in characters, and the words around it.
    public static func glimpse(of query: String, in text: String) -> (offset: Int, text: String)? {
        for word in query.split(whereSeparator: \.isWhitespace) {
            guard let at = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) else { continue }
            let from = text.index(at.lowerBound, offsetBy: -60, limitedBy: text.startIndex) ?? text.startIndex
            let to = text.index(at.upperBound, offsetBy: 80, limitedBy: text.endIndex) ?? text.endIndex
            return (text.distance(from: text.startIndex, to: at.lowerBound), text[from..<to].split(whereSeparator: \.isWhitespace).joined(separator: " "))
        }
        return nil
    }
}
