// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table that spells English words by sound in Arabic letters.
// It is rough, written from memory, and has been checked by no reader of Arabic.
// Keys are one to four small Latin letters; the reader takes the longest key that fits.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// English-by-sound in Arabic letters.
    ///
    /// Choices that are not obvious:
    /// - Vowels are always written with the long-vowel letters (alef, waw, yeh), so no
    ///   marks are needed. Real Arabic would leave most short vowels out.
    /// - p, v, g and ch use the Persian letters (peh, veh, gaf, tcheh), which readers of
    ///   Arabic know from loan words; the plain Arabic letters would lose the sound.
    /// - "c" alone is kaf; "ce" and "ci" are seen (soft c). "x" is kaf plus seen.
    /// - "th" is theh (as in "thin"); the voiced "th" of "the" is not told apart.
    /// - No direction marks are added; the text view lays the run out right to left.
    static let arabicRough: [String: String] = [
        // Single letters.
        "a": "ا", "b": "ب", "c": "ك", "d": "د", "e": "ي", "f": "ف", "g": "گ",
        "h": "ه", "i": "ي", "j": "ج", "k": "ك", "l": "ل", "m": "م", "n": "ن",
        "o": "و", "p": "پ", "q": "ق", "r": "ر", "s": "س", "t": "ت", "u": "و",
        "v": "ڤ", "w": "و", "x": "كس", "y": "ي", "z": "ز",

        // Consonant groups.
        "sh": "ش", "ch": "چ", "tch": "چ", "th": "ث", "ph": "ف", "kh": "خ",
        "gh": "غ", "dh": "ذ", "zh": "ژ", "ng": "نگ", "ck": "ك", "qu": "كو",
        "wh": "و", "wr": "ر", "kn": "ن", "ps": "س", "sch": "سك", "dge": "ج",
        "ce": "سي", "ci": "سي", "cy": "سي", "ge": "جي", "gi": "جي",
        "tion": "شن", "sion": "شن", "ture": "چر", "ough": "و", "ight": "ايت",

        // Doubled consonants are written once (Arabic would use a mark for these).
        "bb": "ب", "cc": "ك", "dd": "د", "ff": "ف", "gg": "گ", "ll": "ل",
        "mm": "م", "nn": "ن", "pp": "پ", "rr": "ر", "ss": "س", "tt": "ت", "zz": "ز",

        // Vowel groups.
        "oo": "و", "ee": "ي", "ea": "ي", "ie": "ي", "ei": "ي", "ey": "ي",
        "ai": "اي", "ay": "اي", "oa": "و", "ou": "او", "ow": "او", "au": "او",
        "aw": "او", "oi": "وي", "oy": "وي", "ue": "و", "ew": "يو", "aa": "ا",
        "er": "ر", "ar": "ار", "or": "ور", "ir": "ير", "ur": "ور",
    ]
}
