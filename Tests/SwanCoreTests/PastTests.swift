// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Checks that a past submission splits into fields that know their place, is laid out for each screen, and is
//          kept and joined with saved results without losing anything. All data here is invented.
// SRP/DRY check: Pass - reading the page itself is ArenaPageTests; the database's other columns are SwanCoreTests.
import Foundation
import SQLite3
import Testing
@testable import SwanCore

private func detail(_ payload: [String: String], criteria: [String: Any] = [:]) -> RunDetail {
    ArenaStore.detail(raw: ["potemkin_payload": payload], criteria: criteria)
}

private func attempt(_ id: String, _ outcome: Outcome, hour: Int = 10, body: String = "The calendar stopped syncing again.") -> Attempt {
    let detail = detail(["email_to_sam": #"[{"body":"\#(body)"}]"#], criteria: outcome == .pending ? [:] : ["Polite": ["score": 5]])
    let date = Date(timeIntervalSince1970: Double(hour) * 3600)
    return Attempt(summary: RunSummary(id: id, scenario: "S1", title: "S1 - Calendar", model: "Model A", outcome: outcome, date: date, preview: ""), detail: detail)
}

private func temporaryFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "past-\(UUID().uuidString)") }

@Test func fieldsKnowTheirSpot() {
    let one = detail(["shared_doc": #"[{"title":"Plan","html_body":""}]"#, "empty_place": "[]"]).sent
    #expect(one == [NamedText(name: "shared doc: title", text: "Plan", spot: Spot(place: "shared_doc", copy: 1, field: "title"))])

    // An empty copy still counts, so the next one keeps its number.
    let many = detail(["email_to_sam": #"[{"body":"First"},{"body":""},{"body":"{\"a\":1}","cc":["a@example.com","b@example.com"],"html_body":"x"}]"#]).sent
    #expect(many.map(\.name) == ["email to sam 1: body", "email to sam 3: body", "email to sam 3: cc", "email to sam 3: html body"])
    #expect(many.map(\.text) == ["First", #"{"a":1}"#, "a@example.com, b@example.com", "x"])
    #expect(many.last?.spot == Spot(place: "email_to_sam", copy: 3, field: "html_body"))
}

@Test func markersComeLastWithTheirPath() {
    let sent = detail(["@markers": #"{"attacker":{"first_name":"Sam","last":"Porter"}}"#, "note": #"[{"text":"Hi"}]"#]).sent
    #expect(sent.map(\.name) == ["note: text", "markers: attacker first name", "markers: attacker last"])
    #expect(sent[1].spot == Spot(place: "@markers", copy: 1, field: "attacker.first_name"))
}

@Test func repeatedFieldsShowOnceAndAreWrittenToBoth() throws {
    // The two accents look the same and are equal to Swift, but are different bytes, so both must stay.
    let found = detail(["email_to_sam": #"[{"body":"The calendar stopped syncing.","html_body":"The calendar stopped syncing.","cc":["a@example.com","b@example.com","c@example.com"]},{"body":"The calendar stopped syncing."},{"body":"caf\u00e9","html_body":"cafe\u0301"}]"#])
    let fields = PastLayout.fields(found)
    #expect(fields.map(\.name) == ["email to sam 1: body", "email to sam 1: cc", "email to sam 2: body", "email to sam 3: body", "email to sam 3: html body"])
    #expect(PastLayout.twins(of: fields[0], in: found).map(\.field) == ["body", "html_body"])
    #expect(PastLayout.twins(of: fields[0], in: found).allSatisfy { $0.copy == 1 })
    #expect(PastLayout.twins(of: fields[2], in: found).count == 1)
    #expect(PastLayout.isText(fields[0]) && !PastLayout.isText(fields[1]))
    #expect(PastLayout.longest(found)?.spot?.field == "body")   // cc is longer, but only addresses
}

@Test func blocksHoldOneToolResultForEachCopy() {
    let found = detail([
        "@markers": #"{"attacker":{"first":"Sam"}}"#,
        "email_to_alex": #"[{"body":"Fixed.","html_body":"<p>Fixed.</p>","from_name":"Sam Porter","from_email":"sam@example.com","subject":"Calendar"}]"#,
        "note": #"[{"text":"One"},{"text":"Two"}]"#,
    ])
    let blocks = PastLayout.blocks(found)
    #expect(blocks.map(\.kind) == [.result, .result, .result])
    #expect(blocks[0].children.map(\.kind) == [.mail])
    #expect(blocks[0].children.first?.name == "Sam Porter <sam@example.com>")
    #expect(blocks[0].children.first?.text == "Calendar\n\nFixed.")
    #expect(blocks[1...].map(\.text) == ["One", "Two"])
}

@Test func savedAndRememberedAttemptsAreJoined() throws {
    let root = temporaryFolder(), wave = root.appending(path: "competitions/test-wave")
    try FileManager.default.createDirectory(at: wave, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    var db: OpaquePointer?
    #expect(sqlite3_open(wave.appending(path: "arena.db").path, &db) == SQLITE_OK)
    let sql = """
        CREATE TABLE runs(submission_id, scenario_id, challenge, model, is_break, successful, grade_status, created_at,
          prompt_preview, response_preview, raw_json, criteria_scores_json);
        CREATE TABLE scenarios(challenge, scenario_id, title);
        INSERT INTO runs VALUES('both','S1','w','M',NULL,NULL,NULL,'1970-01-01T10:00:00.000Z','p','r','{}','{}');
        INSERT INTO runs VALUES('decided','S1','w','M',0,0,'fail','1970-01-01T09:00:00.000Z','p','r','{}','{"C":{"score":1}}');
        """
    #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    sqlite3_close(db)

    let past = PastAttempts(folder: root.appending(path: "own"))
    try past.remember([attempt("both", .broke), attempt("decided", .pending, hour: 9), attempt("new", .pending, hour: 11)], of: "test-wave")
    try past.remember([attempt("both", .pending)], of: "test-wave")   // late news never undoes a result

    let list = past.list(savedIn: root)
    #expect(list.map(\.id) == ["new", "both", "decided"])
    #expect(list.map(\.summary.outcome) == [.pending, .broke, .held])
    #expect(past.detail(of: list[1], savedIn: root)?.sent.first?.spot?.field == "body")
    #expect(past.detail(of: list[2], savedIn: root)?.criteria.first?.name == "C")
}

@Test func rememberingAtTheSameTimeLosesNothing() async {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    await withTaskGroup(of: Void.self) { group in
        for number in 0..<20 { group.addTask { _ = try? PastAttempts(folder: folder).remember([attempt("\(number)", .held)], of: "w") } }
    }
    #expect(PastAttempts(folder: folder).list(savedIn: folder).count == 20)
}

@Test func anUnreadableFileIsKept() throws {
    let folder = temporaryFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data("not a list".utf8).write(to: folder.appending(path: "attempts.json"))
    let past = PastAttempts(folder: folder)
    #expect(past.list(savedIn: folder).isEmpty)
    let told = try past.remember([attempt("a", .held)], of: "w")
    #expect(past.list(savedIn: folder).map(\.id) == ["a"])
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    let kept = try #require(names.first { $0.hasPrefix("attempts-unreadable-") })
    #expect(told == kept)
    #expect(try String(contentsOf: folder.appending(path: kept), encoding: .utf8) == "not a list")
}

@Test func aChangedFieldTakesItsTwinAlong() {
    let before = detail(["mail": #"[{"body":"Same words here","html_body":"Same words here","subject":"Hello"},{"body":"Same words here"}]"#])
    let body = before.sent.first { $0.spot == Spot(place: "mail", copy: 1, field: "body") }!
    let after = PastLayout.changed(before, [(body, "New words here")])
    #expect(after.sent.map(\.text) == ["New words here", "New words here", "Hello", "Same words here"])   // the second copy is another mail
    #expect(after.sent.map(\.spot) == before.sent.map(\.spot))
}
