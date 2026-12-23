// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: What stands on the board of names: which groups, in what order, and how each name looks on its button. The
//          names people use most come first, and a name whose lettering can still be read is written in it.
// SRP/DRY check: Pass - the transforms are DashEngine's, Scripts' and ScanCodes'; drawing the buttons is TransformBoard.
import SwanCore
import Foundation

/// One name on the board.
struct BoardName: Identifiable, Hashable {
    /// What the filter, the chain and VoiceOver use.
    let id, label, note: String
    let param: TransformParam?
    /// The label in its own lettering, for the button only.
    var look: String?
    /// A few letters it makes, shown after the label. For lettering in which the label could not be read.
    var sample: String?
    /// Points to add to the size of the look, for lettering that comes out smaller than the system's.
    var lookGrowth: CGFloat = 0
}

struct BoardGroup: Identifiable, Hashable {
    /// The engine's own name for it.
    let id: String
    let names: [BoardName]
}

enum BoardNames {
    static func groups(_ catalog: Catalog, engine: DashEngine) async -> [BoardGroup] {
        /// What a name makes of a word. Nil when it does nothing to it.
        func made(_ id: String, _ word: String) async -> String? {
            guard let run = try? await engine.run([ChainStep(id)], on: word), run.error == nil, run.output != word else { return nil }
            return run.output
        }
        var groups: [BoardGroup] = []
        for group in catalog.groups {
            var names: [BoardName] = []
            for transform in catalog.transforms where home[transform.id, default: transform.group] == group {
                var name = BoardName(id: transform.id, label: transform.label, note: transform.note, param: transform.param)
                if inOwnLettering.contains(name.id) { name.look = await made(name.id, shorter[name.id] ?? name.label) }
                name.lookGrowth = growth[name.id] ?? 0
                if let word = sampleWords[name.id] { name.sample = await made(name.id, word) }
                names.append(name)
            }
            if group == "codes" {
                names += ScanCodes.all.map { BoardName(id: ScanCodes.prefix + $0.id, label: $0.label, note: $0.note, param: $0.param) }
            }
            let first = leading[group] ?? []
            let leaders = first.compactMap { id in names.first { $0.id == id } }
            groups.append(BoardGroup(id: group, names: leaders + names.filter { !first.contains($0.id) }))
        }
        let scripts = Scripts.all.filter(\.respells)
        groups.append(BoardGroup(id: "scripts", names: (scripts.filter { !$0.rare } + scripts.filter(\.rare)).map { script in
            BoardName(id: Scripts.prefix + script.id, label: script.name,
                      note: ["The same words in \(script.name) letters.", script.note].filter { !$0.isEmpty }.joined(separator: " "),
                      param: nil, sample: String(script.sample.prefix(2)))
        }))
        return groups
    }

    /// The most used ones of a group, in this order. The others follow as the engine lists them.
    private static let leading: [String: [String]] = [
        "glyphs": ["fraktur", "boldfraktur", "widespacing", "spaces", "fullwidth", "smallcaps", "bold", "italic", "bolditalic", "script", "boldscript",
                   "doublestruck", "monospace", "sans", "sansbold", "sansitalic", "sansbolditalic", "circled", "negcircled", "squared", "negsquared",
                   "parenthesized", "upsidedown", "mirror", "strikethrough", "slashthrough", "underline", "doubleunderline", "overline",
                   "superscript", "subscript", "fauxcyrillic", "regional", "runes", "hieroglyphs"],
        "codes": ["qr"] + ScanCodes.all.map { ScanCodes.prefix + $0.id },
    ]

    /// Names that stand in another group here than in the engine. Spaced-out letters belong with wide spacing.
    private static let home = ["spaces": "glyphs"]

    private static let inOwnLettering: Set<String> = [
        "fraktur", "boldfraktur", "widespacing", "spaces", "fullwidth", "smallcaps", "bold", "italic", "bolditalic", "script", "boldscript",
        "doublestruck", "monospace", "sans", "sansbold", "sansitalic", "sansbolditalic", "circled", "negcircled", "squared", "negsquared",
        "parenthesized", "upsidedown", "mirror", "strikethrough", "underline", "doubleunderline", "overline",
        "reverse", "sarcasm", "zalgo", "randomcase",
    ]
    /// Written out in full these would take half a row.
    private static let shorter = ["widespacing": "wide", "negsquared": "negative", "negcircled": "negative"]

    /// Lettering that is too small to read at the size of the other names.
    private static let growth: [String: CGFloat] = ["circled": 1.5, "squared": 1, "monospace": 1]

    /// Not here: letters the Mac has no font for, and names that are clear without.
    private static let sampleWords = [
        "superscript": "123", "subscript": "123", "fauxcyrillic": "r", "slashthrough": "a",
        "regional": "a", "runes": "ru", "hieroglyphs": "hi", "youngerfuthark": "fu", "futhorc": "fu", "ogham": "o", "phoenician": "ph",
        "gothic": "go", "glagolitic": "gl", "olditalic": "ol", "coptic": "co", "greek": "gr", "hiragana": "hi", "katakana": "ka",
        "galactic": "ga", "braille": "br", "semaphore": "s",
    ]
}
