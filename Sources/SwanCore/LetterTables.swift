// Author: Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Our own letter tables: English letters written in another script's letters, one table per script, with no
//          service and no help from macOS. Rough on purpose; it spells sounds, it does not translate. Used by
//          Scripts.respell. One table per file, LettersGreek.swift and so on; Cyrillic (Russian) is here as the model.
// SRP/DRY check: Pass - the list of scripts is Scripts.swift; translating is Translator.swift.
import Foundation

public struct LetterTable: Sendable {
    /// The script's four-letter code, the same as `Script.id`.
    public let id: String
    /// English letters, lower case, to the script's letters. Groups such as "sh" sit beside single letters.
    let letters: [String: String]
    /// The longest group of English letters in the table, so the reader knows how far ahead to look.
    let longest: Int
    /// False for a script with no capitals. Georgian needs it: the Mac "capitalises" its everyday letters into a
    /// second set that is only used for headlines.
    let capitals: Bool

    init(id: String, capitals: Bool = true, _ letters: [String: String]) {
        (self.id, self.letters, self.capitals) = (id, letters, capitals)
        longest = letters.keys.map(\.count).max() ?? 1
    }

    /// The same words in this script's letters. Anything the table has no letter for stays exactly as it is.
    public func respell(_ text: String) -> String {
        let characters = Array(text)
        var result = "", index = 0
        while index < characters.count {
            var matched = false
            // Longest group first, so "shch" becomes one letter and not "sh" then "ch".
            for length in stride(from: min(longest, characters.count - index), through: 1, by: -1) {
                let piece = String(characters[index..<index + length])
                guard let letter = letters[piece.lowercased()] else { continue }
                result += cased(letter, like: piece)
                index += length
                matched = true
                break
            }
            if !matched { result.append(characters[index]); index += 1 }
        }
        return result
    }

    /// "Sh" gives a capital, "SH" gives capitals throughout, "J" gives "Дж" and not "ДЖ".
    private func cased(_ letter: String, like piece: String) -> String {
        guard capitals, let first = piece.first, first.isUppercase else { return letter }
        if piece.count > 1, piece == piece.uppercased() { return letter.uppercased() }
        return letter.prefix(1).uppercased() + letter.dropFirst()
    }
}

public enum LetterTables {
    /// Russian letters by sound. "c" is always hard and "y" is always short, which is wrong half the time.
    public static let cyrillic = LetterTable(id: "Cyrl", [
        "a": "а", "b": "б", "c": "к", "d": "д", "e": "е", "f": "ф", "g": "г", "h": "х", "i": "и", "j": "дж",
        "k": "к", "l": "л", "m": "м", "n": "н", "o": "о", "p": "п", "q": "к", "r": "р", "s": "с", "t": "т",
        "u": "у", "v": "в", "w": "в", "x": "кс", "y": "й", "z": "з",
        "shch": "щ", "zh": "ж", "kh": "х", "ts": "ц", "ch": "ч", "sh": "ш", "ph": "ф", "th": "т", "ck": "к",
        "qu": "кв", "yu": "ю", "ya": "я", "yo": "ё", "oo": "у", "ee": "и",
    ])

    public static let all: [String: LetterTable] = Dictionary(uniqueKeysWithValues:
        [cyrillic, greek, armenian, georgian, devanagari, bengali, mongolian, vietnamese].map { ($0.id, $0) })
}
