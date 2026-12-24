// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Sinhala letters.
// It is rough on purpose: written from memory, built by looping consonants over
// vowels, and checked by no reader of Sinhala.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Latin groups (one to four small letters) to Sinhala text.
    /// Sinhala consonants carry an "a" of their own, so "ka" is the bare letter,
    /// "ki" is the letter plus a vowel sign, and "k" alone gets the hal kirima
    /// (U+0DCA) to kill the vowel. A vowel with no consonant before it is the
    /// independent vowel letter. English t and d use the retroflex letters, as
    /// Sinhala writers usually do for loan words; "th" and "dh" get the dental ones.
    static let sinhalaRough: [String: String] = sinhalaRoughBuild()

    /// Latin spelling, independent letter, sign after a consonant ("" for the inherent a).
    private static let sinhalaRoughVowels: [(String, String, String)] = [
        ("a", "අ", ""), ("aa", "ආ", "ා"), ("ae", "ඇ", "ැ"),
        ("i", "ඉ", "ි"), ("ee", "ඊ", "ී"), ("ea", "ඊ", "ී"), ("ie", "ඊ", "ී"),
        ("u", "උ", "ු"), ("oo", "ඌ", "ූ"), ("e", "එ", "ෙ"), ("o", "ඔ", "ො"),
        ("ai", "ඓ", "ෛ"), ("ay", "ඒ", "ේ"), ("au", "ඖ", "ෞ"), ("ou", "ඖ", "ෞ"),
        ("oa", "ඕ", "ෝ"),
    ]

    /// Latin spelling to the bare consonant (or cluster ending in a consonant).
    /// c, q and ck all fall to the k letter; x and qu are clusters joined by the
    /// hal kirima; f and ph share the borrowed fa; z has no letter, so it is s.
    private static let sinhalaRoughConsonants: [(String, String)] = [
        ("k", "ක"), ("c", "ක"), ("q", "ක"), ("ck", "ක"), ("kh", "ඛ"), ("g", "ග"),
        ("ng", "ඞ"), ("ch", "ච"), ("tch", "ච"), ("j", "ජ"), ("t", "ට"), ("d", "ඩ"),
        ("th", "ත"), ("dh", "ද"), ("n", "න"), ("p", "ප"), ("b", "බ"), ("m", "ම"),
        ("y", "ය"), ("r", "ර"), ("l", "ල"), ("v", "ව"), ("w", "ව"), ("wh", "ව"),
        ("s", "ස"), ("z", "ස"), ("sh", "ශ"), ("h", "හ"), ("f", "ෆ"), ("ph", "ෆ"),
        ("x", "ක්ස"), ("qu", "ක්ව"),
    ]

    private static func sinhalaRoughBuild() -> [String: String] {
        var table: [String: String] = [:]
        for (latin, letter, _) in sinhalaRoughVowels {
            table[latin] = letter
        }
        for (latin, base) in sinhalaRoughConsonants {
            // A consonant with no vowel after it: silence the inherent "a".
            table[latin] = base + "\u{0DCA}"
            for (vowel, _, sign) in sinhalaRoughVowels {
                let key = latin + vowel
                // The reader never looks past four letters, so longer keys are waste.
                if key.count <= 4 { table[key] = base + sign }
            }
        }
        // "y" is a consonant above; at a word's end it will read as a dead "y",
        // which is rough but left alone. "ng" before a vowel is rare in English,
        // so the plain group is the nasal sign instead of a dead letter.
        table["ng"] = "ං"
        return table
    }
}
