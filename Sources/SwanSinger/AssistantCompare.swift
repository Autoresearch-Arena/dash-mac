// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for comparing two attempts and saving the evidence do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsCompare in SwanCore; taking calls is AssistantDesk.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func compare(_ call: ToolCall, _ desk: Desk) async throws -> String? { nil }
}
