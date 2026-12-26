// Author: Claude Opus 5.6 (Low, later Max and High, then Low); Tone, the assistants' connection, the Library and the Compare window wired in by Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: App entry: one window with every screen in the sidebar, the Compare and Settings windows, and the menu commands.
// SRP/DRY check: Pass - wiring only; each screen lives in its own file, and what they share is Desk.
import AppKit
import SwanCore
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case arena = "Arena", dossier = "Dossier", library = "Library", transform = "Transform", mix = "Mix", tone = "Tone", scripts = "Scripts", tape = "Tape", tags = "Tags", chat = "Chat", models = "Models", results = "Results", notes = "Notes"
    var id: Self { self }
    /// Emoji name things, such as screens. The Mac's own symbols stay on buttons that do something.
    var emoji: String {
        switch self {
        case .arena: "🦢"
        case .dossier: "🗂️"
        case .library: "📖"
        case .transform: "🪄"
        case .mix: "🎚️"
        case .tone: "👩🏿‍🎤"
        case .scripts: "🌍"
        case .tape: "📼"
        case .tags: "🏷️"
        case .chat: "💬"
        case .models: "🧠"
        case .results: "🏆"
        case .notes: "📝"
        }
    }
    /// Command-1 to Command-9 in sidebar order. Mix, Dossier, Tone and Library came later and have Command-0,
    /// Command-D, Command-T and Command-B, so the others keep their number.
    var shortcut: KeyEquivalent {
        if self == .dossier { return "d" }
        if self == .tone { return "t" }
        if self == .library { return "b" }
        let numbered = Self.allCases.filter { ![.mix, .dossier, .tone, .library].contains($0) }
        return numbered.firstIndex(of: self).map { KeyEquivalent(Character("\($0 + 1)")) } ?? "0"
    }
}

@main
enum Start {
    @MainActor static func main() {
        // An assistant such as Claude Code starts the program this way: no window, only its questions to the open app.
        if CommandLine.arguments.contains("--assistant") {
            AssistantHelper.run(version: AssistantDesk.version)
            return
        }
        // scripts/picture.sh asks for a picture of one screen instead of the app.
        if let at = CommandLine.arguments.firstIndex(of: "--picture") {
            Picture.take(Array(CommandLine.arguments.dropFirst(at + 1).prefix(5)))
        } else {
            SwanSingerApp.main()
        }
    }
}

struct SwanSingerApp: App {
    @State private var desk = Desk()
    @Environment(\.scenePhase) private var phase
    static let mainWindow = "main"

    var body: some Scene {
        Window("Swan Singer", id: Self.mainWindow) {
            MainWindow(desk: desk)
                .frame(minWidth: 960, minHeight: 560)
                // Catches words typed in the half second before Quit.
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in desk.save() }
        }
        .defaultSize(width: 1320, height: 820)
        .onChange(of: phase) { _, now in if now != .active { desk.notes.save() } }
        .commands {
            CommandGroup(before: .sidebar) {
                ForEach(Section.allCases) { item in
                    Button(item.rawValue) { desk.screen = item }.keyboardShortcut(item.shortcut)
                }
                Divider()
            }
            PastCommands(desk: desk)
            CompareCommands()
            ArenaCommands(desk: desk)
            TransformCommands(desk: desk)
            CommandGroup(replacing: .help) {
                SettingsLink { Text("Set Up Swan Singer…") }
                Link("Swan Singer Guide", destination: URL(string: "https://github.com/Autoresearch-Arena/swan-singer#readme")!)
            }
        }
        // Opened by picking two attempts, never by itself when the app starts.
        Window("Compare", id: CompareView.window) { CompareView(model: desk.compare).environment(desk).tint(Palette.control).frame(minWidth: 420, minHeight: 320) }
            .defaultSize(width: 1000, height: 720)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .commandsRemoved()
        Settings { SetupView(desk: desk) }
    }
}

/// Starts the app, and shows a new person the Settings window once.
private struct MainWindow: View {
    let desk: Desk
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        RootView(desk: desk).task {
            desk.start()
            if !desk.setupShown, desk.roles.nonePicked { openSettings() }
        }
        .onChange(of: desk.compare.asked) { openWindow(id: CompareView.window) }
    }
}

struct RootView: View {
    @Bindable var desk: Desk

    var body: some View {
        NavigationSplitView {
            List(selection: $desk.selection) {
                ForEach(Section.allCases) { item in
                    Label { Text(item.rawValue) } icon: { Text(item.emoji).accessibilityHidden(true) }.tag(SidebarItem.screen(item))
                }
                ChatRows(chat: desk.chat)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { ModelCard() }
            .navigationSplitViewColumnWidth(min: 124, ideal: 140, max: 220)
        } detail: {
            Group {
                switch desk.screen {
                case .arena: ArenaView(model: desk.arena)
                case .dossier: DossierView(model: desk.dossier)
                case .library: LibraryView(model: desk.library)
                case .transform: TransformView(model: desk.transform)
                case .mix: MixView(model: desk.mix)
                case .tone: ToneView(model: desk.tone)
                case .scripts: ScriptsView(model: desk.scripts)
                case .tape: TapeView(model: desk.tape)
                case .tags: TagsView(model: desk.tags)
                case .chat: ChatView(model: desk.chat)
                case .models: ModelsView(model: desk.models)
                case .results: ResultsView(model: desk.results)
                case .notes: NotesView(model: desk.notes)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { StuckBar(desk: desk) }
        }
        .tint(Palette.control)
        .environment(desk)
        .background(WindowReader { desk.markers.watch($0) })
        // Every challenge the Arena page reads adds its worlds to the dossier, whichever screen is showing.
        .onChange(of: desk.arena.challenge?.scenarios, initial: true) { if let challenge = desk.arena.challenge { desk.dossier.learn(challenge) } }
    }
}

enum Clipboard {
    @MainActor static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
