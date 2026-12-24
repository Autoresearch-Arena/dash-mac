// Author: Claude Fable 5.2 Low helper
// Date: 24-December-2026
// PURPOSE: A rough table of Polish marked letters for a "leet" look: English text that
// still reads as English, with plain letters swapped for Polish ones. Written from memory
// and checked by no reader of Polish; it is not real Polish spelling.
// SRP/DRY check: Pass - the reader is in LetterTables.swift; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Plain small Latin letters to Polish marked letters, one marked letter per plain letter,
    /// so capitals can be kept letter by letter (every value letter is a single precomposed
    /// character with a normal uppercase form).
    ///
    /// Only the nine letters the Polish alphabet really has are used: ą ć ę ł ń ó ś ź ż.
    /// Plain letters with no Polish marked form (b, d, i, t, u and so on) are left out.
    ///
    /// Polish has two marked forms only for z (ź and ż). The single letter takes ż, and the
    /// two-letter keys are all pairs with z in them that take ź instead, since that is the
    /// only place a pair can pick a different mark than its single letters would.
    static let polishMarks: [String: String] = [
        // Single letters: every plain letter Polish has a marked form of.
        "a": "ą",
        "c": "ć",
        "e": "ę",
        "l": "ł",
        "n": "ń",
        "o": "ó",
        "s": "ś",
        "z": "ż",

        // Pairs: z turns to ź here (ż on its own), and a doubled z shows both.
        "zz": "źż",
        "za": "źą",
        "ze": "źę",
        "zo": "źó",
        "az": "ąź",
        "ez": "ęź",
        "oz": "óź",
        "nz": "ńź",
    ]
}
