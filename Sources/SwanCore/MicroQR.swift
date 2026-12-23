// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Makes a Micro QR code (ISO/IEC 18004, versions M1 to M4), which macOS can read but not make.
// SRP/DRY check: Pass - the pattern only; drawing it as text is ScanCodes.swift.
import Foundation

enum MicroQR {
    /// The smallest code that holds the text, without an empty edge. Throws when no size does.
    static func squares(for text: String) throws -> Squares {
        let bytes = Array(text.utf8)
        let mode = Mode.fitting(bytes)
        // Smallest first, and within a size the strongest error correction first, so the first that fits is the one.
        for symbol in symbols {
            guard let data = codewords(bytes, mode, in: symbol) else { continue }
            let correction = correction(for: data, count: symbol.correction)
            return drawn(data.flatMap { bits($0, 8) }.prefix(symbol.dataBits) + correction.flatMap { bits($0, 8) }, symbol)
        }
        throw EngineError(message: "micro qr holds 15 letters at most, 21 if all are capitals, or 35 digits. "
            + "Accented letters and emoji count as two or more")
    }

    // MARK: Sizes

    private struct Symbol {
        /// The number the format squares carry: it names the version and the error correction together.
        let number: Int
        let version: Int
        /// M1 and M3 end their data with half a codeword, four bits.
        let dataBits: Int
        let correction: Int

        var size: Int { 9 + 2 * version }
    }

    private static let symbols = [
        Symbol(number: 0, version: 1, dataBits: 20, correction: 2),    // M1, which only notices errors
        Symbol(number: 2, version: 2, dataBits: 32, correction: 6),    // M2, medium
        Symbol(number: 1, version: 2, dataBits: 40, correction: 5),    // M2, low
        Symbol(number: 4, version: 3, dataBits: 68, correction: 8),    // M3, medium
        Symbol(number: 3, version: 3, dataBits: 84, correction: 6),    // M3, low
        Symbol(number: 7, version: 4, dataBits: 80, correction: 14),   // M4, quarter
        Symbol(number: 6, version: 4, dataBits: 112, correction: 10),  // M4, medium
        Symbol(number: 5, version: 4, dataBits: 128, correction: 8),   // M4, low
    ]

    // MARK: Text to bits

    private enum Mode: Int {
        case digits, alphanumeric, bytes

        static let signs = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:".utf8)

        static func fitting(_ text: [UInt8]) -> Mode {
            if text.allSatisfy({ (48...57).contains($0) }) { return .digits }
            return text.allSatisfy(signs.contains) ? .alphanumeric : .bytes
        }

        /// How many bits hold the length, or nil when the version does not have this mode.
        func lengthBits(version: Int) -> Int? {
            switch self {
            case .digits: version + 2
            case .alphanumeric: version >= 2 ? version + 1 : nil
            case .bytes: version >= 3 ? version + 1 : nil
            }
        }

        func encoded(_ text: [UInt8]) -> [Bool] {
            switch self {
            case .digits:
                // Three digits take 10 bits, two left over take 7, one takes 4.
                stride(from: 0, to: text.count, by: 3).flatMap { start in
                    let group = text[start..<min(start + 3, text.count)]
                    return bits(group.reduce(0) { $0 * 10 + Int($1) - 48 }, group.count * 3 + 1)
                }
            case .alphanumeric:
                // Two characters take 11 bits, one left over takes 6.
                stride(from: 0, to: text.count, by: 2).flatMap { start in
                    let group = text[start..<min(start + 2, text.count)]
                    return bits(group.reduce(0) { $0 * 45 + Self.signs.firstIndex(of: $1)! }, group.count * 5 + 1)
                }
            case .bytes: text.flatMap { bits(Int($0), 8) }
            }
        }
    }

    /// The data codewords, filled up to the symbol's size, or nil when the text does not fit.
    /// A half codeword is the upper four bits of its number, which is how the error correction counts it.
    private static func codewords(_ text: [UInt8], _ mode: Mode, in symbol: Symbol) -> [Int]? {
        guard let lengthBits = mode.lengthBits(version: symbol.version), text.count < 1 << lengthBits else { return nil }
        var stream = bits(mode.rawValue, symbol.version - 1) + bits(text.count, lengthBits) + mode.encoded(text)
        guard stream.count <= symbol.dataBits else { return nil }

        // The end mark is 3, 5, 7 or 9 zeros, cut short when the symbol is full. Then zeros up to a whole codeword.
        let ended = stream.count + 2 * symbol.version + 1
        let whole = min((ended + 7) / 8 * 8, symbol.dataBits)
        stream += [Bool](repeating: false, count: whole - stream.count)
        var filler = 0b1110_1100
        while stream.count + 8 <= symbol.dataBits {
            stream += bits(filler, 8)
            filler ^= 0b1110_1100 ^ 0b0001_0001
        }
        stream += [Bool](repeating: false, count: (symbol.dataBits + 7) / 8 * 8 - stream.count)
        return stride(from: 0, to: stream.count, by: 8).map { start in
            stream[start..<start + 8].reduce(0) { $0 * 2 + ($1 ? 1 : 0) }
        }
    }

    private static func bits(_ value: Int, _ count: Int) -> [Bool] {
        (0..<count).reversed().map { value >> $0 & 1 == 1 }
    }

    // MARK: Error correction

    /// Reed-Solomon over the 256-element field QR uses: the remainder of the data divided by (x - 1)(x - 2)(x - 4)...
    private static func correction(for data: [Int], count: Int) -> [Int] {
        var divisor = [1]
        var root = 1
        for _ in 0..<count {
            let shifted = divisor + [0]
            let scaled = [0] + divisor.map { times($0, root) }
            divisor = zip(shifted, scaled).map { $0 ^ $1 }
            root = times(root, 2)
        }
        var remainder = [Int](repeating: 0, count: count)
        for codeword in data {
            let factor = codeword ^ remainder[0]
            remainder = zip(remainder.dropFirst() + [0], divisor.dropFirst()).map { $0 ^ times($1, factor) }
        }
        return remainder
    }

    private static func times(_ a: Int, _ b: Int) -> Int {
        var product = 0
        for bit in (0..<8).reversed() {
            product = product << 1 ^ (product >> 7) * 0x11D
            if b >> bit & 1 == 1 { product ^= a }
        }
        return product
    }

    // MARK: Drawing

    private static func drawn(_ stream: [Bool], _ symbol: Symbol) -> Squares {
        let size = symbol.size
        var rows = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)

        // Timing: every other square along the top and left edges.
        for place in stride(from: 8, to: size, by: 2) {
            rows[0][place] = true
            rows[place][0] = true
        }
        // The corner square: a dark ring, a light ring, a dark middle. Its light edge is row 7 and column 7.
        for row in 0..<7 {
            for column in 0..<7 { rows[row][column] = max(abs(row - 3), abs(column - 3)) != 2 }
        }

        let masked = masks.enumerated().map { number, mask in
            var rows = rows
            for (place, bit) in zip(places(size), stream) { rows[place.row][place.column] = bit != mask(place.row, place.column) }
            // Along row 8 from the left, then up column 8.
            for (index, bit) in format(symbol.number << 2 | number).enumerated() {
                if index < 8 { rows[8][index + 1] = bit } else { rows[15 - index][8] = bit }
            }
            return Squares(rows: rows)
        }
        return masked.max { score($0) < score($1) }!
    }

    /// The squares that hold data, in order: two columns at a time from the right, up and then down.
    private static func places(_ size: Int) -> [(row: Int, column: Int)] {
        stride(from: size - 1, to: 0, by: -2).enumerated().flatMap { turn, right in
            (1..<size).flatMap { step in
                let row = turn.isMultiple(of: 2) ? size - step : step
                return [(row, right), (row, right - 1)].filter { $0.0 > 8 || $0.1 > 8 }
            }
        }
    }

    private static let masks: [@Sendable (Int, Int) -> Bool] = [
        { row, _ in row % 2 == 0 },
        { row, column in (row / 2 + column / 3) % 2 == 0 },
        { row, column in (row * column % 2 + row * column % 3) % 2 == 0 },
        { row, column in ((row + column) % 2 + row * column % 3) % 2 == 0 },
    ]

    /// Dark squares on the right and bottom edges help a scanner see where the code ends, so more is better.
    /// The edge with fewer counts most.
    private static func score(_ squares: Squares) -> Int {
        let right = squares.rows.dropFirst().count { $0.last! }
        let bottom = squares.rows.last!.dropFirst().count { $0 }
        return min(right, bottom) * 16 + max(right, bottom)
    }

    /// Fifteen bits: five that say the symbol and mask, ten that correct errors in them, all flipped by a fixed pattern.
    private static func format(_ value: Int) -> [Bool] {
        var remainder = value << 10
        for bit in (10..<15).reversed() where remainder >> bit & 1 == 1 { remainder ^= 0x537 << (bit - 10) }
        return bits((value << 10 | remainder) ^ 0x4445, 15)
    }
}
