// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The Bengali letter table: English letters written in Bengali letters, by sound, with no service and no
//          help from macOS. Rough on purpose; it spells sounds, it does not translate. Bengali writes a vowel after
//          a consonant as a small mark on that consonant, so the table is built in code: every consonant paired
//          with every vowel. Read by LetterTable.respell in LetterTables.swift; nothing is written anywhere.
// SRP/DRY check: Pass - the reader and the other scripts' tables are in their own files; only Bengali is here.
import Foundation

extension LetterTables {
    /// Bengali letters by sound. "a" is always the long "aa" sound and "c" is always hard, which is wrong half the time.
    public static let bengali = LetterTable(id: "Beng", bengaliLetters())
}

/// Builds the whole table. Three kinds of entry come out of it:
/// a vowel on its own ("a") gives the full vowel letter; a consonant followed by a vowel ("ka") gives the consonant
/// carrying that vowel's mark; a consonant on its own ("k") gives the consonant with a hasanta, the small stroke
/// that says "no vowel here", so that two consonants in a row join up the way Bengali expects.
private func bengaliLetters() -> [String: String] {
    // English vowel or vowel group: (the letter when it stands alone, the mark when it follows a consonant).
    let vowels: [String: (alone: String, mark: String)] = [
        "a": ("আ", "\u{09BE}"), "aa": ("আ", "\u{09BE}"),
        "i": ("ই", "\u{09BF}"), "ee": ("ঈ", "\u{09C0}"),
        "u": ("উ", "\u{09C1}"), "oo": ("ঊ", "\u{09C2}"),
        "e": ("এ", "\u{09C7}"), "ai": ("ঐ", "\u{09C8}"),
        "o": ("ও", "\u{09CB}"), "au": ("ঔ", "\u{09CC}"),
    ]
    // English consonant or consonant group: the Bengali consonant. "x" is two consonants joined (k and s);
    // "w" and "y" use the letter Bengali itself borrows for those sounds (U+09DF, written as one code point).
    let consonants: [String: String] = [
        "b": "ব", "c": "ক", "d": "দ", "f": "ফ", "g": "গ", "h": "হ", "j": "জ", "k": "ক", "l": "ল", "m": "ম",
        "n": "ন", "p": "প", "q": "ক", "r": "র", "s": "স", "t": "ত", "v": "ভ", "w": "ও\u{09DF}",
        "x": "ক\u{09CD}স", "y": "\u{09DF}", "z": "জ",
        "sh": "শ", "ch": "চ", "th": "থ", "kh": "খ", "gh": "ঘ", "bh": "ভ", "dh": "ধ", "ph": "ফ",
    ]
    let hasanta = "\u{09CD}"

    var table: [String: String] = [:]
    for (english, vowel) in vowels { table[english] = vowel.alone }
    for (english, consonant) in consonants {
        table[english] = consonant + hasanta
        // No two entries can collide: every vowel key starts with a vowel and no consonant key holds one.
        for (englishVowel, vowel) in vowels { table[english + englishVowel] = consonant + vowel.mark }
    }
    return table
}
