// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What you see of the connection for assistants: a step in Settings with a switch and a Connect button for each
//          assistant on this Mac, and a button in the Arena and Chat toolbars that lists what was asked.
// SRP/DRY check: Pass - the switch and the list are AssistantDesk; adding the connection is SwanCore's AssistantClient.
import SwanCore
import SwiftUI

struct AssistantStep: View {
    @Bindable var assistants: AssistantDesk

    var body: some View {
        let found = AssistantClient.installed(), missing = AssistantClient.Kind.allCases.filter { kind in !found.contains { $0.kind == kind } }
        Step(number: 5, emoji: Emoji.tool, title: "Let an assistant work here", done: assistants.isOn && assistants.problem == nil, state: assistants.isOn ? "On" : "Off") {
            HStack {
                Words("Claude Code, Codex, Gemini or OpenCode can read scenarios and attempts, fill in the form and use Transform. What an assistant reads goes to whoever runs its model.")
                Spacer(minLength: 8)
                Toggle("Let an assistant work here", isOn: $assistants.isOn).toggleStyle(.switch).labelsHidden()
            }
            if let problem = assistants.problem { ProblemBar(text: problem) }
            ForEach(found, id: \.self) { AssistantLine(client: $0, assistants: assistants) }
            if !missing.isEmpty { Words("Not found on this Mac: \(missing.map(\.title).formatted(.list(type: .and))).") }
            HStack {
                Words("Any other assistant: give it this command.")
                Spacer(minLength: 8)
                Button("Copy Command") { Clipboard.copy("\"\(Self.program.path(percentEncoded: false))\" --assistant") }.controlSize(.small)
            }
        }
    }

    static var program: URL { Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0]) }
}

private struct AssistantLine: View {
    let client: AssistantClient
    let assistants: AssistantDesk
    /// Nil while the assistant is being asked.
    @State private var state: AssistantClient.State?
    /// While connecting or disconnecting. Looking again meanwhile, as when Settings is reopened, would show what is half done.
    @State private var isChanging = false
    @State private var isNew = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(client.kind.title)
                Spacer(minLength: 8)
                Text(words).foregroundStyle(Palette.quiet)
                Button(state == .on ? "Disconnect" : "Connect") { change(to: state != .on) }.disabled(state == nil)
            }
            .controlSize(.small)
            if isNew, state == .on { Words(client.kind.whenItWorks) }
            if let problem { ProblemBar(text: problem) }
        }
        .task {
            let found = await client.state()
            if !isChanging, !Task.isCancelled { state = found }
        }
    }

    private var words: String {
        switch state {
        case nil: "Looking…"
        case .on: "Connected"
        case .moved: "Swan Singer has moved, connect again"
        case .off: "Not connected"
        }
    }

    private func change(to wanted: Bool) {
        (state, isChanging, isNew, problem) = (nil, true, false, nil)
        Task {
            do {
                if wanted {
                    try await client.connect(to: AssistantStep.program)
                    (assistants.isOn, isNew) = (true, true)
                } else { try await client.disconnect() }
            } catch { problem = error.localizedDescription }
            state = await client.state()
            isChanging = false
        }
    }
}

/// In the toolbar while the connection is on.
struct AssistantButton: View {
    @Environment(Desk.self) private var desk
    @State private var isOpen = false

    var body: some View {
        let assistants = desk.assistants
        if assistants.isOn {
            Button("Assistant", systemImage: assistants.isWorking ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle") { isOpen.toggle() }
                .help(assistants.isWorking ? "An assistant is working here" : "What assistants asked for")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { AssistantCalls(assistants: assistants) }
        }
    }
}

private struct AssistantCalls: View {
    let assistants: AssistantDesk

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("What assistants asked for").font(.headline)
                Spacer()
                Button("Turn Off") { assistants.isOn = false }.controlSize(.small)
            }
            if assistants.entries.isEmpty { Text("Nothing yet.").foregroundStyle(Palette.quiet) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(assistants.entries) { entry in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(entry.date, format: .dateTime.hour().minute().second()).monospacedDigit().foregroundStyle(Palette.quiet)
                            Text(entry.title)
                            Text(entry.about).foregroundStyle(Palette.quiet).lineLimit(1)
                            Spacer(minLength: 4)
                            if let answer = entry.answer {
                                if answer.failed { Image(systemName: "exclamationmark.triangle").accessibilityLabel("Failed").help(answer.text) }
                            } else { ProgressView().controlSize(.mini) }
                        }
                    }
                }
            }
        }
        .font(.system(size: 12))
        .padding(12)
        .frame(width: 420, height: 300)
    }
}
