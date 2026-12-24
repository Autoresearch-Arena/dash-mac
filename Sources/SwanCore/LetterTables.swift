// Author: Claude Opus 5.6 (High, later Max); the marks by Claude Fable 5.2 Low
// Date: 23-December-2026
// PURPOSE: Letter tables for the five scripts macOS cannot respell into: traditional Mongolian, Tibetan, N'Ko, Adlam and
//          Tifinagh. No reader of these scripts has checked them. Also the marks (Vietnamese here; Polish, Turkish,
//          Czech and mixed in their own files), which are for the look of it.
//          Where the five came from:
//          Mongolian: the Library of Congress table for vertical script, and the Unicode names for the letters made for
//          foreign sounds (f, k, kh, ts, z, h), with zh as Wikipedia lists it. It has one letter for v and w.
//          Tibetan: the Library of Congress table (Wylie), with f and v as Extended Wylie writes them. Every syllable
//          inside a word is closed off with the tsheg dot, as Tibetan does. Consonants are never stacked.
//          N'Ko: the Unicode Standard, chapter 19, with table 19-3 for foreign sounds, and its rule that the
//          dagbasinna letter goes between two consonants with no vowel between them.
//          Adlam: the Unicode names and the alphabet as listed on Wikipedia, supplementary letters included.
//          Tifinagh: the Library of Congress table for Moroccan Tamazight (IRCAM spelling), with p, o and th from the
//          Unicode names.
// SRP/DRY check: Pass - finding the words, and what must not be touched, is Scripts.swift.
import Foundation

enum LetterTables {
    /// Spells one word of small Latin letters. Nil when the script has no table here.
    static func spell(_ word: String, in script: String) -> String? {
        switch script {
        case "Mong": return replace(word, using: mongolian)
        case "Adlm": return replace(word, using: adlam)
        case "Tfng": return replace(word, using: tifinagh)
        case "Nkoo": return joinConsonants(replace(word, using: nko))
        case "Tibt": return tibetan(word)
        default: return more[script].map { replace(word, using: $0) }
        }
    }

    /// Reads left to right, always taking the longest entry that fits (four letters at most). The rest stays as it is.
    static func replace(_ word: String, using table: [String: String]) -> String {
        var result = "", rest = Substring(word)
        while let first = rest.first {
            let hit = (1...4).reversed().lazy.compactMap { length in table[String(rest.prefix(length))].map { (length, $0) } }.first
            result += hit?.1 ?? String(first)
            rest = rest.dropFirst(hit?.0 ?? 1)
        }
        return result
    }

    private static let mongolian = [
        "a": "\u{1820}", "e": "\u{1821}", "i": "\u{1822}", "o": "\u{1823}", "u": "\u{1824}",
        "n": "\u{1828}", "ng": "\u{1829}", "b": "\u{182A}", "p": "\u{182B}", "q": "\u{182C}", "g": "\u{182D}", "gh": "\u{182D}",
        "m": "\u{182E}", "l": "\u{182F}", "s": "\u{1830}", "sh": "\u{1831}", "t": "\u{1832}", "th": "\u{1832}", "d": "\u{1833}", "ch": "\u{1834}",
        "j": "\u{1835}", "y": "\u{1836}", "r": "\u{1837}", "w": "\u{1838}", "v": "\u{1838}", "f": "\u{1839}", "k": "\u{183A}",
        "kh": "\u{183B}", "ts": "\u{183C}", "z": "\u{183D}", "h": "\u{183E}", "zh": "\u{183F}", "x": "\u{183A}\u{1830}",
    ]

    private static let adlam = [
        "a": "𞤢", "e": "𞤫", "i": "𞤭", "o": "𞤮", "u": "𞤵",
        "d": "𞤣", "l": "𞤤", "m": "𞤥", "b": "𞤦", "s": "𞤧", "p": "𞤨", "r": "𞤪", "f": "𞤬", "w": "𞤱", "n": "𞤲", "k": "𞤳",
        "y": "𞤴", "j": "𞤶", "ch": "𞤷", "h": "𞤸", "q": "𞤹", "g": "𞤺", "ny": "𞤻", "t": "𞤼", "th": "𞤼", "ng": "𞤽", "v": "𞤾",
        "kh": "𞤿", "gb": "𞥀", "z": "𞥁", "kp": "𞥂", "sh": "𞥃", "x": "𞤳𞤧",
    ]

    private static let tifinagh = [
        "a": "ⴰ", "e": "ⴻ", "i": "ⵉ", "o": "ⵧ", "u": "ⵓ",
        "b": "ⴱ", "g": "ⴳ", "dj": "ⴵ", "d": "ⴷ", "f": "ⴼ", "k": "ⴽ", "h": "ⵀ", "kh": "ⵅ", "q": "ⵇ", "j": "ⵊ", "zh": "ⵊ",
        "l": "ⵍ", "m": "ⵎ", "n": "ⵏ", "p": "ⵒ", "r": "ⵔ", "gh": "ⵖ", "s": "ⵙ", "sh": "ⵛ", "t": "ⵜ", "th": "ⵝ", "ch": "ⵞ",
        "v": "ⵠ", "w": "ⵡ", "y": "ⵢ", "z": "ⵣ", "x": "ⴽⵙ",
    ]

    /// U+07ED, U+07EB and U+07F3 are the marks that turn a letter into a foreign sound.
    private static let nko = [
        "a": "\u{07CA}", "e": "\u{07CB}", "i": "\u{07CC}", "u": "\u{07CE}", "o": "\u{07CF}",
        "b": "\u{07D3}", "p": "\u{07D4}", "t": "\u{07D5}", "j": "\u{07D6}", "ch": "\u{07D7}", "d": "\u{07D8}", "r": "\u{07D9}",
        "s": "\u{07DB}", "gb": "\u{07DC}", "f": "\u{07DD}", "k": "\u{07DE}", "l": "\u{07DF}", "m": "\u{07E1}", "ny": "\u{07E2}",
        "n": "\u{07E3}", "h": "\u{07E4}", "w": "\u{07E5}", "y": "\u{07E6}", "g": "\u{07DC}\u{07ED}", "v": "\u{07DD}\u{07ED}",
        "z": "\u{07D6}\u{07ED}", "zh": "\u{07D7}\u{07ED}", "sh": "\u{07DB}\u{07ED}", "kh": "\u{07DE}\u{07ED}",
        "ng": "\u{07E2}\u{07ED}", "gh": "\u{07DC}\u{07EB}", "q": "\u{07DE}\u{07EB}", "th": "\u{07DB}\u{07F3}",
        "kp": "\u{07DC}\u{07F3}", "x": "\u{07DE}\u{07DB}",
    ]

    /// Without the dagbasinna, a consonant with no vowel is read with the vowel of the next syllable.
    private static func joinConsonants(_ word: String) -> String {
        var result = String.UnicodeScalarView(), afterConsonant = false
        for scalar in word.unicodeScalars {
            let consonant = (0x07D3...0x07E7).contains(scalar.value)
            if consonant, afterConsonant { result.append("\u{07D1}") }
            // A mark belongs to the letter before it.
            if !(0x07EB...0x07F3).contains(scalar.value) { afterConsonant = consonant }
            result.append(scalar)
        }
        return String(result)
    }

    private static let tibetanConsonants = [
        "k": "ཀ", "q": "ཀ", "kh": "ཁ", "g": "ག", "gh": "ག", "ng": "ང", "ch": "ཆ", "j": "ཇ", "ny": "ཉ", "t": "ཏ", "th": "ཐ", "d": "ད",
        "n": "ན", "p": "པ", "b": "བ", "m": "མ", "ts": "ཙ", "tsh": "ཚ", "dz": "ཛ", "w": "ཝ", "zh": "ཞ", "z": "ཟ", "y": "ཡ", "r": "ར",
        "l": "ལ", "sh": "ཤ", "s": "ས", "h": "ཧ", "f": "ཕ\u{0F39}", "v": "བ\u{0F39}",
    ]
    private static let tibetanVowels: [Character: String] = ["a": "", "i": "\u{0F72}", "u": "\u{0F74}", "e": "\u{0F7A}", "o": "\u{0F7C}"]

    /// A consonant already carries an "a", other vowels are signs on it, and a vowel with no consonant sits on ཨ.
    private static func tibetan(_ word: String) -> String {
        var result = "", rest = Substring(word.replacingOccurrences(of: "x", with: "ks"))
        while let first = rest.first {
            var letter = tibetanVowels[first] == nil ? String(first) : "ཨ"
            if let hit = (1...3).reversed().lazy.compactMap({ length in tibetanConsonants[String(rest.prefix(length))].map { (length, $0) } }).first {
                letter = hit.1
                rest = rest.dropFirst(hit.0)
            } else if tibetanVowels[first] == nil {
                rest = rest.dropFirst()
            }
            if let vowel = rest.first.flatMap({ tibetanVowels[$0] }) {
                if let last = result.last, last != " " { result += "་" }
                letter += vowel
                rest = rest.dropFirst()
            }
            result += letter
        }
        return result
    }

    // MARK: Vietnamese marks

    /// English that still reads as English, with Vietnamese marks on every vowel and a bar through every d. Not
    /// Vietnamese spelling, and not meant to be. The other letters have no marked form in Vietnamese, so they stay.
    static func vietnameseMarks(_ text: String) -> String { marks(text, using: vietnamese) }

    /// The marks of one language, or nil when the code is not one of the marks. These stay English on purpose.
    static func marker(for script: String) -> ((String) -> String)? {
        switch script {
        case "Viet": return vietnameseMarks
        case "LatnPl": return { marks($0, using: polishMarks) }
        case "LatnTr": return { marks($0, using: turkishMarks) }
        case "LatnCs": return { marks($0, using: czechMarks) }
        case "LatnMix": return mixed
        default: return nil
        }
    }

    /// Every letter takes one of its marked forms from any language, a different one each time it comes round.
    /// Which one depends only on how many times the letter has come up, so the same text always gives the same result.
    private static func mixed(_ text: String) -> String {
        var result = String.UnicodeScalarView(), seen: [String: Int] = [:]
        for letter in text.unicodeScalars {
            let plain = String(letter).lowercased()
            guard let forms = mixedMarks[plain], !forms.isEmpty else { result.append(letter); continue }
            let form = forms[seen[plain, default: 0] % forms.count]
            seen[plain, default: 0] += 1
            result.append(contentsOf: (letter.properties.isUppercase ? form.uppercased() : form).unicodeScalars)
        }
        return String(result)
    }

    /// Lays a table of marked letters over plain ones. A key of two letters wins over one.
    static func marks(_ text: String, using table: [String: String]) -> String {
        var result = String.UnicodeScalarView(), rest = text.unicodeScalars[...]
        func marked(_ letters: Substring.UnicodeScalarView) -> String? { table[String(letters).lowercased()] }
        while let first = rest.first {
            let length = marked(rest.prefix(2)) != nil ? 2 : 1
            let plain = rest.prefix(length)
            // One marked letter for each plain one, so each keeps its own capital.
            for (letter, mark) in zip(plain, (marked(plain) ?? String(first)).unicodeScalars) {
                result.append(contentsOf: letter.properties.isUppercase ? String(mark).uppercased().unicodeScalars : String(mark).unicodeScalars)
            }
            rest = rest.dropFirst(length)
        }
        return String(result)
    }

    /// Two vowels in a row get other marks than one, for variety.
    private static let vietnamese = [
        "a": "ầ", "e": "ệ", "i": "ỉ", "o": "ợ", "u": "ữ", "y": "ỹ", "d": "đ",
        "aa": "ắẫ", "ee": "ếể", "oo": "ốỡ", "ou": "ỗử", "ea": "ẹẩ", "ai": "ặĩ", "io": "ịờ",
    ]
}
