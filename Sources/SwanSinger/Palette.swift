// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: Every colour the app uses, each with its light and dark value. Text boxes keep the system's own background.
// SRP/DRY check: Pass - no other file names a colour.
import AppKit
import SwiftUI

enum Palette {
    static let accent = pair(0x0F766E, 0x2DD4BF)
    /// The same colour for the Mac's own buttons and switches. They always write in white, so the dark one is deeper.
    static let control = pair(0x0F766E, 0x0D9488)
    /// Text and symbols on top of `accent`.
    static let onAccent = pair(0xFFFFFF, 0x062B27)
    /// The one thing the next click will change.
    static let lit = pair(0xB4420A, 0xFB923C)
    static let broke = pair(0x166534, 0x4ADE80)
    static let held = pair(0x475569, 0x94A3B8)
    static let pending = pair(0x92400E, 0xFBBF24)
    static let problem = pair(0xB91C1C, 0xF87171)
    /// Real tokens and trained tags on the Tags screen.
    static let token = pair(0x7E22CE, 0xC084FC)
    static let trained = pair(0x1D4ED8, 0x60A5FA)
    /// Text that matters less, such as counts. The system's own grey is too faint on these backgrounds.
    static let quiet = pair(0x55616A, 0xA3AFB7)
    static let panel = pair(0xFFFFFF, 0x1B2125)
    static let ground = pair(0xF3F5F6, 0x14191C)
    static let chip = pair(0xE6EAEC, 0x283036)
    static let line = pair(0xD3DADD, 0x364047)
    /// The keys: names on the board and other small things to click. The face, the face under the pointer, and the lower edge.
    static let key = pair(0xFCFDFD, 0x2F383E)
    static let keyOver = pair(0xFFFFFF, 0x3E4A52)
    static let keyEdge = pair(0xB4BEC3, 0x101416)

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { look in
            let hex = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
