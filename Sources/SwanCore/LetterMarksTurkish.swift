// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table of Turkish marked letters for a "leet" look: English text that
// still reads as English, with plain letters swapped for letters the Turkish alphabet has.
// Written from memory and checked by no reader of Turkish.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Plain small Latin letters to Turkish marked ones.
    ///
    /// - Every value has exactly as many letters as its key, each one precomposed
    ///   character, so capitals can be kept letter by letter.
    /// - Single letters take the alphabet's own marks (ç ğ ı ö ş ü) plus â, the only
    ///   marked a Turkish writes. Plain i becomes dotless ı; its capital is plain I,
    ///   which is fine for this look.
    /// - Two-letter keys pick the circumflex forms î and û where the single letters
    ///   pick ı and ü, so a run of text does not carry the same mark everywhere.
    /// - Letters Turkish has no marked form of (b, d, e, h, ...) are left out.
    static let turkishMarks: [String: String] = [
        // Single letters.
        "a": "â",
        "c": "ç",
        "g": "ğ",
        "i": "ı",
        "o": "ö",
        "s": "ş",
        "u": "ü",

        // Pairs: the circumflex vowels get their turn here.
        "ii": "îı",
        "uu": "ûü",
        "ai": "âî",
        "io": "îö",
        "ou": "öû",
        "ui": "ûı",
        "is": "îş",
        "us": "ûş",
        "si": "şî",
        "ci": "çî",
        "gu": "ğû",
    ]
}
