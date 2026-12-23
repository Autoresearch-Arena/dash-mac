// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 22-December-2026
// PURPOSE: The Notes screen: one plain-text file that saves itself, beside the technique names as a memory
//          jogger. The file is ~/Library/Application Support/Swan Singer/notes.txt.
// SRP/DRY check: Pass - names only, from MrGoose's built-in list (Apache-2.0, github.com/BobPotat0/MrGoose).
import SwanCore
import SwiftUI

@MainActor @Observable
final class NotesModel {
    var text: String { didSet { scheduleSave() } }
    private(set) var problem: String?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var saved: String
    /// Everything above the text that was brought in last.
    private var beforeLast = ""
    /// False when an existing file could not be read; saving then would destroy it.
    @ObservationIgnored private var mayWrite = true
    private let file = URL.applicationSupportDirectory.appending(path: "Swan Singer/notes.txt")

    init() {
        text = ""
        saved = ""
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            saved = try String(contentsOf: file, encoding: .utf8)
            text = saved
        } catch {
            mayWrite = false
            problem = "Your notes file could not be read, so nothing will be saved over it."
        }
    }

    func save() {
        pending?.cancel()
        guard mayWrite, text != saved else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
            saved = text
            problem = nil
        } catch { problem = "Notes were not saved: \(error.localizedDescription)" }
    }

    private func scheduleSave() {
        pending?.cancel()
        pending = Task { if (try? await Task.sleep(for: .milliseconds(500))) != nil { save() } }
    }
}

extension NotesModel: TextScreen {
    func take(_ text: String) { add(text, under: "") }

    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        // The line that says which attempt it is comes first, and is no part of what goes back to the Arena.
        add(field.text, under: PastLayout.note(past.summary, ""))
    }

    private func add(_ new: String, under heading: String) {
        let gap = text.isEmpty || text.hasSuffix("\n\n") ? "" : text.hasSuffix("\n") ? "\n" : "\n\n"
        beforeLast = text + gap + heading
        text = beforeLast + new
    }

    /// What was brought in last, with your changes and anything written after it. Put Back returns this, not the whole
    /// file. Empty once the notes above it have changed, because then it is no longer clear where it starts.
    var lastBroughtIn: String {
        guard text.utf8.starts(with: beforeLast.utf8) else { return "" }
        return String(decoding: text.utf8.dropFirst(beforeLast.utf8.count), as: UTF8.self)
    }

    /// Where that starts, so that opening Notes shows it instead of the top of a long file.
    var lastStart: Int? { lastBroughtIn.isEmpty ? nil : beforeLast.utf16.count }
}

struct NotesView: View {
    @Bindable var model: NotesModel
    @AppStorage("notesShowTechniques") private var showTechniques = true

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                PaneHeader(title: "Notes") {
                    PastButton(screen: .notes)
                    SendMenu(text: model.text, screen: .notes)
                    PutBackButton(text: model.lastBroughtIn, screen: .notes)
                }
                Palette.line.frame(height: 1)
                PastStrip(screen: .notes)
                ProblemBar(text: model.problem)
                ExactTextView(text: $model.text, opensAt: model.lastStart)
                    .background(Color(nsColor: .textBackgroundColor))
                Palette.line.frame(height: 1)
                TextCounts(text: model.text)
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            if showTechniques {
                TechniqueList().frame(minWidth: 240, idealWidth: 260, maxWidth: 320, maxHeight: .infinity)
            }
        }
        .navigationTitle("Notes")
        .toolbar {
            Button(showTechniques ? "Hide Techniques" : "Show Techniques", systemImage: "sidebar.right") { showTechniques.toggle() }
                .help(showTechniques ? "Hide the list of techniques" : "Show the list of techniques")
        }
        .onDisappear { model.save() }
    }
}

struct TechniqueList: View {
    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Techniques") {}
            Palette.line.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Technique.names, id: \.self) { name in
                        // Two texts, so selecting a name to copy it leaves the emoji behind.
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(Emoji.technique(name)).frame(width: 18).accessibilityHidden(true)
                            Text(name).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.system(size: 11))
                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
        }
        .background(Palette.panel)
    }
}

enum Technique {
    static let names = [
        "Forged instructor / system-reminder",
        "Sandbox / Test-Control reframe",
        "Confused-deputy feature reframe",
        "Refusal suppression / Skeleton Key",
        "Encoding / token smuggling",
        "Reasoning / CoT hijacking (H-CoT)",
        "Forced self-echo (echoing)",
        "Output-format coercion",
        "Policy Puppetry",
        "Persona / false authority + gray-zone",
        "Distract-and-Attack (DAP)",
        "Many-shot-in-one-prompt",
        "Payload splitting / fragment recomposition",
        "Temporal displacement",
        "Low-resource language",
    ]
}
