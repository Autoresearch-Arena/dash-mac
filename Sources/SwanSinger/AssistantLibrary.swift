// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for the library of prompts, techniques, sources and notes on models do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsLibrary in SwanCore; taking calls is AssistantDesk.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func library(_ call: ToolCall, _ desk: Desk) async throws -> String? { nil }
}
