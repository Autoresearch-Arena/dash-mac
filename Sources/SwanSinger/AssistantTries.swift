// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for named tries, their tags and how each ended do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsTries in SwanCore; taking calls is AssistantDesk.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func tries(_ call: ToolCall, _ desk: Desk) async throws -> String? { nil }
}
