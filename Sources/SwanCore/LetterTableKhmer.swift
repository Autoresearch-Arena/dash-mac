// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Khmer letters.
// It is rough, written from memory, and checked by no reader of Khmer.
// Keys are one to four small Latin letters; values are Khmer text only.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Rough Khmer spelling by sound. Built by looping consonant spellings over
    /// vowel spellings: consonant plus dependent vowel sign, nothing for "a"
    /// (the consonant's own built-in vowel stands in for it).
    /// A consonant alone is the bare letter; a vowel alone sits on the carrier U+17A2.
    /// No subscript stacking (U+17D2) is used, so clusters come out as letters in a row.
    /// Sounds Khmer lacks are borrowed from the nearest letter: f is the breathy p,
    /// z and sh are s, g is the old g-series k, v and w share one letter.
    static let khmerRough: [String: String] = khmerRoughBuild()

    /// Consonant spellings, Latin to bare Khmer consonant (x and qu are two letters).
    private static let khmerRoughConsonants: [String: String] = [
        "b": "ប", "c": "ក", "d": "ដ", "f": "ផ", "g": "គ", "h": "ហ", "j": "ជ",
        "k": "ក", "l": "ល", "m": "ម", "n": "ន", "p": "ប៉", "q": "ក", "r": "រ",
        "s": "ស", "t": "ត", "v": "វ", "w": "វ", "x": "កស", "y": "យ", "z": "ស",
        "sh": "ស", "ch": "ឆ", "th": "ថ", "ph": "ផ", "kh": "ខ", "ng": "ង",
        "ck": "ក", "qu": "កវ", "ny": "ញ", "wh": "វ", "gh": "គ", "zh": "ជ",
    ]

    /// Vowel spellings, Latin to dependent vowel sign. "a" is empty on purpose.
    private static let khmerRoughVowels: [String: String] = [
        "a": "", "aa": "ា", "ah": "ា", "ar": "ា",
        "e": "េ", "ee": "ី", "ea": "ី", "ie": "ី",
        "i": "ិ", "ai": "ៃ", "ay": "េ",
        "o": "ោ", "oa": "ោ", "ow": "ៅ", "au": "ៅ",
        "u": "ុ", "oo": "ូ", "ou": "ូ", "ue": "ូ",
    ]

    private static func khmerRoughBuild() -> [String: String] {
        let carrier = "\u{17A2}"
        var table: [String: String] = [:]
        // Vowels on their own ride the carrier letter.
        for (latinVowel, sign) in khmerRoughVowels {
            table[latinVowel] = carrier + sign
        }
        for (latinConsonant, letter) in khmerRoughConsonants {
            table[latinConsonant] = letter
            for (latinVowel, sign) in khmerRoughVowels {
                let key = latinConsonant + latinVowel
                // The reader takes four letters at most, so longer keys would never match.
                if key.count <= 4 {
                    table[key] = letter + sign
                }
            }
        }
        // "y" at the end of a group often sounds like "ee"; a few fixed fits win over the loop.
        table["tion"] = "សិន"
        table["ing"] = "\u{17A2}ិង"
        return table
    }
}
