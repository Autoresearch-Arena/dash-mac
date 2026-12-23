// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: The Armenian letter table: English letters written in Armenian letters, by sound, one letter or letter
//          group at a time. Rough on purpose; it spells sounds, it does not translate. Read by the shared reader in
//          LetterTables.swift (LetterTable.respell), which also turns small letters into capitals where the English
//          had them, so only small letters are listed here.
// SRP/DRY check: Pass - only the Armenian table lives here; the reader and the other scripts are in their own files.
import Foundation

extension LetterTables {
    /// Armenian letters by sound. "c" is always hard, "e" is always the plain one and "u" is the two-letter "ու",
    /// which is wrong some of the time. The ligature "և" is left out because it has no clean capital.
    public static let armenian = LetterTable(id: "Armn", [
        // The 26 English letters, one by one.
        "a": "ա", "b": "բ", "c": "կ", "d": "դ", "e": "ե", "f": "ֆ", "g": "գ", "h": "հ", "i": "ի", "j": "ջ",
        "k": "կ", "l": "լ", "m": "մ", "n": "ն", "o": "ո", "p": "պ", "q": "ք", "r": "ր", "s": "ս", "t": "տ",
        "u": "ու", "v": "վ", "w": "վ", "x": "քս", "y": "յ", "z": "զ",
        // Groups that Armenian has a single letter for. The reader tries the longest group first.
        "sh": "շ", "ch": "չ", "zh": "ժ", "kh": "խ", "ts": "ծ", "dz": "ձ", "gh": "ղ", "th": "թ", "ph": "փ",
        "tch": "ճ", "rr": "ռ",
        // English spelling habits.
        "ck": "կ", "qu": "քվ", "oo": "ու", "ee": "ի",
    ])
}
