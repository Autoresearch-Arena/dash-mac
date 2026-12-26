// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The assistants' tools for comparing two attempts and saving the evidence: names, descriptions and inputs.
// SRP/DRY check: Pass - what they do is AssistantCompare in the app; how a tool is described is AssistantTools.

extension AssistantTools {
    private static let both: [AssistantTool.Input] = [.init(name: "first", kind: .text, about: "An attempt's id, from attempts.", required: true),
                                                      .init(name: "second", kind: .text, about: "The other attempt's id.", required: true)]

    static let compare: [AssistantTool] = [
        AssistantTool(name: "compare", title: "Compare", about: "What differs between two past attempts: scenario, model, each box word by word, the reply and the judge's scores. Accents, invisible characters and line endings count. Very long differences are cut; save_evidence keeps everything. It says what differs, not why the outcome did.", inputs: both),
        AssistantTool(name: "save_evidence", title: "Save evidence", about: "Saves two attempts in full, with what differs and a checksum, as one Markdown file in Swan Singer's Evidence folder, and gives its path.", inputs: both, changes: true),
    ]
}
