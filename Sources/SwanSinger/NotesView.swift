// Author: Claude Opus 5.6 (Low, later Max)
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

/// Stand-in: piece 11 decides how an entry looks.
extension NotesModel: TextScreen {
    func take(_ text: String) { self.text += (self.text.isEmpty ? "" : "\n\n") + text }
    func take(_ past: PastInHand) { if let field = past.field { take(PastLayout.note(past.summary, field.text)) } }
}

struct NotesView: View {
    @Bindable var model: NotesModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(8)
                }
                ExactTextView(text: $model.text)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            List(Technique.names, id: \.self) { Text($0).textSelection(.enabled) }
                .frame(minWidth: 220, idealWidth: 280, maxWidth: 380, maxHeight: .infinity)
        }
        .navigationTitle("Notes")
        .onDisappear { model.save() }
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
