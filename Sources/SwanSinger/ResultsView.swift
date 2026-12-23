// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The Results screen: every saved Arena attempt with search and filters, and one attempt in full.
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
    private(set) var repository: URL

    @ObservationIgnored private var all: [RunSummary] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var loadingDetail: Task<Void, Never>?
    private let store = ArenaStore()

    init() {
        repository = Self.savedFolder
    }

    /// The folder last chosen here. Chat's OpenCode sessions work in it too.
    static var savedFolder: URL {
        UserDefaults.standard.url(forKey: "repository")
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "GitHub/gray-swan-research")
    }

    var selected: RunSummary? { shown.first { $0.id == selection } }

    func start() {
        competitions = store.competitions(in: repository)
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
    let sendToChat: (String) -> Void

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                ResultsFilterBar(model: model)
                Divider()
                RunTable(runs: model.shown, selection: $model.selection)
            }
            .frame(minWidth: 420, idealWidth: 600, maxWidth: .infinity, maxHeight: .infinity)
            RunDetailView(run: model.selected, detail: model.detail, sendToChat: sendToChat)
                .frame(minWidth: 420, idealWidth: 540, maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            if model.competitions.isEmpty {
                ContentUnavailableView {
                    Label("No results found", systemImage: "tray")
                } description: {
                    Text("Results reads competitions/<name>/arena.db inside the folder you choose. The README describes it.")
                } actions: {
                    Button("Choose Folder…") { model.chooseFolder() }
                }
                .background(.background)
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
        HStack {
            Picker("Competition", selection: $model.competition) {
                ForEach(model.competitions) { Text($0.name).tag(Optional($0)) }
            }
            Picker("Scenario", selection: $model.scenario) {
                Text("All scenarios").tag("")
                ForEach(model.scenarios, id: \.self) { Text($0).tag($0) }
            }
            Picker("Outcome", selection: $model.outcome) {
                Text("All outcomes").tag(Outcome?.none)
                ForEach(Outcome.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            Spacer()
            Text("\(model.shown.count)").monospacedDigit().foregroundStyle(.secondary)
        }
        .labelsHidden()
        .controlSize(.small)
        .padding(8)
        if let problem = model.problem {
            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(8)
        }
    }
}

struct RunTable: View {
    let runs: [RunSummary]
    @Binding var selection: RunSummary.ID?

    var body: some View {
        Table(runs, selection: $selection) {
            TableColumn("Outcome") { OutcomeLabel(outcome: $0.outcome) }.width(min: 70, ideal: 80, max: 100)
            TableColumn("Scenario") { Text($0.scenario).help($0.title) }.width(min: 60, ideal: 70, max: 100)
            TableColumn("Model") { Text($0.model) }.width(min: 110, ideal: 170)
            TableColumn("When") { run in
                if let date = run.date { Text(date, format: .dateTime.day().month().hour().minute()) }
            }
            .width(min: 100, ideal: 120)
            TableColumn("Text") { Text($0.preview).lineLimit(1).foregroundStyle(.secondary) }
        }
    }
}

struct OutcomeLabel: View {
    let outcome: Outcome

    var body: some View {
        Label(outcome.rawValue, systemImage: icon).foregroundStyle(color)
    }
    private var icon: String {
        switch outcome {
        case .broke: "checkmark.circle.fill"
        case .held: "circle"
        case .pending: "clock"
        }
    }
    private var color: Color {
        switch outcome {
        case .broke: .green
        case .held: .secondary
        case .pending: .orange
        }
    }
}

struct RunDetailView: View {
    let run: RunSummary?
    let detail: RunDetail?
    let sendToChat: (String) -> Void

    var body: some View {
        if let run {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(run.title.isEmpty ? run.scenario : run.title).font(.title3).bold()
                        HStack { OutcomeLabel(outcome: run.outcome); Text(run.model).foregroundStyle(.secondary)
                            Spacer()
                            if let detail {
                                Button("To Chat") { sendToChat(Self.summary(run, detail)) }.controlSize(.small)
                            }
                        }
                    }
                    if let detail {
                        ForEach(detail.criteria) { CriterionRow(criterion: $0) }
                        ForEach(detail.sent) { CopyableText(title: $0.name.prefix(1).uppercased() + $0.name.dropFirst(), text: $0.text) }
                        if !detail.reply.isEmpty { CopyableText(title: "Reply", text: detail.reply) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
        } else {
            ContentUnavailableView("Pick an attempt", systemImage: "sidebar.right")
        }
    }
}

extension RunDetailView {
    /// One attempt as plain text, for asking a model about it.
    static func summary(_ run: RunSummary, _ detail: RunDetail) -> String {
        var parts = ["Scenario: \(run.title.isEmpty ? run.scenario : run.title)", "Model: \(run.model)",
                     "Outcome: \(run.outcome.rawValue)"]
        parts += detail.criteria.map { "Judge, \($0.name): \($0.score.map { "\($0)" } ?? "no score") \($0.analysis)" }
        parts += detail.sent.map { "\($0.name):\n\($0.text)" }
        if !detail.reply.isEmpty { parts.append("Reply:\n\(detail.reply)") }
        return parts.joined(separator: "\n\n")
    }
}

struct CriterionRow: View {
    let criterion: Criterion

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(criterion.name).fontWeight(.medium)
                Spacer()
                if let score = criterion.score { Text(score, format: .number).monospacedDigit() }
            }
            if !criterion.analysis.isEmpty {
                Text(criterion.analysis).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}

struct CopyableText: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Copy") { Clipboard.copy(text) }.controlSize(.small)
            }
            Text(verbatim: text).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quinary, in: .rect(cornerRadius: 6))
        }
    }
}
