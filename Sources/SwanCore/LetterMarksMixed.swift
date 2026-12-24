// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: The "mixed marks" table: each small English letter with a handful of marked
// forms borrowed from Latin-alphabet languages, so English still reads as English.
// It is rough, written from memory, and checked by no reader of any of those languages.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Small letter to its marked forms. The reader picks one by position in the text.
    ///
    /// Choices that are not obvious:
    /// - Every form is one precomposed character with an ordinary capital, so capitals
    ///   can be made by plain uppercasing. That rules out the sharp s, the dotless i,
    ///   and j with caron (its capital is two characters).
    /// - Forms that stop looking like the letter are left out: eth and thorn, the
    ///   o-with-stroke family stays out of "o" too, since it reads as a zero or a null.
    /// - The commonest, best-supported forms come first; the rarer dot-above and
    ///   dot-below forms (old Irish, Vietnamese, transliteration) come last.
    /// - "q" has no usable marked form and is left out. "f", "j", "v" and "x" have
    ///   only two each, fewer than the three asked for; there are no more to give.
    static let mixedMarks: [String: [String]] = [
        "a": ["á", "à", "â", "ä", "ã", "å"],
        "b": ["ḃ", "ḅ", "ḇ"],
        "c": ["ç", "ć", "č", "ĉ", "ċ"],
        "d": ["ď", "đ", "ḋ", "ḍ"],
        "e": ["é", "è", "ê", "ë", "ę", "ě"],
        "f": ["ḟ", "ƒ"],
        "g": ["ğ", "ĝ", "ġ", "ģ", "ǧ", "ǵ"],
        "h": ["ĥ", "ħ", "ḥ", "ȟ", "ḧ", "ḫ"],
        "i": ["í", "ì", "î", "ï", "į", "ī"],
        "j": ["ĵ", "ɉ"],
        "k": ["ķ", "ǩ", "ḱ", "ḳ", "ḵ"],
        "l": ["ł", "ľ", "ĺ", "ļ", "ḷ"],
        "m": ["ḿ", "ṁ", "ṃ"],
        "n": ["ñ", "ń", "ň", "ņ", "ǹ", "ṅ"],
        "o": ["ó", "ò", "ô", "ö", "õ", "ő"],
        "p": ["ṕ", "ṗ", "ƥ"],
        "r": ["ŕ", "ř", "ŗ", "ȑ", "ṙ", "ṛ"],
        "s": ["ś", "š", "ş", "ș", "ŝ", "ṣ"],
        "t": ["ť", "ţ", "ț", "ŧ", "ṫ", "ṭ"],
        "u": ["ú", "ù", "û", "ü", "ů", "ű"],
        "v": ["ṽ", "ṿ"],
        "w": ["ŵ", "ẁ", "ẃ", "ẅ", "ẇ", "ẉ"],
        "x": ["ẋ", "ẍ"],
        "y": ["ý", "ÿ", "ŷ", "ỳ", "ỹ", "ȳ"],
        "z": ["ź", "ż", "ž", "ẑ", "ẓ", "ƶ"],
    ]
}
