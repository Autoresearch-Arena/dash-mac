// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Decides which words of a message change, and into what: the ones you set by hand, and out of the rest as many
//          as the slider asks for. Used by the Mix screen.
// SRP/DRY check: Pass - choosing only. Changing a piece is the app's ChainRunner, with DashEngine and Scripts.
import Foundation

/// What a word turns into: one name from the Transform board, or several run one after another.
public struct Look: Codable, Sendable {
    public var steps: [ChainStep]
    public init(_ steps: [ChainStep]) { self.steps = steps }

    /// Stays as it is, whatever the slider says.
    public static let plain = Look([])
}

/// The same steps with the same settings. A step's own id only tells two places in a chain apart.
extension Look: Hashable {
    public static func == (one: Look, other: Look) -> Bool {
        one.steps.elementsEqual(other.steps) { $0.transform == $1.transform && $0.param == $1.param }
    }
    public func hash(into hasher: inout Hasher) {
        for step in steps { hasher.combine(step.transform); hasher.combine(step.param) }
    }
}

/// How the words you did not set by hand change. Nothing in it belongs to one message, so it can be saved and used again.
public struct Mix: Codable, Sendable, Hashable {
    /// Taken in turn, so each gets about as many words as the others.
    public var looks: [Look] = []
    /// The share of those words that changes, from 0 to 1.
    public var amount = 0.4
    /// Neighbours with the same look are changed as one piece, with the space between them.
    public var joins = false
    public init() {}
}

public struct SavedMix: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public var mix: Mix
    public var id: String { name }
    public init(name: String, mix: Mix) { (self.name, self.mix) = (name, mix) }
}

public struct MixWord: Sendable, Hashable {
    /// Where it is in the message, counted as the Mac's text boxes count.
    public let range: NSRange
    public let text: String
    /// Part of an address, a {{marker}} or an HTML tag. The slider leaves it alone; you can still set it by hand.
    public let isKept: Bool
    public init(range: NSRange, text: String, isKept: Bool) { (self.range, self.text, self.isKept) = (range, text, isKept) }
}

/// A piece of the message that is changed in one go: a word, or neighbours joined.
public struct MixRun: Sendable, Hashable {
    public let range: NSRange
    public let text: String
    public let look: Look
    /// The words in it, by number.
    public let words: ClosedRange<Int>
    public init(range: NSRange, text: String, look: Look, words: ClosedRange<Int>) {
        (self.range, self.text, self.look, self.words) = (range, text, look, words)
    }
}

public enum Mixer {
    /// The words of a message, in order. Spaces, punctuation and emoji are between them and never change.
    public static func words(in text: String) -> [MixWord] {
        let whole = NSRange(location: 0, length: text.utf16.count)
        var places = kept.matches(in: text, range: whole).map(\.range)[...]
        var words: [MixWord] = []
        (text as NSString).enumerateSubstrings(in: whole, options: .byWords) { word, range, _, _ in
            guard var word else { return }
            // Comes from the Mac's own string type, whose bytes are slow to read, and they are read on every key press.
            word.makeContiguousUTF8()
            while let place = places.first, NSMaxRange(place) <= range.location { places.removeFirst() }
            let isKept = places.first.map { $0.location < NSMaxRange(range) } ?? false
            words.append(MixWord(range: range, text: word, isKept: isKept))
        }
        return words
    }

    /// The look of every word that has one, by its number. Raising the amount only adds words, and typing elsewhere in the
    /// message does not deal them out anew. Another `shuffle` picks others.
    public static func looks(for words: [MixWord], byHand: [Int: Look], mix: Mix, shuffle: Int) -> [Int: Look] {
        guard !mix.looks.isEmpty, mix.amount > 0 else { return byHand }
        var seen: [String: Int] = [:]
        var free: [(number: UInt64, word: Int)] = []
        for (index, word) in words.enumerated() {
            let text = word.text.lowercased()
            // Words that are not free count too. Otherwise setting one by hand would give its later twins new numbers.
            let time = seen[text, default: 0]
            seen[text] = time + 1
            if byHand[index] == nil, !word.isKept { free.append((number(text, time: time, shuffle: shuffle), index)) }
        }
        free.sort { ($0.number, $0.word) < ($1.number, $1.word) }
        // The tiny bit less keeps 55% of 100 words at 55, which multiplies out to slightly more than that.
        let count = Int((Double(free.count) * min(mix.amount, 1) - 1e-9).rounded(.up))
        var looks = byHand
        for (turn, pick) in free.prefix(count).enumerated() { looks[pick.word] = mix.looks[turn % mix.looks.count] }
        return looks
    }

    /// The pieces to change, in order. Words that stay as they are have none.
    public static func runs(in text: String, words: [MixWord], looks: [Int: Look], joins: Bool) -> [MixRun] {
        let whole = text as NSString
        var runs: [MixRun] = []
        for (index, word) in words.enumerated() {
            guard let look = looks[index], look != .plain else { continue }
            // An unset word in between, kept or not, breaks the run, because only the word right before this one counts.
            if joins, let last = runs.last, last.words.upperBound == index - 1, last.look == look {
                let end = NSMaxRange(last.range)
                let between = whole.substring(with: NSRange(location: end, length: word.range.location - end))
                if between.unicodeScalars.allSatisfy(joinable.contains) {
                    let range = NSUnionRange(last.range, word.range)
                    runs[runs.count - 1] = MixRun(range: range, text: whole.substring(with: range), look: look,
                                                  words: last.words.lowerBound...index)
                    continue
                }
            }
            runs.append(MixRun(range: word.range, text: word.text, look: look, words: index...index))
        }
        return runs
    }

    /// What you set by hand, moved along with its words after the message was edited.
    public static func carry(_ byHand: [Int: Look], from old: [MixWord], to new: [MixWord]) -> [Int: Look] {
        guard !byHand.isEmpty else { return [:] }
        func same(_ one: MixWord, _ other: MixWord) -> Bool { one.text.utf8.elementsEqual(other.text.utf8) }

        // Almost every edit is in one spot, so the start and the end are the same and only the middle needs comparing.
        let shorter = min(old.count, new.count)
        var start = 0, end = 0
        while start < shorter, same(old[start], new[start]) { start += 1 }
        while end < shorter - start, same(old[old.count - 1 - end], new[new.count - 1 - end]) { end += 1 }
        let oldEnd = old.count - end, newEnd = new.count - end

        var moved: [Int: Look] = [:]
        for (index, look) in byHand {
            if index < start { moved[index] = look }
            if index >= oldEnd, index < old.count { moved[index + new.count - old.count] = look }
        }
        let middle = byHand.filter { (start..<oldEnd).contains($0.key) }
        guard !middle.isEmpty else { return moved }

        var last = (old: start - 1, new: start - 1)
        for pair in pairs(old, start..<oldEnd, new, start..<newEnd) + [(oldEnd, newEnd)] {
            // One word where there was one word: a typo was fixed, so it keeps its look.
            if pair.old - last.old == 2, pair.new - last.new == 2, let look = middle[last.old + 1] { moved[last.new + 1] = look }
            if let look = middle[pair.old] { moved[pair.new] = look }
            last = pair
        }
        return moved
    }

    /// Which word became which, in order, for the words that are in both lists.
    private static func pairs(_ old: [MixWord], _ oldPart: Range<Int>, _ new: [MixWord], _ newPart: Range<Int>) -> [(old: Int, new: Int)] {
        // Bytes, because Swift's own comparing treats differently composed accents as equal.
        var numbers: [[UInt8]: Int] = [:]
        func numbered(_ word: MixWord) -> Int {
            let bytes = Array(word.text.utf8)
            if let number = numbers[bytes] { return number }
            numbers[bytes] = numbers.count
            return numbers.count - 1
        }
        let before = oldPart.map { (place: $0, number: numbered(old[$0])) }
        let after = newPart.map { (place: $0, number: numbered(new[$0])) }
        // Words that are only on one side cannot match. Without them a whole new message is compared quickly too.
        let inBefore = Set(before.map(\.number)), inAfter = Set(after.map(\.number))
        let left = before.filter { inAfter.contains($0.number) }, right = after.filter { inBefore.contains($0.number) }

        var removed = Set<Int>(), inserted = Set<Int>()
        for change in right.map(\.number).difference(from: left.map(\.number)) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        let stayed = left.indices.filter { !removed.contains($0) }, arrived = right.indices.filter { !inserted.contains($0) }
        return zip(stayed, arrived).map { (left[$0].place, right[$1].place) }
    }

    /// A word's place in the queue for the slider. Swift's own Hasher gives other numbers after every launch.
    private static func number(_ text: String, time: Int, shuffle: Int) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325   // FNV-1a
        func add(_ byte: UInt8) { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        text.utf8.forEach(add)
        for value in [time, shuffle] { withUnsafeBytes(of: Int64(value).littleEndian) { $0.forEach(add) } }
        // FNV alone leaves similar words close together. This is MurmurHash3's last step, which spreads them out.
        hash = (hash ^ (hash >> 33)) &* 0xff51_afd7_ed55_8ccd
        hash = (hash ^ (hash >> 33)) &* 0xc4ce_b9fe_1a85_ec53
        return hash ^ (hash >> 33)
    }

    /// What may stand between two words that are changed as one piece. Line breaks are in neither set.
    private static let joinable = CharacterSet.whitespaces.union(.punctuationCharacters)

    /// Web and mail addresses, site names, {{markers}}, HTML tags and HTML's codes for signs.
    /// All but the last three patterns are the ones Scripts leaves alone. The doubled plus signs stop the search from going
    /// back over what it has read, which is slow on long odd text.
    private static let kept: NSRegularExpression = {
        let marker = #"\{\{(?:[^{}]++|\{(?!\{)|\}(?!\}))*+\}\}"#
        let sites = "com|org|net|edu|gov|io|ai|app|dev|co|uk|info|example|test"
        let patterns = [
            #"(?:https?|ftp)://(?:\#(marker)|[^\s<>"{}])+"#,
            #"(?:mailto:|\bwww\.)(?:\#(marker)|[^\s<>"{}])+"#,
            #"(?<![\w.+%-])(?:\#(marker)|[\w.+%-])++@[\w-]++(?:\.[\w-]++)+"#,
            #"(?<![\w.-])(?:[\w-]++\.)+(?:\#(sites))\b(?:/(?:\#(marker)|[^\s<>"{}])*)?"#,
            marker,
            #"<!--[\s\S]*?-->"#,
            #"</?[a-z](?:[^<>"']++|"[^"]*+"|'[^']*+')*+>"#,
            #"&(?:[a-z][a-z0-9]*+|#[0-9]++|#x[0-9a-f]++);"#,
        ]
        return try! NSRegularExpression(pattern: patterns.joined(separator: "|"), options: .caseInsensitive)
    }()
}
