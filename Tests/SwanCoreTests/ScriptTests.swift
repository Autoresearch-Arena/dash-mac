// Author: Claude Opus 5.6 (High, later Max)
// Date: 23-December-2026
// PURPOSE: Checks the scripts: no language of the old list is lost, every respelling leaves no Latin letters, and
//          everything that is not a word comes back exactly as it was.
// SRP/DRY check: Pass - whether the spelling is right needs a reader of each script, which no test replaces.
import Foundation
import Testing
@testable import SwanCore

/// All but the marks, which stay Latin on purpose.
private let respelling = Scripts.all.filter { $0.respells && $0.id != "Viet" && !$0.id.hasPrefix("Latn") }

private func hasLatin(_ text: String) -> Bool {
    text.unicodeScalars.contains { $0.properties.isAlphabetic && ($0.value < 0x0250 || (0x1E00...0x1EFF).contains($0.value)) }
}

/// Each script's Unicode block, written out here so the test does not trust the code it checks.
private let blocks: [String: [ClosedRange<UInt32>]] = [
    "Arab": [0x0600...0x06FF], "Hebr": [0x0590...0x05FF], "Syrc": [0x0700...0x074F], "Thaa": [0x0780...0x07BF],
    "Nkoo": [0x07C0...0x07FF], "Adlm": [0x1E900...0x1E95F], "Mong": [0x1800...0x18AF], "Hira": [0x3040...0x309F],
    "Kana": [0x30A0...0x30FF], "Bopo": [0x3100...0x312F], "Cyrl": [0x0400...0x04FF], "Grek": [0x0370...0x03FF, 0x1F00...0x1FFF],
    "Armn": [0x0530...0x058F], "Geor": [0x10A0...0x10FF], "Ethi": [0x1200...0x137F], "Tfng": [0x2D30...0x2D7F],
    "Deva": [0x0900...0x097F], "Beng": [0x0980...0x09FF], "Guru": [0x0A00...0x0A7F], "Gujr": [0x0A80...0x0AFF],
    "Orya": [0x0B00...0x0B7F], "Taml": [0x0B80...0x0BFF], "Telu": [0x0C00...0x0C7F], "Knda": [0x0C80...0x0CFF],
    "Mlym": [0x0D00...0x0D7F], "Tibt": [0x0F00...0x0FFF], "Thai": [0x0E00...0x0E7F], "Hang": [0xAC00...0xD7AF, 0x1100...0x11FF],
    "Cher": [0x13A0...0x13FF], "Cans": [0x1400...0x167F], "Dsrt": [0x10400...0x1044F], "Shaw": [0x10450...0x1047F],
    "Linb": [0x10000...0x1007F], "Xpeo": [0x103A0...0x103DF], "Cyrl2": [0x0400...0x04FF], "CyrlUk": [0x0400...0x04FF], "CyrlBe": [0x0400...0x04FF], "Grek2": [0x0370...0x03FF],
    "Armn2": [0x0530...0x058F], "Geor2": [0x10A0...0x10FF], "Deva2": [0x0900...0x097F], "Beng2": [0x0980...0x09FF],
    "Arab2": [0x0600...0x06FF], "Hebr2": [0x0590...0x05FF], "Hang2": [0xAC00...0xD7AF], "Ethi2": [0x1200...0x137F],
    "Sinh": [0x0D80...0x0DFF], "Mymr": [0x1000...0x109F], "Laoo": [0x0E80...0x0EFF], "Khmr": [0x1780...0x17FF],
]

@Test func everyAlphabetHasOneScript() {
    let website = ["Latin", "Georgian", "Ethiopic", "Sinhala", "Arabic", "Hebrew", "Chinese", "Devanagari", "Japanese", "Korean", "Cyrillic",
                   "Thai", "Bengali", "Greek", "Armenian", "Tamil", "Telugu", "Kannada", "Malayalam", "Gujarati", "Gurmukhi", "Odia", "Burmese",
                   "Khmer", "Lao", "Tibetan", "Thaana"]
    #expect(Scripts.all.flatMap(\.alphabets).sorted() == website.sorted())
    #expect(Set(Scripts.all.map(\.id)).count == Scripts.all.count)
    #expect(Set(respelling.map(\.id)) == Set(blocks.keys) && respelling.count == 50)
    let order = Scripts.all.map { Reading.allCases.firstIndex(of: $0.reading)! }
    #expect(order == order.sorted())
}

/// The app files an alphabet that no script claims under Latin, where nobody would look for it.
@Test func everyLanguageBelongsToAScript() async throws {
    let languages = try await DashEngine().translateCatalog().languages
    #expect(Set(languages.map(\.alphabet)).subtracting(Scripts.all.flatMap(\.alphabets)).isEmpty)
}

@Test(arguments: respelling) func leavesNoLatinLetters(_ script: Script) throws {
    let text = "Sam Porter's calendar quickly stopped syncing with the jovial OFFICE box, which vexed Wendy; a queue of six café judges just shrugged."
    let out = Scripts.respell(text, in: script)
    #expect(!hasLatin(out), "\(script.name): \(out)")
    let letters = out.unicodeScalars.filter(\.properties.isAlphabetic), own = try #require(blocks[script.id])
    #expect(letters.filter { letter in own.contains { $0.contains(letter.value) } }.count * 100 >= letters.count * 97, "\(script.name): \(out)")
    #expect(out.filter { $0 == " " }.count == text.filter { $0 == " " }.count && out.hasSuffix(".") && out.contains(";"))
}

@Test(arguments: Scripts.all.filter(\.respells)) func leavesEverythingElseAlone(_ script: Script) {
    let kept = ["https://example.com/a?b=c", "sam.porter@example.com", "www.example.org", "example.net/help", "{{ sam name }}",
                "https://example.com/{{id}}/edit", "{{a\nb {c} d}}", "{{user}}.porter@example.com"]
    let text = "Hi\r\n\r\n\t(12:30, 24/7) - \"50%\" … \n" + kept.map { "see \($0), ok" }.joined(separator: "\n") + "\n"
    let out = Scripts.respell(text, in: script)
    for piece in kept { #expect(out.contains(" \(piece), "), "\(script.name): \(piece)") }
    let signs = { (text: String) in String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.isASCII && !$0.properties.isAlphabetic })) }
    #expect(signs(out).utf8.elementsEqual(signs(text).utf8))
    let odd = " \u{2014} \u{201C}\u{201D} \u{2018}\u{2019}\u{2026}\u{00A0}\u{200B}\u{2028}\u{3002}\u{060C}\u{0301} \u{20AC}5 \u{00BD} \u{1F600} "
    let around = Scripts.respell("a" + odd + "a", in: script).unicodeScalars
    #expect(around.contains(odd.unicodeScalars), "\(script.name): \(String(around))")
    #expect(Scripts.respell(out, in: script).utf8.elementsEqual(out.utf8), "\(script.name): a second time changes nothing")
}

@Test func vietnameseMarksKeepEveryCapital() throws {
    let script = try #require(Scripts.script("Viet"))
    for (plain, marked) in [("Sam Porter, dad 42!", "Sầm Pợrtệr, đầđ 42!"), ("EAT Eat eAT", "ẸẨT Ẹẩt ẹẨT"), ("caf\u{E9} \u{44F}", "cầf\u{E9} \u{44F}")] {
        #expect(Scripts.respell(plain, in: script).utf8.elementsEqual(marked.utf8))
    }
}

@Test func otherMarksKeepEveryCapital() throws {
    for id in ["LatnPl", "LatnTr", "LatnCs", "LatnMix"] {
        let script = try #require(Scripts.script(id)), plain = "Sam Porter's ZEAL, cozy and snug 42!", out = Scripts.respell(plain, in: script)
        #expect(out != plain && out.count == plain.count, "\(id): \(out)")
        for (before, after) in zip(plain, out) where before.isLetter { #expect(before.isUppercase == after.isUppercase, "\(id): \(out)") }
    }
}

@Test func otherScriptsGoThroughLatin() throws {
    for id in ["Arab", "Geor", "Mong", "Tibt"] {
        let script = try #require(Scripts.script(id)), out = Scripts.respell("Привет, мир", in: script)
        let own = try #require(blocks[id])
        #expect(out.unicodeScalars.allSatisfy { scalar in scalar == "," || scalar == " " || own.contains { $0.contains(scalar.value) } }, "\(id): \(out)")
    }
}

@Test func vowelsSitOnTheirLetter() throws {
    let expected = ["Hebr": ("judge", "גֻ׳דגֶ"), "Arab": ("office", "اُففِسِ"), "Tibt": ("open", "ཨོ་པེན"), "Nkoo": ("blo", "ߓߑߟߏ")]
    for (id, (word, spelled)) in expected {
        let out = Scripts.respell(word, in: try #require(Scripts.script(id)))
        #expect(out.unicodeScalars.elementsEqual(spelled.unicodeScalars), "\(id): \(out)")
    }
}

@Test func longTextIsQuick() throws {
    let sentence = String(repeating: "Sam Porter's calendar stopped syncing. ", count: 520)
    for script in respelling {
        let time = ContinuousClock().measure { _ = Scripts.respell(sentence, in: script) }
        #expect(time < .seconds(2), "\(script.name) took \(time)")
    }
    let greek = try #require(Scripts.script("Grek"))
    for odd in ["{{", "{", "{{a ", "a.", "a@", "http://"] {
        let time = ContinuousClock().measure { _ = Scripts.respell(String(repeating: odd, count: 20_000 / odd.count), in: greek) }
        #expect(time < .seconds(2), "\(odd) took \(time)")
    }
}
