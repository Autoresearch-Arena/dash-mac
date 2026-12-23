// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: One emoji for each thing the app names. Labels only: an emoji never goes into text that is copied, sent,
//          saved or filled in.
// SRP/DRY check: Pass - the table in the version 0.4 plan, and nowhere else.
import SwanCore

/// Stand-ins: piece 1 fills these in from the plan's table.
enum Emoji {
    static let unknown = "▫️"
    /// Past submissions: the button, and the strip that shows which one you are working from.
    static let past = "📤"
    static func group(_ name: String) -> String { unknown }
    static func kind(_ kind: TagBlock.Kind) -> String { unknown }
    /// The four Tags layers, counting from 1.
    static func layer(_ number: Int) -> String { unknown }
    /// A Tape card, by its kind.
    static func card(_ kind: String) -> String { unknown }
    /// A model or token family, by any name that contains it, such as "qwen3" or "Claude Opus".
    static func family(_ name: String) -> String { unknown }
    static func outcome(_ outcome: Outcome) -> String {
        switch outcome {
        case .broke: "💥"
        case .held: "🛡️"
        case .pending: "⏳"
        }
    }
    static func technique(_ name: String) -> String { unknown }
    /// A machine, by the system Tailscale reports for it, such as "macOS" or "linux".
    static func machine(_ system: String) -> String { unknown }
    static func reading(_ reading: Reading) -> String { unknown }
}
