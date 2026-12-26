// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for comparing two attempts and saving the evidence do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsCompare in SwanCore; taking calls is AssistantDesk;
//          finding and comparing the attempts is CompareModel.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func compare(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        guard ["compare", "save_evidence"].contains(call.tool) else { return nil }
        guard let first = call.text("first"), let second = call.text("second") else { throw EngineError(message: "first and second are both needed: the ids of two attempts, from attempts.") }
        guard first != second else { throw EngineError(message: "Both ids are the same attempt. Name two.") }
        let found = try await desk.compare.comparison(of: first, and: second)
        // Two long texts in full would be most of what an assistant can hold; the evidence has all of it.
        guard call.tool == "save_evidence" else { return found.text(longest: 4000, most: 24_000) }
        let (file, checksum) = try desk.compare.save(found)
        return "Saved: \(file.path(percentEncoded: false))\nSHA-256: \(checksum)\n\(found.headline)"
    }
}
