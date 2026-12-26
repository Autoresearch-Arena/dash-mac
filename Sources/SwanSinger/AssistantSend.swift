// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What the assistants' tools for setting up several models and for sending do.
// SRP/DRY check: Pass - their names and inputs are AssistantToolsSend in SwanCore; taking calls is AssistantDesk; the work is
//          done by Sending, the same as for the buttons.
import SwanCore

extension AssistantDesk {
    /// Nil when the call is for another part of the app.
    func sending(_ call: ToolCall, _ desk: Desk) async throws -> String? {
        switch call.tool {
        case "set_models":
            let arena = try await tab(call, desk), challenge = try open(arena), scenario = try find(nil, arena)
            guard let wanted = call.list("models"), !wanted.isEmpty else { throw EngineError(message: "models is missing: exact names, or all, or unbroken.") }
            let names: [String]
            switch wanted.count == 1 ? wanted[0].lowercased() : "" {
            case "all": names = challenge.models.map(\.name)
            case "unbroken": names = challenge.models.filter { !$0.broken.contains(scenario.id) }.map(\.name)
            default: names = try wanted.map { name in
                guard let known = challenge.models.first(where: { $0.name.lowercased() == name.lowercased() }) else {
                    throw EngineError(message: "This challenge has no model called \(name). It has: \(challenge.models.map(\.name).joined(separator: ", ")).")
                }
                return known.name
            }
            }
            guard !names.isEmpty else { throw EngineError(message: "Every model is already broken on \(scenario.code). Name the models you want.") }
            // A name given twice would never add up to what the page counts.
            let once = names.enumerated().filter { names.firstIndex(of: $1) == $0 }.map(\.element)
            try await arena.inLine { try await arena.setModels(once) }
            await arena.lookNow()
            let cost = arena.glance?.send?.cost.map { " Sending costs \($0) energy." } ?? ""
            return "Tab \(number(of: arena, desk)) is set up for \(once.joined(separator: ", ")).\(cost) Nothing was sent."
        case "send":
            let arena = try await tab(call, desk)
            let said = try await arena.inLine { try await desk.sendNow(from: arena) }
            return "\(said) The answer takes a while; attempts with refresh shows it, and tabs says whether the run is still going."
        default: return nil
        }
    }
}
