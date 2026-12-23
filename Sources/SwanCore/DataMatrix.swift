// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Makes a Data Matrix code (ISO/IEC 16022, ECC 200), which macOS can read but not make.
// SRP/DRY check: Pass - the pattern only; drawing it as text is ScanCodes.swift.
import Foundation

enum DataMatrix {
    /// The smallest code that holds the text, without an empty edge. Throws when no size does.
    static func squares(for text: String) throws -> Squares {
        let bytes = [UInt8](text.utf8)
        // Two digits to a codeword is the densest there is, so anything longer needs no trying.
        if bytes.count <= 2 * 1558 {
            let ways: [(Int) -> [UInt8]?]
            if bytes.allSatisfy({ $0 < 128 }) {
                let (plain, c40, small) = (ascii(bytes), Triples(bytes, lowercase: false), Triples(bytes, lowercase: true))
                ways = [{ plain.count <= $0 ? plain : nil }, c40.codewords, small.codewords, { base256(bytes, after: [], room: $0) }]
            } else {
                // 241 27 says that the bytes after it are UTF-8. Without it, readers guess.
                ways = [{ base256(bytes, after: [241, 27], room: $0) }]
            }
            for size in sizes {
                for way in ways {
                    if let codewords = way(size.data) { return draw(withChecks(padded(codewords, to: size.data), size), size) }
                }
            }
        }
        throw EngineError(message: "the text is too long: keep it to about 1,550 characters, or fewer with accents, emoji or other scripts")
    }

    // MARK: Sizes

    private struct Size {
        /// Squares from top to bottom and from left to right, edges included.
        let height, width: Int
        /// How many framed regions the code is made of, down and across.
        let down, across: Int
        /// Codewords that carry the text, codewords that repair damage, and how many blocks both are dealt out to.
        let data, check, blocks: Int

        init(_ height: Int, _ width: Int, _ down: Int, _ across: Int, _ data: Int, _ check: Int, _ blocks: Int) {
            (self.height, self.width, self.down, self.across) = (height, width, down, across)
            (self.data, self.check, self.blocks) = (data, check, blocks)
        }
    }

    /// Smallest area first, and the square before a rectangle of the same area.
    private static let sizes: [Size] = [
        // height, width, regions down, regions across, text codewords, check codewords, blocks
        Size(10, 10, 1, 1, 3, 5, 1), Size(12, 12, 1, 1, 5, 7, 1), Size(14, 14, 1, 1, 8, 10, 1), Size(16, 16, 1, 1, 12, 12, 1),
        Size(18, 18, 1, 1, 18, 14, 1), Size(20, 20, 1, 1, 22, 18, 1), Size(22, 22, 1, 1, 30, 20, 1), Size(24, 24, 1, 1, 36, 24, 1),
        Size(26, 26, 1, 1, 44, 28, 1), Size(32, 32, 2, 2, 62, 36, 1), Size(36, 36, 2, 2, 86, 42, 1), Size(40, 40, 2, 2, 114, 48, 1),
        Size(44, 44, 2, 2, 144, 56, 1), Size(48, 48, 2, 2, 174, 68, 1), Size(52, 52, 2, 2, 204, 84, 2), Size(64, 64, 4, 4, 280, 112, 2),
        Size(72, 72, 4, 4, 368, 144, 4), Size(80, 80, 4, 4, 456, 192, 4), Size(88, 88, 4, 4, 576, 224, 4), Size(96, 96, 4, 4, 696, 272, 4),
        Size(104, 104, 4, 4, 816, 336, 6), Size(120, 120, 6, 6, 1050, 408, 6), Size(132, 132, 6, 6, 1304, 496, 8), Size(144, 144, 6, 6, 1558, 620, 10),
        Size(8, 18, 1, 1, 5, 7, 1), Size(8, 32, 1, 2, 10, 11, 1), Size(12, 26, 1, 1, 16, 14, 1),
        Size(12, 36, 1, 2, 22, 18, 1), Size(16, 36, 1, 2, 32, 24, 1), Size(16, 48, 1, 2, 49, 28, 1),
    ].sorted { ($0.height * $0.width, $0.height == $0.width ? 0 : 1) < ($1.height * $1.width, $1.height == $1.width ? 0 : 1) }

    // MARK: Text to codewords

    /// One codeword to a character, or to two digits in a row.
    private static func ascii(_ bytes: some Collection<UInt8>) -> [UInt8] {
        let bytes = Array(bytes), digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        var result: [UInt8] = [], i = 0
        while i < bytes.count {
            if i + 1 < bytes.count, digits.contains(bytes[i]), digits.contains(bytes[i + 1]) {
                result.append(130 + 10 * (bytes[i] - 48) + (bytes[i + 1] - 48))
                i += 2
            } else {
                result.append(bytes[i] + 1)
                i += 1
            }
        }
        return result
    }

    /// C40, and Text, which is the same with capitals and small letters swapped: three values to two codewords. A space, a
    /// digit or a favoured letter is one value, anything else two.
    private struct Triples {
        /// Everything up to the last whole triple, with the codeword that starts this way of writing.
        private var body: [UInt8]
        /// What is left over, as ASCII.
        private var tail: [UInt8] = []

        init(_ bytes: [UInt8], lowercase: Bool) {
            body = [lowercase ? 239 : 230]
            var values: [Int] = [], end = bytes.count
            // Where each character starts, so that whole characters can be taken off the end.
            var starts: [Int] = []
            for byte in bytes {
                starts.append(values.count)
                values += Self.values(byte, lowercase)
            }
            if values.count % 3 == 2 { values.append(0) }
            while values.count % 3 != 0 {
                end -= 1
                values.removeSubrange(starts[end]...)
            }
            for i in stride(from: 0, to: values.count, by: 3) {
                let packed = 1600 * values[i] + 40 * values[i + 1] + values[i + 2] + 1
                body += [UInt8(packed >> 8), UInt8(packed & 255)]
            }
            tail = DataMatrix.ascii(bytes[end...])
        }

        /// 254 goes back to ASCII. A code that is full, or has room for just one more codeword, goes back without it.
        func codewords(room: Int) -> [UInt8]? {
            if body.count + tail.count == room, tail.count <= 1 { return body + tail }
            return body.count + 1 + tail.count <= room ? body + [254] + tail : nil
        }

        /// 0, 1 and 2 in front pick one of three further sets.
        private static func values(_ byte: UInt8, _ lowercase: Bool) -> [Int] {
            let code = Int(byte)
            switch code {
            case 32: return [3]
            case 48...57: return [code - 44]
            case 65...90: return lowercase ? [2, code - 64] : [code - 51]
            case 97...122: return lowercase ? [code - 83] : [2, code - 96]
            case 0...31: return [0, code]
            case 33...47: return [1, code - 33]
            case 58...64: return [1, code - 43]
            case 91...95: return [1, code - 69]
            default: return [2, code - 96]
            }
        }
    }

    /// The bytes as they are, after their number. Number and bytes are scrambled by position, as the standard asks.
    private static func base256(_ bytes: [UInt8], after start: [UInt8], room: Int) -> [UInt8]? {
        let count = bytes.count, free = room - start.count - 1
        let length: [UInt8]
        if count <= 249, count + 1 <= free {
            length = [UInt8(count)]
        } else if count > 249, count + 2 <= free {
            length = [UInt8(count / 250 + 249), UInt8(count % 250)]
        } else if count + 1 == free {
            length = [0]   // All the way to the end.
        } else {
            return nil
        }
        var result = start + [231]
        for byte in length + bytes { result.append(UInt8((Int(byte) + 149 * (result.count + 1) % 255 + 1) % 256)) }
        return result
    }

    /// 129 ends the text. What fills the rest is scrambled, so that it makes no pattern.
    private static func padded(_ codewords: [UInt8], to count: Int) -> [UInt8] {
        var result = codewords
        if result.count < count { result.append(129) }
        while result.count < count {
            let value = 129 + 149 * (result.count + 1) % 253 + 1
            result.append(UInt8(value > 254 ? value - 254 : value))
        }
        return result
    }

    // MARK: Check codewords (Reed-Solomon)

    /// Powers of 2 in the field of 256 numbers that Data Matrix uses, twice over to save a remainder, and their logarithms.
    private static let (powers, logs): ([UInt8], [Int]) = {
        var powers = [UInt8](repeating: 0, count: 510), logs = [Int](repeating: 0, count: 256), value = 1
        for i in 0..<255 {
            (powers[i], powers[i + 255], logs[value]) = (UInt8(value), UInt8(value), i)
            value <<= 1
            if value > 255 { value ^= 0x12D }
        }
        return (powers, logs)
    }()

    private static func times(_ a: UInt8, _ b: UInt8) -> UInt8 { a == 0 || b == 0 ? 0 : powers[logs[Int(a)] + logs[Int(b)]] }

    /// Codewords are dealt out to the blocks in turn, and the check codewords carry on where the text stopped. That matters only
    /// for 144 by 144, where the last two blocks get one codeword of text fewer.
    private static func withChecks(_ data: [UInt8], _ size: Size) -> [UInt8] {
        let count = size.check / size.blocks
        // The product of (x - 2^1) to (x - 2^count), highest power first and its leading 1 left out.
        var divisor = [UInt8](repeating: 0, count: count - 1) + [1]
        for root in 1...count {
            for i in 0..<count { divisor[i] = times(divisor[i], powers[root]) ^ (i + 1 < count ? divisor[i + 1] : 0) }
        }
        var result = data + [UInt8](repeating: 0, count: size.check)
        for block in 0..<size.blocks {
            var rest = [UInt8](repeating: 0, count: count)
            for i in stride(from: block, to: data.count, by: size.blocks) {
                let factor = data[i] ^ rest[0]
                for j in 0..<count { rest[j] = (j + 1 < count ? rest[j + 1] : 0) ^ times(divisor[j], factor) }
            }
            let places = (data.count..<result.count).filter { $0 % size.blocks == block }
            for (place, value) in zip(places, rest) { result[place] = value }
        }
        return result
    }

    // MARK: Codewords to squares

    private static func draw(_ codewords: [UInt8], _ size: Size) -> Squares {
        let (tall, wide) = (size.height / size.down, size.width / size.across)
        let inside = placed(codewords, size.height - 2 * size.down, size.width - 2 * size.across)
        return Squares(rows: (0..<size.height).map { row in
            (0..<size.width).map { column in
                let (y, x) = (row % tall, column % wide)
                // Each region has a dark edge on the left and below, and a dotted one on top and on the right.
                if x == 0 || y == tall - 1 { return true }
                if y == 0 { return x % 2 == 0 }
                if x == wide - 1 { return y % 2 == 1 }
                return inside[row - 1 - 2 * (row / tall)][column - 1 - 2 * (column / wide)]
            }
        })
    }

    /// The standard's own walk (annex F): each codeword is a small L-shaped tile, laid in diagonal sweeps, up and then down.
    private static func placed(_ codewords: [UInt8], _ height: Int, _ width: Int) -> [[Bool]] {
        var cells = [[Bool?]](repeating: [Bool?](repeating: nil, count: width), count: height)
        var next = 0
        /// Eight places, highest bit first.
        func lay(_ places: [(Int, Int)]) {
            for (i, place) in places.enumerated() {
                var (row, column) = place
                // A tile over the edge comes in again on the other side, a little shifted.
                if row < 0 { (row, column) = (row + height, column + 4 - (height + 4) % 8) }
                if column < 0 { (row, column) = (row + 4 - (width + 4) % 8, column + width) }
                cells[row][column] = codewords[next] & (0x80 >> UInt8(i)) != 0
            }
            next += 1
        }
        func tile(_ r: Int, _ c: Int) {
            lay([(r - 2, c - 2), (r - 2, c - 1), (r - 1, c - 2), (r - 1, c - 1), (r - 1, c), (r, c - 2), (r, c - 1), (r, c)])
        }
        let (h, w) = (height, width)
        var row = 4, column = 0
        repeat {
            // Four tiles that are split over the corners.
            if row == h, column == 0 {
                lay([(h - 1, 0), (h - 1, 1), (h - 1, 2), (0, w - 2), (0, w - 1), (1, w - 1), (2, w - 1), (3, w - 1)])
            }
            if row == h - 2, column == 0, w % 4 != 0 {
                lay([(h - 3, 0), (h - 2, 0), (h - 1, 0), (0, w - 4), (0, w - 3), (0, w - 2), (0, w - 1), (1, w - 1)])
            }
            if row == h - 2, column == 0, w % 8 == 4 {
                lay([(h - 3, 0), (h - 2, 0), (h - 1, 0), (0, w - 2), (0, w - 1), (1, w - 1), (2, w - 1), (3, w - 1)])
            }
            if row == h + 4, column == 2, w % 8 == 0 {
                lay([(h - 1, 0), (h - 1, w - 1), (0, w - 3), (0, w - 2), (0, w - 1), (1, w - 3), (1, w - 2), (1, w - 1)])
            }
            repeat {
                if row < h, column >= 0, cells[row][column] == nil { tile(row, column) }
                (row, column) = (row - 2, column + 2)
            } while row >= 0 && column < w
            (row, column) = (row + 1, column + 3)
            repeat {
                if row >= 0, column < w, cells[row][column] == nil { tile(row, column) }
                (row, column) = (row + 2, column - 2)
            } while row < h && column >= 0
            (row, column) = (row + 3, column + 1)
        } while row < h || column < w
        // Some sizes leave the last four squares over: dark on the diagonal, light beside it.
        if cells[h - 1][w - 1] == nil { (cells[h - 1][w - 1], cells[h - 2][w - 2]) = (true, true) }
        return cells.map { $0.map { $0 ?? false } }
    }
}
