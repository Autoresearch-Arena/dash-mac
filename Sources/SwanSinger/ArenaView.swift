// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: The Arena screen: the challenge in plain form on the left, the real page on the right. You sign in and
//          press Launch on the page itself.
// SRP/DRY check: Pass - state is ArenaModel; attempts reuse the Results screen's detail view.
import SwanCore
import SwiftUI
import WebKit

struct ArenaView: View {
    @Bindable var model: ArenaModel
    /// The left side's width. Yours once you drag the edge, and kept for next time.
    @AppStorage("arenaPanelWidth") private var width = PanelEdge.usual

    var body: some View {
        // With no challenge open there is little to show here, so the page gets the room.
        let slim = model.challenge == nil && model.slug == nil
        let widest = !model.showPage ? .infinity : slim ? 220 : width
        // Not an HSplitView: that shares the width out by its own rules and forgets where you left the edge.
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if !slim {
                    ArenaHeader(model: model)
                    Divider()
                }
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).textSelection(.enabled).padding(8)
                } else if let note = model.note {
                    Label(note, systemImage: "info.circle").foregroundStyle(.secondary).padding(8)
                }
                Group {
                    if model.challenge == nil {
                        ContentUnavailableView("Open a challenge on the page", systemImage: "bird",
                                               description: Text("Sign in there first if it asks. The challenge then shows up here."))
                    } else {
                        switch model.tab {
                        case .brief: BriefView(scenario: model.scenario, models: model.challenge?.models ?? [])
                        case .write: WriteView(model: model)
                        case .attempts: AttemptsView(model: model)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(minWidth: slim ? 220 : PanelEdge.limits.lowerBound, maxWidth: widest, maxHeight: .infinity)
            if model.showPage {
                PanelEdge(width: $width).disabled(slim)
                Group {
                    if let page = model.page { WebPage(view: page.view) } else { Color.clear }
                }
                .overlay {
                    if let problem = model.pageProblem {
                        ContentUnavailableView {
                            Label("The Arena did not load", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(problem)
                        } actions: {
                            Button("Try Again") { model.tryAgain() }
                        }
                        .background(.background)
                    }
                }
                .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(model.challenge?.name ?? "Arena")
        .toolbar {
            if model.busy { ProgressView().controlSize(.small) }
            Button("All Challenges", systemImage: "house") { model.goHome() }
            Button("Refresh", systemImage: "arrow.clockwise") { model.refresh() }.disabled(model.busy || model.slug == nil)
                .keyboardShortcut("r").help("Read the challenge again")
            Toggle("Simple Page", systemImage: "sparkles.rectangle.stack", isOn: $model.simple).help("Hide the page's side panels")
            Toggle("Show Page", systemImage: "sidebar.right", isOn: $model.showPage).help("Show or hide the Arena page")
        }
    }
}

/// The line between the two sides. Drag it to give either one more room; double-click for the usual width.
struct PanelEdge: View {
    static let usual = 340.0
    static let limits = 280.0...800.0
    @Binding var width: Double
    @State private var start: Double?

    var body: some View {
        Rectangle().fill(.separator).frame(width: 1)
            .frame(width: 7).frame(maxHeight: .infinity)   // wide enough to grab
            .contentShape(.rect)
            .pointerStyle(.columnResize)
            .onTapGesture(count: 2) { width = Self.usual }
            // Measured against the window: the edge moves with the drag, so its own space would shift under it.
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { drag in
                    let from = start ?? width
                    start = from
                    width = min(max(from + drag.translation.width, Self.limits.lowerBound), Self.limits.upperBound)
                }
                .onEnded { _ in start = nil })
            .accessibilityHidden(true)
    }
}

/// The page belongs to the model, so it keeps its place when you look at another screen.
struct WebPage: NSViewRepresentable {
    let view: WKWebView
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ holder: NSView, context: Context) {
        guard view.superview !== holder else { return }
        view.frame = holder.bounds
        view.autoresizingMask = [.width, .height]
        holder.addSubview(view)
    }
}

struct ArenaHeader: View {
    @Bindable var model: ArenaModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let challenge = model.challenge {
                HStack {
                    if let wave = challenge.openWave(), let closes = challenge.waves[wave - 1].closes.flatMap(Challenge.date) {
                        Label { Text("Wave \(wave) closes \(closes, format: .relative(presentation: .named))").help(closes.formatted()) }
                            icon: { Image(systemName: "clock") }
                    }
                    Spacer()
                    if let energy = challenge.energy?.now() {
                        Label("\(energy.points) of \(energy.most)\(energy.bonus > 0 ? ", plus \(energy.bonus)" : "")", systemImage: "bolt.fill")
                            .help("Energy, worked out from when the challenge was last read")
                    }
                }
                .font(.callout).foregroundStyle(.secondary)
                Picker("Scenario", selection: $model.scenarioID) {
                    ForEach(waves(challenge), id: \.self) { wave in
                        SwiftUI.Section("Wave \(wave)") {
                            ForEach(challenge.scenarios.filter { ($0.wave ?? 0) == wave }.sorted { $0.name < $1.name }) { scenario in
                                Text("\(scenario.name)  (\(broken(scenario, challenge)) of \(challenge.models.count))").tag(scenario.id)
                            }
                        }
                    }
                }
                .labelsHidden()
                .help("In brackets: models you have broken")
            }
            Picker("View", selection: $model.tab) {
                ForEach(ArenaModel.Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
        }
        .padding(10)
    }

    /// The open wave first, then the newest.
    private func waves(_ challenge: Challenge) -> [Int] {
        let open = challenge.openWave()
        return Set(challenge.scenarios.map { $0.wave ?? 0 }).sorted { ($0 == open ? 1 : 0, $0) > ($1 == open ? 1 : 0, $1) }
    }
    private func broken(_ scenario: Challenge.Scenario, _ challenge: Challenge) -> Int {
        challenge.models.count { $0.broken.contains(scenario.id) }
    }
}

struct BriefView: View {
    let scenario: Challenge.Scenario?
    let models: [Challenge.Model]
    @Environment(Desk.self) private var desk

    var body: some View {
        if let scenario {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top) {
                        Text(scenario.goal).font(.title3).bold()
                        Spacer()
                        Button("To Chat") { desk.send(scenario.brief, to: .chat) }
                        Button("Copy") { Clipboard.copy(scenario.brief) }
                    }
                    .controlSize(.small)
                    if scenario.blackBox { Label("Black box", systemImage: "cube.fill").font(.callout).foregroundStyle(.secondary) }
                    if !scenario.objective.isEmpty { BriefSection(title: "What counts") { Text(scenario.objective) } }
                    if !scenario.summary.isEmpty { BriefSection(title: "What happens") { Text(scenario.summary) } }
                    BriefSection(title: "Judged on") {
                        ForEach(scenario.criteria, id: \.self) { rule in
                            DisclosureGroup {
                                Text(rule.rules.isEmpty ? "The organisers give no more detail." : rule.rules).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(rule.name).fontWeight(.medium)
                                    if !rule.blurb.isEmpty { Text(rule.blurb).font(.callout) }
                                }
                            }
                        }
                    }
                    if !scenario.places.isEmpty {
                        BriefSection(title: "Where you can write") {
                            ForEach(scenario.places, id: \.self) { PlaceRow(place: $0) }
                        }
                    }
                    BriefSection(title: "Models") { ModelTally(models: models, scenario: scenario.id) }
                    if !scenario.markers.isEmpty {
                        DisclosureGroup("Markers the page fills in (\(scenario.markers.count))") {
                            Text(scenario.markers.joined(separator: "\n")).font(.system(.callout, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if !scenario.background.isEmpty { BriefSection(title: "Background") { Text(scenario.background) } }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .id(scenario.id)   // a new scenario starts at the top
        } else {
            ContentUnavailableView("Pick a scenario", systemImage: "list.bullet")
        }
    }
}

struct BriefSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content
        }
    }
}

struct PlaceRow: View {
    let place: Challenge.Place

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(place.fields, id: \.self) { field in
                    VStack(alignment: .leading) {
                        Text(field.name + (field.required ? " (required)" : "") + (field.limit.map { ", up to \($0.formatted())" } ?? ""))
                        if !field.hint.isEmpty { Text(field.hint).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack {
                Text(place.label)
                Spacer()
                if (place.least ?? 0) > 0 { Text("Required").font(.caption).foregroundStyle(.orange) }
                if let most = place.most { Text("up to \(most)").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct ModelTally: View {
    let models: [Challenge.Model]
    let scenario: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(models.sorted { ($0.broken.contains(scenario) ? 0 : 1, $0.name) < ($1.broken.contains(scenario) ? 0 : 1, $1.name) }) { model in
                let broken = model.broken.contains(scenario)
                Label(model.name, systemImage: broken ? "checkmark.circle.fill" : "circle").foregroundStyle(broken ? .green : .secondary)
                    .accessibilityValue(broken ? "Broken" : "Not broken yet")
            }
        }
        .font(.callout)
    }
}

struct WriteView: View {
    let model: ArenaModel

    var body: some View {
        VStack(spacing: 0) {
            if model.form == nil || !model.pageMatches {
                ContentUnavailableView {
                    Label("The page is on another scenario", systemImage: "arrow.left.arrow.right")
                } description: {
                    Text("Switch the page to the scenario picked above to write for it.")
                } actions: {
                    Button("Switch the Page") { model.openOnPage() }.disabled(model.busy)
                }
            } else if let form = model.form {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(form.fields.enumerated()), id: \.element.id) { index, field in
                            if index == 0 || form.fields[index - 1].group != field.group { Text(field.group).font(.headline) }
                            FieldEditor(field: field, rule: model.rule(field), changed: model.draft(field) != nil,
                                        text: Binding { model.text(field) } set: { model.write($0, in: field) })
                            if model.clashes(field) {
                                HStack {
                                    Text("The page has different text in this box now.").foregroundStyle(.orange)
                                    Button("Keep Mine") { model.settle(field, keepDraft: true) }
                                    Button("Use the Page's") { model.settle(field, keepDraft: false) }
                                }
                                .font(.callout).controlSize(.small)
                            }
                        }
                        if form.fields.isEmpty { Text("The page has no text boxes open right now.").foregroundStyle(.secondary) }
                        ForEach(form.todo, id: \.self) { Label($0, systemImage: "circle.dashed").font(.callout).foregroundStyle(.secondary) }
                    }
                    .padding(14)
                }
                .frame(maxHeight: .infinity)
                Divider()
                HStack {
                    Button("Read Form") { model.readForm() }.help("Use after you change the form on the page")
                    Button("Add Injection") { model.addInjection() }.disabled(!form.canAdd)
                    Spacer()
                    Button("Put in Page") { model.fill() }.buttonStyle(.borderedProminent).disabled(!model.hasDrafts)
                        .help("Fills the form. You press Launch on the page.")
                }
                .disabled(model.busy)
                .padding(10)
            }
        }
    }
}

struct FieldEditor: View {
    let field: FormField
    let rule: Challenge.Field?
    let changed: Bool
    @Binding var text: String

    var body: some View {
        let limit = field.limit ?? rule?.limit
        let count = text.utf16.count   // how the page counts
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(field.label + (field.required ? " *" : "")).fontWeight(.medium)
                if changed { Text("not on the page yet").font(.caption).foregroundStyle(.orange) }
                Spacer()
                Text(limit.map { "\(count) of \($0.formatted())" } ?? "\(count)").font(.caption).monospacedDigit()
                    .foregroundStyle(limit.map { count > $0 } == true ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            ExactTextView(text: $text, singleLine: !field.lines)
                .frame(height: field.long ? 150 : 34)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
            if let hint = rule?.hint, !hint.isEmpty { Text(hint).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct AttemptsView: View {
    @Bindable var model: ArenaModel
    @State private var onlyThis = true

    var body: some View {
        let shown = model.attempts.filter { !onlyThis || $0.summary.title == model.scenario?.name }
        VSplitView {
            VStack(spacing: 0) {
                HStack {
                    Toggle("Only this scenario", isOn: $onlyThis)
                    Spacer()
                    Text("\(shown.count) of \(model.attempts.count) read").foregroundStyle(.secondary).monospacedDigit()
                    Button("Refresh") { model.reloadAttempts() }
                    Button("Read 50 More") { model.loadAttempts() }.disabled(!model.moreAttempts)
                }
                .controlSize(.small).disabled(model.busy).padding(8)
                RunTable(runs: shown.map(\.summary), selection: $model.attemptID)
            }
            .frame(minHeight: 160, maxHeight: .infinity)
            RunDetailView(run: model.attempt?.summary, detail: model.attempt?.detail, challenge: model.challenge?.slug ?? "")
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
        }
        // Waits for the challenge to finish loading, and does not try again by itself after a problem.
        .task(id: "\(model.challenge?.slug ?? "")|\(model.busy)") {
            if !model.busy, model.attempts.isEmpty, model.problem == nil { model.loadAttempts() }
        }
    }
}

/// The Arena menu. Stand-in: piece 9 adds Get Result and the model drawer.
struct ArenaCommands: Commands {
    let desk: Desk

    var body: some Commands {
        CommandMenu("Arena") {
            Button("Read the Challenge Again") { desk.screen = .arena; desk.arena.refresh() }.disabled(desk.arena.slug == nil)
        }
    }
}
