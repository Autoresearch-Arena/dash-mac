// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Lao letters.
// It is rough: written from memory, with no tone marks, and checked by no reader of Lao.
// Keys are one to four small Latin letters; values are Lao text only.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Rough Lao table. Three kinds of key:
    /// a consonant spelling alone (one Lao consonant), a vowel spelling alone
    /// (the vowel sign sitting on the carrier letter U+0EAD), and every consonant
    /// spelling followed by every vowel spelling (consonant then sign), so the
    /// longest-key reader puts the sign on the consonant instead of on a carrier.
    /// Only signs written after, above or below the consonant are used, so nothing
    /// is ever reordered in front. "e" borrows U+0EB6 and "o" borrows U+0EBB, the
    /// nearest such signs; the true Lao e and o are written in front and are left out.
    static let laoRough: [String: String] = laoRoughBuild()

    /// Consonant spellings, each to one Lao consonant. "c" is hard (k), "x" is
    /// two letters (k, s), and sounds Lao lacks take the nearest letter (g to k,
    /// j to ch, v to w, z to the low s).
    private static let laoRoughConsonants: [String: String] = [
        "b": "\u{0E9A}", "c": "\u{0E81}", "d": "\u{0E94}", "f": "\u{0E9F}",
        "g": "\u{0E81}", "h": "\u{0EAE}", "j": "\u{0E88}", "k": "\u{0E81}",
        "l": "\u{0EA5}", "m": "\u{0EA1}", "n": "\u{0E99}", "p": "\u{0E9B}",
        "q": "\u{0E81}", "r": "\u{0EA3}", "s": "\u{0EAA}", "t": "\u{0E95}",
        "v": "\u{0EA7}", "w": "\u{0EA7}", "x": "\u{0E81}\u{0EAA}", "y": "\u{0EA2}",
        "z": "\u{0E8A}",
        "sh": "\u{0E8A}", "ch": "\u{0E88}", "th": "\u{0E97}", "ph": "\u{0E9F}",
        "kh": "\u{0E84}", "ng": "\u{0E87}", "ck": "\u{0E81}", "qu": "\u{0E84}\u{0EA7}",
        "ny": "\u{0E8D}", "wh": "\u{0EA7}", "gh": "\u{0E81}", "ts": "\u{0E8A}",
        "ll": "\u{0EA5}", "ss": "\u{0EAA}", "tt": "\u{0E95}", "nn": "\u{0E99}",
    ]

    /// Vowel spellings, each to one sign that follows its consonant.
    private static let laoRoughVowels: [String: String] = [
        "a": "\u{0EB0}", "aa": "\u{0EB2}", "ah": "\u{0EB2}", "ar": "\u{0EB2}",
        "i": "\u{0EB4}", "ee": "\u{0EB5}", "ea": "\u{0EB5}", "ie": "\u{0EB5}", "ii": "\u{0EB5}",
        "u": "\u{0EB8}", "oo": "\u{0EB9}", "ou": "\u{0EB9}", "ue": "\u{0EB9}", "uu": "\u{0EB9}",
        "e": "\u{0EB6}", "er": "\u{0EB7}", "ur": "\u{0EB7}", "ir": "\u{0EB7}",
        "o": "\u{0EBB}", "or": "\u{0ECD}", "aw": "\u{0ECD}", "au": "\u{0ECD}",
    ]

    private static func laoRoughBuild() -> [String: String] {
        let carrier = "\u{0EAD}"
        var table: [String: String] = [:]
        for (latin, lao) in laoRoughConsonants { table[latin] = lao }
        for (latin, sign) in laoRoughVowels { table[latin] = carrier + sign }
        for (consonant, lao) in laoRoughConsonants {
            for (vowel, sign) in laoRoughVowels where consonant.count + vowel.count <= 4 {
                table[consonant + vowel] = lao + sign
            }
        }
        return table
    }
}
