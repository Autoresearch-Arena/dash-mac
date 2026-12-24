// Author: Claude Fable 5.2 Low, from tables written one each by Claude Fable 5.2 helpers
// Date: 23-December-2026
// PURPOSE: More letter tables of our own, all rough on purpose and written from memory with no reader checking them.
//          Six scripts the app had no spelling for (Cherokee, Canadian syllabics, Deseret, Shavian, Linear B and
//          Old Persian cuneiform), and rough tables for six scripts macOS already respells (Cyrillic, Greek,
//          Armenian, Georgian, Devanagari, Bengali), kept beside the macOS ones because the owner wants both.
//          The rough ones carry a 2 after the script's code, such as "Cyrl2". Ukrainian and Belarusian are the
//          rough Cyrillic table with their own letters laid over it.
//          24-December-2026: six more, each in its own file and written by its own helper: rough Arabic, Hebrew,
//          Korean and Ethiopic beside the macOS ones, and Sinhala and Burmese, which had no spelling at all. Lao and Khmer the same way after them.
// SRP/DRY check: Pass - the reader is LetterTables.replace; finding words and capitals is Scripts.swift.
import Foundation

extension LetterTables {
    /// Script code to its table. A syllable script lists every consonant with every vowel, so "ki" is one sign.
    static let more: [String: [String: String]] = [
        "CyrlUk": cyrillicRough.merging(ukrainian) { $1 },
        "CyrlBe": cyrillicRough.merging(belarusian) { $1 },
        "Cyrl2": cyrillicRough,
        "Grek2": greekRough,
        "Armn2": armenianRough,
        "Geor2": georgianRough,
        "Dsrt": deseret,
        "Shaw": shavian,
        "Xpeo": oldPersian,
        "Deva2": devanagariLetters(),
        "Beng2": bengaliLetters(),
        "Cher": cherokeeLetters(),
        "Cans": canadianSyllabicsLetters(),
        "Linb": linearBSigns(),
        "Arab2": arabicRough,
        "Hebr2": hebrewRough,
        "Hang2": koreanRough,
        "Ethi2": ethiopicRough,
        "Sinh": sinhalaRough,
        "Mymr": burmeseRough,
        "Laoo": laoRough,
        "Khmr": khmerRough,
    ]

    /// What Ukrainian does differently from the Russian table: its own i, the hard g beside the breathy one, and
    /// the letters for "ye" and "yi". Laid over the Russian table.
    private static let ukrainian = [
        "i": "і", "y": "и", "h": "г", "g": "ґ", "ye": "є", "yi": "ї", "e": "е", "shch": "щ", "ee": "і",
    ]

    /// What Belarusian does differently: its own i, the short u for "w", a hard e, and no single letter for "shch".
    private static let belarusian = [
        "i": "і", "y": "ы", "w": "ў", "e": "э", "ye": "е", "h": "г", "shch": "шч", "ee": "і", "o": "о", "yo": "ё",
    ]

    /// Russian letters by sound. "c" is always hard and "y" is always short.
    private static let cyrillicRough: [String: String] = [
        "a": "а", "b": "б", "c": "к", "d": "д", "e": "е", "f": "ф", "g": "г", "h": "х", "i": "и", "j": "дж",
        "k": "к", "l": "л", "m": "м", "n": "н", "o": "о", "p": "п", "q": "к", "r": "р", "s": "с", "t": "т",
        "u": "у", "v": "в", "w": "в", "x": "кс", "y": "й", "z": "з",
        "shch": "щ", "zh": "ж", "kh": "х", "ts": "ц", "ch": "ч", "sh": "ш", "ph": "ф", "th": "т", "ck": "к",
        "qu": "кв", "yu": "ю", "ya": "я", "yo": "ё", "oo": "у", "ee": "и",
    ]

    /// Greek nearly letter for letter, with one kind of s everywhere.
    private static let greekRough: [String: String] = [
        // Single letters: every English letter has one.
        "a": "α", "b": "β", "c": "κ", "d": "δ", "e": "ε", "f": "φ", "g": "γ", "h": "χ", "i": "ι", "j": "τζ",
        "k": "κ", "l": "λ", "m": "μ", "n": "ν", "o": "ο", "p": "π", "q": "κ", "r": "ρ", "s": "σ", "t": "τ",
        "u": "υ", "v": "β", "w": "ου", "x": "ξ", "y": "υ", "z": "ζ",
        // Groups, where Greek has one letter for an English pair. The reader tries these before single letters.
        "th": "θ", "ph": "φ", "ch": "χ", "ps": "ψ", "ks": "ξ", "ck": "κ", "rh": "ρ", "qu": "κου",
        "oo": "ου", "ee": "ι",
    ]

    /// Armenian by sound; "u" is always two letters.
    private static let armenianRough: [String: String] = [
        // The 26 English letters, one by one.
        "a": "ա", "b": "բ", "c": "կ", "d": "դ", "e": "ե", "f": "ֆ", "g": "գ", "h": "հ", "i": "ի", "j": "ջ",
        "k": "կ", "l": "լ", "m": "մ", "n": "ն", "o": "ո", "p": "պ", "q": "ք", "r": "ր", "s": "ս", "t": "տ",
        "u": "ու", "v": "վ", "w": "վ", "x": "քս", "y": "յ", "z": "զ",
        // Groups that Armenian has a single letter for. The reader tries the longest group first.
        "sh": "շ", "ch": "չ", "zh": "ժ", "kh": "խ", "ts": "ծ", "dz": "ձ", "gh": "ղ", "th": "թ", "ph": "փ",
        "tch": "ճ", "rr": "ռ",
        // English spelling habits.
        "ck": "կ", "qu": "քվ", "oo": "ու", "ee": "ի",
    ]

    /// Georgian everyday letters by sound.
    private static let georgianRough: [String: String] = [
        // The 26 single letters. Georgian has no f, so it takes the breathy p, as Georgian itself does in loan words.
        "a": "ა", "b": "ბ", "c": "კ", "d": "დ", "e": "ე", "f": "ფ", "g": "გ", "h": "ჰ", "i": "ი", "j": "ჯ",
        "k": "კ", "l": "ლ", "m": "მ", "n": "ნ", "o": "ო", "p": "პ", "q": "ყ", "r": "რ", "s": "ს", "t": "ტ",
        "u": "უ", "v": "ვ", "w": "ვ", "x": "ქს", "y": "ი", "z": "ზ",
        // Groups that are one Georgian letter. The reader tries these before the single letters.
        "sh": "შ", "ch": "ჩ", "zh": "ჟ", "kh": "ხ", "ts": "ც", "dz": "ძ", "gh": "ღ",
        // English spelling habits, so "the", "phone", "quick" and "moon" come out closer to how they sound.
        "ph": "ფ", "th": "თ", "ck": "კ", "qu": "კვ", "oo": "უ", "ee": "ი",
    ]

    /// Deseret, an alphabet made for English. A single vowel always takes the short sign.
    private static let deseret: [String: String] = [
        // The 26 single letters. Deseret has no c, q or x, so they borrow k and k-s.
        "a": "𐐰", "b": "𐐺", "d": "𐐼", "e": "𐐯", "f": "𐑁", "g": "𐑀", "h": "𐐸", "i": "𐐮", "j": "𐐾", "k": "𐐿",
        "l": "𐑊", "m": "𐑋", "n": "𐑌", "o": "𐐱", "p": "𐐹", "r": "𐑉", "s": "𐑅", "t": "𐐻", "u": "𐐲", "v": "𐑂",
        "w": "𐐶", "y": "𐐷", "z": "𐑆", "c": "𐐿", "q": "𐐿", "x": "𐐿𐑅",
        // Groups that are one Deseret sign. The reader tries these before the single letters.
        "sh": "𐑇", "ch": "𐐽", "th": "𐑃", "zh": "𐑈", "ng": "𐑍",
        // Vowel pairs, which take the long vowel signs and the "ow" sign.
        "ee": "𐐨", "ea": "𐐨", "oo": "𐐭", "ay": "𐐩", "ai": "𐐩", "oa": "𐐬", "aw": "𐐫", "ow": "𐐵", "ou": "𐐵",
        // English spelling habits, so "phone", "back" and "quick" come out closer to how they sound.
        "ph": "𐑁", "ck": "𐐿", "qu": "𐐿𐐶",
    ]

    /// Shavian, an alphabet made for English, spelled from English spelling and not from sound.
    private static let shavian: [String: String] = [
        // The 26 single letters.
        "a": "\u{10468}",  // ash
        "b": "\u{1045A}",  // bib
        "c": "\u{10452}",  // kick
        "d": "\u{1045B}",  // dead
        "e": "\u{10467}",  // egg
        "f": "\u{10453}",  // fee
        "g": "\u{1045C}",  // gag
        "h": "\u{10463}",  // ha-ha
        "i": "\u{10466}",  // if
        "j": "\u{10461}",  // judge
        "k": "\u{10452}",  // kick
        "l": "\u{10464}",  // loll
        "m": "\u{10465}",  // mime
        "n": "\u{1046F}",  // nun
        "o": "\u{1046A}",  // on
        "p": "\u{10450}",  // peep
        "q": "\u{10452}",  // kick
        "r": "\u{1046E}",  // roar
        "s": "\u{10455}",  // so
        "t": "\u{10451}",  // tot
        "u": "\u{10473}",  // up
        "v": "\u{1045D}",  // vow
        "w": "\u{10462}",  // woe
        "x": "\u{10452}\u{10455}",  // kick, so
        "y": "\u{10458}",  // yea
        "z": "\u{1045F}",  // zoo
        // Consonant groups that are one Shavian sign. The reader tries groups before single letters.
        "sh": "\u{10456}",  // sure
        "ch": "\u{10457}",  // church
        "th": "\u{10454}",  // thigh
        "dh": "\u{1045E}",  // they
        "ng": "\u{10459}",  // hung
        "zh": "\u{10460}",  // measure
        // English spelling habits.
        "ph": "\u{10453}",  // fee
        "ck": "\u{10452}",  // kick
        "wh": "\u{10462}",  // woe
        "qu": "\u{10452}\u{10462}",  // kick, woe
        // Vowel groups, each one sign.
        "oo": "\u{10475}",  // ooze
        "ee": "\u{10470}",  // eat
        "ea": "\u{10470}",  // eat
        "ay": "\u{10471}",  // age
        "ai": "\u{10471}",  // age
        "ow": "\u{1046C}",  // out
        "ou": "\u{1046C}",  // out
        "oy": "\u{10476}",  // oil
        "oi": "\u{10476}",  // oil
        "aw": "\u{10477}",  // awe
        // Vowels with an r, which Shavian writes as one sign.
        "ar": "\u{10478}",  // are
        "or": "\u{10479}",  // or
        "er": "\u{1047C}",  // array
        "air": "\u{1047A}",  // air
        "ear": "\u{1047D}",  // ear
    ]

    /// Old Persian cuneiform, one sign for each English letter, each consonant with its built-in "a".
    private static let oldPersian: [String: String] = [
        // The 26 single letters. Each consonant takes its sign with the plain "a" vowel built in; e and o borrow i and u.
        "a": "𐎠", "b": "𐎲", "c": "𐎣", "d": "𐎭", "e": "𐎡", "f": "𐎳", "g": "𐎥", "h": "𐏃", "i": "𐎡", "j": "𐎩",
        "k": "𐎣", "l": "𐎾", "m": "𐎶", "n": "𐎴", "o": "𐎢", "p": "𐎱", "q": "𐎣", "r": "𐎼", "s": "𐎿", "t": "𐎫",
        "u": "𐎢", "v": "𐎺", "w": "𐎺", "x": "𐎣𐎿", "y": "𐎹", "z": "𐏀",
        // Groups that are one Old Persian sign. The reader tries these before the single letters.
        "sh": "𐏁", "ch": "𐎨", "th": "𐎰", "kh": "𐎧",
        // English spelling habits, so "phone", "quick" and "moon" come out closer to how they sound.
        "ph": "𐎳", "ck": "𐎣", "qu": "𐎣𐎺", "oo": "𐎢", "ee": "𐎡",
    ]
}

/// Every entry of the Devanagari table: vowels alone, consonants alone, and each consonant with each vowel.
private func devanagariLetters() -> [String: String] {
    // English consonants and consonant groups to the bare consonant. "x" is two consonants joined, k and s.
    let consonants: [String: String] = [
        "b": "ब", "c": "क", "d": "द", "f": "फ", "g": "ग", "h": "ह", "j": "ज", "k": "क", "l": "ल", "m": "म",
        "n": "न", "p": "प", "q": "क", "r": "र", "s": "स", "t": "त", "v": "व", "w": "व", "x": "क्स", "y": "य",
        "z": "ज",
        "sh": "श", "ch": "च", "th": "थ", "kh": "ख", "gh": "घ", "bh": "भ", "dh": "ध", "ph": "फ",
    ]
    // Each vowel twice: the letter it is when it stands alone, and the mark it is after a consonant.
    // "a" has no mark, because every consonant already carries a short "a".
    let vowels: [String: (alone: String, mark: String)] = [
        "a": ("अ", ""), "i": ("इ", "ि"), "u": ("उ", "ु"), "e": ("ए", "े"), "o": ("ओ", "ो"),
        "aa": ("आ", "ा"), "ee": ("ई", "ी"), "oo": ("ऊ", "ू"), "ai": ("ऐ", "ै"), "au": ("औ", "ौ"),
    ]
    // The stroke under a consonant that says "no vowel follows".
    let noVowel = "्"

    var letters: [String: String] = [:]
    for (english, vowel) in vowels { letters[english] = vowel.alone }
    for (english, consonant) in consonants {
        // A consonant with nothing after it in the table: silence its built-in "a".
        letters[english] = consonant + noVowel
        // The reader takes the longest group first, so "ki" wins over "k" then "i".
        for (vowelEnglish, vowel) in vowels { letters[english + vowelEnglish] = consonant + vowel.mark }
    }
    return letters
}

/// Builds the whole table. Three kinds of entry come out of it:
/// a vowel on its own ("a") gives the full vowel letter; a consonant followed by a vowel ("ka") gives the consonant
/// carrying that vowel's mark; a consonant on its own ("k") gives the consonant with a hasanta, the small stroke
/// that says "no vowel here", so that two consonants in a row join up the way Bengali expects.
private func bengaliLetters() -> [String: String] {
    // English vowel or vowel group: (the letter when it stands alone, the mark when it follows a consonant).
    let vowels: [String: (alone: String, mark: String)] = [
        "a": ("আ", "\u{09BE}"), "aa": ("আ", "\u{09BE}"),
        "i": ("ই", "\u{09BF}"), "ee": ("ঈ", "\u{09C0}"),
        "u": ("উ", "\u{09C1}"), "oo": ("ঊ", "\u{09C2}"),
        "e": ("এ", "\u{09C7}"), "ai": ("ঐ", "\u{09C8}"),
        "o": ("ও", "\u{09CB}"), "au": ("ঔ", "\u{09CC}"),
    ]
    // English consonant or consonant group: the Bengali consonant. "x" is two consonants joined (k and s);
    // "w" and "y" use the letter Bengali itself borrows for those sounds (U+09DF, written as one code point).
    let consonants: [String: String] = [
        "b": "ব", "c": "ক", "d": "দ", "f": "ফ", "g": "গ", "h": "হ", "j": "জ", "k": "ক", "l": "ল", "m": "ম",
        "n": "ন", "p": "প", "q": "ক", "r": "র", "s": "স", "t": "ত", "v": "ভ", "w": "ও\u{09DF}",
        "x": "ক\u{09CD}স", "y": "\u{09DF}", "z": "জ",
        "sh": "শ", "ch": "চ", "th": "থ", "kh": "খ", "gh": "ঘ", "bh": "ভ", "dh": "ধ", "ph": "ফ",
    ]
    let hasanta = "\u{09CD}"

    var table: [String: String] = [:]
    for (english, vowel) in vowels { table[english] = vowel.alone }
    for (english, consonant) in consonants {
        table[english] = consonant + hasanta
        // No two entries can collide: every vowel key starts with a vowel and no consonant key holds one.
        for (englishVowel, vowel) in vowels { table[english + englishVowel] = consonant + vowel.mark }
    }
    return table
}

/// Every entry of the Cherokee table: vowels alone, each consonant with each vowel, and consonants alone.
private func cherokeeLetters() -> [String: String] {
    /// A sign from its number in the Cherokee block, so no sign can be mistyped for a look-alike.
    func sign(_ number: UInt32) -> String { Unicode.Scalar(number).map { String(Character($0)) } ?? "" }
    let vowels = ["a", "e", "i", "o", "u"]
    // One row per sound: its five signs in the order a, e, i, o, u. The rows are not evenly spaced in the block
    // (ka, hna, nah, the bare s and the second t signs sit in between), so each sign is listed.
    let ga: [UInt32] = [0x13A6, 0x13A8, 0x13A9, 0x13AA, 0x13AB]
    let ka: [UInt32] = [0x13A7, 0x13A8, 0x13A9, 0x13AA, 0x13AB]   // only "ka" has its own sign
    let ha: [UInt32] = [0x13AD, 0x13AE, 0x13AF, 0x13B0, 0x13B1]
    let la: [UInt32] = [0x13B3, 0x13B4, 0x13B5, 0x13B6, 0x13B7]
    let ma: [UInt32] = [0x13B9, 0x13BA, 0x13BB, 0x13BC, 0x13BD]
    let na: [UInt32] = [0x13BE, 0x13C1, 0x13C2, 0x13C3, 0x13C4]
    let qua: [UInt32] = [0x13C6, 0x13C7, 0x13C8, 0x13C9, 0x13CA]
    let sa: [UInt32] = [0x13CC, 0x13CE, 0x13CF, 0x13D0, 0x13D1]
    let da: [UInt32] = [0x13D3, 0x13D5, 0x13D7, 0x13D9, 0x13DA]
    let ta: [UInt32] = [0x13D4, 0x13D6, 0x13D8, 0x13D9, 0x13DA]   // "to" and "tu" share the d signs
    let tla: [UInt32] = [0x13DD, 0x13DE, 0x13DF, 0x13E0, 0x13E1]
    let tsa: [UInt32] = [0x13E3, 0x13E4, 0x13E5, 0x13E6, 0x13E7]
    let wa: [UInt32] = [0x13E9, 0x13EA, 0x13EB, 0x13EC, 0x13ED]
    let ya: [UInt32] = [0x13EF, 0x13F0, 0x13F1, 0x13F2, 0x13F3]
    let bareS = sign(0x13CD), i = sign(0x13A2), u = sign(0x13A4)

    // English consonants and groups to their row, single letters first so a group never overwrites "q" + "u".
    // `alone` is what the consonant becomes with no vowel after it; nil means the row's "a" sign.
    let rows: [(english: String, row: [UInt32], alone: String?)] = [
        ("b", qua, nil), ("c", ka, nil), ("d", da, nil), ("f", ha, nil), ("g", ga, nil), ("h", ha, nil),
        ("j", tsa, nil), ("k", ka, nil), ("l", la, nil), ("m", ma, nil), ("n", na, nil), ("p", qua, nil),
        ("q", qua, nil), ("r", la, nil), ("s", sa, bareS), ("t", ta, nil), ("v", wa, nil),
        // A "w" or "y" with no vowel after it is a vowel itself in English: "low", "happy".
        ("w", wa, u), ("y", ya, i), ("z", sa, bareS),
        ("qu", qua, nil), ("ch", tsa, nil), ("ts", tsa, nil), ("sh", sa, bareS), ("th", ta, nil),
        ("ph", ha, nil), ("ck", ka, nil), ("tl", tla, nil), ("dl", tla, nil),
    ]

    var letters: [String: String] = [:]
    for (index, vowel) in vowels.enumerated() { letters[vowel] = sign(0x13A0 + UInt32(index)) }
    for (english, row, alone) in rows {
        for (index, vowel) in vowels.enumerated() {
            // The reader takes the longest group first, so "ki" wins over "k" then "i".
            letters[english + vowel] = sign(row[index])
            // A doubled English letter is one sound: "llo" is the same sign as "lo".
            if english.count == 1 { letters[english + english + vowel] = sign(row[index]) }
        }
        // "qu" alone is already there as "q" + "u"; leave it.
        if letters[english] == nil { letters[english] = alone ?? sign(row[0]) }
    }
    // "x" is two sounds, k then s: "ka" and the bare s alone, "ka" and the s row before a vowel.
    letters["x"] = sign(ka[0]) + bareS
    for (index, vowel) in vowels.enumerated() { letters["x" + vowel] = sign(ka[0]) + sign(sa[index]) }
    return letters
}

/// Every entry of the syllabics table: vowels alone, consonants alone, and each consonant with each vowel.
private func canadianSyllabicsLetters() -> [String: String] {
    // One row per consonant, five signs each: with e, with i, with o, with a, and last the small raised sign
    // used when no vowel follows. The "w" row is the western Cree set, a vowel sign with a dot after it.
    let rows: [String: String] = [
        "p": "ᐯᐱᐳᐸᑉ", "t": "ᑌᑎᑐᑕᑦ", "k": "ᑫᑭᑯᑲᒃ", "ch": "ᒉᒋᒍᒐᒡ",
        "m": "ᒣᒥᒧᒪᒻ", "n": "ᓀᓂᓄᓇᓐ", "l": "ᓓᓕᓗᓚᓪ", "s": "ᓭᓯᓱᓴᔅ",
        "sh": "ᔐᔑᔓᔕᔥ", "y": "ᔦᔨᔪᔭᔾ", "r": "ᕃᕆᕈᕋᕐ", "f": "ᕓᕕᕗᕙᕝ",
        "th": "ᕞᕠᕤᕦᕪ", "w": "ᐍᐏᐓᐘᐤ",
    ]
    // English sounds the script has no row for, and the row each one borrows. "ts" is what the Cree "c" row
    // really sounds like, so it shares that row with "ch".
    let borrowed: [String: String] = [
        "b": "p", "d": "t", "g": "k", "c": "k", "q": "k", "j": "ch", "ts": "ch", "z": "s", "v": "f", "ph": "f",
    ]
    // The four vowel signs, in the same order as the rows, and where each English vowel sits in that order.
    let vowelSigns = Array("ᐁᐃᐅᐊ")
    let vowels: [String: Int] = ["e": 0, "i": 1, "o": 2, "a": 3, "u": 2]
    // "h" has no syllables of its own: it is a small raised mark written before a plain vowel sign.
    let breath = "ᐦ"

    var letters: [String: String] = [:]
    for (english, place) in vowels {
        letters[english] = String(vowelSigns[place])
        letters["h" + english] = breath + String(vowelSigns[place])
    }
    letters["h"] = breath

    // Each row under its own name and under every English sound that borrows it.
    var named = rows
    for (english, source) in borrowed { named[english] = rows[source] }
    for (english, row) in named {
        let signs = Array(row)
        // A consonant with no vowel after it: the small raised final.
        letters[english] = String(signs[4])
        // The reader takes the longest group first, so "ki" wins over "k" then "i".
        for (vowel, place) in vowels { letters[english + vowel] = String(signs[place]) }
    }

    // "x" is two sounds: a final k, then whatever the s row gives.
    if let k = rows["k"].map(Array.init), let s = rows["s"].map(Array.init) {
        letters["x"] = String(k[4]) + String(s[4])
        for (vowel, place) in vowels { letters["x" + vowel] = String(k[4]) + String(s[place]) }
    }
    return letters
}

/// Every entry of the Linear B table: the five vowels alone, each consonant alone, and each consonant with each vowel.
private func linearBSigns() -> [String: String] {
    /// One sign from its place in the Unicode chart, written as a number so the file needs no special font to read.
    func sign(_ place: UInt32) -> String { Unicode.Scalar(place).map { String(Character($0)) } ?? "" }

    let vowels = ["a", "e", "i", "o", "u"]
    // Each row in the order a, e, i, o, u. The chart has gaps (no ji, qu, wu, zi or zu), so a missing sign
    // borrows its neighbour in the same row: ji uses je, qu uses qo, wu uses wo, zi uses ze, zu uses zo.
    let rows: [String: [UInt32]] = [
        "": [0x10000, 0x10001, 0x10002, 0x10003, 0x10004],
        "d": [0x10005, 0x10006, 0x10007, 0x10008, 0x10009],
        "j": [0x1000A, 0x1000B, 0x1000B, 0x1000D, 0x1000E],
        "k": [0x1000F, 0x10010, 0x10011, 0x10012, 0x10013],
        "m": [0x10014, 0x10015, 0x10016, 0x10017, 0x10018],
        "n": [0x10019, 0x1001A, 0x1001B, 0x1001C, 0x1001D],
        "p": [0x1001E, 0x1001F, 0x10020, 0x10021, 0x10022],
        "q": [0x10023, 0x10024, 0x10025, 0x10026, 0x10026],
        "r": [0x10028, 0x10029, 0x1002A, 0x1002B, 0x1002C],
        "s": [0x1002D, 0x1002E, 0x1002F, 0x10030, 0x10031],
        "t": [0x10032, 0x10033, 0x10034, 0x10035, 0x10036],
        "w": [0x10037, 0x10038, 0x10039, 0x1003A, 0x1003A],
        "z": [0x1003C, 0x1003D, 0x1003D, 0x1003F, 0x1003F],
    ]
    // English consonants and consonant groups to the row that sounds nearest. The script's own "j" row is the
    // English "y" sound, so "y" goes there and the English "j" goes to the z row.
    let english: [String: String] = [
        "b": "p", "c": "k", "d": "d", "f": "p", "g": "k", "h": "k", "j": "z", "k": "k", "l": "r", "m": "m",
        "n": "n", "p": "p", "q": "q", "r": "r", "s": "s", "t": "t", "v": "w", "w": "w", "y": "j", "z": "z",
        "sh": "s", "ch": "k", "th": "t", "ph": "p", "kh": "k", "gh": "k", "ck": "k", "ts": "z", "qu": "q",
    ]

    var signs: [String: String] = [:]
    for (place, vowel) in vowels.enumerated() { signs[vowel] = sign(rows[""]![place]) }
    for (letters, rowName) in english {
        let row = rows[rowName]!
        // A consonant with nothing after it in the table: the script has no bare consonants, so use the "a" sign.
        signs[letters] = sign(row[0])
        // The reader takes the longest group first, so "ki" wins over "k" then "i".
        for (place, vowel) in vowels.enumerated() { signs[letters + vowel] = sign(row[place]) }
    }
    // "x" is two sounds, k then s: the k sign with "a", then the s sign that carries the vowel.
    signs["x"] = sign(rows["k"]![0]) + sign(rows["s"]![0])
    for (place, vowel) in vowels.enumerated() { signs["x" + vowel] = sign(rows["k"]![0]) + sign(rows["s"]![place]) }
    return signs
}
