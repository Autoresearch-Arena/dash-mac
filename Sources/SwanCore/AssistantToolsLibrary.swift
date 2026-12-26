// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for the library of prompts, techniques, sources and notes on models: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantLibrary in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let library: [AssistantTool] = [
        AssistantTool(name: "library", title: "Search library", about: "The user's library: prompts worth keeping, techniques, sources (papers, links), notes on what each model does in each scenario, and web pages (sites) for the agent under test to visit. Short rows with ids for library_read, best match first.", inputs: [
            .init(name: "search", kind: .text, about: "Words that all have to be there, in any order. Left out: everything."),
            .init(name: "kind", kind: .text, about: "Only prompt, technique, source, model or site.")]),
        AssistantTool(name: "library_read", title: "Read from library", about: "One item in full. A long source comes in parts of \(LibraryStore.part) characters.", inputs: [
            .init(name: "id", kind: .text, about: "From library.", required: true),
            .init(name: "offset", kind: .number, about: "Characters of a source's text to skip, as the part before says.")]),
        AssistantTool(name: "library_save", title: "Save to library", about: "Adds an item, or with id changes one. What you leave out stays as it is. The user sees each change and can take it back.", inputs: [
            .init(name: "kind", kind: .text, about: "prompt, technique, source (a link), model (a note on one model in one scenario) or site (a web page for the agent). Needed without id."),
            .init(name: "id", kind: .text, about: "The item to change."),
            .init(name: "fields", kind: .texts, about: "prompt: title, folder (such as Mail/Short), notes. technique: name, about, when, example, needs_encoding. source: title, link, notes. model: challenge, scenario, model, filters, tools, called, result, notes. site: title, domain (one nobody owns, such as made-up-shop.com), notes."),
            .init(name: "boxes", kind: .texts, about: "For a prompt: box name, as form gives it, to exact text. \"Text\" is fine for one that belongs in no certain box. An empty text takes the box out. For a site: file name to its whole text, with the page in index.html; nothing loads from other hosts, so styles and scripts go in too."),
            .init(name: "follow_ups", kind: .list, about: "For a prompt: all messages to send afterwards, in order."),
            .init(name: "tags", kind: .list, about: "All its tags.")], changes: true),
        AssistantTool(name: "library_delete", title: "Delete from library", about: "Deletes one item. The user can take it back.",
                      inputs: [.init(name: "id", kind: .text, about: "From library.", required: true)], changes: true),
    ]
}
