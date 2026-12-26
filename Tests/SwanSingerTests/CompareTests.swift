// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Uses the assistants' compare and save_evidence on made-up attempts, and checks what the Compare window is given
//          when two are picked. Nothing here contacts the Arena or touches your own files.
// SRP/DRY check: Pass - that the comparison itself is exact is checked in ComparisonTests.
import Foundation
@testable import SwanCore
import Testing
@testable import SwanSinger

private let slug = "made-up-\(UUID().uuidString)"

private func attempt(_ id: String, _ model: String, _ outcome: Outcome, hour: Double, body: String) -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1 - Made up", model: model, outcome: outcome, date: Date(timeIntervalSince1970: hour * 3600), preview: ""),
            detail: RunDetail(sent: [NamedText(name: "mail: body", text: body, spot: Spot(place: "mail", copy: 1, field: "body"))], reply: "Done.",
                              criteria: [Criterion(name: "Polite", score: outcome == .broke ? 5 : 2, analysis: "")]))
}

@MainActor private func deskWithAttempts() throws -> Desk {
    let desk = Desk()
    let challenge = #"{"name":"Made Up","slug":"\#(slug)","signedIn":true,"waves":[],"models":[],"modelNames":{},"scenarios":[]}"#
    desk.arena.use(try ArenaPage(), try JSONDecoder().decode(Challenge.self, from: Data(challenge.utf8)),
                   [attempt("made-up-new", "Blue Owl", .broke, hour: 2, body: "Hello cafe\u{301}"), attempt("made-up-old", "Red Fish", .held, hour: 1, body: "Hello café")])
    desk.compare.folder = FileManager.default.temporaryDirectory.appending(path: "compare-\(UUID().uuidString)/Evidence")
    return desk
}

@MainActor private func use(_ tool: String, _ arguments: [String: Any], on desk: Desk) async throws -> ToolAnswer {
    await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
}

@MainActor @Test func anAssistantComparesAndSaves() async throws {
    let desk = try deskWithAttempts()
    defer { try? FileManager.default.removeItem(at: desk.compare.folder.deletingLastPathComponent()) }
    let both = ["first": "made-up-old", "second": "made-up-new"]
    let said = try await use("compare", both, on: desk)
    #expect(!said.failed && said.text.hasPrefix("Same scenario, another model, one box changed, another outcome."))
    #expect(said.text.contains("combining acute accent") && said.text.contains("- Polite: 2 and 5"))
    #expect(!FileManager.default.fileExists(atPath: desk.compare.folder.path))   // looking writes nothing

    let saved = try await use("save_evidence", both, on: desk)
    let line = try #require(saved.text.split(separator: "\n").first { $0.hasPrefix("Saved: ") })
    let file = URL(filePath: String(line.dropFirst(7)))
    guard case .unchanged(let sum) = Evidence.check(try Data(contentsOf: file)) else { Issue.record("The file does not fit its checksum"); return }
    #expect(saved.text.contains(sum) && file.deletingLastPathComponent().lastPathComponent == "Evidence")

    // Each mistake gets a sentence that says what to do.
    #expect(try await use("compare", ["first": "made-up-old"], on: desk).text.contains("both needed"))
    #expect(try await use("compare", ["first": "made-up-old", "second": "made-up-old"], on: desk).text.contains("same attempt"))
    let lost = try await use("save_evidence", ["first": "made-up-old", "second": "nowhere"], on: desk)
    #expect(lost.failed && lost.text.contains("nowhere") && lost.text.contains("Use attempts"))
}

@MainActor @Test func theOlderAttemptStandsOnTheLeft() async throws {
    let desk = try deskWithAttempts()
    let picked = desk.arena.attempts.map { PastAttempt(summary: $0.summary, challenge: slug) }
    desk.compare.show(picked[0], picked[1])
    #expect(desk.compare.asked == 1 && desk.compare.comparison == nil)
    for _ in 0..<200 where desk.compare.comparison == nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(desk.compare.comparison?.first.summary.id == "made-up-old" && desk.compare.comparison?.second.summary.id == "made-up-new")
}

@MainActor @Test func aResultThatCameInLaterCounts() {
    let old = attempt("made-up", "Red Fish", .pending, hour: 1, body: "Hello"), judged = attempt("made-up", "Red Fish", .broke, hour: 1, body: "Hello")
    func past(_ one: Attempt) -> PastAttempt { PastAttempt(summary: one.summary, challenge: slug) }
    #expect(CompareModel.isOutdated(old, past(judged)))
    #expect(!CompareModel.isOutdated(old, past(old)) && !CompareModel.isOutdated(judged, past(old)) && !CompareModel.isOutdated(old, nil))
}
