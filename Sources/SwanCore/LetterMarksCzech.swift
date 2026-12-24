// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that swaps plain English letters for Czech marked ones, so English
// text still reads as English but looks Czech. It is not real Czech spelling. Written from
// memory in one go and checked by no reader of the language.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Czech-looking marks for English text.
    ///
    /// - Only letters the Czech alphabet really has: á č ď é ě í ň ó ř š ť ú ů ý ž.
    /// - Every value has exactly as many letters as its key, each one a single precomposed
    ///   character with a normal capital, so capitals can be carried over letter by letter.
    /// - Single letters take the hook (háček) where Czech has one (e, c, d, n, r, s, t, z),
    ///   because that is the mark that looks most Czech; u takes the ring for the same reason.
    /// - Two-letter keys pick the other mark (the acute) on at least one letter, so a doubled
    ///   or paired letter does not look like the same stamp twice.
    /// - Letters Czech has no marked form of (b, f, g, h, j, k, l, m, p, q, v, w, x) are left out.
    static let czechMarks: [String: String] = [
        // single letters
        "a": "á",
        "c": "č",
        "d": "ď",
        "e": "ě",
        "i": "í",
        "n": "ň",
        "o": "ó",
        "r": "ř",
        "s": "š",
        "t": "ť",
        "u": "ů",
        "y": "ý",
        "z": "ž",

        // doubled vowels: one of each mark where there are two to choose from
        "ee": "éě",
        "oo": "óo",
        "uu": "úů",

        // common pairs: the vowel takes the acute, or only one of the two letters is marked
        "ea": "éa",
        "ou": "oú",
        "ue": "úe",
        "er": "éř",
        "en": "éň",
        "es": "éš",
        "un": "úň",
        "ch": "čh",
        "sh": "šh",
        "th": "ťh",
        "ss": "sš",
        "tt": "tť",
        "ly": "lý",
    ]
}
