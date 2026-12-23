// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Makes a Micro QR code (ISO/IEC 18004, versions M1 to M4), which macOS can read but not make.
// SRP/DRY check: Pass - the pattern only; drawing it as text is ScanCodes.swift.
import Foundation

enum MicroQR {
    /// The smallest code that holds the text, without an empty edge. Throws when no size does.
    static func squares(for text: String) throws -> Squares { throw EngineError(message: "not built yet") }   // Stand-in
}
