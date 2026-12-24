// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Burmese letters.
// It is rough on purpose: written from memory, built by a loop, no tone marks,
// and checked by no reader of Burmese.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Keys are one to four small Latin letters; the reader takes the longest key that fits.
    /// Built as consonant spelling + vowel spelling, so "sha", "thee", "kou" and the like
    /// each become one Burmese syllable rather than a letter-by-letter string.
    static let burmeseRough: [String: String] = burmeseRoughBuild()

    /// Consonant spellings. Each Burmese consonant carries an inherent "a".
    /// f and v have no letter of their own, so they borrow ph and b; c and q borrow k;
    /// sh, ch and j are a base letter plus a medial sign, which is how loan words are written.
    private static let burmeseRoughConsonants: [(String, String)] = [
        ("k", "\u{1000}"), ("kh", "\u{1001}"), ("g", "\u{1002}"), ("gh", "\u{1003}"),
        ("ng", "\u{1004}"), ("s", "\u{1005}"), ("z", "\u{1007}"), ("ny", "\u{100A}"),
        ("t", "\u{1010}"), ("d", "\u{1012}"), ("dh", "\u{1013}"), ("n", "\u{1014}"),
        ("p", "\u{1015}"), ("ph", "\u{1016}"), ("f", "\u{1016}"), ("b", "\u{1017}"),
        ("bh", "\u{1018}"), ("v", "\u{1017}"), ("m", "\u{1019}"), ("y", "\u{101A}"),
        ("r", "\u{101B}"), ("l", "\u{101C}"), ("w", "\u{101D}"), ("th", "\u{101E}"),
        ("h", "\u{101F}"), ("c", "\u{1000}"), ("q", "\u{1000}"),
        ("sh", "\u{101B}\u{103E}"), ("ch", "\u{1001}\u{103B}"), ("j", "\u{1002}\u{103B}"),
        ("qu", "\u{1000}\u{103D}"), ("kw", "\u{1000}\u{103D}"),
    ]

    /// Vowel spellings as dependent signs. "a" is nothing: it is already in the consonant.
    private static let burmeseRoughVowels: [(String, String)] = [
        ("a", ""), ("aa", "\u{102C}"), ("i", "\u{102D}"), ("ee", "\u{102E}"), ("ea", "\u{102E}"),
        ("u", "\u{102F}"), ("oo", "\u{1030}"), ("e", "\u{1031}"), ("ay", "\u{1031}"),
        ("ai", "\u{1032}"), ("o", "\u{1031}\u{102C}"), ("aw", "\u{1031}\u{102C}"),
        ("au", "\u{1031}\u{102C}"), ("ou", "\u{102D}\u{102F}"), ("oa", "\u{102D}\u{102F}"),
    ]

    private static func burmeseRoughBuild() -> [String: String] {
        let asat = "\u{103A}"      // kills the inherent "a" on a consonant standing alone
        let carrier = "\u{1021}"   // the letter a vowel sits on when it has no consonant
        var table: [String: String] = [:]

        for (latin, sign) in burmeseRoughVowels {
            table[latin] = carrier + sign
        }
        for (latin, letter) in burmeseRoughConsonants {
            table[latin] = letter + asat
            for (vowelLatin, sign) in burmeseRoughVowels {
                let key = latin + vowelLatin
                // The reader never looks past four letters, so longer keys would be dead weight.
                if key.count <= 4 { table[key] = letter + sign }
            }
        }

        // Groups the loop does not reach. x is written as two closed sounds, k then s.
        table["ck"] = "\u{1000}" + asat
        table["x"] = "\u{1000}" + asat + "\u{1005}" + asat
        table["tion"] = "\u{101B}\u{103E}\u{1004}" + asat
        table["ing"] = carrier + "\u{102D}\u{1004}" + asat
        return table
    }
}
