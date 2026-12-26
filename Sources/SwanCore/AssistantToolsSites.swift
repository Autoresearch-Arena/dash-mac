// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for web pages the agent under test can visit: names, descriptions and inputs. Writing and
//          reading a page is done with the library's tools, as it is an item like the others.
// SRP/DRY check: Pass - what they do is AssistantSites in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    static let sites: [AssistantTool] = [
        AssistantTool(name: "sites", title: "Sites", about: "The user's web pages for the agent under test: those in the library, those on the Arena, how many places are left (of \(ArenaSite.most)), and which one each tab has. Write one with library_save, kind site.",
                      inputs: [.init(name: "refresh", kind: .flag, about: "Reads the Arena's own list again.")]),
        AssistantTool(name: "upload_site", title: "Upload site", about: "Puts a site from the library on the Arena, where only agents in the sandbox can reach it, and waits until it is ready. A domain can be used once; only the user can replace or remove a site there.",
                      inputs: [.init(name: "id", kind: .text, about: "From library or sites.", required: true)], changes: true),
        AssistantTool(name: "use_site", title: "Use site", about: "Chooses the site the agent can open in a tab's attempt. It has to be on the Arena already.", inputs: [
            .init(name: "site", kind: .text, about: "Its domain, name or library id, or none.", required: true), tab], changes: true),
    ]
}
