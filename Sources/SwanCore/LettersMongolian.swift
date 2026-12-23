// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The letter table for the traditional Mongolian script (the vertical one, not Cyrillic): English letters
//          written in Mongolian letters by sound, one letter at a time. Rough on purpose; it spells sounds, it does
//          not translate, and it is not how a Mongolian speaker would spell the word. Read by LetterTable.respell
//          in LetterTables.swift. Only plain letters are written; the font picks the joined shapes, and showing
//          the text in columns is the job of whichever screen draws it.
// SRP/DRY check: Pass - only the Mongolian table lives here; the reader and the other scripts are in their own files.
import Foundation

extension LetterTables {
    /// Mongolian letters by sound. The script has no capitals, so capitals in the English come out the same as
    /// small letters. "c" is always hard, "v" and "w" share one letter, and "oo" and "ee" are the long u and i.
    public static let mongolian = LetterTable(id: "Mong", capitals: false, [
        // The 26 single letters. "x" has no letter of its own, so it is spelled k then s.
        "a": "ᠠ", "b": "ᠪ", "c": "ᠺ", "d": "ᠳ", "e": "ᠡ", "f": "ᠹ", "g": "ᠭ", "h": "ᠾ", "i": "ᠢ", "j": "ᠵ",
        "k": "ᠺ", "l": "ᠯ", "m": "ᠮ", "n": "ᠨ", "o": "ᠣ", "p": "ᠫ", "q": "ᠬ", "r": "ᠷ", "s": "ᠰ", "t": "ᠲ",
        "u": "ᠤ", "v": "ᠸ", "w": "ᠸ", "x": "ᠺᠰ", "y": "ᠶ", "z": "ᠽ",
        // Groups the script has one letter for, and a few English habits ("ph", "th", "ck", "qu").
        "sh": "ᠱ", "ch": "ᠴ", "ng": "ᠩ", "kh": "ᠬ", "ts": "ᠼ", "zh": "ᡁ", "ph": "ᠹ", "th": "ᠲ", "ck": "ᠺ",
        "qu": "ᠺᠸ", "oo": "ᠤ", "ee": "ᠢ",
    ])
}
