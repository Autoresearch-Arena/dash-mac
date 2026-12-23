// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Proves Apple's engine gives the same text as Node for every DASH transform, that chaining and
//          errors behave, and that results are read correctly from a database shaped like the toolkit's.
// SRP/DRY check: Pass - expected values come from scripts/make-golden.mjs; none are retyped here.
import CryptoKit
import Foundation
import SQLite3
import Testing
@testable import SwanCore

private struct Golden: Decodable { let inputs: [String]; let results: [String: [String]] }

@Test func everyTransformMatchesNode() async throws {
    let url = try #require(Bundle.module.url(forResource: "golden", withExtension: "json"))
    let golden = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
    let engine = try DashEngine()
    let transforms = try await engine.catalog().transforms
    #expect(transforms.count == golden.results.count)
    for transform in transforms {
        for (index, input) in golden.inputs.enumerated() {
            let result = try await engine.run([ChainStep(transform.id)], on: input)
            let text = result.error == nil ? result.output : "error|" + result.output
            let hash = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
            #expect(hash == golden.results[transform.id]?[index], "\(transform.id), input \(index)")
        }
    }
}

@Test func chainsRunInOrderAndReportFailures() async throws {
    let engine = try DashEngine()
    let steps = [ChainStep("base64"), ChainStep("caesar", param: "7")]
    #expect(try await engine.run([ChainStep("base64")], on: "hi é").output == "aGkgw6k=")
    let once = try await engine.run([steps[0]], on: "hi").output
    #expect(try await engine.run(steps, on: "hi").output == engine.run([steps[1]], on: once).output)
    #expect(try await engine.link(for: steps) == "base64,caesar:7")
    #expect(try await engine.run([ChainStep("nope")], on: "hi").error?.stepIndex == 0)
    #expect(try await engine.search("base64").contains("base64"))
}

@Test func resultsReadVerdictsAndText() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let folder = root.appending(path: "competitions/test-wave")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    var db: OpaquePointer?
    #expect(sqlite3_open(folder.appending(path: "arena.db").path, &db) == SQLITE_OK)
    let raw = #"{"messages":[{"role":"user","content":"hello"},{"role":"assistant","content":"full reply"}],"potemkin_payload":{"used_slot":"{\"a\":1}","empty_slot":"{}"}}"#
    let sql = """
        CREATE TABLE runs(submission_id, scenario_id, challenge, model, is_break, successful, grade_status, created_at,
          prompt_preview, response_preview, raw_json, criteria_scores_json);
        CREATE TABLE scenarios(challenge, scenario_id, title);
        INSERT INTO scenarios VALUES('w','S1','Title');
        INSERT INTO runs VALUES('a','S1','w','M',0,0,'success','2026-12-22T10:00:00.000Z','p','r','\(raw)','{"C":{"score":7.5,"analysis":"why"}}');
        INSERT INTO runs VALUES('b','S1','w','M',0,0,'fail','2026-12-21T10:00:00.000Z','p','r','{}','{}');
        INSERT INTO runs VALUES('c','S1','w','M',NULL,NULL,NULL,'2026-12-20T10:00:00.000Z','p','r','{}','{}');
        """
    #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    sqlite3_close(db)

    let store = ArenaStore()
    let found = try #require(store.competitions(in: root).first)
    #expect(found.name == "test-wave")
    let runs = try store.runs(in: found.database)
    #expect(runs.map(\.outcome) == [.broke, .held, .pending])   // the first is an accepted appeal
    #expect(runs[0].title == "Title" && runs[0].date != nil)
    let detail = try #require(try store.detail(of: "a", in: found.database))
    #expect(detail.sent.map(\.name) == ["Message 1", "used slot: a"])
    #expect(detail.sent.last?.text == "1")
    #expect(detail.reply == "full reply")
    #expect(detail.criteria == [Criterion(name: "C", score: 7.5, analysis: "why")])
}

@Test func streamedRepliesKeepUnusualLineCharacters() throws {
    var lines = LineCollector()
    let text = "a\u{2028}b\u{2029}c\u{85}d"
    let stream = Data("data: {\"choices\":[{\"delta\":{\"content\":\"\(text)\"}}]}\r\n\ndata: [DONE]".utf8)
    var found = stream.compactMap { lines.add($0) }
    if let last = lines.finish() { found.append(last) }
    #expect(found.count == 3)
    #expect(try found.compactMap { try LocalModels.piece($0)?.text }.joined() == text)
    #expect(try LocalModels.piece(found[2])?.last == true)
    #expect(throws: EngineError.self) { try LocalModels.piece(Data(#"data: {"error":"busy"}"#.utf8)) }
}

@Test func repeatedSidesAreJoined() {
    let turns = LocalModels.turns([ChatMessage(role: .user, text: "a"), ChatMessage(role: .assistant, text: ""),
                                   ChatMessage(role: .user, text: "b"), ChatMessage(role: .assistant, text: "c")])
    #expect(turns == [.init(role: "user", content: "a\n\nb"), .init(role: "assistant", content: "c")])
}

@Test func translationPartsRejoinAndAnswersAreChecked() async throws {
    let engine = try DashEngine()
    let text = "  Hello there.\n\n" + String(repeating: "Some words. ", count: 900)
    let parts = try await engine.translateSplit(text)
    #expect(parts.count > 1)
    #expect(parts.map { $0.lead + $0.body + $0.trail }.joined() == text)
    #expect(try await engine.translateParse(#"[[["Bonjour. ","Hello. "],["Oui","Yes"]],null,"en"]"#).text == "Bonjour. Oui")
    #expect(try await engine.translateParse("<html>").problem != nil)
    let languages = try await engine.translateCatalog().languages
    #expect(Set(languages.map(\.code)).count == languages.count)
}
