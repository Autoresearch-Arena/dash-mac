// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The Greek letter table: English letters written in Greek letters, by sound, nearly letter for letter.
//          Rough on purpose; it spells sounds, it does not translate. Read by LetterTable.respell in
//          LetterTables.swift, which does the matching and the capitals. Nothing else is read or written.
// SRP/DRY check: Pass - only the Greek table lives here; the reader and the other scripts are in their own files.
import Foundation

extension LetterTables {
    /// Greek letters by sound. "c" is always hard, "b" and "v" share beta, and "w" is spelled with two letters.
    /// The plain sigma is used everywhere, word endings included, because the reader works one letter at a time
    /// and cannot tell where a word stops.
    public static let greek = LetterTable(id: "Grek", [
        // Single letters: every English letter has one.
        "a": "α", "b": "β", "c": "κ", "d": "δ", "e": "ε", "f": "φ", "g": "γ", "h": "χ", "i": "ι", "j": "τζ",
        "k": "κ", "l": "λ", "m": "μ", "n": "ν", "o": "ο", "p": "π", "q": "κ", "r": "ρ", "s": "σ", "t": "τ",
        "u": "υ", "v": "β", "w": "ου", "x": "ξ", "y": "υ", "z": "ζ",
        // Groups, where Greek has one letter for an English pair. The reader tries these before single letters.
        "th": "θ", "ph": "φ", "ch": "χ", "ps": "ψ", "ks": "ξ", "ck": "κ", "rh": "ρ", "qu": "κου",
        "oo": "ου", "ee": "ι",
    ])
}
