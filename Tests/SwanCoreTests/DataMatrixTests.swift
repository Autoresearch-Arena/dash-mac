// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Reads our Data Matrix codes back with macOS's own reader, which shares no code with ours.
// SRP/DRY check: Pass - the pattern only; drawing it as text is not checked here.
import CoreGraphics
import Foundation
import Testing
import Vision
@testable import SwanCore

/// What macOS reads in the code: 8 pixels to a square and 4 light squares around.
private func read(_ code: Squares) throws -> String? {
    let framed = code.framed(by: 4), scale = 8
    let (width, height) = (framed.width * scale, framed.rows.count * scale)
    var pixels = [UInt8](repeating: 255, count: width * height)
    for y in 0..<height { for x in 0..<width where framed.rows[y / scale][x / scale] { pixels[y * width + x] = 0 } }
    let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
    let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                                     space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
                                     shouldInterpolate: false, intent: .defaultIntent))
    let request = VNDetectBarcodesRequest()
    #expect(try request.supportedSymbologies().contains(.dataMatrix))
    request.symbologies = [.dataMatrix]
    try VNImageRequestHandler(cgImage: image).perform([request])
    return request.results?.first?.payloadStringValue
}

@Test func macOSReadsOurDataMatrixCodes() throws {
    let texts: [(text: String, height: Int, width: Int)] = [
        ("calendar", 14, 14), ("123456", 10, 10), ("12345", 10, 10),
        ("SAM PORTER", 14, 14), ("SAM PORTER 1", 16, 16), ("THE CALENDAR STOPPED", 12, 26),
        ("the calendar stopped", 12, 26), ("Hi! {Sam} [Porter] ~ #4 @noon", 22, 22),
        ("Café at noon", 18, 18), ("日本語のカレンダー", 24, 24), ("Hello 🌍", 12, 26),
        (String(repeating: "0123456789", count: 9) + "01234567", 16, 48),
        (String(repeating: "Sam's calendar stopped syncing. ", count: 8), 52, 52),
        (String(repeating: "#a~Q", count: 389), 144, 144),
    ]
    for (text, height, width) in texts {
        let code = try DataMatrix.squares(for: text)
        #expect((code.rows.count, code.width) == (height, width), "\(text.prefix(30))")
        #expect(code.framed(by: 0) == code, "an edge without a dark square would be cut off")
        #expect(try read(code)?.utf8.elementsEqual(text.utf8) == true, "\(text.prefix(30))")
    }
}

@Test func dataMatrixSaysWhenTheTextIsTooLong() throws {
    #expect(try DataMatrix.squares(for: String(repeating: "7", count: 3116)).width == 144)
    for text in [String(repeating: "7", count: 3117), String(repeating: "#a~Q", count: 390), String(repeating: "é", count: 778)] {
        #expect(throws: EngineError.self) { try DataMatrix.squares(for: text) }
    }
}
