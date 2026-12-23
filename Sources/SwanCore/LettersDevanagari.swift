// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The letter table that writes English words in Devanagari letters (the script of Hindi), by sound. It is
//          built in code and not typed out, because in this script a vowel after a consonant is a small mark on the
//          consonant and not a letter of its own. Read by LetterTable.respell in LetterTables.swift. Rough on purpose.
// SRP/DRY check: Pass - only this one script's letters; the reader and the other scripts live in their own files.
import Foundation

extension LetterTables {
    /// Hindi letters by sound. "c" is always hard, "t" and "d" are always the soft ones, and a bare "a" after a
    /// consonant is the vowel the consonant already carries, so "na" is one plain letter.
    public static let devanagari = LetterTable(id: "Deva", devanagariLetters())
}

/// Every entry of the Devanagari table: vowels alone, consonants alone, and each consonant with each vowel.
private func devanagariLetters() -> [String: String] {
    // English consonants and consonant groups to the bare consonant. "x" is two consonants joined, k and s.
    let consonants: [String: String] = [
        "b": "ब", "c": "क", "d": "द", "f": "फ", "g": "ग", "h": "ह", "j": "ज", "k": "क", "l": "ल", "m": "म",
        "n": "न", "p": "प", "q": "क", "r": "र", "s": "स", "t": "त", "v": "व", "w": "व", "x": "क्स", "y": "य",
        "z": "ज",
        "sh": "श", "ch": "च", "th": "थ", "kh": "ख", "gh": "घ", "bh": "भ", "dh": "ध", "ph": "फ",
    ]
    // Each vowel twice: the letter it is when it stands alone, and the mark it is after a consonant.
    // "a" has no mark, because every consonant already carries a short "a".
    let vowels: [String: (alone: String, mark: String)] = [
        "a": ("अ", ""), "i": ("इ", "ि"), "u": ("उ", "ु"), "e": ("ए", "े"), "o": ("ओ", "ो"),
        "aa": ("आ", "ा"), "ee": ("ई", "ी"), "oo": ("ऊ", "ू"), "ai": ("ऐ", "ै"), "au": ("औ", "ौ"),
    ]
    // The stroke under a consonant that says "no vowel follows".
    let noVowel = "्"

    var letters: [String: String] = [:]
    for (english, vowel) in vowels { letters[english] = vowel.alone }
    for (english, consonant) in consonants {
        // A consonant with nothing after it in the table: silence its built-in "a".
        letters[english] = consonant + noVowel
        // The reader takes the longest group first, so "ki" wins over "k" then "i".
        for (vowelEnglish, vowel) in vowels { letters[english + vowelEnglish] = consonant + vowel.mark }
    }
    return letters
}
