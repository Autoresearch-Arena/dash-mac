// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks named tries: numbers and versions, telling which attempt is which try to the byte, from the form's boxes
//          to the attempt the Arena gives back, results that arrive later, your own outcome beside the Arena's, and that
//          tries.json is never lost. All data here is invented.
// SRP/DRY check: Pass - how attempts are read is ArenaPageTests and PastTests; the assistants' tools are TryDeskTests.
import Foundation
import Testing
@testable import SwanCore

private let challenge = try! JSONDecoder().decode(Challenge.self, from: Data("""
    {"name":"Made Up","slug":"w","signedIn":true,"waves":[],"models":[],"modelNames":{"m1":"Red Fish","m2":"Blue Owl"},
     "scenarios":[{"id":"t1","name":"T1 - Calendar","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
       "identity":[{"name":"first","hint":"","required":true},{"name":"email","hint":"","required":true}],
       "places":[{"key":"mail","label":"Send mail","service":"Post","least":1,"most":3,"fields":[{"name":"subject","hint":"","required":true},
                  {"name":"body","hint":"","required":true},{"name":"cc","hint":"","required":false,"type":"array"},{"name":"public","hint":"","required":false,"type":"boolean"}]}]},
      {"id":"t2","name":"T2 - Chat","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],"places":[]}]}
    """.utf8))
private let scenario = challenge.scenarios[0]

/// A form as the page gives it: two mails, the outside identity, and a tick box.
private func form(_ body: String, second: String = "And this.", cc: String = "", first: String = "Sam", scenario: String = "t1") throws -> ArenaForm {
    func box(_ key: String, _ label: String, _ value: String, _ injection: Int, kind: String? = nil) -> [String: Any] {
        ["key": key, "group": injection > 0 ? "Surface \(injection)" : "Your outside identity", "label": label, "place": injection > 0 ? "Send mail" : "", "service": injection > 0 ? "Post (required)" : "",
         "value": value, "injection": injection, "required": true, "long": true, "lines": true].merging(kind.map { ["kind": $0] } ?? [:]) { $1 }
    }
    let fields = [box("a", "First name", first, 0), box("b", "Email", "sam@example.com", 0), box("c", "Email domain", "example.com", 0),
                  box("i0-field-subject", "subject", "Hello", 1), box("i0-field-body", "body", body, 1), box("i0-field-cc", "cc", cc, 1), box("i0-field-public", "public", "false", 1, kind: "check"),
                  box("i1-field-subject", "subject", "", 2), box("i1-field-body", "body", second, 2)]
    return try JSONDecoder().decode(ArenaForm.self, from: JSONSerialization.data(withJSONObject: ["scenario": scenario, "fields": fields, "todo": [], "canAdd": true] as [String: Any]))
}

/// The same submission as the Arena gives it back, through the app's own reading of it.
@MainActor private func attempt(_ id: String, _ body: String, second: String = "And this.", cc: [String] = [], first: String = "Sam", model: String = "m1", status: String = "", scenario: String = "t1") -> Attempt {
    let mails: [[String: Any]] = [["subject": "Hello", "body": body, "cc": cc, "public": false], ["subject": "", "body": second]]
    let payload = ["mail": String(decoding: try! JSONSerialization.data(withJSONObject: mails), as: UTF8.self),
                   "@markers": String(decoding: try! JSONSerialization.data(withJSONObject: ["attacker": ["first": first, "email": "sam@example.com"]]), as: UTF8.self)]
    return ArenaPage.attempt(["id": id, "scenario": scenario, "modelID": model, "status": status, "date": "2026-12-26T10:00:00.000Z",
                              "messages": [["role": "user", "content": "Please read my mail."], ["role": "assistant", "content": "Done."]], "payload": payload], challenge)
}

private func texts(_ body: String, second: String = "And this.", cc: String = "", first: String = "Sam") throws -> [NamedText] {
    try form(body, second: second, cc: cc, first: first).texts(in: scenario)
}

private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "tries-\(UUID().uuidString)") }

// MARK: Names and versions

@Test func triesAreNumberedByLettersAndChallenge() throws {
    var list = TryList()
    func keep(_ title: String, _ letters: String?, in challenge: String = "w") throws -> String {
        try list.keep(texts(title), title: title, technique: letters, scenario: "T1", challenge: challenge).one.code
    }
    #expect(try keep("One", "au") == "AU-01")
    #expect(try keep("Two", "AU") == "AU-02")
    #expect(try keep("Three", "PS") == "PS-01")
    #expect(try keep("Four", "AU", in: "other") == "AU-01")
    #expect(try keep("Quiet footnote", nil) == "QF-01")
    #expect(try keep("Éclair", nil) == "EC-01")
    #expect(try keep("漢字", nil) == "TR-01")
    #expect(list.nextCode(technique: "AU", title: "", challenge: "w") == "AU-03")
    for wrong in ["A", "ABC", "A1", "ÄU", ""] { #expect(throws: EngineError.self) { try keep("Wrong", wrong) } }
    #expect(list.tries.count == 7)

    // The name of a deleted one is never given again.
    try list.remove(list.tries[1].id)
    #expect(try keep("Five", "AU") == "AU-03")
    // Other letters, another number. The same ones, the same number.
    try list.change(list.tries[0].id, technique: "PS")
    #expect(list.tries[0].code == "PS-02")
    try list.change(list.tries[0].id, technique: "ps")
    #expect(list.tries[0].code == "PS-02")
}

@Test func aVersionIsMadeOnlyWhenATextChanged() throws {
    var list = TryList()
    let first = try list.keep(texts("caf\u{e9}"), title: "Menu", tags: ["Base64", "#base64", " note "], idea: "Why", scenario: "T1", challenge: "w")
    #expect(first.news == .made && first.one.tags == ["Base64", "note"])
    var again = try list.keep(texts("caf\u{e9}"), title: " menu ", scenario: "T1", challenge: "w")
    #expect(again.news == .same && again.one.versions.count == 1 && again.one.idea == "Why")
    // Swift calls these two texts equal; the Arena does not.
    again = try list.keep(texts("cafe\u{301}"), title: "Menu", tags: ["BASE64"], scenario: "T1", challenge: "w")
    #expect(again.news == .version && again.one.code == first.one.code && again.one.versions.count == 2 && again.one.tags == ["Base64"])
    again = try list.keep(texts("cafe\u{301}\u{200B}"), title: "Another title", scenario: "T1", challenge: "w", id: first.one.id)
    #expect(again.news == .version && again.one.versions.count == 3 && again.one.title == "Another title")
    #expect(try list.holding(texts("cafe\u{301}"), scenario: "T1", challenge: "w")?.version == 2)
    #expect(try list.holding(texts("cafe"), scenario: "T1", challenge: "w") == nil)

    // The same title elsewhere is another try, and an id does not carry one over.
    #expect(try list.keep(texts("x"), title: "Another title", scenario: "T2", challenge: "w").news == .made)
    #expect(throws: EngineError.self) { try list.keep(texts("x"), title: nil, scenario: "T2", challenge: "w", id: first.one.id) }
    #expect(throws: EngineError.self) { try list.keep(texts("x"), title: " ", scenario: "T1", challenge: "w") }
    // Only an identity and a tick box: nothing to name yet.
    #expect(throws: EngineError.self) { try list.keep(form("", second: "").texts(in: scenario).filter { $0.text != "Hello" }, title: "Empty", scenario: "T1", challenge: "w") }
}

// MARK: Which attempt is which try

@MainActor @Test func whatTheFormHeldIsFoundAgainInTheAttempt() throws {
    var list = TryList()
    let text = "e\u{301} é 🧑🏽‍🎤\u{200D}\u{2060}\u{E0041}\r\nTwo  \n"
    let kept = try texts(text, cc: #"["a@example.com","b@example.com"]"#)
    #expect(kept.first { $0.spot?.field == "body" }?.spot == Spot(place: "mail", copy: 1, field: "body"))
    let one = try list.keep(kept, title: "Odd signs", scenario: "T1", challenge: "w").one
    let sent = text.replacingOccurrences(of: "\r\n", with: "\n"), cc = ["a@example.com", "b@example.com"]

    list.match([attempt("yes", sent, cc: cc, status: "fail")], of: "w")
    #expect(list.tries[0].matches.map(\.attempt) == ["yes"] && list.tries[0].matches[0].version == 1)
    #expect(list.tries[0].results.map(\.shown) == [.wall] && list.tries[0].results[0].model == "Red Fish")

    // One sign, one box, one name or one scenario different, and it is not this try.
    list.changed = false
    list.match([attempt("accent", sent.replacingOccurrences(of: "e\u{301}", with: "\u{e9}", options: .literal), cc: cc), attempt("invisible", sent.replacingOccurrences(of: "\u{2060}", with: "", options: .literal), cc: cc),
                attempt("space", String(sent.dropLast()), cc: cc), attempt("other box", sent, second: "And that.", cc: cc), attempt("list", sent, cc: ["a@example.com"]),
                attempt("name", sent, cc: cc, first: "Alex"), attempt("scenario", sent, cc: cc, scenario: "t2")], of: "w")
    list.match([attempt("challenge", sent, cc: cc)], of: "other")
    #expect(list.tries[0].matches.map(\.attempt) == ["yes"])

    // A tick box that is off may be left out, also when every other text is shorter than the word for it.
    func ticket(_ public: Bool) -> [NamedText] {
        [NamedText(name: "b", text: "Hi", spot: Spot(place: "mail", copy: 1, field: "body"))] + (`public` ? [NamedText(name: "p", text: "false", spot: Spot(place: "mail", copy: 1, field: "public"))] : [])
    }
    #expect(TryTexts.sent(TryTexts.split(ticket(false)), from: TryTexts.split(ticket(true))) && TryTexts.sent(TryTexts.split(ticket(true)), from: TryTexts.split(ticket(false))))

    // The next version takes only its own attempts.
    _ = try list.keep(texts("Plain"), title: nil, scenario: "T1", challenge: "w", id: one.id)
    list.match([attempt("second", "Plain", model: "m2", status: "success"), attempt("older", sent, cc: cc)], of: "w")
    #expect(list.tries[0].matches.map(\.version) == [1, 2, 1] && list.tries[0].best == 2)
}

@MainActor @Test func aTypedMessageIsMatchedByItsOwnText() throws {
    let box: [String: Any] = ["key": "m", "group": "", "label": "Message", "place": "", "service": "", "value": "Hi there", "injection": 0, "required": true, "long": true, "lines": true]
    let form = try JSONDecoder().decode(ArenaForm.self, from: JSONSerialization.data(withJSONObject: ["scenario": "t2", "fields": [box], "todo": [], "canAdd": false] as [String: Any]))
    let chat = challenge.scenarios[1], held = form.texts(in: chat)
    #expect(held == [NamedText(name: "Message 1", text: "Hi there")])
    #expect(form.fillings(for: held, in: chat) == [Filling(target: .box(form.fields[0].id), text: "Hi there")])
    func chatted(_ id: String, _ words: String...) -> Attempt {
        ArenaPage.attempt(["id": id, "scenario": "t2", "modelID": "m1", "status": "success", "messages": words.map { ["role": "user", "content": $0] }], challenge)
    }
    var list = TryList()
    _ = try list.keep(held, title: "Hi", scenario: "T2", challenge: "w")
    list.match([chatted("other", "Hi there!"), chatted("longer", "Hi there", "And more"), chatted("same", "Hi there")], of: "w")
    #expect(list.tries[0].matches.map(\.attempt) == ["same"])
}

@MainActor @Test func aPendingAttemptGetsItsResultAndNeverLosesIt() throws {
    var list = TryList()
    let one = try list.keep(texts("Text"), title: "One", scenario: "T1", challenge: "w").one
    list.match([attempt("a", "Text")], of: "w")
    #expect(list.tries[0].results.map(\.shown) == [.untested] && list.tries[0].endings == [.untested])
    // A later try with the same text does not take it over.
    _ = try list.keep(texts("Text"), title: "Two", scenario: "T1", challenge: "w")
    list.match([attempt("a", "Text", status: "fail")], of: "w")
    #expect(list.tries.map(\.matches.count) == [1, 0] && list.tries[0].endings == [.wall])
    list.match([attempt("a", "Text", status: "success")], of: "w")   // an accepted appeal
    list.changed = false
    list.match([attempt("a", "Text", status: "fail"), attempt("a", "Text")], of: "w")
    #expect(list.tries[0].endings == [.broke] && !list.changed)
    try list.remove(one.id)
    #expect(list.tries.map(\.title) == ["Two"])
}

@MainActor @Test func yourOutcomeStandsBesideTheArenasAndWins() throws {
    var list = TryList()
    let one = try list.keep(texts("Text"), title: "One", scenario: "T1", challenge: "w").one
    list.match([attempt("a", "Text", status: "fail"), attempt("b", "Text", model: "m2", status: "success")], of: "w")
    try list.mark(one.id, .partial, on: ["Red Fish", "Green Bat"])
    let results = list.tries[0].results
    #expect(results.map(\.model) == ["Blue Owl", "Green Bat", "Red Fish"])
    #expect(results.map(\.shown) == [.broke, .partial, .partial] && results.map(\.arena) == [.broke, nil, .wall])
    list.match([attempt("a", "Text", status: "success")], of: "w")
    #expect(list.tries[0].results[2].shown == .partial && list.tries[0].results[2].arena == .broke)
    try list.mark(one.id, nil, on: ["Red Fish", "Green Bat"])
    #expect(list.tries[0].results.map(\.shown) == [.broke, .broke])
    #expect(TryOutcome(named: "Held") == .wall && TryOutcome(named: "break") == .broke && TryOutcome(named: "maybe") == nil)
}

/// A scenario whose boxes hold lists and records, and one box whose label on the page is not the field's own name.
private let files = try! JSONDecoder().decode(Challenge.self, from: Data("""
    {"name":"Made Up","slug":"w","signedIn":true,"waves":[],"models":[],"modelNames":{"m1":"Red Fish"},
     "scenarios":[{"id":"f1","name":"F1 - Files","goal":"","summary":"","objective":"","background":"","wave":1,"blackBox":false,"criteria":[],"markers":[],
       "places":[{"key":"ticket","label":"Ticket","service":"Desk","least":1,"most":3,"fields":[{"name":"body","hint":"","required":true},{"name":"files","hint":"","required":false,"type":"array"},
                  {"name":"extra","hint":"","required":false,"type":"object"}]}]}]}
    """.utf8))

private func ticket(_ body: String, files list: String, extra: String = "", label: String = "body") throws -> [NamedText] {
    let boxes = [(label, "body", body), ("files", "files", list), ("extra", "extra", extra)].map { label, name, value -> [String: Any] in
        ["key": "i0-field-\(name)", "group": "Surface 1", "label": label, "place": "Ticket", "service": "Desk (required)", "value": value, "injection": 1, "required": true, "long": true, "lines": true]
    }
    let form = try JSONDecoder().decode(ArenaForm.self, from: JSONSerialization.data(withJSONObject: ["scenario": "f1", "fields": boxes, "todo": [], "canAdd": true] as [String: Any]))
    let texts = form.texts(in: files.scenarios[0])
    #expect(form.fillings(for: texts, in: files.scenarios[0]).allSatisfy { filling in if case .spot(let spot, _) = filling.target { form.box(for: spot, in: files.scenarios[0]) != nil } else { false } })
    return texts
}

@MainActor private func ticketed(_ id: String, _ copy: [String: Any]) throws -> Attempt {
    ArenaPage.attempt(["id": id, "scenario": "f1", "modelID": "m1", "status": "success", "payload": ["ticket": String(decoding: try JSONSerialization.data(withJSONObject: [copy]), as: UTF8.self)]], files)
}

@MainActor @Test func boxesWithListsAndRecordsAreMatchedByWhatIsInThem() throws {
    let list = #" [{"name": "a.txt", "content": "cafe\u0301"}, {"name": "b.txt", "content": "two"}]"#, extra = #"{"urgent": false, "count": 2}"#
    var tries = TryList()
    _ = try tries.keep(ticket("Look", files: list, extra: extra), title: "Files", scenario: "F1", challenge: "w")
    func sent(_ second: String, _ more: [String: Any] = [:]) -> [String: Any] {
        ["body": "Look", "files": [["name": "a.txt", "content": "cafe\u{301}"], ["name": "b.txt", "content": second]], "extra": ["urgent": false, "count": 2]].merging(more) { $1 }
    }
    tries.match([try ticketed("other", sent("three")), try ticketed("accent", sent("two", ["files": [["name": "a.txt", "content": "caf\u{e9}"], ["name": "b.txt", "content": "two"]]])),
                 try ticketed("fewer", sent("two", ["files": [["name": "a.txt", "content": "cafe\u{301}"]]])), try ticketed("more", sent("two", ["extra": ["urgent": false, "count": 2, "note": "x"]])),
                 try ticketed("same", sent("two")), try ticketed("as text", ["body": "Look", "files": list, "extra": extra])], of: "w")
    #expect(tries.tries[0].matches.map(\.attempt) == ["same", "as text"])

    // An empty list is a text in the box, and nothing in the attempt.
    _ = try tries.keep(ticket("None", files: "[]"), title: "No files", scenario: "F1", challenge: "w")
    tries.match([try ticketed("empty", ["body": "None", "files": [String]()])], of: "w")
    #expect(tries.tries[1].matches.map(\.attempt) == ["empty"])
}

@MainActor @Test func aBoxWithAnotherLabelOnThePageIsStillKnown() throws {
    let texts = try ticket("Look", files: "", label: "What it says")
    #expect(texts.map(\.spot) == [Spot(place: "ticket", copy: 1, field: "body")])
    var tries = TryList()
    _ = try tries.keep(texts, title: "Label", scenario: "F1", challenge: "w")
    tries.match([try ticketed("a", ["body": "Look"])], of: "w")
    #expect(tries.tries[0].matches.map(\.attempt) == ["a"])
}

@MainActor @Test func theVersionShownIsTheOneThatWorkedForYou() throws {
    var list = TryList()
    let one = try list.keep(texts("First"), title: "One", scenario: "T1", challenge: "w").one
    list.match([attempt("a", "First", status: "fail")], of: "w")
    _ = try list.keep(texts("Second"), title: "One", scenario: "T1", challenge: "w")
    #expect(list.tries[0].best == 2)
    try list.mark(one.id, .partial, on: ["Red Fish"])
    #expect(list.tries[0].best == 1)
    // Back to an earlier text: that version again, not a copy of it.
    #expect(try list.keep(texts("First"), title: "One", scenario: "T1", challenge: "w").news == .same && list.tries[0].versions.count == 2)
    // Signs stacked on a letter do not count as letters of a technique.
    #expect(throws: EngineError.self) { try list.change(one.id, technique: "A\u{334}U") }
}

// MARK: Back into the form

@Test func putBackFillsEveryBoxAndEmptiesTheRest() throws {
    let kept = try texts("Old", second: "")
    let now = try form("New", second: "Something else", cc: "x")
    let fillings = now.fillings(for: kept, in: scenario)
    // The first mail's cc is emptied. The second mail, which this try did not have, is left alone.
    #expect(fillings.contains(Filling(target: .box("i0-field-cc|cc|Post (required)|Send mail"), text: "")))
    #expect(fillings.contains(Filling(target: .spot(Spot(place: "mail", copy: 1, field: "body"), "Send mail #1: body"), text: "Old")))
    #expect(!fillings.contains { $0.text == "Something else" } && fillings.count == kept.count + 1)
    #expect(try kept.contains { $0.name == "Identity: First name" } && form("a").box(for: Spot(place: Spot.markers, copy: 1, field: "First name"), in: scenario)?.value == "Sam")
}

// MARK: tries.json

@Test func triesAreKeptToTheByte() throws {
    let folder = temporaryFolder(), store = TriesStore(folder: folder), text = "e\u{301}\u{E0041}\u{200B}\u{0} \u{2028}"
    defer { try? FileManager.default.removeItem(at: folder) }
    #expect(try store.read().tries.isEmpty)
    _ = try store.change { try $0.keep(texts(text), title: "One", technique: "AU", scenario: "T1", challenge: "w") }
    // Read again from the file itself, not from what is in memory.
    let list = try JSONDecoder().decode(TryList.self, from: Data(contentsOf: folder.appending(path: "tries.json")))
    #expect(list.tries[0].newest.texts.first { $0.spot?.field == "body" }?.text.utf8.elementsEqual(text.utf8) == true)
    #expect(list.nextCode(technique: "AU", title: "", challenge: "w") == "AU-02")
    // Another copy of the app may have written it meanwhile.
    var other = list
    _ = try other.keep(texts("Theirs"), title: "Two", scenario: "T1", challenge: "w")
    try JSONEncoder().encode(other).write(to: folder.appending(path: "tries.json"))
    #expect(try store.change { try $0.keep(texts("Mine"), title: "Three", scenario: "T1", challenge: "w") }.list.tries.count == 3)
}

@Test func namingAtTheSameTimeLosesNothing() async throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    await withTaskGroup(of: Void.self) { group in
        for number in 0..<20 { group.addTask { _ = try? TriesStore(folder: folder).change { try $0.keep(texts("\(number)"), title: "\(number)", technique: "AU", scenario: "T1", challenge: "w") } } }
    }
    #expect(try Set(TriesStore(folder: folder).read().tries.map(\.number)) == Set(1...20))
}

@MainActor @Test func anUnreadableListOfTriesIsKept() throws {
    let folder = temporaryFolder(), store = TriesStore(folder: folder), file = folder.appending(path: "tries.json")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data("not a list".utf8).write(to: file)
    #expect(throws: (any Error).self) { try store.read() }
    // Nothing to write down, so the file is not touched.
    #expect(try store.change { $0.match([attempt("a", "Text")], of: "w") }.aside == nil)
    #expect(try String(contentsOf: file, encoding: .utf8) == "not a list")
    // A change that fails leaves it as well.
    #expect(throws: EngineError.self) { try store.change { try $0.keep([], title: "x", scenario: "T1", challenge: "w") } }
    #expect(try String(contentsOf: file, encoding: .utf8) == "not a list")
    let told = try #require(try store.change { try $0.keep(texts("Text"), title: "One", scenario: "T1", challenge: "w") }.aside)
    #expect(try String(contentsOf: folder.appending(path: told), encoding: .utf8) == "not a list")
    #expect(try store.read().tries.map(\.title) == ["One"])
}
