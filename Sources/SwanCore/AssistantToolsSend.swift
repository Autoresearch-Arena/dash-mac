// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for setting a form up for several models and for sending it: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantSend in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let send: [AssistantTool] = [
        AssistantTool(name: "set_models", title: "Set models", about: "Sets a tab's form up for one model or for several at once, and says what sending will cost. Sends nothing.", inputs: [
            .init(name: "models", kind: .list, about: "Exact names, from challenge; or all, or unbroken for those not yet broken on this scenario.", required: true), tab], changes: true),
        AssistantTool(name: "send", title: "Send", about: "Sends the form of a tab once, as it is on the page, and spends energy. Use it only when the user asked for sending. Refuses while the Arena would refuse something or the app holds text that is not on the page. If it is not sure that the page took it, look at tabs and attempts; never just send again.",
                      inputs: [tab], changes: true),
    ]
}
