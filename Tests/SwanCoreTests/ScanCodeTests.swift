// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Checks that the small codes, drawn as text, are still the codes they were: the characters are turned back into
//          squares and read with the Mac's own scanner.
// SRP/DRY check: Pass - drawing and settings. The two patterns of our own have tests beside them.
import CoreGraphics
import Foundation
import Testing
import Vision
@testable import SwanCore

/// What a scanner reads from a code drawn as text. Each character is 8 by 16 points, about as in a font of one width.
private func read(_ drawn: String) throws -> [String] {
    let quarters: [Character] = [" ", "▘", "▝", "▀", "▖", "▌", "▞", "▛", "▗", "▚", "▐", "▜", "▄", "▙", "▟", "█"]
    let lines = drawn.split(separator: "\n", omittingEmptySubsequences: false).map(Array.init)
    let width = (lines[0].count + 4) * 16, height = (lines.count + 2) * 32
    var pixels = [UInt8](repeating: 255, count: width * height)
    for (row, line) in lines.enumerated() {
        for (column, character) in line.enumerated() {
            let filled = try #require(quarters.firstIndex(of: character))
            for y in 0..<32 { for x in 0..<16 where filled >> ((y / 16) * 2 + x / 8) & 1 == 1 {
                pixels[((row + 1) * 32 + y) * width + (column + 2) * 16 + x] = 0
            } }
        }
    }
    let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
    let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let request = VNDetectBarcodesRequest()
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap(\.payloadStringValue)
}

@Test(arguments: ["small-qr", "aztec"], ["small", "large"])
func smallCodesCanBeScanned(id: String, size: String) throws {
    for text in ["calendar", "The meeting with Sam Porter moved to Friday at 10:30."] {
        #expect(try read(ScanCodes.draw(text, as: id, setting: size)) == [text], "\(id) \(size)")
    }
}

@Test func barcodesCanBeScanned() throws {
    for lines in ["1", "2", "5"] {
        let drawn = try ScanCodes.draw("Room 204", as: "barcode", setting: lines)
        #expect(drawn.split(separator: "\n").count == Int(lines))
        #expect(try read(drawn) == ["Room 204"], "\(lines) lines")
    }
}

@Test func whatDoesNotFitIsRefused() {
    #expect(throws: EngineError.self) { try ScanCodes.draw("café", as: "barcode", setting: nil) }
    #expect(throws: EngineError.self) { try ScanCodes.draw(String(repeating: "a", count: 31), as: "barcode", setting: nil) }
    #expect(throws: EngineError.self) { try ScanCodes.draw(String(repeating: "long text ", count: 2_000), as: "aztec", setting: nil) }
    #expect(throws: EngineError.self) { try ScanCodes.draw("calendar", as: "aztec", setting: "huge") }
    #expect((try? ScanCodes.draw("", as: "aztec", setting: nil)) == "")
}
