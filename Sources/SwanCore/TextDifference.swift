// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What differs between two texts, exactly: first by words, then by characters inside a word that changed. Goes by
//          the bytes, so two accents that look the same but are put together differently count as different, and so do
//          characters nobody can see. Those are written out by name. Reads and writes no files.
// SRP/DRY check: Pass - the only text comparison here; what is done with it is Comparison and the app's CompareView.
import Foundation

public struct TextDifference: Sendable, Equatable {
    public struct Piece: Sendable, Equatable {
        public enum Kind: Sendable { case same, removed, added }
        public let kind: Kind
        /// Exactly as it stands in the text.
        public let text: String
        /// The same for reading: what cannot be seen, or looks like what it was changed from, is followed by its name.
        public internal(set) var shown: String

        /// Swift's own == would call two differently composed accents equal.
        public static func == (one: Piece, other: Piece) -> Bool {
            one.kind == other.kind && one.text.utf8.elementsEqual(other.text.utf8) && one.shown.utf8.elementsEqual(other.shown.utf8)
        }
    }

    /// In reading order. Those that are not `added` make up the first text exactly, those that are not `removed` the second.
    public let pieces: [Piece]
    /// Places where something changed. Text replaced by other text is one place.
    public let count: Int
    /// What kind of difference it is, in words such as "3 changes" or "only the line endings differ". Empty when there is none.
    public let summary: String
    /// So little is the same that marking every word would only hide the texts. All of the first is then removed and all of
    /// the second added.
    public let isThorough: Bool
    public var isSame: Bool { count == 0 }

    public init(_ first: String, _ second: String) {
        guard !first.utf8.elementsEqual(second.utf8) else {
            (pieces, count, summary, isThorough) = (first.isEmpty ? [] : [Piece(kind: .same, text: first, shown: first)], 0, "", false)
            return
        }
        let (one, two) = (Units(first), Units(second))
        var found = Self.byWords(one, two)
        let same = found.reduce(0) { $0 + ($1.kind == .same ? $1.text.utf8.count : 0) }
        let kind = Self.kind(first, second)
        // A short name or a word that was replaced is simply one change. Only for longer texts is it worth saying.
        isThorough = kind == nil && min(first.utf8.count, second.utf8.count) > 80 && same * 4 < max(first.utf8.count, second.utf8.count)
        if isThorough { found = [Piece(kind: .removed, text: first, shown: first), Piece(kind: .added, text: second, shown: second)] }
        pieces = Self.named(found)
        count = zip([.same] + pieces.map(\.kind), pieces.map(\.kind)).count { $0 == .same && $1 != .same }
        summary = kind ?? (isThorough ? "different throughout" : count == 1 ? "1 change" : "\(count) changes")
    }

    // MARK: In words

    /// The three kinds of difference that are hard to see. Nil for any other.
    private static func kind(_ first: String, _ second: String) -> String? {
        func lines(_ text: String) -> String.UnicodeScalarView {
            var kept = String.UnicodeScalarView(), previous: Unicode.Scalar?
            for scalar in text.unicodeScalars {
                if scalar == "\n", previous == "\r" { kept.removeLast() }
                kept.append(scalar == "\r" ? "\n" : scalar)
                previous = scalar
            }
            return kept
        }
        let (one, two) = (lines(first), lines(second))
        if one.elementsEqual(two) { return "only the line endings differ" }
        if one.lazy.filter({ !isUnseen($0) }).elementsEqual(two.lazy.filter { !isUnseen($0) }) { return "only characters that cannot be seen differ" }
        if first == second { return "only the way accented letters are put together differs" }
        return nil
    }

    /// The changes with a little of what stands around them, the first text's words in [- -] and the second's in {+ +}.
    /// `around` is how much of the same text is kept beside a change. `longest` cuts one changed piece short.
    public func marked(around: Int = 60, longest: Int = .max) -> String {
        pieces.enumerated().map { index, piece in
            let text = piece.shown
            switch piece.kind {
            case .same:
                let folded = Self.folded(text, before: index == 0 ? 0 : around, after: index == pieces.count - 1 ? 0 : around)
                return folded.map { "\($0.start) […\($0.left) characters the same…] \($0.end)" } ?? text
            case .removed: return "[-\(Self.cut(text, longest))-]"
            case .added: return "{+\(Self.cut(text, longest))+}"
            }
        }.joined()
    }

    static func cut(_ text: String, _ longest: Int) -> String {
        guard longest < .max, text.count > longest else { return text }
        return "\(text.prefix(longest)) […\(text.count - longest) more characters…]"
    }

    /// The two ends of a long text that is the same in both. Nil when it is short enough to be left whole.
    public static func folded(_ text: String, before: Int, after: Int) -> (start: Substring, left: Int, end: Substring)? {
        let left = text.count - before - after
        return left > 80 ? (text.prefix(before), left, text.suffix(after)) : nil
    }

    // MARK: Splitting

    /// A text in the smallest parts worth marking: what a person sees as one character, but with anything that cannot be
    /// seen as a part of its own, unless it holds one emoji together.
    private struct Units {
        let bytes: [UInt8]
        /// Where each unit begins, and then the end of the text.
        private(set) var starts: [Int] = []
        /// Units in each word, as places in `starts`, and then the end. What is not a word is one by itself.
        private(set) var words: [Int] = []

        init(_ text: String) {
            bytes = Array(text.utf8)
            var at = 0
            var inWord = false, inSpaces = false
            func begin(_ first: Unicode.Scalar, isUnseen: Bool) {
                let isLetter = !isUnseen && TextDifference.isInWord(first), isSpace = first == " "
                if !(isLetter && inWord), !(isSpace && inSpaces) { words.append(starts.count) }
                (inWord, inSpaces) = (isLetter, isSpace)
                starts.append(at)
            }
            for character in text {
                let scalars = character.unicodeScalars, first = scalars.first!
                if scalars.count == 1 || !scalars.contains(where: TextDifference.isUnseen) || TextDifference.isWholeEmoji(scalars) {
                    begin(first, isUnseen: TextDifference.isUnseen(first))
                    at += character.utf8.count
                } else {
                    var isNew = true   // a letter's own marks stay with it
                    for scalar in scalars {
                        let unseen = TextDifference.isUnseen(scalar)
                        if isNew || unseen { begin(scalar, isUnseen: unseen) }
                        isNew = unseen
                        at += UTF8.width(scalar)
                    }
                }
            }
            words.append(starts.count)
            starts.append(at)
        }

        func text(_ units: Range<Int>) -> String { String(decoding: bytes[starts[units.lowerBound]..<starts[units.upperBound]], as: UTF8.self) }
        func bytes(_ units: Range<Int>) -> ArraySlice<UInt8> { bytes[starts[units.lowerBound]..<starts[units.upperBound]] }
    }

    /// Letters and digits. Writing without spaces between words, such as Chinese or Thai, goes letter by letter.
    private static func isInWord(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII { return scalar.properties.isAlphabetic || scalar.properties.numericType != nil || scalar == "_" }
        guard scalar.properties.isAlphabetic || scalar.properties.numericType != nil || isMark(scalar) else { return false }
        return !(scalar.properties.isIdeographic || 0x0E00...0x0FFF ~= scalar.value || 0x1000...0x109F ~= scalar.value
            || 0x1780...0x17FF ~= scalar.value || 0x3040...0x30FF ~= scalar.value)
    }

    private static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        [.nonspacingMark, .spacingMark, .enclosingMark].contains(scalar.properties.generalCategory)
    }

    /// True for a character that leaves no trace on the screen, or only a gap that looks like an ordinary space.
    static func isUnseen(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII { return (scalar.value < 0x20 && scalar != "\n" && scalar != "\t") || scalar.value == 0x7F }
        if scalar.properties.isDefaultIgnorableCodePoint || scalar.value == 0x2800 { return true }   // the last is an empty braille cell
        return [.control, .format, .lineSeparator, .paragraphSeparator, .spaceSeparator].contains(scalar.properties.generalCategory)
    }

    /// One emoji of several parts, such as a singer with a skin tone or a flag. More than its parts need, as when a message
    /// is hidden behind it, does not count.
    private static func isWholeEmoji(_ scalars: Character.UnicodeScalarView) -> Bool {
        guard let first = scalars.first, first.properties.isEmoji else { return false }
        let hidden = scalars.filter(isUnseen)
        if first.value == 0x1F3F4, hidden.allSatisfy({ 0xE0020...0xE007F ~= $0.value }) { return hidden.count <= 8 && hidden.last?.value == 0xE007F }
        guard hidden.allSatisfy({ $0.value == 0x200D || $0.value == 0xFE0F || $0.value == 0xFE0E }), !isJoiner(scalars.last!) else { return false }
        return zip(scalars, scalars.dropFirst()).allSatisfy { !(isUnseen($0) && isUnseen($1) && !($0.value == 0xFE0F && isJoiner($1))) }
    }
    private static func isJoiner(_ scalar: Unicode.Scalar) -> Bool { scalar.value == 0x200D }

    // MARK: Comparing

    private static func byWords(_ one: Units, _ two: Units) -> [Piece] {
        var pieces: [Piece] = []
        func add(_ kind: Piece.Kind, _ text: String) {
            guard !text.isEmpty else { return }
            if let last = pieces.last, last.kind == kind { pieces[pieces.count - 1] = Piece(kind: kind, text: last.text + text, shown: "") }
            else { pieces.append(Piece(kind: kind, text: text, shown: "")) }
        }
        let (first, second) = numbered(one, one.words, two, two.words)
        var gaps = changes(first, second).map { (one.words[$0.lowerBound]..<one.words[$0.upperBound], two.words[$1.lowerBound]..<two.words[$1.upperBound]) }
        // Inside each changed stretch, by character, where enough of it is left to recognise.
        var finer: [(Range<Int>, Range<Int>)] = [], isWhole: [Bool] = []
        for (left, right) in gaps {
            if let inside = byCharacters(one, left, two, right) {
                finer += inside
                isWhole += inside.map { _ in false }
            } else {
                finer.append((left, right))
                isWhole.append(true)
            }
        }
        // Two words replaced one after the other, with only a space between them that stayed, read better as one change.
        gaps = []
        for (index, gap) in finer.enumerated() {
            if index > 0, isWhole[index], isWhole[index - 1], let last = gaps.last, gap.0.lowerBound - last.0.upperBound == 1,
               !last.0.isEmpty, !last.1.isEmpty, !gap.0.isEmpty, !gap.1.isEmpty, one.bytes(last.0.upperBound..<gap.0.lowerBound).elementsEqual([0x20]) {
                gaps[gaps.count - 1] = (last.0.lowerBound..<gap.0.upperBound, last.1.lowerBound..<gap.1.upperBound)
            } else { gaps.append(gap) }
        }
        var at = 0
        for (left, right) in gaps {
            add(.same, one.text(at..<left.lowerBound))
            add(.removed, one.text(left))
            add(.added, two.text(right))
            at = left.upperBound
        }
        add(.same, one.text(at..<(one.starts.count - 1)))
        return pieces
    }

    /// Nil when less than half of the longer side is still there: then whole words read better than scattered letters.
    private static func byCharacters(_ one: Units, _ left: Range<Int>, _ two: Units, _ right: Range<Int>) -> [(Range<Int>, Range<Int>)]? {
        guard left.count > 1 || right.count > 1, !left.isEmpty, !right.isEmpty else { return nil }
        let (first, second) = numbered(one, Array(left.lowerBound...left.upperBound), two, Array(right.lowerBound...right.upperBound))
        let inside = changes(first, second)
        guard (left.count - inside.reduce(0) { $0 + $1.0.count }) * 2 >= max(left.count, right.count) else { return nil }
        return inside.map { (left.lowerBound + $0.lowerBound..<left.lowerBound + $0.upperBound, right.lowerBound + $1.lowerBound..<right.lowerBound + $1.upperBound) }
    }

    /// Both sides as numbers, the same number for the same bytes, so that comparing two parts is quick.
    private static func numbered(_ one: Units, _ first: [Int], _ two: Units, _ second: [Int]) -> ([Int], [Int]) {
        var numbers: [ArraySlice<UInt8>: Int] = [:]
        func number(_ units: Units, _ bounds: [Int]) -> [Int] {
            zip(bounds, bounds.dropFirst()).map { start, end in
                let bytes = units.bytes(start..<end)
                if let known = numbers[bytes] { return known }
                numbers[bytes] = numbers.count
                return numbers.count - 1
            }
        }
        return (number(one, first), number(two, second))
    }

    /// The stretches that differ, in order. Everything between them is the same on both sides.
    static func changes(_ first: [Int], _ second: [Int]) -> [(Range<Int>, Range<Int>)] {
        var same: [(Int, Int, Int)] = []   // start in the first, start in the second, length
        match(first, 0..<first.count, second, 0..<second.count, depth: 0, &same)
        var found: [(Range<Int>, Range<Int>)] = [], (x, y) = (0, 0)
        for (a, b, length) in same + [(first.count, second.count, 0)] {
            if a > x || b > y { found.append((x..<a, y..<b)) }
            (x, y) = (a + length, b + length)
        }
        return found
    }

    /// How many differences are looked for at once. The work grows with its square, so it bounds the time; a stretch
    /// with more is first cut at whatever occurs once on both sides.
    private static let most = 300

    private static func match(_ first: [Int], _ left: Range<Int>, _ second: [Int], _ right: Range<Int>, depth: Int, _ same: inout [(Int, Int, Int)]) {
        var (left, right) = (left, right)
        var start = 0
        while start < min(left.count, right.count), first[left.lowerBound + start] == second[right.lowerBound + start] { start += 1 }
        if start > 0 { same.append((left.lowerBound, right.lowerBound, start)) }
        (left, right) = (left.lowerBound + start..<left.upperBound, right.lowerBound + start..<right.upperBound)
        var end = 0
        while end < min(left.count, right.count), first[left.upperBound - 1 - end] == second[right.upperBound - 1 - end] { end += 1 }
        let tail = (left.upperBound - end, right.upperBound - end, end)
        (left, right) = (left.lowerBound..<tail.0, right.lowerBound..<tail.1)
        defer { if end > 0 { same.append(tail) } }   // it comes after whatever is found in between
        guard !left.isEmpty, !right.isEmpty else { return }

        let (path, isWhole) = shortest(first, left, second, right)
        if !isWhole, depth < 12, case let anchors = anchors(first, left, second, right), !anchors.isEmpty {
            var (x, y) = (left.lowerBound, right.lowerBound)
            for (a, b, length) in anchors + [(left.upperBound, right.upperBound, 0)] {
                match(first, x..<a, second, y..<b, depth: depth + 1, &same)
                if length > 0 { same.append((a, b, length)) }
                (x, y) = (a + length, b + length)
            }
            return
        }
        same += path.steps
        // Nothing to cut at, so what was found is kept and the search goes on from where it got furthest. It does not look
        // for cuts again there: doing that at every step would take minutes on a long text.
        if !isWhole { match(first, path.end.0..<left.upperBound, second, path.end.1..<right.upperBound, depth: 12, &same) }
    }

    /// Myers' shortest way from one text to the other, given up after `most` differences. Then it is the way to the
    /// furthest place it reached.
    private static func shortest(_ first: [Int], _ left: Range<Int>, _ second: [Int], _ right: Range<Int>) -> (path: (steps: [(Int, Int, Int)], end: (Int, Int)), isWhole: Bool) {
        let (n, m) = (left.count, right.count), limit = min(most, n + m)
        var furthest = [Int](repeating: 0, count: 2 * limit + 3), rounds: [[Int]] = []
        let middle = limit + 1
        func path(_ x: Int, _ y: Int, _ last: Int) -> [(Int, Int, Int)] {
            var (x, y) = (x, y), steps: [(Int, Int, Int)] = []
            for round in stride(from: last, through: 0, by: -1) {
                let before = rounds[round], k = x - y
                // rounds[r] holds what round r began with, for the diagonals -r...r with one more on each side.
                func at(_ k: Int) -> Int { before[k + round + 1] }
                let isDown = round == 0 || k == -round || (k != round && at(k - 1) < at(k + 1))
                let from = round == 0 ? 0 : isDown ? at(k + 1) : at(k - 1) + 1
                if x > from { steps.append((left.lowerBound + from, right.lowerBound + from - k, x - from)) }
                guard round > 0 else { break }
                x = isDown ? from : from - 1
                y = x - (isDown ? k + 1 : k - 1)
            }
            return steps.reversed()
        }
        for round in 0...limit {
            rounds.append(Array(furthest[(middle - round - 1)...(middle + round + 1)]))
            for k in stride(from: -round, through: round, by: 2) {
                let isDown = k == -round || (k != round && furthest[middle + k - 1] < furthest[middle + k + 1])
                var x = round == 0 ? 0 : isDown ? furthest[middle + k + 1] : furthest[middle + k - 1] + 1
                // Beyond an edge there is nothing; such a diagonal only has to stay out of the way.
                while x < n, x - k < m, x - k >= 0, first[left.lowerBound + x] == second[right.lowerBound + x - k] { x += 1 }
                furthest[middle + k] = x
                if x >= n, x - k >= m { return ((path(n, m, round), (left.upperBound, right.upperBound)), true) }
            }
        }
        let best = stride(from: -limit, through: limit, by: 2).map { (x: furthest[middle + $0], y: furthest[middle + $0] - $0) }
            .filter { $0.x <= n && $0.y <= m && $0.y >= 0 }.max { $0.x + $0.y < $1.x + $1.y }
        guard let best else { return (([], (left.upperBound, right.upperBound)), true) }
        return ((path(best.x, best.y, limit), (left.lowerBound + best.x, right.lowerBound + best.y)), false)
    }

    /// Runs that occur exactly once on each side, in an order both sides share. Long runs first: they are the surest.
    private static func anchors(_ first: [Int], _ left: Range<Int>, _ second: [Int], _ right: Range<Int>) -> [(Int, Int, Int)] {
        for length in [8, 4, 1] where left.count >= length && right.count >= length {
            // Nil once a run was seen a second time.
            func once(_ side: [Int], _ range: Range<Int>) -> [ArraySlice<Int>: Int?] {
                var seen: [ArraySlice<Int>: Int?] = [:]
                for at in range.lowerBound...(range.upperBound - length) {
                    let run = side[at..<at + length]
                    seen.updateValue(seen[run] == nil ? at : nil, forKey: run)
                }
                return seen
            }
            let there = once(second, right)
            let pairs = once(first, left).compactMap { run, at in at.flatMap { a in (there[run] ?? nil).map { (a, $0) } } }.sorted { $0.0 < $1.0 }
            // The longest row of pairs that goes forward on both sides.
            var ends: [Int] = [], before = [Int](repeating: -1, count: pairs.count)
            for (index, pair) in pairs.enumerated() {
                var (low, high) = (0, ends.count)
                while low < high {
                    let half = (low + high) / 2
                    if pairs[ends[half]].1 < pair.1 { low = half + 1 } else { high = half }
                }
                if low > 0 { before[index] = ends[low - 1] }
                if low == ends.count { ends.append(index) } else { ends[low] = index }
            }
            var row: [(Int, Int)] = [], next = ends.last ?? -1
            while next >= 0 { row.append(pairs[next]); next = before[next] }
            // Runs overlap, so each one after the first gives only what is new, and only on the same diagonal.
            var found: [(Int, Int, Int)] = []
            for (a, b) in row.reversed() {
                guard let last = found.last else { found.append((a, b, length)); continue }
                let (endA, endB) = (last.0 + last.2, last.1 + last.2)
                if a - last.0 == b - last.1, a <= endA { found[found.count - 1].2 = a + length - last.0 }
                else if a >= endA, b >= endB { found.append((a, b, length)) }
            }
            if !found.isEmpty { return found }
        }
        return []
    }

    // MARK: Names for what cannot be seen

    /// Writes names into the changed pieces.
    private static func named(_ pieces: [Piece]) -> [Piece] {
        pieces.enumerated().map { index, piece in
            var piece = piece
            guard piece.kind != .same else { piece.shown = piece.text; return piece }
            let other = piece.kind == .removed ? pieces[(index + 1)...].first.flatMap { $0.kind == .added ? $0 : nil } : index > 0 && pieces[index - 1].kind == .removed ? pieces[index - 1] : nil
            piece.shown = named(piece.text, against: other?.text)
            return piece
        }
    }

    /// In or near the alphabets whose letters can pass for Latin ones: accents, Greek, Cyrillic, wide and mathematical letters.
    private static func isLookalike(_ scalar: Unicode.Scalar) -> Bool {
        [0x80...0x058F, 0x13A0...0x13FF, 0x1C80...0x1FFF, 0x2010...0x2060, 0x2100...0x218F, 0xFF00...0xFFEF, 0x1D400...0x1D7FF].contains { $0.contains(scalar.value) }
    }

    static func named(_ text: String, against other: String?) -> String {
        // Only white space changed: then even an ordinary space or a new line needs its name.
        let isBlank = text.unicodeScalars.allSatisfy { isUnseen($0) || $0.properties.isWhitespace }
        // One letter for another, such as a Cyrillic а for a Latin a.
        let isLetter = text.count <= 2 && (other?.count ?? 9) <= 2
        // Differently composed accents, wherever they are in a longer piece.
        let twins = other.map { Dictionary($0.filter { $0.utf8.count > 1 }.map { ($0, Array($0.utf8)) }) { first, _ in first } } ?? [:]
        // An emoji is spelled out only when the other side has the same one without its unseen parts, or with others.
        // Looked up as bytes: Swift's own contains goes character by character, which took a minute with thousands of emoji.
        let plainOther = Data((other.map { String(String.UnicodeScalarView($0.unicodeScalars.filter { !isUnseen($0) })) } ?? "").utf8)
        var shown = "", waiting: [Unicode.Scalar] = [], isLatin = false
        let characters = Array(text)
        func finish() {
            if !waiting.isEmpty { shown += "⟨\(names(waiting))⟩" }
            waiting = []
        }
        for (at, character) in characters.enumerated() {
            let scalars = Array(character.unicodeScalars)
            // A letter that passes for a Latin one in the middle of a Latin word.
            let isForeign = isLookalike(scalars[0]) && scalars[0].properties.isAlphabetic && scalars[0].properties.name?.hasPrefix("LATIN") != true
            let next = at + 1 < characters.count ? characters[at + 1].unicodeScalars.first : nil
            let isMixed = isForeign && (isLatin || next.map { $0.isASCII && $0.properties.isAlphabetic } == true)
            if !isForeign { isLatin = scalars[0].isASCII && scalars[0].properties.isAlphabetic }
            if isBlank {
                waiting += scalars
                if scalars.contains("\n") { finish(); shown += "\n" }   // so the lines still stand under each other
            } else if scalars.allSatisfy(isUnseen) {
                waiting += scalars
            } else {
                finish()
                let isTwin = twins[character].map { !$0.elementsEqual(character.utf8) } ?? false
                if scalars == ["\r", "\n"] {
                    shown += "⟨carriage return⟩\n"
                } else if isWholeEmoji(character.unicodeScalars), !isTwin {
                    let plain = String(String.UnicodeScalarView(scalars.filter { !isUnseen($0) }))
                    shown += String(character) + (scalars.contains(where: isUnseen) && plainOther.range(of: Data(plain.utf8)) != nil ? "⟨\(names(scalars))⟩" : "")
                } else if isTwin || isMixed || scalars.contains(where: isUnseen) || (isLetter && scalars.contains(where: isLookalike)) {
                    // What is hidden behind a character stands after it, so an emoji stays whole.
                    let isWhole = isTwin || isMixed || isLetter
                    shown += (isWhole ? String(character) : String(String.UnicodeScalarView(scalars.filter { !isUnseen($0) })))
                        + "⟨\(names(isWhole ? scalars : scalars.filter(isUnseen)))⟩"
                } else { shown.append(character) }
            }
        }
        finish()
        return shown
    }

    /// The names in a row, with repeats counted and hidden letters spelled out.
    private static func names(_ scalars: [Unicode.Scalar]) -> String {
        var parts: [(name: String, count: Int)] = [], hidden = ""
        func finish() {
            if !hidden.isEmpty { parts.append(("hidden tag letters “\(hidden)”", 1)) }
            hidden = ""
        }
        for scalar in scalars {
            // Tag characters are ordinary letters moved out of sight, one for one.
            if 0xE0020...0xE007E ~= scalar.value, let letter = Unicode.Scalar(scalar.value - 0xE0000) { hidden.unicodeScalars.append(letter); continue }
            finish()
            let name = name(scalar)
            if parts.last?.name == name { parts[parts.count - 1].count += 1 } else { parts.append((name, 1)) }
        }
        finish()
        return parts.map { $0.count == 1 ? $0.name : "\($0.name) ×\($0.count)" }.joined(separator: ", ")
    }

    private static func name(_ scalar: Unicode.Scalar) -> String {
        let plain: [Unicode.Scalar: String] = ["\n": "line feed", "\r": "carriage return", "\t": "tab", "\0": "null", "\u{1B}": "escape", "\u{7F}": "delete", "\u{FEFF}": "byte order mark"]
        return plain[scalar] ?? scalar.properties.name?.lowercased() ?? "U+\(String(format: "%04X", scalar.value))"
    }
}
