// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 26-December-2026
// PURPOSE: The Results screen: every saved Arena attempt with search and filters, and one attempt in full, with a way to compare two.
//          Reads the arena.db files a sync tool has saved (layout in the README), and reloads when the app comes forward.
// SRP/DRY check: Pass - reading is SwanCore's ArenaStore.
import AppKit
import SwanCore
import SwiftUI

@MainActor @Observable
final class ResultsModel {
    private(set) var competitions: [Competition] = []
    var competition: Competition? {
        didSet {
            guard competition != oldValue else { return }
            // Drop the old rows now, so they can never sit under the new name if the new file will not open.
            (all, scenarios, lastSaved, scenario) = ([], [], nil, "")
            reload()
        }
    }
    var scenario = "" { didSet { filter() } }
    var outcome: Outcome? { didSet { filter() } }
    var query = "" { didSet { filter() } }
    var selection: RunSummary.ID? { didSet { if selection != oldValue { detail = nil; loadDetail() } } }

    private(set) var shown: [RunSummary] = []
    private(set) var scenarios: [String] = []
    private(set) var detail: RunDetail?
    private(set) var problem: String?
    private(set) var lastSaved: Date?
    /// Nil until you choose a folder.
    private(set) var repository: URL?

    @ObservationIgnored private var all: [RunSummary] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var loadingDetail: Task<Void, Never>?
    private let store = ArenaStore()
    /// Told each time the saved results are looked at again, so the list of past submissions is read again too.
    @ObservationIgnored var refreshed: () -> Void = {}

    init() {
        repository = Self.savedFolder
    }

    /// The folder last chosen here, or nil when none was. Chat's OpenCode sessions work in it too.
    static var savedFolder: URL? { UserDefaults.standard.url(forKey: "repository") }

    var selected: RunSummary? { shown.first { $0.id == selection } }

    func start() {
        refreshed()
        competitions = repository.map(store.competitions) ?? []
        if let competition, competitions.contains(competition) { reload(); return }
        // Newest results first, so the wave being worked on opens by itself.
        competition = competitions.max { Self.changed($0.database) < Self.changed($1.database) }
        if competition == nil { all = []; filter() }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the folder that contains competitions/<name>/arena.db"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        repository = url
        UserDefaults.standard.set(url, forKey: "repository")
        start()
    }

    private func reload() {
        loading?.cancel()
        guard let competition else { return }
        let store = store
        loading = Task {
            do {
                let rows = try await Task.detached { try store.runs(in: competition.database) }.value
                try Task.checkCancellation()
                all = rows
                scenarios = Set(rows.map(\.scenario)).filter { !$0.isEmpty }.sorted()
                if !scenarios.contains(scenario) { scenario = "" }
                lastSaved = Self.changed(competition.database)
                problem = nil
                filter()
                if selection != nil { loadDetail() }
            } catch is CancellationError {
            } catch { problem = error.localizedDescription }
        }
    }

    private func filter() {
        shown = all.filter { run in
            (scenario.isEmpty || run.scenario == scenario) && (outcome == nil || run.outcome == outcome)
                && (query.isEmpty || [run.model, run.title, run.scenario, run.preview]
                    .contains { $0.localizedStandardContains(query) })
        }
        if let selection, !shown.contains(where: { $0.id == selection }) { self.selection = nil }
    }

    private func loadDetail() {
        // What is showing stays up while the same attempt is read again, so coming back keeps your place.
        loadingDetail?.cancel()
        guard let selection, let competition else { return }
        let store = store
        loadingDetail = Task {
            do {
                let found = try await Task.detached { try store.detail(of: selection, in: competition.database) }.value
                try Task.checkCancellation()
                detail = found
            } catch is CancellationError {
            } catch { problem = error.localizedDescription }
        }
    }

    /// The newest rows may still be in SQLite's side file, so take whichever changed last.
    private static func changed(_ file: URL) -> Date {
        [file.path, file.path + "-wal"].compactMap {
            (try? FileManager.default.attributesOfItem(atPath: $0))?[.modificationDate] as? Date
        }.max() ?? .distantPast
    }
}

struct ResultsView: View {
    @Bindable var model: ResultsModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                ResultsFilterBar(model: model)
                Palette.line.frame(height: 1)
                ProblemBar(text: model.problem)
                RunTable(runs: model.shown, selection: $model.selection, challenge: model.competition?.name ?? "")
            }
            .frame(minWidth: 400, idealWidth: 620, maxWidth: .infinity, maxHeight: .infinity)
            RunDetailView(run: model.selected, detail: model.detail, challenge: model.competition?.name ?? "")
                .frame(minWidth: 360, idealWidth: 540, maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            if model.competitions.isEmpty {
                VStack(spacing: 0) {
                    EmptyPane(emoji: Section.results.emoji, title: model.repository == nil ? "No folder chosen" : "No results in that folder",
                              text: "This screen is for results you save yourself. It reads competitions/<name>/arena.db inside the folder you choose; the README describes it. What you sent is under Past on every screen, without any folder.")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Choose Folder…") { model.chooseFolder() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.ground)
            }
        }
        .navigationTitle("Results")
        .navigationSubtitle(model.lastSaved.map { "Saved \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "")
        .searchable(text: $model.query, prompt: "Search model, scenario or text")
        .task { model.start() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.start()
        }
    }
}

struct ResultsFilterBar: View {
    @Bindable var model: ResultsModel

    var body: some View {
        HStack(spacing: 6) {
            Picker("Competition", selection: $model.competition) {
                ForEach(model.competitions) { Text($0.name).tag(Optional($0)) }
            }
            Picker("Scenario", selection: $model.scenario) {
                Text("All scenarios").tag("")
                ForEach(model.scenarios, id: \.self) { Text($0).tag($0) }
            }
            Picker("Outcome", selection: $model.outcome) {
                Text("All outcomes").tag(Outcome?.none)
                ForEach(Outcome.allCases, id: \.self) { Text("\(Emoji.outcome($0)) \($0.rawValue)").tag(Optional($0)) }
            }
            Spacer(minLength: 0)
            Text("\(model.shown.count)").monospacedDigit().foregroundStyle(Palette.quiet).fixedSize()
            Button("Choose Folder…", systemImage: "folder") { model.chooseFolder() }
                .labelStyle(.iconOnly).help("Choose the folder your saved results are in")
        }
        .labelsHidden()
        .controlSize(.small)
        .padding(.horizontal, 8)
        .frame(height: 28)
    }
}

/// Also the list under the Arena's Attempts.
struct RunTable: View {
    let runs: [RunSummary]
    @Binding var selection: RunSummary.ID?
    /// The challenge's short name.
    let challenge: String
    /// How many models an attempt was sent to at once, for those that were.
    var together: [RunSummary.ID: Int] = [:]
    /// More than one, picked with Command or Shift. The one in `selection` is among them and stays the one in full.
    @State private var several: Set<RunSummary.ID> = []

    private var picked: Binding<Set<RunSummary.ID>> {
        Binding {
            // Once another one is picked elsewhere, for example by Get Result, these no longer count.
            selection.map { several.contains($0) ? several : [$0] } ?? []
        } set: { new in
            several = new.count > 1 ? new : []
            if selection.map(new.contains) != true { selection = new.first }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            table
            let both = picked.wrappedValue
            if both.count == 2 { CompareBar(runs: runs.filter { both.contains($0.id) }, challenge: challenge) }
        }
    }

    private var table: some View {
        Table(runs, selection: picked) {
            TableColumn("Outcome") { OutcomeLabel(outcome: $0.outcome) }.width(min: 66, ideal: 72, max: 90)
            TableColumn("Scenario") { Text($0.scenario).help($0.title) }.width(min: 48, ideal: 54, max: 100)
            TableColumn("Model") { run in
                let count = together[run.id]
                Text("\(count == nil ? "" : "┃ ")\(run.model)").help(count.map { "\(run.model), sent to \($0) models at once" } ?? run.model)
            }
            .width(min: 90, ideal: 130)
            TableColumn("When") { run in
                if let date = run.date { Text(date, format: .attempt).monospacedDigit() }
            }
            .width(min: 84, ideal: 106)
            TableColumn("Text") { Text($0.preview).foregroundStyle(.secondary) }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .controlSize(.small)
        .environment(\.defaultMinListRowHeight, 20)
    }
}

struct OutcomeLabel: View {
    let outcome: Outcome

    var body: some View {
        NameLabel(emoji: Emoji.outcome(outcome), text: outcome.rawValue).foregroundStyle(color)
    }
    private var color: Color {
        switch outcome {
        case .broke: Palette.broke
        case .held: Palette.held
        case .pending: Palette.pending
        }
    }
}

/// One attempt in full. Also under the Arena's Attempts.
struct RunDetailView: View {
    let run: RunSummary?
    let detail: RunDetail?
    /// The challenge's short name.
    let challenge: String

    var body: some View {
        if let run {
            VStack(spacing: 0) {
                // Stays in place while the texts scroll, so Send To is always at hand.
                RunHeader(attempt: PastAttempt(summary: run, challenge: challenge), detail: detail)
                Palette.line.frame(height: 1)
                ScrollView {
                    if let detail { RunTexts(detail: detail) }
                }
                .id(run.id)   // another attempt starts at the top
            }
            .background(Palette.ground)
        } else {
            EmptyPane(emoji: Emoji.attempts, title: "Pick an attempt").background(Palette.ground)
        }
    }
}

private struct RunHeader: View {
    let attempt: PastAttempt
    let detail: RunDetail?

    var body: some View {
        let run = attempt.summary
        VStack(alignment: .leading, spacing: 3) {
            Text(run.title.isEmpty ? run.scenario : run.title).font(.headline).textSelection(.enabled)
            HStack(spacing: 8) {
                OutcomeLabel(outcome: run.outcome).fixedSize()
                Text(run.model).lineLimit(1).help(run.model)
                if let date = run.date { Text(date, format: .attempt).foregroundStyle(Palette.quiet).fixedSize() }
                Spacer(minLength: 4)
                CompareButton(attempt: attempt)
                PastSendMenu(attempt: attempt, detail: detail)
            }
            .font(.system(size: 11))
        }
        .padding(8)
    }
}

private struct RunTexts: View {
    let detail: RunDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !detail.criteria.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        NameLabel(emoji: Emoji.judged, text: "Judged on").fontWeight(.semibold)
                        ForEach(detail.criteria) { CriterionRow(criterion: $0) }
                    }
                }
            }
            // A conversation is shown in the order it was held, and not once more as separate texts.
            ForEach(PastLayout.fields(detail).filter { detail.turns == nil || $0.spot != nil }) { field in
                CopyableText(emoji: Emoji.sent, title: field.name.prefix(1).uppercased() + field.name.dropFirst(), detail: alsoIn(field), text: field.text)
            }
            if let turns = detail.turns {
                ForEach(Array(turns.enumerated()), id: \.offset) { _, turn in
                    CopyableText(emoji: turn.isYours ? Emoji.sent : Emoji.reply, title: turn.isYours ? "You" : "The agent", text: turn.text)
                }
            } else if !detail.reply.isEmpty { CopyableText(emoji: Emoji.reply, title: "Reply", text: detail.reply) }
        }
        .padding(8)
    }

    /// Names the boxes that held exactly the same text, which is shown once.
    private func alsoIn(_ field: NamedText) -> String {
        let twins = PastLayout.twins(of: field, in: detail).dropFirst()
        return twins.isEmpty ? "" : "also in " + twins.map { $0.field.replacing("_", with: " ") }.joined(separator: ", ")
    }
}

struct CriterionRow: View {
    let criterion: Criterion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(criterion.name).fontWeight(.medium)
                Spacer()
                if let score = criterion.score { Text(score, format: .number).monospacedDigit() }
            }
            if !criterion.analysis.isEmpty { Text(criterion.analysis).foregroundStyle(Palette.quiet) }
        }
        .font(.system(size: 11))
        .textSelection(.enabled)
    }
}

struct CopyableText: View {
    let emoji: String
    let title: String
    var detail = ""
    let text: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    NameLabel(emoji: emoji, text: title).fontWeight(.semibold).help(title)
                    if !detail.isEmpty { Text(detail).foregroundStyle(Palette.quiet).lineLimit(1) }
                    Spacer(minLength: 4)
                    Button("Copy") { Clipboard.copy(text) }.controlSize(.small)
                }
                Text(verbatim: text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
