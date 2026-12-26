// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for named tries, their tags and how each ended: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantTries in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let tries: [AssistantTool] = [
        AssistantTool(name: "tries", title: "Tries", about: "The user's named tries at the open challenge: what was tried and how it ended on each model. Look here before writing something new. Those that broke or partly worked come with their full text.", inputs: [
            .init(name: "id", kind: .text, about: "A try's code, such as AU-01, for every version and attempt of it."), .init(name: "scenario", kind: .text, about: "Only this scenario, by code or name."),
            .init(name: "outcome", kind: .text, about: "Only break, partial, wall or untested."), .init(name: "tag", kind: .text, about: "Only this tag.")]),
        AssistantTool(name: "name_try", title: "Name try", about: "Names what is in the form now, so its results can be told apart later. The same title or id again makes a new version if a text or the custom site changed. Do this after write, before the user sends.", inputs: [
            .init(name: "title", kind: .text, about: "A few words. Needed for a new try."), .init(name: "id", kind: .text, about: "The code of the try this is a changed version of."),
            .init(name: "technique", kind: .text, about: "Two letters, such as AU for authority. Use the ones tries lists where they fit."), .init(name: "tags", kind: .list, about: "Short tags. They replace the try's earlier ones."),
            .init(name: "idea", kind: .text, about: "Why it might work, in a sentence or two."), tab], changes: true),
        AssistantTool(name: "mark", title: "Mark outcome", about: "Writes down how a try ended when the user has said so. Never guess one: the Arena's own results arrive by themselves and stay beside the user's.", inputs: [
            .init(name: "id", kind: .text, about: "The try's code.", required: true), .init(name: "outcome", kind: .text, about: "What the user said: break, partial, wall or untested. clear takes the user's own outcome back.", required: true),
            .init(name: "models", kind: .list, about: "The models it is about. Can be left out when the try has a result on one model only, or on none and is meant for the one on the page.")], changes: true),
        AssistantTool(name: "put_back_try", title: "Put back try", about: "Puts a try's newest version in the form, on its own scenario, adds the surfaces it needs, and chooses the custom site it had, or none.",
                      inputs: [.init(name: "id", kind: .text, about: "The try's code.", required: true), tab], changes: true),
    ]
}
