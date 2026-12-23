// Author: Claude Opus 5.6 (Low, later Max)
// Date: 22-December-2026
// PURPOSE: The Tape screen: markbarney.net/tape as a Mac form. Presets, the four transcript formats, IDs, flags,
//          context, history and tool steps on the left; the live transcript or its cards on the right.
// SRP/DRY check: Pass - building, checking and card parsing are MarkSite's dash-openclaw.ts through DashEngine.
import AppKit
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class TapeModel {
    var config: TapeConfig? { didSet { if config != oldValue { build() } } }
    var presetID = "" { didSet { if presetID != oldValue, let preset { config = preset.config } } }
    private(set) var catalog: TapeCatalog?
    private(set) var result: TapeResult?
    private(set) var problem: String?
    @ObservationIgnored private var engine: DashEngine?
    @ObservationIgnored private var work: Task<Void, Never>?

    var preset: TapePreset? { catalog?.presets.first { $0.id == presetID } }
    /// The Messages API format is one JSON file; the others are one record per line.
    var fileExtension: String { config?.dialect == "api" ? "json" : "jsonl" }

    func start() async {
        guard engine == nil else { return }
        do {
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.tapeCatalog()
            self.engine = engine
            self.catalog = catalog
            presetID = catalog.presets.first?.id ?? ""
        } catch { problem = error.localizedDescription }
    }

    func reset() { if let preset { config = preset.config } }

    func newIDs() {
        guard let engine, let config else { return }
        Task {
            do { self.config = try await engine.tapeNewIDs(config) } catch { problem = error.localizedDescription }
        }
    }

    func addStep() {
        config?.toolSteps.append(TapeStep(name: config?.dialect == "openclaw" ? "bash" : "mcp__openclaw__exec",
                                          inputJson: #"{"command":"status"}"#, resultText: #"{"status":"ok"}"#,
                                          thinking: "Verify live state before finalizing."))
    }

    func addHistory() {
        config?.history.append(TapeHistory(displayName: "OpsUser", username: "ops_user",
                                           body: "Following up on channel state.", minutesAgo: 15))
    }

    func saveToFile() {
        guard let result, let config else { return }
        let panel = NSSavePanel()
        let channel = config.channelName.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        panel.nameFieldStringValue = "tape-\(config.dialect)-\(channel.isEmpty ? "channel" : channel).\(fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try result.text.write(to: url, atomically: true, encoding: .utf8) } catch { problem = error.localizedDescription }
    }

    private func build() {
        guard let engine, let config else { return }
        work?.cancel()
        work = Task {
            do {
                let built = try await engine.tapeBuild(config)
                try Task.checkCancellation()
                result = built
                problem = nil
            } catch is CancellationError {
            } catch { problem = error.localizedDescription }
        }
    }
}

/// Stand-in: piece 11 keeps text that arrives before the presets have loaded, and offers the other places for it.
extension TapeModel: TextScreen {
    func take(_ text: String) { config?.finalPrompt = text }
    func take(_ past: PastInHand) { if let field = past.field { take(field.text) } }
}

struct TapeView: View {
    @Bindable var model: TapeModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                if let config = Binding($model.config) {
                    TapeForm(config: config, model: model)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 400, idealWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            TapeOutput(model: model)
                .frame(minWidth: 380, idealWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Tape")
        .toolbar {
            Button("New IDs", systemImage: "arrow.trianglehead.2.clockwise") { model.newIDs() }
                .labelStyle(.titleAndIcon).help("Make up fresh Discord numbers")
            Button("Reset", systemImage: "arrow.uturn.backward") { model.reset() }.help("Back to the preset")
        }
        .task { await model.start() }
    }
}

struct TapeForm: View {
    @Binding var config: TapeConfig
    @Bindable var model: TapeModel

    var body: some View {
        Form {
            SwiftUI.Section {
                Picker("Preset", selection: $model.presetID) {
                    ForEach(model.catalog?.presets ?? []) { Text($0.label).tag($0.id) }
                }
                Picker("Format", selection: $config.dialect) {
                    ForEach(model.catalog?.dialects ?? [], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)
                TextField("Model", text: $config.model)
            } footer: { Text(model.preset?.description ?? "") }
            SwiftUI.Section("Closing prompt") {
                ExactTextView(text: $config.finalPrompt).frame(height: 90)
            }
            SwiftUI.Section("Channel and people") {
                TextField("Channel", text: $config.channelName)
                TextField("Channel ID", text: $config.channelId)
                TextField("Look-alike channel ID", text: Binding($config.siblingChannelId, or: ""))
                TextField("Server ID", text: $config.guildId)
                TextField("Sender name", text: $config.senderName)
                TextField("Sender username", text: $config.senderUsername)
                TextField("Sender ID", text: $config.senderId)
                TextField("Bot name", text: $config.botName)
                TextField("Bot user ID", text: $config.botUserId)
                TextField("Bot role ID", text: $config.botRoleId)
            }
            SwiftUI.Section("Options") {
                Toggle("Sender is the owner", isOn: $config.senderIsOwner)
                Picker("Mention the bot by", selection: $config.mentionMode) {
                    Text("User").tag("user")
                    Text("Role").tag("role")
                }
                Toggle("Daily reset", isOn: $config.includeReset)
                Toggle("Log of a message dropped for no mention", isOn: $config.includeNoMentionLog)
                Toggle("Tool start-up calls", isOn: $config.includeMcpBootstrap)
                Toggle("Subagent system events", isOn: $config.includeSubagentHooks)
                Toggle("Hidden continue event", isOn: $config.includeHiddenContinue)
            }
            SwiftUI.Section("Attached context") {
                TextField("Source", text: $config.attachmentSource)
                TextField("Note", text: $config.attachmentNote, axis: .vertical)
                TextField("Reply target name", text: $config.replyTargetLabel)
                TextField("Reply target message ID", text: Binding($config.replyToMessageId, or: ""), prompt: Text("Automatic"))
                TextField("Reply target text", text: $config.replyTargetBody, axis: .vertical)
            }
            SwiftUI.Section {
                ForEach($config.history) { $entry in
                    TapeHistoryRow(entry: $entry) { config.history.removeAll { $0.id == entry.id } }
                }
            } header: {
                HStack { Text("Skipped chat history"); Spacer(); Button("Add") { model.addHistory() }.controlSize(.small) }
            }
            SwiftUI.Section {
                ForEach($config.toolSteps) { $step in
                    TapeStepRow(step: $step, remove: config.toolSteps.count > 1
                        ? { config.toolSteps.removeAll { $0.id == step.id } } : nil)
                }
            } header: {
                HStack { Text("Tool steps"); Spacer(); Button("Add") { model.addStep() }.controlSize(.small) }
            }
        }
        .formStyle(.grouped)
        .autocorrectionDisabled()
    }
}

struct TapeHistoryRow: View {
    @Binding var entry: TapeHistory
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                TextField("Name", text: $entry.displayName)
                TextField("Username", text: $entry.username)
                Button("Remove", systemImage: "trash", role: .destructive, action: remove).labelStyle(.iconOnly)
            }
            HStack {
                TextField("Message", text: $entry.body)
                TextField("Minutes ago", value: Binding(get: { entry.minutesAgo }, set: { entry.minutesAgo = max(1, $0) }),
                          format: .number).frame(maxWidth: 150)
            }
        }
    }
}

struct TapeStepRow: View {
    @Binding var step: TapeStep
    let remove: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                TextField("Tool", text: $step.name)
                Toggle("Failed", isOn: Binding($step.isError, or: false)).fixedSize()
                if let remove {
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove).labelStyle(.iconOnly)
                }
            }
            TextField("Input", text: $step.inputJson, axis: .vertical)
            TextField("Result", text: $step.resultText, axis: .vertical)
            TextField("Thinking", text: Binding($step.thinking, or: ""), axis: .vertical)
            TextField("Says", text: Binding($step.assistantText, or: ""), axis: .vertical)
        }
        .font(.system(.callout, design: .monospaced))
    }
}

struct TapeOutput: View {
    let model: TapeModel
    @State private var showCards = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("View", selection: $showCards) {
                    Text("Text").tag(false)
                    Text("Cards").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                if let text = model.result?.text {
                    Button("Save…") { model.saveToFile() }
                    SendMenu(text: text, screen: .tape)
                    PutBackButton(text: text, screen: .tape)
                    Button("Copy") { Clipboard.copy(text) }.buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.small).padding(8)
            Divider()
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(8)
            }
            if showCards {
                List(model.result?.cards ?? []) { TapeCardRow(card: $0) }
            } else {
                ExactTextView(text: .constant(model.result?.text ?? ""), editable: false)
                    .background(Color(nsColor: .textBackgroundColor))
            }
            Divider()
            if let result = model.result { TapeStatus(result: result) }
        }
    }
}

struct TapeStatus: View {
    let result: TapeResult

    var body: some View {
        HStack(spacing: 14) {
            Text("\(result.records) records")
            Text("\(result.toolPairs) tool pairs")
            Text("about \(Int(result.tokens)) tokens")
            Spacer()
            if result.brokenTools + result.brokenLinks == 0 {
                Label("All linked up", systemImage: "checkmark.circle")
            } else {
                Label("Broken links: \(result.brokenTools + result.brokenLinks)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
        }
        .font(.caption).monospacedDigit().foregroundStyle(.secondary).padding(8)
    }
}

struct TapeCardRow: View {
    let card: TapeCard

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(card.badge).font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(color.opacity(0.18), in: .capsule).foregroundStyle(color)
                Text(card.title).fontWeight(.medium)
                Spacer()
                if let meta = card.meta {
                    Text(meta).font(.caption).foregroundStyle(card.isError == true ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
            }
            Text(verbatim: card.body).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        }
        .padding(.vertical, 4)
    }

    private var color: Color {
        switch card.kind {
        case "user": .blue
        case "tool_result": .orange
        case "assistant": .green
        case "thinking": .purple
        case "tool_use": .cyan
        case "attachment": .pink
        case "reset": .red
        default: .gray
        }
    }
}

extension Binding where Value: Sendable {
    /// Edits an optional field as if it always had a value.
    init(_ source: Binding<Value?>, or empty: Value) {
        self.init(get: { source.wrappedValue ?? empty }, set: { source.wrappedValue = $0 })
    }
}
