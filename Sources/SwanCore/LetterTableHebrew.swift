// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Hebrew letters.
// It is rough, written from memory, and checked by no reader of Hebrew.
// Keys are one to four small Latin letters; the reader takes the longest key that fits.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// English-by-sound in Hebrew letters, the way modern Hebrew writes foreign words.
    ///
    /// - No vowel points: alef carries a, vav carries o and u, yod carries i and e-e,
    ///   and plain e is left out more often than not (here it is alef, so no letter vanishes).
    /// - No final forms (kaf, mem, nun, pe, tsadi stay in their ordinary shape), so the
    ///   reader never needs to know where a word ends.
    /// - The foreign sounds use the geresh mark as Hebrew does: gimel+geresh for j,
    ///   tsadi+geresh for ch, zayin+geresh for zh, tav+geresh for th.
    /// - t is tet and k is qof, the usual choice for loan words; tav and kaf are kept
    ///   for th and kh.
    /// - w is a double vav, v is a single vav's rival bet; v is written with bet here
    ///   so that it does not read as o or u.
    static let hebrewRough: [String: String] = [
        // single letters
        "a": "א", "b": "ב", "c": "ק", "d": "ד", "e": "א", "f": "פ", "g": "ג",
        "h": "ה", "i": "י", "j": "ג׳", "k": "ק", "l": "ל", "m": "מ", "n": "נ",
        "o": "ו", "p": "פ", "q": "ק", "r": "ר", "s": "ס", "t": "ט", "u": "ו",
        "v": "ב", "w": "וו", "x": "קס", "y": "י", "z": "ז",

        // consonant groups
        "sh": "ש", "ch": "צ׳", "tch": "צ׳", "th": "ת׳", "ph": "פ", "kh": "כ",
        "gh": "ג", "zh": "ז׳", "ts": "צ", "tz": "צ", "ng": "נג", "nk": "נק",
        "ck": "ק", "qu": "קוו", "wh": "וו", "wr": "ר", "kn": "נ", "sch": "ש",
        "dg": "ג׳", "dge": "ג׳", "ss": "ס", "ll": "ל", "tt": "ט", "mm": "מ",
        "nn": "נ", "pp": "פ", "bb": "ב", "dd": "ד", "ff": "פ", "gg": "ג",
        "rr": "ר", "zz": "ז", "cc": "ק",

        // soft c and g before front vowels
        "ce": "סא", "ci": "סי", "cy": "סי", "ge": "ג׳א", "gi": "ג׳י",

        // vowel groups
        "oo": "ו", "ou": "או", "ow": "או", "oa": "ו", "oi": "וי", "oy": "וי",
        "ee": "י", "ea": "י", "ie": "י", "ei": "יי", "ey": "יי",
        "ai": "יי", "ay": "יי", "au": "או", "aw": "ו", "ue": "ו", "ew": "יו",
        "igh": "יי", "eigh": "יי", "ough": "ו", "augh": "ו",

        // common endings
        "tion": "שן", "sion": "ז׳ן", "ture": "צ׳ר", "ing": "ינג", "er": "ר",
        "le": "ל", "ly": "לי", "ed": "ד",
    ]
}
