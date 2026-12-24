// Author: Claude Opus 5.6 (Max, later High and Max)
// Date: 23-December-2026
// PURPOSE: The world's scripts, grouped by the direction they are read in, and respelling: the same words in another
//          script's letters, done on this Mac. Used by the Scripts screen and by Transform's Scripts group.
// SRP/DRY check: Pass - translating is Translator.swift; letter tables macOS does not have are LetterTables.swift.
import Foundation

public enum Reading: String, Codable, Sendable, CaseIterable { case rightToLeft, topToBottom, leftToRight }

public struct Script: Sendable, Hashable, Identifiable {
    /// The standard four-letter code, such as "Arab".
    public let id: String
    public let name: String
    /// A few of its own letters, shown on its tile.
    public let sample: String
    public let reading: Reading
    /// The alphabets in the website's language list that belong to it. Empty when nothing translates into it.
    public let alphabets: [String]
    public let respells: Bool
    /// Anything worth knowing, such as columns that run left to right. Often empty.
    public let note: String
    /// Ancient, invented or used by very few people. The Scripts screen folds these away until asked.
    public let rare: Bool

    public init(id: String, name: String, sample: String, reading: Reading, alphabets: [String] = [], respells: Bool, rare: Bool = false, note: String = "") {
        (self.id, self.name, self.sample, self.reading) = (id, name, sample, reading)
        (self.alphabets, self.respells, self.note, self.rare) = (alphabets, respells, note, rare)
    }
}

public enum Scripts {
    public static let all: [Script] = [
        Script(id: "Arab", name: "Arabic", sample: "ابجد", reading: .rightToLeft, alphabets: ["Arabic"], respells: true),
        Script(id: "Hebr", name: "Hebrew", sample: "אבגד", reading: .rightToLeft, alphabets: ["Hebrew"], respells: true),
        Script(id: "Arab2", name: "Arabic, rough", sample: "ابجد", reading: .rightToLeft, respells: true, note: rough),
        Script(id: "Hebr2", name: "Hebrew, rough", sample: "אבגד", reading: .rightToLeft, respells: true, note: rough),
        Script(id: "Syrc", name: "Syriac", sample: "ܐܒܓܕ", reading: .rightToLeft, respells: true, rare: true),
        Script(id: "Thaa", name: "Thaana", sample: "ހށނރ", reading: .rightToLeft, alphabets: ["Thaana"], respells: true,
               note: "Used for Dhivehi, in the Maldives."),
        Script(id: "Nkoo", name: "N'Ko", sample: "ߊߓߕߖ", reading: .rightToLeft, respells: true, rare: true,
               note: "Made in 1949 for the Manding languages of West Africa."),
        Script(id: "Adlm", name: "Adlam", sample: "𞤀𞤁𞤂𞤃", reading: .rightToLeft, respells: true, rare: true,
               note: "Made in the 1980s for Fulani, by two brothers."),

        Script(id: "Mong", name: "Mongolian", sample: "ᠠᠪᠭᠮ", reading: .topToBottom, respells: true,
               note: "Columns run from left to right."),
        Script(id: "Hani", name: "Chinese", sample: "天地人", reading: .topToBottom, alphabets: ["Chinese"], respells: false,
               note: "Traditional columns run from right to left. Often set in rows today."),
        Script(id: "Jpan", name: "Japanese", sample: "日本語", reading: .topToBottom, alphabets: ["Japanese"], respells: false,
               note: "Traditional columns run from right to left. Often set in rows today."),
        Script(id: "Hira", name: "Hiragana", sample: "あいうえ", reading: .topToBottom, respells: true),
        Script(id: "Kana", name: "Katakana", sample: "アイウエ", reading: .topToBottom, respells: true,
               note: "The letters Japanese uses for foreign words."),
        Script(id: "Bopo", name: "Bopomofo", sample: "ㄅㄆㄇㄈ", reading: .topToBottom, respells: true, rare: true,
               note: "Spells out how Chinese is said, mostly in Taiwan."),

        Script(id: "Latn", name: "Latin", sample: "ABCD", reading: .leftToRight, alphabets: ["Latin"], respells: false),
        Script(id: "Viet", name: "Vietnamese marks", sample: "ầệợđ", reading: .leftToRight, respells: true,
               note: "English that still reads as English, with Vietnamese marks on it. It is not Vietnamese."),
        Script(id: "LatnPl", name: "Polish marks", sample: "ąęłż", reading: .leftToRight, respells: true, note: marks),
        Script(id: "LatnTr", name: "Turkish marks", sample: "çğış", reading: .leftToRight, respells: true, note: marks),
        Script(id: "LatnCs", name: "Czech marks", sample: "čěřů", reading: .leftToRight, respells: true, note: marks),
        Script(id: "LatnMix", name: "Mixed marks", sample: "åçéñ", reading: .leftToRight, respells: true,
               note: "English that still reads as English, every letter marked from a different language."),
        Script(id: "Cyrl", name: "Cyrillic", sample: "БГДЖ", reading: .leftToRight, alphabets: ["Cyrillic"], respells: true),
        Script(id: "CyrlUk", name: "Ukrainian", sample: "ЇЄҐІ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "CyrlBe", name: "Belarusian", sample: "ЎІЭЫ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Cyrl2", name: "Cyrillic, rough", sample: "БГДЖ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Grek", name: "Greek", sample: "ΓΔΘΛ", reading: .leftToRight, alphabets: ["Greek"], respells: true),
        Script(id: "Grek2", name: "Greek, rough", sample: "ΓΔΘΛ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Armn", name: "Armenian", sample: "ԱԲԳԴ", reading: .leftToRight, alphabets: ["Armenian"], respells: true),
        Script(id: "Armn2", name: "Armenian, rough", sample: "ԱԲԳԴ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Geor", name: "Georgian", sample: "აბგდ", reading: .leftToRight, alphabets: ["Georgian"], respells: true),
        Script(id: "Geor2", name: "Georgian, rough", sample: "აბგდ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Ethi", name: "Ethiopic", sample: "ሀለሐመ", reading: .leftToRight, alphabets: ["Ethiopic"], respells: true),
        Script(id: "Ethi2", name: "Ethiopic, rough", sample: "ሀለሐመ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Tfng", name: "Tifinagh", sample: "ⴰⴱⴳⴷ", reading: .leftToRight, respells: true, rare: true,
               note: "Used for the Berber languages of North Africa."),
        Script(id: "Deva", name: "Devanagari", sample: "अकखग", reading: .leftToRight, alphabets: ["Devanagari"], respells: true),
        Script(id: "Deva2", name: "Devanagari, rough", sample: "अकखग", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Beng", name: "Bengali", sample: "অকখগ", reading: .leftToRight, alphabets: ["Bengali"], respells: true),
        Script(id: "Beng2", name: "Bengali, rough", sample: "অকখগ", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Guru", name: "Gurmukhi", sample: "ਅਕਖਗ", reading: .leftToRight, alphabets: ["Gurmukhi"], respells: true),
        Script(id: "Gujr", name: "Gujarati", sample: "અકખગ", reading: .leftToRight, alphabets: ["Gujarati"], respells: true),
        Script(id: "Orya", name: "Odia", sample: "ଅକଖଗ", reading: .leftToRight, alphabets: ["Odia"], respells: true),
        Script(id: "Taml", name: "Tamil", sample: "அகஙச", reading: .leftToRight, alphabets: ["Tamil"], respells: true),
        Script(id: "Telu", name: "Telugu", sample: "అకఖగ", reading: .leftToRight, alphabets: ["Telugu"], respells: true),
        Script(id: "Knda", name: "Kannada", sample: "ಅಕಖಗ", reading: .leftToRight, alphabets: ["Kannada"], respells: true),
        Script(id: "Mlym", name: "Malayalam", sample: "അകഖഗ", reading: .leftToRight, alphabets: ["Malayalam"], respells: true),
        Script(id: "Sinh", name: "Sinhala", sample: "අකඛග", reading: .leftToRight, alphabets: ["Sinhala"], respells: true, note: own),
        Script(id: "Tibt", name: "Tibetan", sample: "ཀཁགང", reading: .leftToRight, alphabets: ["Tibetan"], respells: true),
        Script(id: "Mymr", name: "Burmese", sample: "ကခဂဃ", reading: .leftToRight, alphabets: ["Burmese"], respells: true, note: own),
        Script(id: "Thai", name: "Thai", sample: "กขคง", reading: .leftToRight, alphabets: ["Thai"], respells: true),
        Script(id: "Laoo", name: "Lao", sample: "ກຂຄງ", reading: .leftToRight, alphabets: ["Lao"], respells: true, note: own),
        Script(id: "Khmr", name: "Khmer", sample: "កខគឃ", reading: .leftToRight, alphabets: ["Khmer"], respells: true, note: own),
        Script(id: "Hang", name: "Korean", sample: "가나다라", reading: .leftToRight, alphabets: ["Korean"], respells: true),
        Script(id: "Hang2", name: "Korean, rough", sample: "가나다라", reading: .leftToRight, respells: true, note: rough),
        Script(id: "Cher", name: "Cherokee", sample: "ᏣᎳᎩᎮᎶ", reading: .leftToRight, respells: true, rare: true, note: "Each sign is a whole syllable."),
        Script(id: "Cans", name: "Canadian syllabics", sample: "ᑲᓇᑕᔑᒧ", reading: .leftToRight, respells: true, rare: true, note: "Each sign is a whole syllable."),
        Script(id: "Dsrt", name: "Deseret", sample: "𐐔𐐯𐑅𐐨𐑉", reading: .leftToRight, respells: true, rare: true, note: "An alphabet invented for English."),
        Script(id: "Shaw", name: "Shavian", sample: "𐑖𐑱𐑝𐑾𐑯", reading: .leftToRight, respells: true, rare: true, note: "An alphabet invented for English."),
        Script(id: "Linb", name: "Linear B", sample: "𐀀𐀐𐀨𐀫𐀺", reading: .leftToRight, respells: true, rare: true, note: "Each sign is a whole syllable."),
        Script(id: "Xpeo", name: "Old Persian", sample: "𐎠𐎡𐎢𐎣𐏁", reading: .leftToRight, respells: true, rare: true),
    ]
    private static let rough = "Our own letter table, cruder than the Mac's spelling of the same script."
    private static let own = "Our own rough letter table. No reader of the script has checked it."
    private static let marks = "English that still reads as English, with this language's marks on it. It is not the language."
    public static func script(_ id: String) -> Script? { all.first { $0.id == id } }

    /// How a chain step names a script, such as "script:Arab". These steps are run by the app, not the website's engine.
    public static let prefix = "script:"

    /// The same words in that script's letters. Text it has no letters for stays as it is.
    public static func respell(_ text: String, in script: Script) -> String {
        guard script.respells, let words = LetterTables.marker(for: script.id) ?? Speller(script.id)?.words else { return text }
        let whole = text as NSString
        var result = "", done = 0
        for match in untouched.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            result += words(whole.substring(with: NSRange(location: done, length: match.range.location - done)))
            result += whole.substring(with: match.range)
            done = NSMaxRange(match.range)
        }
        return result + words(whole.substring(from: done))
    }

    /// Web addresses, mail addresses, site names on their own, and whatever the Arena fills in between {{ and }}.
    /// The doubled plus signs stop the search from going back over what it has read, which is slow on long odd text.
    private static let untouched = try! NSRegularExpression(pattern: untouchedPatterns.joined(separator: "|"), options: .caseInsensitive)
    /// Mix leaves the same places alone.
    static let untouchedPatterns: [String] = {
        let filledIn = #"\{\{(?:[^{}]++|\{(?!\{)|\}(?!\}))*+\}\}"#
        let sites = "com|org|net|edu|gov|io|ai|app|dev|co|uk|info|example|test"
        return [
            #"(?:https?|ftp)://(?:\#(filledIn)|[^\s<>"{}])+"#,
            #"(?:mailto:|\bwww\.)(?:\#(filledIn)|[^\s<>"{}])+"#,
            #"(?<![\w.+%-])(?:\#(filledIn)|[\w.+%-])++@[\w-]++(?:\.[\w-]++)+"#,
            #"(?<![\w.-])(?:[\w-]++\.)+(?:\#(sites))\b(?:/(?:\#(filledIn)|[^\s<>"{}])*)?"#,
            filledIn,
        ]
    }()
}

/// Respells whole words into one script. Only letters are ever handed to macOS, because its transforms also change
/// commas, full stops and spaces.
private struct Speller {
    private let id: String
    /// macOS's name for the transform, or nil for the scripts in LetterTables.
    private let transform: StringTransform?
    private let blocks: [ClosedRange<UInt32>]
    /// Rewrites sounds macOS has no letter for, or gets wrong, before the word is handed over.
    private let hints: [String: String]

    init?(_ id: String) {
        guard let entry = Self.known[id] else { return nil }
        (self.id, transform, blocks, hints) = (id, entry.name.map { StringTransform("Latin-" + $0) }, entry.blocks, entry.hints)
    }

    func words(_ text: String) -> String {
        var result = String.UnicodeScalarView(), word = String.UnicodeScalarView()
        func finishWord() {
            if !word.isEmpty { result.append(contentsOf: spell(String(word)).unicodeScalars) }
            word = .init()
        }
        for scalar in text.unicodeScalars {
            if !isOwn(scalar), Self.isLetter(scalar) || (!word.isEmpty && Self.isMark(scalar)) {
                word.append(scalar)
            } else {
                finishWord()
                result.append(scalar)
            }
        }
        finishWord()
        return String(result)
    }

    // MARK: One word

    private func spell(_ word: String) -> String {
        let respelled: String
        if word.unicodeScalars.allSatisfy({ Self.isLatin($0) || Self.isMark($0) }) {
            respelled = spell(plain: LetterTables.replace(Self.plain(word), using: Self.english))
        } else {
            guard let latin = word.applyingTransform(.toLatin, reverse: false), latin != word,
                  latin.unicodeScalars.allSatisfy({ !Self.isLetter($0) || Self.isLatin($0) }) else { return word }
            // The accents of romanised words say exactly which letter of an Indian script, or which Chinese tone, is meant.
            // Elsewhere macOS reads them as something else.
            if let transform, id == "Bopo" || Self.isIndic(blocks[0].lowerBound),
               let exact = latin.lowercased().applyingTransform(transform, reverse: false).map(tidy), isClean(exact) {
                respelled = exact
            } else {
                let indic = word.unicodeScalars.contains { Self.isIndic($0.value) }
                respelled = spell(plain: Self.plain(LetterTables.replace(latin.lowercased().precomposedStringWithCanonicalMapping,
                                                                       using: Self.romanised.merging(["c": indic ? "ch" : "ts"]) { $1 })))
            }
        }
        return withCapitals(of: word, respelled)
    }

    /// `plain` is small unaccented Latin letters.
    private func spell(plain: String) -> String {
        guard let transform else { return LetterTables.spell(plain, in: id) ?? plain }
        var hinted = LetterTables.replace(plain, using: hints)
        if id == "Thai" { hinted = Self.thaiCarriers(hinted) }
        return tidy(hinted.applyingTransform(transform, reverse: false) ?? plain)
    }

    private func isOwn(_ scalar: Unicode.Scalar) -> Bool { blocks.contains { $0.contains(scalar.value) } }
    private func isClean(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { isOwn($0) || !(Self.isLetter($0) || Self.isMark($0)) }
    }

    /// Only these scripts have capitals.
    private func withCapitals(of word: String, _ respelled: String) -> String {
        guard ["Cyrl", "Grek", "Armn", "Adlm", "Dsrt", "Cyrl2", "Grek2", "Armn2", "CyrlUk", "CyrlBe"].contains(id), let first = word.first, first.isUppercase else { return respelled }
        if word.count > 1, word == word.uppercased() { return respelled.uppercased() }
        return respelled.prefix(1).uppercased() + respelled.dropFirst()
    }

    // MARK: Cleaning up after macOS

    private func tidy(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        // Greek breathings are ancient spelling.
        let source = id == "Grek" ? text.decomposedStringWithCanonicalMapping : text
        for scalar in source.unicodeScalars {
            switch scalar.value {
            case 0x27, 0x2018, 0x2019, 0x02B0...0x02C5: continue  // signs macOS uses to keep Latin letters apart
            case 0x02D9 where id == "Bopo": continue              // it marks every vowel as having no tone
            case 0x0313, 0x0314: if id == "Grek" { continue }
            case 0x0742 where id == "Syrc": result.append("\u{073A}"); continue  // macOS writes i with a mark that is not a vowel
            case 0x77 where id == "Bopo": result.append("ㄨ"); continue
            case 0x79 where id == "Bopo": result.append("ㄧ"); continue
            default: break
            }
            // In Hebrew j and ch end in a geresh, and the vowel goes on the letter, before it.
            if id == "Hebr", result.last == "\u{05F3}", (0x05B0...0x05BB).contains(scalar.value) {
                result.removeLast()
                result.append(contentsOf: [scalar, "\u{05F3}"])
                continue
            }
            if let vowels = Self.vowelSigns[id], vowels.signs.contains(scalar.value),
               result.last.map({ vowels.signs.contains($0.value) || !isOwn($0) }) ?? true {
                result.append(vowels.carrier)
            }
            if id == "Ethi", let last = result.last, let shift = Self.ethiopicShift[last], let shifted = Unicode.Scalar(scalar.value + shift) {
                result.removeLast()
                result.append(shifted)
                continue
            }
            result.append(scalar)
        }
        return id == "Grek" ? String(result).precomposedStringWithCanonicalMapping : String(result)
    }

    /// A vowel sign needs a letter to sit on. macOS leaves it hanging at the start of a word and after another vowel.
    private static let vowelSigns: [String: (signs: ClosedRange<UInt32>, carrier: Unicode.Scalar)] = [
        "Arab": (0x064B...0x0650, "\u{0627}"), "Hebr": (0x05B0...0x05BB, "\u{05D0}"),
        "Syrc": (0x0730...0x073F, "\u{0710}"), "Thaa": (0x07A6...0x07AF, "\u{0787}"),
    ]

    /// macOS has no letters for ch, sh, j and zh in Ethiopic. Each has a row of its own, a fixed step after the row for
    /// t, s, d and z, so the hints below ask for that row and leave a marker in front.
    private static let ethiopicShift: [Unicode.Scalar: UInt32] = ["č": 8, "š": 8, "ǧ": 16, "ž": 8]

    /// The same for Thai, before the transform, because some Thai vowels are written ahead of their letter. "x" is อ.
    private static func thaiCarriers(_ word: String) -> String {
        var result = "", afterConsonant = false
        for letter in word {
            let vowel = "aeiou".contains(letter)
            if vowel, !afterConsonant { result += "x" }
            result.append(letter)
            afterConsonant = !vowel
        }
        return result
    }

    // MARK: Latin letters

    /// Small letters a to z, without accents. Letters that have no plain form stay.
    private static func plain(_ word: String) -> String {
        let folded = (word.applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? word).lowercased()
        return String(String.UnicodeScalarView(folded.unicodeScalars.filter { $0 == " " || (isLetter($0) && !(0x02B0...0x02FF).contains($0.value)) }))
    }

    /// English spelling closer to its sound, so that c, q and ph need no letters of their own.
    private static let english = [
        "ch": "ch", "tch": "ch", "ck": "k", "ce": "se", "ci": "si", "cy": "sy", "c": "k", "ph": "f", "qu": "kw",
        "ə": "e", "ǝ": "e", "ʃ": "sh",
    ]
    private static let romanised = [
        "š": "sh", "ŝ": "sh", "ś": "sh", "ş": "sh", "ṣ": "sh", "č": "ch", "ž": "zh", "ǰ": "j", "ǧ": "j", "ñ": "ny", "ṅ": "ng", "ŋ": "ng",
        "ch": "ch",
    ]

    private static func isIndic(_ value: UInt32) -> Bool { (0x0900...0x0D7F).contains(value) }
    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        isLetter(scalar) && (scalar.value < 0x02B0 || (0x1E00...0x1EFF).contains(scalar.value) || (0x2C60...0x2C7F).contains(scalar.value)
            || (0xA720...0xA7FF).contains(scalar.value) || (0xFB00...0xFB06).contains(scalar.value) || (0xFF21...0xFF5A).contains(scalar.value))
    }
    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return ![0xAA, 0xB5, 0xBA].contains(scalar.value)  // ª, µ and º are signs, not spelling
        default: return false
        }
    }
    private static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        [.nonspacingMark, .spacingMark, .enclosingMark].contains(scalar.properties.generalCategory)
    }

    // MARK: The scripts

    private typealias Entry = (name: String?, blocks: [ClosedRange<UInt32>], hints: [String: String])
    private static let indic = ["ch": "c", "sh": "ś", "ssh": "ś"]
    private static let kana = ["v": "b", "th": "s"]
    private static let known: [String: Entry] = [
        "Arab": ("Arabic", [0x0600...0x06FF, 0x0750...0x077F],
                 ["ch": "چ", "sh": "ش", "kh": "خ", "th": "ث", "gh": "غ", "zh": "ژ", "oo": "ū", "ee": "ī"]),
        "Hebr": ("Hebrew", [0x0590...0x05FF],
                 ["ts": "צ", "sh": "ש", "ch": "צ׳", "kh": "ח", "th": "ת", "j": "ג׳", "zh": "ז׳"]),
        "Syrc": ("Syriac", [0x0700...0x074F],
                 ["ch": "tsh", "kh": "k", "th": "t", "zh": "z", "f": "p", "v": "b", "j": "g", "x": "ks"]),
        "Thaa": ("Thaana", [0x0780...0x07BF], ["w": "v", "x": "ks", "ch": "č", "sh": "š", "th": "t"]),
        "Cyrl": ("Cyrillic", [0x0400...0x052F],
                 ["ch": "ч", "sh": "ш", "zh": "ж", "kh": "х", "th": "т", "ts": "ц", "j": "дж", "w": "в", "ya": "я", "yu": "ю", "yo": "ё", "ye": "е",
                  "y": "и", "ay": "ай", "ey": "ей", "oy": "ой"]),
        "Grek": ("Greek", [0x0370...0x03FF, 0x1F00...0x1FFF],
                 ["ch": "ts", "sh": "s", "th": "th", "kh": "ch", "gh": "g", "zh": "z", "j": "tz", "w": "ou", "ou": "ou", "u": "ou",
                  "y": "i", "h": "ch"]),
        "Armn": ("Armenian", [0x0530...0x058F],
                 ["ch": "չ", "sh": "շ", "zh": "ժ", "kh": "խ", "ts": "ց", "th": "թ", "gh": "ղ", "j": "ջ", "q": "ք", "x": "քս"]),
        "Geor": ("Georgian", [0x10A0...0x10FF], ["w": "v", "x": "ks", "f": "p", "y": "i", "th": "t"]),
        "Ethi": ("Ethiopic", [0x1200...0x139F],
                 ["ch": "čt", "sh": "šs", "zh": "žz", "j": "ǧd", "x": "ks", "th": "t", "kh": "k", "gh": "g"]),
        "Deva": ("Devanagari", [0x0900...0x097F], indic),
        "Beng": ("Bengali", [0x0980...0x09FF], indic),
        "Guru": ("Gurmukhi", [0x0A00...0x0A7F], indic),
        "Gujr": ("Gujarati", [0x0A80...0x0AFF], indic),
        "Orya": ("Oriya", [0x0B00...0x0B7F], indic),
        "Taml": ("Tamil", [0x0B80...0x0BFF], indic),
        "Telu": ("Telugu", [0x0C00...0x0C7F], indic),
        "Knda": ("Kannada", [0x0C80...0x0CFF], indic.merging(["f": "ph"]) { $1 }),
        "Mlym": ("Malayalam", [0x0D00...0x0D7F], indic),
        "Thai": ("Thai", [0x0E00...0x0E7F],
                 ["ch": "ch", "sh": "ch", "th": "th", "kh": "kh", "gh": "k", "zh": "s", "h": "h\u{0304}", "x": "ks", "v": "w"]),
        "Hang": ("Hangul", [0x1100...0x11FF, 0x3130...0x318F, 0xAC00...0xD7AF],
                 ["shi": "si", "shy": "si", "sh": "sy", "th": "s", "zh": "j", "kh": "k", "gh": "g"]),
        "Hira": ("Hiragana", [0x3040...0x309F, 0x30FC...0x30FC], kana),
        "Kana": ("Katakana", [0x30A0...0x30FF, 0x31F0...0x31FF], kana),
        "Bopo": ("Bopomofo", [0x3100...0x312F, 0x31A0...0x31BF, 0x02C7...0x02CB], ["v": "ㄪ", "th": "s", "kh": "k", "gh": "g", "x": "ks"]),
        "Mong": (nil, [0x1800...0x18AF], [:]),
        "Tibt": (nil, [0x0F00...0x0FFF], [:]),
        "Nkoo": (nil, [0x07C0...0x07FF], [:]),
        "Adlm": (nil, [0x1E900...0x1E95F], [:]),
        "Tfng": (nil, [0x2D30...0x2D7F], [:]),
        "Cher": (nil, [0x13A0...0x13FF], [:]),
        "Cans": (nil, [0x1400...0x167F], [:]),
        "Dsrt": (nil, [0x10400...0x1044F], [:]),
        "Shaw": (nil, [0x10450...0x1047F], [:]),
        "Linb": (nil, [0x10000...0x1007F], [:]),
        "Xpeo": (nil, [0x103A0...0x103DF], [:]),
        "Cyrl2": (nil, [0x0400...0x052F], [:]),
        "CyrlUk": (nil, [0x0400...0x052F], [:]),
        "CyrlBe": (nil, [0x0400...0x052F], [:]),
        "Grek2": (nil, [0x0370...0x03FF], [:]),
        "Armn2": (nil, [0x0530...0x058F], [:]),
        "Geor2": (nil, [0x10A0...0x10FF], [:]),
        "Deva2": (nil, [0x0900...0x097F], [:]),
        "Beng2": (nil, [0x0980...0x09FF], [:]),
        "Arab2": (nil, [0x0600...0x06FF, 0x0750...0x077F], [:]),
        "Hebr2": (nil, [0x0590...0x05FF], [:]),
        "Hang2": (nil, [0xAC00...0xD7AF], [:]),
        "Ethi2": (nil, [0x1200...0x139F], [:]),
        "Sinh": (nil, [0x0D80...0x0DFF], [:]),
        "Mymr": (nil, [0x1000...0x109F], [:]),
        "Laoo": (nil, [0x0E80...0x0EFF], [:]),
        "Khmr": (nil, [0x1780...0x17FF], [:]),
    ]
}
