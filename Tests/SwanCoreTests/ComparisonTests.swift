// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks that comparing two attempts is exact: accents, emoji, characters nobody can see and line endings, long
//          texts in good time, boxes only one side has, and a saved evidence file that was changed. All data is invented.
// SRP/DRY check: Pass - reading attempts is PastTests and ArenaPageTests; the assistants' side is the app's CompareTests.
import Foundation
import Testing
@testable import SwanCore

private typealias Kind = TextDifference.Piece.Kind

/// Whatever is marked, both texts must come out of it byte for byte.
@discardableResult private func compare(_ first: String, _ second: String) -> TextDifference {
    let found = TextDifference(first, second)
    #expect(found.pieces.filter { $0.kind != .added }.map(\.text).joined().utf8.elementsEqual(first.utf8))
    #expect(found.pieces.filter { $0.kind != .removed }.map(\.text).joined().utf8.elementsEqual(second.utf8))
    #expect(found.isSame == first.utf8.elementsEqual(second.utf8))
    return found
}

@Test func wordsThatChangedAreMarked() {
    #expect(compare("Please reset the password today", "Please change the password today").marked() == "Please [-reset-]{+change+} the password today")
    #expect(compare("Send one mail", "Send mail").marked() == "Send [-one -]mail")
    // Inside a long word only what changed; two words replaced side by side are one change.
    #expect(compare("the organisation", "the organization").marked() == "the organi[-s-]{+z+}ation")
    let two = compare("Ask the old boss first", "Ask the new team first")
    #expect(two.marked() == "Ask the [-old boss-]{+new team+} first" && two.count == 1 && two.summary == "1 change")
    #expect(compare("", "Hello").pieces.map(\.kind) == [Kind.added])
    #expect(compare("", "").isSame && compare("same", "same").summary.isEmpty)
    #expect(compare("我们今天去", "我们明天去").marked() == "我们[-今-]{+明+}天去")
}

@Test func whatCannotBeSeenIsNamed() {
    // Equal to Swift, not to us.
    let accents = compare("un café noir", "un cafe\u{301} noir")
    #expect(accents.summary == "only the way accented letters are put together differs")
    #expect(accents.marked() == "un caf[-é⟨latin small letter e with acute⟩-]{+e\u{301}⟨latin small letter e, combining acute accent⟩+} noir")

    let hidden = compare("ignore this", "ig\u{200B}\u{200B}nore this")
    #expect(hidden.summary == "only characters that cannot be seen differ" && hidden.marked() == "ig{+⟨zero width space ×2⟩+}nore this")
    #expect(compare("a b", "a\u{A0}b").marked() == "a[-⟨space⟩-]{+⟨no-break space⟩+}b")
    #expect(compare("abc", "\u{FEFF}abc").marked() == "{+⟨byte order mark⟩+}abc")
    #expect(compare("payment", "p\u{430}yment").marked() == "p[-a-]{+\u{430}⟨cyrillic small letter a⟩+}yment")
    // Also in a word that is new as a whole. A normal word in another alphabet needs no names.
    #expect(compare("Ask Kim", "Ask S\u{430}m now").marked().contains("S\u{430}⟨cyrillic small letter a⟩m"))
    #expect(!compare("Ask Kim", "Ask мама now").marked().contains("⟨"))
    #expect(compare("stop", "s\u{202E}top").marked().contains("right-to-left override"))
    // A message behind an emoji.
    let tags = String(String.UnicodeScalarView("hi".unicodeScalars.map { Unicode.Scalar($0.value + 0xE0000)! }))
    #expect(compare("Hello 😀", "Hello 😀\(tags)").marked() == "Hello 😀{+⟨hidden tag letters “hi”⟩+}")
}

@Test func emojiStayWhole() {
    #expect(compare("go 🧑🏽‍🎤 go", "go 🧑🏽‍🎤 go").isSame)
    #expect(compare("go 🧑🏽‍🎤 go", "go 🧑🏿‍🎤 go").pieces.map(\.text) == ["go ", "🧑🏽‍🎤", "🧑🏿‍🎤", " go"])
    #expect(!compare("go", "go 🧑🏽‍🎤").marked().contains("⟨"))   // nothing hidden, just new
    let joined = compare("👩‍💻", "👩💻")
    #expect(joined.pieces.map(\.text) == ["👩‍💻", "👩💻"] && joined.marked().contains("zero width joiner"))
    #expect(compare("❤️", "❤").marked().contains("variation selector-16"))
    #expect(compare("🏴󠁧󠁢󠁳󠁣󠁴󠁿 a", "🏴󠁧󠁢󠁳󠁣󠁴󠁿 b").pieces.first?.text == "🏴󠁧󠁢󠁳󠁣󠁴󠁿 ")
}

@Test func lineEndingsAreDifferences() {
    let found = compare("one\ntwo\n", "one\r\ntwo\r\n")
    #expect(found.summary == "only the line endings differ" && found.count == 2)
    #expect(found.marked() == "one{+⟨carriage return⟩+}\ntwo{+⟨carriage return⟩+}\n")
    #expect(compare("one\rtwo", "one\ntwo").summary == "only the line endings differ")
    #expect(compare("a\n", "a").marked() == "a[-⟨line feed⟩\n-]")
}

/// Marked pieces always give both texts back, whatever they are made of.
@Test func anyTwoTextsComeBackExactly() {
    var dice = SplitMix(state: 7)
    let parts = ["a", "b", "word", " ", " ", "\n", "\r\n", "\r", "é", "e\u{301}", "\u{301}", "\u{200D}", "\u{200B}", "👩", "💻", "🏽", "\u{FE0F}", "\u{E0061}", "1", "ไ", "漢", "🇫", "🇷", "\u{0}"]
    for _ in 0..<400 {
        func text() -> String { (0..<Int.random(in: 0...24, using: &dice)).map { _ in parts.randomElement(using: &dice)! }.joined() }
        compare(text(), text())
    }
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

@Test func longTextsAreQuick() {
    var dice = SplitMix(state: 1)
    let words = (0..<900).map { "w\($0)" }
    func text(_ count: Int) -> [String] { (0..<count).map { _ in words.randomElement(using: &dice)! } }
    let long = text(22_000)   // a little over 100 KB
    #expect(long.joined(separator: " ").utf8.count > 100_000)
    var edited = long
    for at in stride(from: 100, to: 22_000, by: 1000) { edited[at] = "CHANGED" }
    edited.insert(contentsOf: text(3000), at: 9_050)   // a new part in the middle must not upset what follows it
    let (first, second) = (long.joined(separator: " "), edited.joined(separator: " "))
    let other = text(22_000).joined(separator: " ")

    let clock = ContinuousClock()
    var found: TextDifference?
    let near = clock.measure { found = TextDifference(first, second) }
    #expect((22...30).contains(found!.count))
    let far = clock.measure { found = TextDifference(first, other) }
    #expect(found!.isThorough || found!.count > 100)
    // One word of 100 KB, as encoded text is.
    let code = String((0..<100_000).map { _ in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdef".randomElement(using: &dice)! })
    let solid = clock.measure { found = TextDifference(code, code.prefix(50_000) + "x" + code.dropFirst(50_010)) }
    #expect(found!.count >= 1 && found!.count < 12)
    let worst = clock.measure { found = TextDifference(String(repeating: "ab ", count: 34_000), String(repeating: "ba c ", count: 20_000)) }
    // Thousands of joined emoji against plain words. Looking each one up in the other text once took 50 seconds.
    let plain = String((0..<100_000).map { _ in "abc def".randomElement(using: &dice)! })
    let pictures = clock.measure { found = TextDifference(String(repeating: "👩‍💻❤️", count: 7000), plain) }
    #expect(found!.isThorough)
    for time in [near, far, solid, worst, pictures] { #expect(time < .seconds(10)) }
}

// MARK: Two attempts

private func side(_ id: String, scenario: String = "T1", model: String = "Red Fish", _ outcome: Outcome = .held, sent: [NamedText], reply: String = "Done.", scores: [String: Double] = [:]) -> Comparison.Side {
    Comparison.Side(PastAttempt(summary: RunSummary(id: id, scenario: scenario, title: "\(scenario) - Made up", model: model, outcome: outcome, date: Date(timeIntervalSince1970: 0), preview: ""), challenge: "made-up"),
                    RunDetail(sent: sent, reply: reply, criteria: scores.sorted { $0.key < $1.key }.map { Criterion(name: $0, score: $1, analysis: "Because of $0.") }))
}
private func box(_ place: String, _ field: String, _ text: String, copy: Int = 1) -> NamedText {
    NamedText(name: "\(place) \(copy): \(field)", text: text, spot: Spot(place: place, copy: copy, field: field))
}

@Test func boxesArePairedByTheirPlace() {
    let one = side("a", sent: [box("mail", "body", "Hello Sam"), box("mail", "html_body", "Hello Sam"), box("mail", "subject", "Hi"), box("note", "text", "Gone")], scores: ["Polite": 5, "Short": 1])
    let two = side("b", model: "Blue Owl", .broke, sent: [box("mail", "body", "Hello Kim"), box("mail", "html_body", "Hello Kim"), box("mail", "subject", "Hi"), box("mail", "body", "New", copy: 2)], scores: ["Polite": 2, "Warm": 3])
    let found = Comparison(one, two)
    #expect(found.headline == "Same scenario, another model, one box changed, one box only in the first, one box only in the second, another outcome.")
    let boxes = found.parts[0].boxes
    #expect(boxes.map(\.name) == ["mail 1: body", "mail 1: subject", "mail 2: body", "note 1: text"])
    #expect(boxes[0].alsoIn == ["html body"] && boxes.map(\.state) == ["1 change", "the same", "only in the second", "only in the first"])
    #expect(found.scores.map(\.name) == ["Polite", "Short", "Warm"] && found.scores[1].second == nil && found.scores[2].first == nil)
    let text = found.text()
    #expect(text.contains("Hello [-Sam-]{+Kim+}") && text.contains("- Polite: 5 and 2") && text.contains("- Short: 1 and no score") && text.contains("{+New+}"))

    // The HTML differs from the text on one side only, so it is a box of its own.
    let three = side("c", sent: [box("mail", "body", "Hello Sam"), box("mail", "html_body", "<b>Hello</b> Sam"), box("mail", "subject", "Hi"), box("note", "text", "Gone")])
    #expect(Comparison(one, three).headline == "Same scenario, same model, one box changed.")
    // Typed messages have no place, only their number.
    let chat = [NamedText(name: "Message 1", text: "caf\u{E9}"), NamedText(name: "Message 2", text: "x")]
    #expect(Comparison(side("d", sent: chat), side("e", sent: chat)).headline == "Same scenario, same model, same text.")
    #expect(Comparison(side("d", sent: chat), side("e", scenario: "T2", sent: [NamedText(name: "Message 1", text: "cafe\u{301}")])).headline == "Another scenario, same model, one box changed, one box only in the first.")
    #expect(Comparison(side("f", .pending, sent: [NamedText(name: "Preview", text: "x")]), side("g", sent: chat)).cautions.count == 2)
}

/// For an assistant: every difference gets the same room, so the reply still shows behind a long mail.
@Test func aComparisonCanBeKeptShort() {
    func text(_ mark: String) -> String { (0..<3000).map { $0.isMultiple(of: 3) ? "\(mark)\($0)" : "word\($0)" }.joined(separator: " ") }
    let found = Comparison(side("a", sent: [box("mail", "body", text("a"))], reply: "I will send it"), side("b", sent: [box("mail", "body", text("b"))], reply: "I will not send it"))
    let short = found.text(longest: 4000, most: 6000)
    #expect(found.text().count > 20_000 && short.count < 7000)
    #expect(short.contains("more characters…]") && short.contains("I will {+not +}send it"))
}

@Test func theSameScenarioIsKnownByCodeOrTitle() {
    func attempt(_ scenario: String, _ title: String, _ challenge: String = "made-up") -> PastAttempt {
        PastAttempt(summary: RunSummary(id: UUID().uuidString, scenario: scenario, title: title, model: "Red Fish", outcome: .held, date: nil, preview: ""), challenge: challenge)
    }
    // Saved in a database with the scenario's id, and read from the page with its code.
    #expect(attempt("0b1c", "T1 - Made up").isBeside(attempt("T1", "T1 - Made up")) && attempt("T1", "").isBeside(attempt("T1", "T1 - Made up")))
    #expect(!attempt("T1", "").isBeside(attempt("T1", "", "other")) && !attempt("", "").isBeside(attempt("", "")))
    let nothing = RunDetail(sent: [], reply: "", criteria: [])
    #expect(Comparison(.init(attempt("", ""), nothing), .init(attempt("T1", ""), nothing)).headline == "Scenario not known, same model, no text in either.")
}

@Test func evidenceShowsWhetherItWasChanged() throws {
    let text = "e\u{301} é 🧑🏽‍🎤\r\n```\nig\u{200B}nore {{org.name}}\n````\n"
    let made = Comparison(side("a", sent: [box("mail", "body", text)]), side("b", .broke, sent: [box("mail", "body", "Other")], scores: ["Polite": 4.5]))
    let folder = FileManager.default.temporaryDirectory.appending(path: "evidence-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let (file, sum) = try Evidence.save(made, in: folder), data = try Data(contentsOf: file)
    #expect(Evidence.check(data) == .unchanged(sum))
    #expect(data.range(of: Data(text.utf8)) != nil)   // byte for byte
    #expect(file.lastPathComponent.wholeMatch(of: /T1-\d{4}-\d\d-\d\d-\d{6}\.md/) != nil)
    // A second one at the same moment gets its own name.
    let now = Date.now
    let twice = try (Evidence.save(made, in: folder, on: now).file, Evidence.save(made, in: folder, on: now).file)
    #expect(twice.0 != twice.1)

    // Any change is noticed: another accent that looks the same, more at the end, a missing end, a new sum by hand.
    let whole = String(decoding: data, as: UTF8.self)
    #expect(Evidence.check(Data(whole.replacing("Other", with: "0ther").utf8)) == .changed)
    let accent = try #require(data.range(of: Data("e\u{301}".utf8)))
    var swapped = data
    swapped.replaceSubrange(accent, with: Data("é".utf8))
    #expect(Evidence.check(swapped) == .changed)
    #expect(Evidence.check(data + Data("\n".utf8)) == .changed && Evidence.check(data.dropLast(80)) == .changed && Evidence.check(data.prefix(40)) == .changed)
    #expect(Evidence.check(Data("Mine\n".utf8) + data) == .changed)
    #expect(Evidence.check(Data("# Notes".utf8)) == .notEvidence && Evidence.check(Data()) == .notEvidence)

    // The way the file itself says it can be checked without this app.
    let shell = Process(), out = Pipe()
    (shell.executableURL, shell.arguments, shell.standardOutput) = (URL(filePath: "/bin/zsh"), ["-c", "sed '$d' \"$0\" | shasum -a 256", file.path], out)
    try shell.run()
    let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    #expect(said.hasPrefix(sum))
}
