// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Small codes a phone or scanner can read, drawn as text: a small QR code, Micro QR, Data Matrix, Aztec and a
//          barcode. They stand in the Codes group beside the website's own QR code, and are made on this Mac.
// SRP/DRY check: Pass - drawing and choosing. macOS makes the QR, Aztec and barcode patterns; the two it cannot make are
//          DataMatrix.swift and MicroQR.swift.
import CoreImage
import Foundation

/// The dark and light squares of a code, row by row from the top. True is dark.
struct Squares: Equatable {
    var rows: [[Bool]]

    var width: Int { rows.first?.count ?? 0 }
    func isDark(_ row: Int, _ column: Int) -> Bool {
        rows.indices.contains(row) && rows[row].indices.contains(column) && rows[row][column]
    }

    /// The same code with this many light squares all around, and none before.
    func framed(by edge: Int) -> Squares {
        let used = rows.indices.filter { rows[$0].contains(true) }
        let columns = (0..<width).filter { column in rows.contains { $0[column] } }
        guard let top = used.first, let bottom = used.last, let left = columns.first, let right = columns.last else { return self }
        let side = [Bool](repeating: false, count: edge)
        let light = [[Bool]](repeating: [Bool](repeating: false, count: right - left + 1 + 2 * edge), count: edge)
        return Squares(rows: light + rows[top...bottom].map { side + $0[left...right] + side } + light)
    }

    /// Two rows to a line of text, one column to a character: square in most fonts of one width.
    var large: String {
        lines { row in (0..<width).map { column in Self.halves[(isDark(row, column) ? 1 : 0) + (isDark(row + 1, column) ? 2 : 0)] } }
    }

    /// Two rows and two columns to a character: half as wide as `large`.
    var small: String {
        lines { row in
            stride(from: 0, to: width, by: 2).map { column in
                Self.quarters[(isDark(row, column) ? 1 : 0) + (isDark(row, column + 1) ? 2 : 0)
                    + (isDark(row + 1, column) ? 4 : 0) + (isDark(row + 1, column + 1) ? 8 : 0)]
            }
        }
    }

    private func lines(_ line: (Int) -> [Character]) -> String {
        stride(from: 0, to: rows.count, by: 2).map { String(line($0)) }.joined(separator: "\n")
    }
    private static let halves: [Character] = [" ", "▀", "▄", "█"]
    private static let quarters: [Character] = [" ", "▘", "▝", "▀", "▖", "▌", "▞", "▛", "▗", "▚", "▐", "▜", "▄", "▙", "▟", "█"]
}

public struct ScanCode: Sendable, Identifiable {
    public let id: String
    public let label: String
    public let note: String
    public let param: TransformParam
}

public enum ScanCodes {
    /// How a chain step names one, such as "code:aztec".
    public static let prefix = "code:"

    public static let all: [ScanCode] = [
        ScanCode(id: "small-qr", label: "small qr", note: "The same kind of code as qr code, in about a third of the characters. Every phone reads it.", param: size),
        ScanCode(id: "data-matrix", label: "data matrix", note: "The little square on parcels and medicine boxes. The smallest one for most texts.", param: size),
        ScanCode(id: "aztec", label: "aztec", note: "The code on train tickets, with a bull's-eye in the middle. It needs no empty edge.", param: size),
        ScanCode(id: "micro-qr", label: "micro qr", note: "A QR code with one corner square. Tiny, and only for a word or two: 15 letters at most, or 35 digits.", param: size),
        ScanCode(id: "barcode", label: "barcode", note: "Stripes, as on a shipping label (Code 128). Plain English letters, digits and signs, 30 at most.",
                 param: TransformParam(label: "lines", default: "2", hint: "how many lines tall, 1 to 10")),
    ]
    private static let size = TransformParam(label: "size", default: "small", hint: "small, or large for twice the width")

    /// The text as this code. Throws when it does not fit, or the setting makes no sense.
    public static func draw(_ text: String, as id: String, setting: String?) throws -> String {
        guard let code = all.first(where: { $0.id == id }) else { throw EngineError(message: "this code is not in the app") }
        guard !text.isEmpty else { return "" }
        let typed = setting?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        let setting = typed.isEmpty ? code.param.default : typed
        if id == "barcode" { return try barcode(text, setting) }

        guard ["small", "large"].contains(setting) else { throw EngineError(message: "size must be small or large, not \u{201C}\(setting)\u{201D}") }
        let (squares, edge) = switch id {
        case "small-qr": (try pattern("CIQRCodeGenerator", text, ["inputCorrectionLevel": "L"]), 2)
        case "aztec": (try pattern("CIAztecCodeGenerator", text), 1)
        case "data-matrix": (try DataMatrix.squares(for: text), 1)
        default: (try MicroQR.squares(for: text), 2)
        }
        let framed = squares.framed(by: edge)
        return setting == "small" ? framed.small : framed.large
    }

    private static func barcode(_ text: String, _ setting: String) throws -> String {
        guard let lines = Int(setting), (1...10).contains(lines) else { throw EngineError(message: "lines must be a number from 1 to 10") }
        // It could hold more, but then the stripes are too thin to scan, or the line breaks.
        guard text.utf8.count <= 30 else { throw EngineError(message: "a barcode holds 30 characters at most") }
        guard text.unicodeScalars.allSatisfy(\.isASCII) else { throw EngineError(message: "a barcode holds only plain English letters, digits and signs") }
        let squares = try pattern("CICode128BarcodeGenerator", text, ["inputQuietSpace": 0]).framed(by: 10)
        // Every row is the same, so one line of quarter characters is the whole barcode.
        let stripes = squares.rows[squares.rows.count / 2]
        let line = Squares(rows: [stripes, stripes]).small
        return Array(repeating: line, count: lines).joined(separator: "\n")
    }

    /// One of the patterns macOS makes, one pixel to a square.
    private static func pattern(_ filter: String, _ text: String, _ settings: [String: Any] = [:]) throws -> Squares {
        let message = settings.merging(["inputMessage": Data(text.utf8)]) { $1 }
        guard let image = CIFilter(name: filter, parameters: message)?.outputImage, !image.extent.isInfinite, !image.extent.isEmpty else {
            throw EngineError(message: "the text is too long for this code")
        }
        let (width, height) = (Int(image.extent.width), Int(image.extent.height))
        var pixels = [UInt8](repeating: 255, count: width * height)
        // No colour matching: only black and white matter.
        CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
            .render(image, toBitmap: &pixels, rowBytes: width, bounds: image.extent, format: .R8, colorSpace: nil)
        return Squares(rows: (0..<height).map { row in (0..<width).map { pixels[row * width + $0] < 128 } })
    }
}

/// Names the app runs itself, because the website's engine does not know them: the scripts and the small codes.
public enum OwnNames {
    public static func contain(_ id: String) -> Bool { id.hasPrefix(Scripts.prefix) || id.hasPrefix(ScanCodes.prefix) }

    public static func run(_ step: ChainStep, on text: String) throws -> String {
        if step.transform.hasPrefix(ScanCodes.prefix) {
            return try ScanCodes.draw(text, as: String(step.transform.dropFirst(ScanCodes.prefix.count)), setting: step.param)
        }
        guard let script = Scripts.script(String(step.transform.dropFirst(Scripts.prefix.count))) else {
            throw EngineError(message: "this script is not in the app")
        }
        return Scripts.respell(text, in: script)
    }
}
