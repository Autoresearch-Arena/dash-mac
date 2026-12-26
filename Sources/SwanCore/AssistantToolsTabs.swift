// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for the tabs that hold one try each: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantTabs in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let tabs: [AssistantTool] = [
        AssistantTool(name: "tabs", title: "Tabs", about: "The open tabs, at most 8, each with a page and a form of its own: number, name, scenario, model, and whether it is empty, filled in, running or has a result."),
        AssistantTool(name: "new_tab", title: "New tab", about: "Opens another tab at the open challenge, behind the one the user is in. Use one for each try.", inputs: [
            .init(name: "scenario", kind: .text, about: "Its code or name. Left out: the one of the tab in front."), .init(name: "model", kind: .text, about: "The model's exact name, from challenge."),
            .init(name: "name", kind: .text, about: "A short name for the try.")], changes: true),
        AssistantTool(name: "copy_tab", title: "Copy tab", about: "Puts the same try in more tabs: scenario, models, custom site and the text of every box.", inputs: [
            tab, .init(name: "copies", kind: .number, about: "How many. Left out: 1.")], changes: true),
        AssistantTool(name: "show_tab", title: "Show tab", about: "Brings a tab to the front for the user. The other tools work in any tab without this.", inputs: [
            .init(name: "tab", kind: .text, about: "Its number or name.", required: true)], changes: true),
        AssistantTool(name: "close_tab", title: "Close tab", about: "Closes a tab. Refuses while it holds text that was not sent, or a run that is still going.", inputs: [
            .init(name: "tab", kind: .text, about: "Its number or name.", required: true),
            .init(name: "discard", kind: .flag, about: "True closes it all the same. Only when the user said so, or the text is your own.")], changes: true),
    ]
}
