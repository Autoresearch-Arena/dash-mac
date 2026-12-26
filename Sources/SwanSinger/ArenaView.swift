// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 26-December-2026
// PURPOSE: The Arena screen: the challenge in plain form on the left, the real page on the right under its row of tabs, and
//          between them the board of markers when it is open. You sign in on the page itself.
// SRP/DRY check: Pass - state is ArenaModel; the Brief and Write tabs are ArenaBrief and ArenaWrite; attempts reuse the
//                Results screen's table and detail view.
import SwanCore
import SwiftUI
import WebKit

struct ArenaView: View {
    @Bindable var model: ArenaModel
    /// The left side's width. Yours once you drag the edge, and kept for next time.
    @AppStorage("arenaPanelWidth") private var width = PanelEdge.usual
    @Environment(Desk.self) private var desk

    var body: some View {
        // With no challenge open there is little to show here, so the page gets the room.
        let slim = model.challenge == nil && model.slug == nil
        let markers = !slim && desk.showsMarkers(on: .arena)
        let widest = !model.showPage ? .infinity : slim ? 220 : width
        // Not an HSplitView: that shares the width out by its own rules and forgets where you left the edge.
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                // With the page hidden there is nothing to put the tabs above but this side.
                if !model.showPage, desk.tabs.list.count > 1 { ArenaTabRow(tabs: desk.tabs) }
                if !slim {
                    ArenaHeader(model: model)
                    Divider()
                }
                ArenaNotices(model: model)
                Group {
                    if model.challenge == nil {
                        EmptyPane(emoji: Section.arena.emoji, title: "Open a challenge on the page",
                                  text: "Sign in there first if it asks. The challenge then shows up here.")
                    } else {
                        switch model.pane {
                        case .brief: BriefView(scenario: model.scenario, models: model.challenge?.models ?? [])
                        case .write: WriteView(model: model)
                        case .attempts: AttemptsView(model: model)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                // Another tab has boxes with the same names. Without this they would share a cursor and an Undo.
                .id(model.tab)
            }
            .frame(minWidth: slim ? 220 : PanelEdge.limits.lowerBound, maxWidth: widest, maxHeight: .infinity)
            if model.showPage {
                PanelEdge(width: $width).disabled(slim)
                if markers { MarkerColumn(screen: .arena, isBesidePage: true) }
                VStack(spacing: 0) {
                    ArenaTabRow(tabs: desk.tabs)
                    PagePane(model: desk.tabs.shown)
                }
                // With the board open as well, the page gives way first in a small window.
                .frame(minWidth: markers ? 200 : 380, maxWidth: .infinity, maxHeight: .infinity)
            } else if markers {
                MarkerColumn(screen: .arena, isBesidePage: false)
            }
        }
        .navigationTitle(model.challenge?.name ?? "Arena")
        .toolbar {
            if model.busy { ProgressView().controlSize(.small) }
            AssistantButton()
            Button("All Challenges", systemImage: "house") { model.goHome() }
            Button("Refresh", systemImage: "arrow.clockwise") { model.refresh() }.disabled(model.busy || model.slug == nil)
                .keyboardShortcut("r").help("Read the challenge again")
            MarkerToggle(screen: .arena)
            Toggle("Simple Page", systemImage: "sparkles.rectangle.stack", isOn: $model.simple).help("Hide the page's side panels")
            Toggle("Show Page", systemImage: "sidebar.right", isOn: $model.showPage).help("Show or hide the Arena page")
        }
    }
}

/// The Arena's own page. It belongs to the model and shows on one screen at a time, here or beside Chat. It is the front
/// tab's, except while a tab behind needs real clicks.
struct PagePane: View {
    let model: ArenaModel

    var body: some View {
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
        .id(model.tab)   // every tab has a web view of its own
    }
}

/// One at a time, the most pressing first, so what is below keeps its room in a small window.
struct ArenaNotices: View {
    let model: ArenaModel

    var body: some View {
        if let problem = model.problem {
            ProblemBar(text: problem).font(.callout)
        } else if let unfinished = model.unfinished {
            UnfinishedBar(model: model, unfinished: unfinished).font(.callout)
        } else if let note = model.note {
            Label(note, systemImage: "info.circle").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                .font(.callout).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 6)
        }
    }
}

/// Every scenario, the open wave first, with how many models you have broken.
struct ScenarioChoices: View {
    let challenge: Challenge

    var body: some View {
        let open = challenge.openWave()
        let waves = Set(challenge.scenarios.map { $0.wave ?? 0 }).sorted { ($0 == open ? 1 : 0, $0) > ($1 == open ? 1 : 0, $1) }
        ForEach(waves, id: \.self) { wave in
            SwiftUI.Section("Wave \(wave)") {
                ForEach(challenge.scenarios.filter { ($0.wave ?? 0) == wave }.sorted { $0.name < $1.name }) { scenario in
                    Text("\(scenario.name)  (\(challenge.models.count { $0.broken.contains(scenario.id) }) of \(challenge.models.count))").tag(scenario.id)
                }
            }
        }
    }
}

/// Says what kept a past attempt from being wholly back under Write, and carries on when you press.
struct UnfinishedBar: View {
    let model: ArenaModel
    let unfinished: Unfinished

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProblemBar(text: unfinished.reason)
            HStack(spacing: 6) {
                Button("Use Again") { model.carryOn(unfinished) }.disabled(model.busy).help("Carry on with what is left of this attempt")
                if !unfinished.texts.isEmpty {
                    Button("Copy Missing Text") { Clipboard.copy(unfinished.texts.map { "\($0.name):\n\($0.text)" }.joined(separator: "\n\n")) }
                }
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark") { model.unfinished = nil }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.bottom, 8)
        }
    }
}

/// The line between the two sides. Drag it to give either one more room; double-click for the usual width.
struct PanelEdge: View {
    static let usual = 340.0
    var usual = PanelEdge.usual
    static let limits = 280.0...800.0
    var limits = PanelEdge.limits
    @Binding var width: Double
    @State private var start: Double?

    var body: some View {
        Rectangle().fill(.separator).frame(width: 1)
            .frame(width: 7).frame(maxHeight: .infinity)   // wide enough to grab
            .contentShape(.rect)
            .pointerStyle(.columnResize)
            .onTapGesture(count: 2) { width = usual }
            // Measured against the window: the edge moves with the drag, so its own space would shift under it.
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { drag in
                    let from = start ?? width
                    start = from
                    width = min(max(from + drag.translation.width, limits.lowerBound), limits.upperBound)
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
        holder.subviews.forEach { $0.removeFromSuperview() }
        view.frame = holder.bounds
        view.autoresizingMask = [.width, .height]
        holder.addSubview(view)
    }
}

struct ArenaHeader: View {
    @Bindable var model: ArenaModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let challenge = model.challenge {
                HStack {
                    if let wave = challenge.openWave(), let closes = challenge.waves[wave - 1].closes.flatMap(Challenge.date) {
                        HStack(spacing: 4) {
                            Text(Emoji.wave).accessibilityHidden(true)
                            Text("Wave \(wave) closes \(closes, format: .relative(presentation: .named))").lineLimit(1)
                        }
                        .help(closes.formatted())
                    }
                    Spacer()
                    if let energy = challenge.energy?.now() {
                        NameLabel(emoji: Emoji.energy, text: "\(energy.points) of \(energy.most)\(energy.bonus > 0 ? ", plus \(energy.bonus)" : "")")
                            .help("Energy, worked out from when the challenge was last read")
                    }
                }
                .font(.callout).foregroundStyle(Palette.quiet)
                // Through pick, so the page switches with it.
                Picker("Scenario", selection: Binding(get: { model.scenarioID }, set: { model.pick($0) })) {
                    ScenarioChoices(challenge: challenge)
                }
                .labelsHidden()
                .help("In brackets: models you have broken")
            }
            HStack(spacing: 6) {
                Picker("View", selection: $model.pane) {
                    ForEach(ArenaModel.Tab.allCases, id: \.self) { Text("\($0.emoji) \($0.rawValue)").tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                // In a narrow panel the symbol alone, so the tabs keep their names.
                ViewThatFits(in: .horizontal) {
                    Button("Get Result") { model.getResult() }.fixedSize()
                    Button("Get Result", systemImage: "tray.and.arrow.down") { model.getResult() }.labelStyle(.iconOnly)
                }
                .disabled(model.busy || model.challenge == nil)
                .help("Read your newest attempts once and show the latest at this scenario (Shift-Command-R)")
            }
            .controlSize(.small)
        }
        .padding(8)
    }
}

struct AttemptsView: View {
    @Bindable var model: ArenaModel
    @State private var onlyThis = true
    @Environment(Desk.self) private var desk

    var body: some View {
        let (shown, together) = ArenaModel.grouped(model.attempts.filter { !onlyThis || $0.summary.title == model.scenario?.name })
        VSplitView {
            VStack(spacing: 0) {
                HStack {
                    Toggle("Only this scenario", isOn: $onlyThis)
                    Spacer()
                    Text("\(shown.count) of \(model.attempts.count) read").foregroundStyle(Palette.quiet).monospacedDigit().lineLimit(1)
                    Button("Read 50 More") { model.loadAttempts() }.disabled(!model.moreAttempts).help("Read the next 50 older attempts")
                }
                .controlSize(.small).disabled(model.busy).padding(8)
                if shown.isEmpty, !model.busy {
                    EmptyPane(emoji: Emoji.attempts, title: "No attempts to show",
                              text: "They are read once when you open a challenge signed in. Get Result reads the newest again.")
                } else {
                    RunTable(runs: shown.map(\.summary), selection: $model.attemptID, challenge: model.challenge?.slug ?? "", together: together)
                }
            }
            .frame(minHeight: 160, maxHeight: .infinity)
            RunDetailView(run: model.attempt?.summary, detail: model.attempt?.detail, challenge: model.challenge?.slug ?? "")
                .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
        }
    }
}

/// The Arena menu. Everything here reads or shows, except Send.
struct ArenaCommands: Commands {
    let desk: Desk

    var body: some Commands {
        CommandMenu("Arena") {
            Button("Read the Challenge Again") { desk.screen = .arena; desk.arena.refresh() }.disabled(desk.arena.slug == nil)
            Button("Get Result") { desk.screen = .arena; desk.arena.getResult() }
                .keyboardShortcut("r", modifiers: [.command, .shift]).disabled(desk.arena.challenge == nil || desk.arena.busy)
            Button("Send") { desk.screen = .arena; desk.arena.pane = .write; desk.send(from: desk.arena) }
                .disabled(desk.arena.busy || !desk.arena.pageMatches || desk.arena.glance?.send == nil)
            Divider()
            Button("Ask a Model") {
                desk.arena.toggleDrawer(visible: desk.screen == .arena)
                desk.screen = .arena
            }
            .keyboardShortcut("j").disabled(desk.arena.challenge == nil)
            Divider()
            TabCommands(desk: desk)
        }
    }
}
