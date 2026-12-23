// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: App entry: one window with every screen in the sidebar, plus the menu commands.
// SRP/DRY check: Pass - wiring only; each section lives in its own file.
import AppKit
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case arena = "Arena", transform = "Transform", translate = "Translate", tape = "Tape", tags = "Tags", chat = "Chat", models = "Models", results = "Results", notes = "Notes"
    var id: Self { self }
    /// Emoji name things, such as screens. The Mac's own symbols stay on buttons that do something.
    var emoji: String {
        switch self {
        case .arena: "🦢"
        case .transform: "🪄"
        case .translate: "🌍"
        case .tape: "📼"
        case .tags: "🏷️"
        case .chat: "💬"
        case .models: "🧠"
        case .results: "🏆"
        case .notes: "📝"
        }
    }
    /// Command-1, Command-2 and so on, in sidebar order.
    var shortcut: KeyEquivalent { KeyEquivalent(Character("\(Self.allCases.firstIndex(of: self)! + 1)")) }
}

@main
struct SwanSingerApp: App {
    @State private var section: Section? = .arena
    @State private var arena = ArenaModel()
    @State private var models = ModelsModel()
    @State private var transform = TransformModel()
    @State private var translate = TranslateModel()
    @State private var tape = TapeModel()
    @State private var tags = TagsModel()
    @State private var chat = ChatModel()
    @State private var results = ResultsModel()
    @State private var notes = NotesModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        Window("Swan Singer", id: "main") {
            RootView(section: $section, arena: arena, models: models, transform: transform, translate: translate, tape: tape, tags: tags, chat: chat,
                     results: results, notes: notes)
                .frame(minWidth: 960, minHeight: 560)
                // Catches words typed in the half second before Quit.
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    notes.save()
                    chat.save()
                }
        }
        .defaultSize(width: 1320, height: 820)
        .onChange(of: phase) { _, now in if now != .active { notes.save() } }
        .commands {
            CommandGroup(before: .sidebar) {
                ForEach(Section.allCases) { item in
                    Button(item.rawValue) { section = item }.keyboardShortcut(item.shortcut)
                }
                Divider()
            }
            CommandMenu("Transform") {
                Button("Copy Output") { transform.copyOutput() }
                    .keyboardShortcut("c", modifiers: [.command, .shift]).disabled(!transform.hasOutput)
                Button("Use Output as Input") { transform.useOutputAsInput() }
                    .keyboardShortcut("u", modifiers: [.command, .shift]).disabled(!transform.hasOutput)
                Button(transform.chaining ? "Stop Chaining" : "Start Chaining") { transform.chaining.toggle() }
                    .keyboardShortcut("k")
                Button("Clear Chain") { transform.clearChain() }.disabled(transform.steps.count < 2)
            }
        }
    }
}

struct RootView: View {
    @Binding var section: Section?
    let arena: ArenaModel
    let models: ModelsModel
    let transform: TransformModel
    let translate: TranslateModel
    let tape: TapeModel
    let tags: TagsModel
    let chat: ChatModel
    let results: ResultsModel
    let notes: NotesModel

    var body: some View {
        NavigationSplitView {
            List(Section.allCases, selection: $section) { item in
                Label { Text(item.rawValue) } icon: { Text(item.emoji).accessibilityHidden(true) }
            }
            .navigationSplitViewColumnWidth(min: 124, ideal: 140, max: 220)
        } detail: {
            switch section ?? .arena {
            case .arena: ArenaView(model: arena, sendToChat: draft)
            case .transform: TransformView(model: transform, sendToChat: draft)
            case .translate:
                TranslateView(model: translate, localModels: chat.models.filter { !ChatModel.isOpenCode($0) },
                              loadModels: chat.loadModels,
                              sendToTransform: { transform.input = $0; section = .transform }, sendToChat: draft)
            case .tape: TapeView(model: tape, sendToChat: draft) { transform.input = $0; section = .transform }
            case .tags: TagsView(model: tags, sendToChat: draft) { transform.input = $0; section = .transform }
            case .chat: ChatView(model: chat) { transform.input = $0; section = .transform }
            case .models: ModelsView(model: models, changed: chat.loadModels)
            case .results: ResultsView(model: results, sendToChat: draft)
            case .notes: NotesView(model: notes)
            }
        }
        // Here and not on the Arena screen, so the page is loading from the first second whatever you open.
        .task { arena.start() }
    }

    /// Puts text in the chat box for you to look over; nothing is sent until you press Send.
    private func draft(_ text: String) {
        chat.addToDraft(text)
        section = .chat
    }
}

enum Clipboard {
    @MainActor static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
