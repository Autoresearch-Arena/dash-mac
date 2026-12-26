// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The Settings window, which is also the walkthrough a new person sees once: sign in to the Arena, connect
//          models, pick who answers, and choose a folder of saved results. Every step is optional.
// SRP/DRY check: Pass - nothing is kept here. Servers are ModelsModel, the picks are ModelRoles and their menus
//          ModelCard, the folder is ResultsModel.
import AppKit
import SwanCore
import SwiftUI

struct SetupView: View {
    let desk: Desk
    @State private var height: CGFloat?

    var body: some View {
        // Leaves room for the title bar and a little air.
        let room = (NSScreen.main?.visibleFrame.height ?? 800) - 60
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                SetupTop()
                ArenaStep(desk: desk)
                ModelsStep(desk: desk)
                RolesStep(roles: desk.roles, models: desk.models)
                ResultsStep(results: desk.results)
                AssistantStep(assistants: desk.assistants)
                SetupFoot()
            }
            .font(.system(size: 12))
            .padding(12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // As tall as the steps, and the window grows along as machines are found. Only a small screen has to scroll.
        .fixedSize(horizontal: false, vertical: height == nil)
        .frame(width: 480, height: height.map { min($0, room) })
        .background(Palette.ground)
        .tint(Palette.control)
        .onAppear { desk.setupShown = true }
    }
}

private struct SetupTop: View {
    var body: some View {
        HStack(spacing: 10) {
            Text(Section.arena.emoji).font(.system(size: 40)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Set up Swan Singer").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Words("Five short steps, all optional. What you choose is kept in your own settings on this Mac, never in the app itself.")
            }
        }
        .padding(.horizontal, 4)
    }
}

/// A quiet sentence that takes as many lines as it needs.
struct Words: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
    }
}

struct Step<Content: View>: View {
    let number: Int
    let emoji, title: String
    var done = false
    var state = ""
    @ViewBuilder let content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("\(number)").monospacedDigit().foregroundStyle(Palette.quiet).accessibilityLabel("Step \(number)")
                    NameLabel(emoji: emoji, text: title).font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent).accessibilityLabel("Finished") }
                    Spacer(minLength: 8)
                    Text(state).foregroundStyle(Palette.quiet).lineLimit(1).truncationMode(.middle).help(state)
                }
                content
            }
        }
    }
}

/// Shows a screen in the main window, also when that was closed or minimised.
private struct ShowButton: View {
    let title: String
    let screen: Section
    let desk: Desk
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(title) {
            desk.screen = screen
            openWindow(id: SwanSingerApp.mainWindow)
            NSApp.windows.first { $0.identifier?.rawValue == SwanSingerApp.mainWindow && $0.isMiniaturized }?.deminiaturize(nil)
        }
    }
}

// MARK: The steps

private struct ArenaStep: View {
    let desk: Desk

    var body: some View {
        // Only what the page has already told the app. Nothing is asked for this.
        let signedIn = desk.arena.challenge?.signedIn
        Step(number: 1, emoji: Section.arena.emoji, title: "Sign in to the Arena", done: signedIn == true,
             state: signedIn.map { $0 ? "Signed in" : "Not signed in" } ?? "Shows once you open a challenge") {
            HStack {
                Words("Sign in on the Arena page in the main window, as you would in a browser. You stay signed in on this Mac.")
                Spacer(minLength: 8)
                ShowButton(title: "Show the Arena", screen: .arena, desk: desk)
            }
        }
    }
}

private struct ModelsStep: View {
    let desk: Desk
    @State private var looking = false

    var body: some View {
        let models = desk.models
        Step(number: 2, emoji: Section.models.emoji, title: "Connect your models", done: models.canPick) {
            Words("Chat, the model under the Arena's boxes and Translate use models on your own machines. LM Studio on this Mac is the easiest start.")
            VStack(alignment: .leading, spacing: 4) {
                if models.servers.isEmpty { Words("Checking…") }
                ForEach(models.servers.prefix(Self.most), id: \.url) { ServerLine(server: $0, models: models, start: start) }
                if models.servers.count > Self.most { Words("And \(models.servers.count - Self.most) more, on the Models screen.") }
            }
            if let problem = models.problem { ProblemBar(text: problem) }
            HStack {
                Button(looking ? "Looking…" : "Look Again", action: look).disabled(looking)
                ShowButton(title: "Add Another Machine…", screen: .models, desk: desk)
            }
            if Tailscale.isInstalled { Words("Your own Tailscale machines are looked at by themselves each time the app opens.") }
        }
        // The first look is the app's own, as it starts. This is for when the window is opened later.
        .task { if !models.servers.isEmpty { await models.refresh() } }
    }

    private static let most = 5

    private func look() {
        looking = true
        desk.models.clearProblem()
        Task { await desk.models.refresh(); await desk.chat.loadModels(); looking = false }
    }

    private func start() { Task { await desk.models.startStudio(); await desk.chat.loadModels() } }
}

private struct ServerLine: View {
    let server: LocalServer
    let models: ModelsModel
    let start: () -> Void

    var body: some View {
        let state = models.states[server.url] ?? .checking
        let offHere = state == .off && server.origin == .thisMac
        HStack(spacing: 8) {
            NameLabel(emoji: models.emoji(of: server), text: server.name).help(server.name)
            Spacer(minLength: 8)
            Text(offHere && !LMStudio.canStart ? "Not installed" : state.words(thisMac: server.origin == .thisMac))
                .foregroundStyle(Palette.quiet).fixedSize()
            if offHere {
                if LMStudio.canStart {
                    Button(models.starting ? "Starting…" : "Start Server", action: start).disabled(models.starting)
                } else {
                    Link("Get LM Studio", destination: URL(string: "https://lmstudio.ai")!)
                }
            }
        }
        .controlSize(.small)
        .frame(minHeight: 18)
    }
}

private extension ModelsModel.State {
    func words(thisMac: Bool) -> String {
        switch self {
        case .checking: "Checking…"
        case .off: thisMac ? "Off" : "Not answering"
        // The two answers a server gives when a key is missing or wrong, and a key that macOS kept back.
        case .refused(let reason): ["error 401", "error 403", "saved key"].contains(where: reason.contains) ? "Wants a key" : "Answers with an error"
        case .on(let rows): rows.isEmpty ? "No models" : rows.count == 1 ? "1 model" : "\(rows.count) models"
        }
    }
}

private struct RolesStep: View {
    let roles: ModelRoles
    let models: ModelsModel

    var body: some View {
        Step(number: 3, emoji: Emoji.main, title: "Pick who answers", done: !roles.line().isEmpty) {
            if roles.nonePicked, !models.canPick {
                Text("Nothing to pick yet. Step 2 comes first.")
            } else {
                Words("The fallback steps in when the main model does not answer.")
                RolePickers(roles: roles, models: models)
            }
        }
    }
}

private struct ResultsStep: View {
    let results: ResultsModel

    var body: some View {
        Step(number: 4, emoji: Section.results.emoji, title: "Your saved results", state: results.repository?.lastPathComponent ?? "None") {
            HStack {
                Words("Swan Singer keeps the attempts it reads from the Arena by itself. If you also save results yourself, choose that folder.")
                Spacer(minLength: 8)
                Button("Choose Folder…") { results.chooseFolder() }
            }
        }
    }
}

private struct SetupFoot: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Words("Your settings are a file in your own user folder. Anyone you give the app to starts with an empty one.")
            HStack {
                Button("Show Settings File", action: showFile)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 4)
    }

    /// macOS names the file after the app's bundle id, and a build that has none after the program.
    private func showFile() {
        let name = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        NSWorkspace.shared.activateFileViewerSelecting([.libraryDirectory.appending(path: "Preferences/\(name).plist")])
    }
}
