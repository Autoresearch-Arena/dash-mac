// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Micro QR codes are read back by macOS's own barcode reader, which shares no code with the encoder.
// SRP/DRY check: Pass - this code only.
import CoreGraphics
import Foundation
import Testing
import Vision
@testable import SwanCore

struct MicroQRTests {
    /// Each text with the width its code should have: 11, 13, 15 or 17 squares for M1 to M4.
    @Test(arguments: [
        ("7", 11), ("20261", 11), ("202612", 13), ("0123456789", 13), ("12345678901234567890123", 15),
        ("00123456789012345678901234567890123", 17), ("SYNC", 13), ("A-1/B:", 13), ("ROOM 12 $5", 15), ("CALENDAR STOPPED 9:30", 17),
        ("a", 15), ("Sam", 15), ("Calendar", 15), ("Monday 9:30", 17), ("calendar synced", 17), ("Café à midi", 17),
    ])
    func readsBack(text: String, width: Int) throws {
        let squares = try MicroQR.squares(for: text)
        #expect(squares.rows.count == width)
        #expect(squares.rows.allSatisfy { $0.count == width })
        let read = try #require(try payload(of: squares))
        #expect(read.utf8.elementsEqual(text.utf8))
    }

    @Test(arguments: ["calendar syncing", "CALENDAR STOPPED AT 930", "123456789012345678901234567890123456"])
    func tooLong(text: String) {
        #expect(throws: EngineError.self) { try MicroQR.squares(for: text) }
    }

    /// What Vision reads from the code as a black and white picture, 8 pixels to a square.
    private func payload(of squares: Squares) throws -> String? {
        let rows = squares.framed(by: 4).rows
        let side = rows.count * 8
        let pixels = (0..<side * side).map { rows[$0 / side / 8][$0 % side / 8] ? UInt8(0) : 255 }
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        let image = try #require(CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.microQR]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first?.payloadStringValue
    }
}
