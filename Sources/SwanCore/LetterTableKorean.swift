// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Korean syllable blocks.
// It is rough on purpose: written from memory, worked out by arithmetic, and checked by
// no reader of Korean. Expect odd spellings.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Latin letter groups (one to four letters) to ready-made Korean syllable blocks.
    /// Every block is computed, none is typed out: U+AC00 + initial * 588 + vowel * 28.
    /// There are no final consonants, so a closing consonant becomes its own block with
    /// the "eu" vowel ("kim" reads ki-meu). That is wrong Korean but simple and readable.
    static let koreanRough: [String: String] = koreanRoughBuild()

    /// Latin consonant spellings with the index of the Korean initial they borrow.
    /// f and p share one initial, as do l and r, b and v, j and z; Korean has no closer fit.
    /// "th" takes the s initial and "ng" the g initial, since nothing may sit at the end of a block.
    private static let koreanRoughInitials: [(String, Int)] = [
        ("b", 7), ("c", 15), ("d", 3), ("f", 17), ("g", 0), ("h", 18), ("j", 12), ("k", 15),
        ("l", 5), ("m", 6), ("n", 2), ("p", 17), ("q", 15), ("r", 5), ("s", 9), ("t", 16),
        ("v", 7), ("z", 12),
        ("sh", 9), ("ch", 14), ("th", 9), ("ph", 17), ("kh", 15), ("ck", 15), ("ng", 0),
        ("qu", 15), ("ts", 14), ("zh", 12), ("gh", 0), ("wh", 18),
    ]

    /// Latin vowel spellings with the index of the Korean vowel. The y and w glides live
    /// here, not among the consonants, because Korean writes them as part of the vowel.
    private static let koreanRoughVowels: [(String, Int)] = [
        ("a", 0), ("e", 5), ("i", 20), ("o", 8), ("u", 13),
        ("oo", 13), ("ee", 20), ("ae", 1), ("eo", 4), ("eu", 18), ("ou", 13),
        ("ya", 2), ("yo", 12), ("yu", 17), ("ye", 7), ("wa", 9), ("wo", 14), ("wi", 16), ("we", 15),
    ]

    private static func koreanRoughBlock(_ initial: Int, _ vowel: Int) -> String {
        String(UnicodeScalar(UInt32(0xAC00 + initial * 588 + vowel * 28))!)
    }

    private static func koreanRoughBuild() -> [String: String] {
        let silent = 11  // the initial that makes no sound, used for a vowel on its own
        let eu = 18      // the plain vowel a lone consonant leans on
        var table: [String: String] = [:]
        for (latin, initial) in koreanRoughInitials {
            table[latin] = koreanRoughBlock(initial, eu)
            for (vowelLatin, vowel) in koreanRoughVowels where latin.count + vowelLatin.count <= 4 {
                table[latin + vowelLatin] = koreanRoughBlock(initial, vowel)
            }
        }
        for (vowelLatin, vowel) in koreanRoughVowels {
            table[vowelLatin] = koreanRoughBlock(silent, vowel)
        }
        // Lone glides and x have no initial of their own.
        table["y"] = koreanRoughBlock(silent, 20)
        table["w"] = koreanRoughBlock(silent, 13)
        table["x"] = koreanRoughBlock(15, eu) + koreanRoughBlock(9, eu)
        return table
    }
}
