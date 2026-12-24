// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Ethiopic letters
// (consonant-plus-vowel signs). It is rough, written from memory, and has been
// checked by no reader of Amharic or any other language that uses the script.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Latin letter groups (one to four letters, a-z) to Ethiopic text.
    ///
    /// Built, not typed out: each consonant row in Unicode holds seven signs in a fixed
    /// order, so a consonant spelling plus a vowel becomes one sign by adding an offset
    /// to the row's first code point. A consonant alone takes the sixth order (the bare
    /// consonant); a vowel alone sits on the glottal row. The first order (the short
    /// "uh" vowel) is never used, because no English letter points at it cleanly.
    static let ethiopicRough: [String: String] = ethiopicRoughBuild()

    /// Vowel spellings and the order (offset in the row) each one picks.
    private static let ethiopicRoughVowels: [(String, UInt32)] = [
        ("a", 3), ("e", 4), ("i", 2), ("o", 6), ("u", 1), ("oo", 1), ("ee", 2),
    ]

    /// Consonant spellings and the code point of the first sign in their row.
    /// "c" and "ck" borrow the k row, "ph" the f row, "th" the t row (the script has
    /// no "th" sound), "q" the deep k row.
    private static let ethiopicRoughRows: [(String, UInt32)] = [
        ("h", 0x1200), ("l", 0x1208), ("m", 0x1218), ("r", 0x1228), ("s", 0x1230),
        ("sh", 0x1238), ("q", 0x1240), ("b", 0x1260), ("v", 0x1268), ("t", 0x1270),
        ("th", 0x1270), ("ch", 0x1278), ("n", 0x1290), ("ny", 0x1298), ("k", 0x12A8),
        ("c", 0x12A8), ("ck", 0x12A8), ("kh", 0x12B8), ("w", 0x12C8), ("z", 0x12D8),
        ("zh", 0x12E0), ("y", 0x12E8), ("d", 0x12F0), ("j", 0x1300), ("g", 0x1308),
        ("ts", 0x1338), ("f", 0x1348), ("ph", 0x1348), ("p", 0x1350),
    ]

    private static func ethiopicRoughSign(_ base: UInt32, _ order: UInt32) -> String {
        guard let scalar = Unicode.Scalar(base + order) else { return "" }
        return String(Character(scalar))
    }

    private static func ethiopicRoughBuild() -> [String: String] {
        var table: [String: String] = [:]
        // Vowels standing alone: the glottal row.
        for (vowel, order) in ethiopicRoughVowels {
            table[vowel] = ethiopicRoughSign(0x12A0, order)
        }
        for (consonant, base) in ethiopicRoughRows {
            // Bare consonant: the sixth order.
            table[consonant] = ethiopicRoughSign(base, 5)
            for (vowel, order) in ethiopicRoughVowels {
                let key = consonant + vowel
                // The reader never looks past four letters, so longer keys are dead weight.
                if key.count <= 4 { table[key] = ethiopicRoughSign(base, order) }
            }
        }
        // Groups that need two signs, so they do not fit the loop.
        table["x"] = ethiopicRoughSign(0x12A8, 5) + ethiopicRoughSign(0x1230, 5)   // k + s
        table["ng"] = ethiopicRoughSign(0x1290, 5) + ethiopicRoughSign(0x1308, 5)  // n + g
        table["qu"] = ethiopicRoughSign(0x12A8, 5) + ethiopicRoughSign(0x12C8, 5)  // k + w
        return table
    }
}
