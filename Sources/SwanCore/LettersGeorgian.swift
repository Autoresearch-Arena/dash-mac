// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The Georgian letter table: English letters written in modern Georgian (Mkhedruli) letters, by sound,
//          letter by letter. Rough on purpose; it spells sounds, it does not translate. Read by the shared reader
//          in LetterTables.swift (LetterTable.respell), which Scripts.respell calls. Needs nothing else.
// SRP/DRY check: Pass - only the Georgian table lives here; the reader and the list of tables are LetterTables.swift.
import Foundation

extension LetterTables {
    /// Georgian letters by sound. Georgian has two of several sounds (a soft one and a hard one); this table
    /// picks one of each and sticks to it, so "c" is always hard, "y" is always "i" and "w" is always "v".
    /// Mkhedruli has no capitals, so the table has lower-case letters only.
    public static let georgian = LetterTable(id: "Geor", capitals: false, [
        // The 26 single letters. Georgian has no f, so it takes the breathy p, as Georgian itself does in loan words.
        "a": "ა", "b": "ბ", "c": "კ", "d": "დ", "e": "ე", "f": "ფ", "g": "გ", "h": "ჰ", "i": "ი", "j": "ჯ",
        "k": "კ", "l": "ლ", "m": "მ", "n": "ნ", "o": "ო", "p": "პ", "q": "ყ", "r": "რ", "s": "ს", "t": "ტ",
        "u": "უ", "v": "ვ", "w": "ვ", "x": "ქს", "y": "ი", "z": "ზ",
        // Groups that are one Georgian letter. The reader tries these before the single letters.
        "sh": "შ", "ch": "ჩ", "zh": "ჟ", "kh": "ხ", "ts": "ც", "dz": "ძ", "gh": "ღ",
        // English spelling habits, so "the", "phone", "quick" and "moon" come out closer to how they sound.
        "ph": "ფ", "th": "თ", "ck": "კ", "qu": "კვ", "oo": "უ", "ee": "ი",
    ])
}
