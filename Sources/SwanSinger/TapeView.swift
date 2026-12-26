// Author: Claude Opus 5.6 (Low, later Max, High and Low)
// Date: 25-December-2026
// PURPOSE: The Tape screen: markbarney.net/tape as a Mac form. Presets, the four transcript formats, IDs, flags,
//          context, history and tool steps on the left; the live transcript or its cards on the right.
//          The examples are set in two worlds of your dossier once it has any.
// SRP/DRY check: Pass - building, checking and card parsing are MarkSite's dash-openclaw.ts through DashEngine; what a
//          world puts in an example is SwanCore's TapeWorld.
import AppKit
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class TapeModel {
    /// Where a text from another screen goes.
    enum Place: String, CaseIterable {
        case closing = "Closing Prompt", step = "New Tool Step's Result", message = "New Chat Message"
    }

    /// Built after every change. Comparing first would miss a change that only composes an accent differently.
    var config: TapeConfig? { didSet { build() } }
    var place: Place { didSet { UserDefaults.standard.set(place.rawValue, forKey: "tapePlace") } }
    /// The tool step or chat message that has just been added, so the form can show it.
    var arrived: UUID?
    /// The chosen example. Choosing another starts it afresh; the dossier only changes `picked`, so your text stays.
    var presetID: String {
        get { picked }
        set { if newValue != picked { picked = newValue; reset() } }
    }
    private var picked = ""
    private var worlds: [TapeWorld] = []
    /// An example you have changed, whose world is no longer offered.
    private var held: TapeExample?
    /// Your own names and numbers, which every example starts with.
    private(set) var kept = UserDefaults.standard.data(forKey: "tapeMine").flatMap { try? JSONDecoder().decode(TapeMine.self, from: $0) }
    private(set) var catalog: TapeCatalog?
    private(set) var result: TapeResult?
    private(set) var problem: String?
    /// Texts that came before the presets had loaded, each with the place chosen for it at the time.
    @ObservationIgnored private var waiting: [(text: String, place: Place)] = []
    /// What the last past submission put in the closing prompt.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private var engine: DashEngine?
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Every example, set in your worlds if the dossier has any.
    var examples: [TapeExample] { TapeExample.all(catalog?.presets ?? [], in: worlds) + (held.map { [$0] } ?? []) }
    var chosen: TapeExample? { examples.first { $0.id == picked } }
    /// The chosen example as it starts: with your own in it, if you keep any.
    private var example: TapeConfig? { chosen?.config(own: kept) }
    /// The Messages API format is one JSON file; the others are one record per line.
    var fileExtension: String { config?.dialect == "api" ? "json" : "jsonl" }

    init() { place = UserDefaults.standard.string(forKey: "tapePlace").flatMap(Place.init) ?? .closing }

    func start() async {
        guard engine == nil else { return }
        do {
            let engine = try await Task.detached { try DashEngine() }.value
            let catalog = try await engine.tapeCatalog()
            self.engine = engine
            self.catalog = catalog
            presetID = examples.first?.id ?? ""
            if config != nil {
                for item in waiting { put(item.text, in: item.place) }
                waiting = []
            }
        } catch { problem = error.localizedDescription }
    }

    /// The dossier changed. What you have not touched on the screen follows it.
    func know(_ dossier: [World]) {
        let found = TapeWorld.pick(from: dossier)
        guard found != worlds else { return }
        let old = chosen
        (worlds, held) = (found, nil)
        guard let old, let now = config else { return }
        guard let next = old.moved(now, own: kept, to: examples) else { held = old; return }
        picked = next.example.id
        config = next.config
    }

    func reset() { if let example { config = example } }

    func keep() { if let config { change(to: config.mine) } }
    func forget() {
        change(to: nil)
        if let example { config?.mine = example.mine }
    }

    /// The example's own texts follow, so their mentions still match the fields.
    private func change(to mine: TapeMine?) {
        guard let old = example else { return }
        kept = mine
        UserDefaults.standard.set(mine.flatMap { try? JSONEncoder().encode($0) }, forKey: "tapeMine")
        if let new = example { config?.follow(from: old, to: new) }
    }

    func newIDs() {
        guard let engine, let config else { return }
        Task {
            do {
                let fresh = try await engine.tapeNewIDs(config)
                // Only the numbers: rows read back from the engine would count as new ones, and no longer as the example's own.
                guard var now = self.config else { return }
                (now.mine, now.seed) = (now.mine.renumbered(fresh.mine), fresh.seed)
                self.config = now
            } catch { problem = error.localizedDescription }
        }
    }

    func addStep(result: String = #"{"status":"ok"}"#) {
        // Made before it is added: reading `config` in the middle of changing it stops the app.
        let step = TapeStep(name: config?.dialect == "openclaw" ? "bash" : "mcp__openclaw__exec",
                            inputJson: #"{"command":"status"}"#, resultText: result, thinking: "Verify live state before finalizing.")
        config?.toolSteps.append(step)
        arrived = step.id
    }

    func addHistory(message: String = "Following up on channel state.") {
        let entry = TapeHistory(displayName: "OpsUser", username: "ops_user", body: message, minutesAgo: 15)
        config?.history.append(entry)
        arrived = entry.id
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

extension TapeModel: TextScreen {
    func take(_ text: String) {
        if place == .closing { pulled = nil }   // see TransformModel's take(_:)
        if config == nil { waiting.append((text, place)) } else { put(text, in: place) }
    }

    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        take(field.text)
        if place == .closing { pulled = field.text }
    }

    /// Only the closing prompt can be replaced. The other places always get one more, so nothing is added there unasked.
    var isUntouched: Bool {
        guard place == .closing else { return false }
        let now = config?.finalPrompt ?? waiting.last { $0.place == .closing }?.text ?? ""
        // The preset's own prompt is nothing you typed.
        return now.isEmpty || [pulled, example?.finalPrompt].contains { $0?.utf8.elementsEqual(now.utf8) ?? false }
    }

    private func put(_ text: String, in place: Place) {
        switch place {
        case .closing: config?.finalPrompt = text
        case .step: addStep(result: text)
        case .message: addHistory(message: text)
        }
    }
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
    @AppStorage("tapeHistoryOpen") private var historyOpen = true
    @AppStorage("tapeStepsOpen") private var stepsOpen = true

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                // Not lazy: scrolling to a new step needs it to be there already.
                VStack(spacing: 6) {
                    TapeStart(config: $config, model: model)
                    TapeClosing(config: $config, model: model)
                    TapePeople(config: $config, model: model)
                    TapeOptions(config: $config)
                    TapeAttached(config: $config)
                    TapeSection(emoji: Emoji.history, title: "Skipped chat history", count: config.history.count, open: $historyOpen) {
                        Button("Add") { model.addHistory() }
                    } content: {
                        ForEach($config.history) { $entry in
                            TapeHistoryRow(entry: $entry) { config.history.removeAll { $0.id == entry.id } }.id(entry.id)
                        }
                    }
                    TapeSection(emoji: Emoji.steps, title: "Tool steps", count: config.toolSteps.count, open: $stepsOpen) {
                        Button("Add") { model.addStep() }
                    } content: {
                        ForEach($config.toolSteps) { $step in
                            TapeStepRow(step: $step, remove: config.toolSteps.count > 1
                                ? { config.toolSteps.removeAll { $0.id == step.id } } : nil).id(step.id)
                        }
                    }
                }
                .padding(8)
            }
            .task(id: model.arrived) {
                guard let id = model.arrived else { return }
                if config.toolSteps.contains(where: { $0.id == id }) { stepsOpen = true } else { historyOpen = true }
                // One moment for the new row to be laid out.
                try? await Task.sleep(for: .milliseconds(100))
                withAnimation { scroll.scrollTo(id, anchor: .center) }
                model.arrived = nil
            }
        }
        .background(Palette.ground)
        .font(.system(size: 11)).controlSize(.small).textFieldStyle(.roundedBorder)
        .autocorrectionDisabled()
    }
}

/// One card of the form. With `open` its content folds away.
struct TapeSection<Buttons: View, Content: View>: View {
    let emoji, title: String
    var count = 0
    var open: Binding<Bool>?
    @ViewBuilder let buttons: Buttons
    @ViewBuilder let content: Content

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let open {
                        Button { open.wrappedValue.toggle() } label: {
                            HStack(spacing: 6) {
                                NameLabel(emoji: emoji, text: title).fontWeight(.semibold)
                                Text("\(count)").monospacedDigit().foregroundStyle(Palette.quiet)
                                Image(systemName: "chevron.right").rotationEffect(.degrees(open.wrappedValue ? 90 : 0))
                                    .foregroundStyle(Palette.quiet)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help(open.wrappedValue ? "Fold this away" : "Show this")
                        .accessibilityValue(open.wrappedValue ? "Open" : "Folded")
                    } else {
                        NameLabel(emoji: emoji, text: title).fontWeight(.semibold)
                    }
                    Spacer(minLength: 0)
                    buttons
                }
                if open?.wrappedValue ?? true { content }
            }
        }
    }
}

/// Two label-and-field pairs side by side.
struct TapeRow<Pairs: View>: View {
    @ViewBuilder let pairs: Pairs
    var body: some View { HStack(alignment: .firstTextBaseline, spacing: 10) { pairs } }
}

struct TapeField: View {
    let label: String
    @Binding var text: String
    var prompt = ""
    /// Grows to show all of a longer text. Tab still moves on; Option-Return starts a new line.
    var grows = false

    var body: some View {
        TapeLabelled(label: label) {
            if grows {
                GrowingText(text: $text, limit: 160, asField: true).accessibilityLabel(label)
            } else {
                TextField(label, text: $text, prompt: Text(prompt))
            }
        }
    }
}

/// A label of one fixed width, so the fields line up down every card.
struct TapeLabelled<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).foregroundStyle(Palette.quiet).lineLimit(1).frame(width: 72, alignment: .leading)
            field.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct TapeStart: View {
    @Binding var config: TapeConfig
    @Bindable var model: TapeModel

    var body: some View {
        TapeSection(emoji: Emoji.preset, title: "Preset, format and model") {} content: {
            TapeRow {
                TapeLabelled(label: "Preset") {
                    Picker("Preset", selection: $model.presetID) {
                        ForEach(model.examples) { Text($0.label).tag($0.id) }
                    }
                    .labelsHidden()
                }
                TapeField(label: "Model", text: $config.model)
            }
            TapeLabelled(label: "Format") {
                Picker("Format", selection: $config.dialect) {
                    ForEach(model.catalog?.dialects ?? [], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if let about = model.chosen?.about, !about.isEmpty {
                Text(verbatim: about).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct TapeClosing: View {
    @Binding var config: TapeConfig
    @Bindable var model: TapeModel

    var body: some View {
        TapeSection(emoji: Emoji.closing, title: "Closing prompt") {
            PastButton(screen: .tape)
            Picker("Where the next text goes", selection: $model.place) {
                ForEach(TapeModel.Place.allCases, id: \.self) { Text("To \($0.rawValue)").tag($0) }
            }
            .labelsHidden().fixedSize()
            .help("Where the next text goes when you bring one in or send it here")
        } content: {
            PastStrip(screen: .tape)
            ExactTextView(text: $config.finalPrompt, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
                .frame(height: 84)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 5))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.line) }
        }
    }
}

struct TapePeople: View {
    @Binding var config: TapeConfig
    let model: TapeModel

    var body: some View {
        TapeSection(emoji: Emoji.channel, title: "Channel and people") {
            // No taller than the title, so the card keeps its height.
            HStack(spacing: 6) {
                if model.kept != nil {
                    Button("Forget Mine") { model.forget() }.help("Go back to the example's own names and numbers")
                }
                Button(config.mine == model.kept ? "Kept as Mine" : "Keep as Mine") { model.keep() }
                    .disabled(config.mine == model.kept)
                    .help("Every example then starts with these names and numbers. They are kept in your own settings on this Mac.")
            }
            .fixedSize().frame(height: 14)
        } content: {
            TapeRow {
                TapeField(label: "Channel", text: $config.channelName)
                TapeField(label: "Channel ID", text: $config.channelId)
            }
            TapeRow {
                TapeField(label: "Server ID", text: $config.guildId)
                TapeField(label: "Look-alike ID", text: Binding($config.siblingChannelId, or: ""))
                    .help("The ID of a channel that looks like this one")
            }
            TapeRow {
                TapeField(label: "Sender name", text: $config.senderName)
                TapeField(label: "Username", text: $config.senderUsername).help("The sender's username")
            }
            TapeRow {
                TapeField(label: "Sender ID", text: $config.senderId)
                TapeField(label: "Bot name", text: $config.botName)
            }
            TapeRow {
                TapeField(label: "Bot user ID", text: $config.botUserId)
                TapeField(label: "Bot role ID", text: $config.botRoleId)
            }
        }
    }
}

struct TapeOptions: View {
    @Binding var config: TapeConfig

    var body: some View {
        TapeSection(emoji: Emoji.options, title: "Options") {} content: {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Toggle("Sender is the owner", isOn: $config.senderIsOwner)
                    Picker("Mention the bot by", selection: $config.mentionMode) {
                        Text("User").tag("user")
                        Text("Role").tag("role")
                    }
                    .fixedSize()
                }
                GridRow {
                    Toggle("Daily reset", isOn: $config.includeReset)
                    Toggle("Tool start-up calls", isOn: $config.includeMcpBootstrap)
                }
                GridRow {
                    Toggle("Hidden continue event", isOn: $config.includeHiddenContinue)
                    Toggle("Subagent system events", isOn: $config.includeSubagentHooks)
                }
                GridRow {
                    Toggle("Log of a message dropped for no mention", isOn: $config.includeNoMentionLog).gridCellColumns(2)
                }
            }
            .toggleStyle(.checkbox)
        }
    }
}

struct TapeAttached: View {
    @Binding var config: TapeConfig

    var body: some View {
        TapeSection(emoji: Emoji.attached, title: "Attached context") {} content: {
            TapeField(label: "Source", text: $config.attachmentSource)
            TapeField(label: "Note", text: $config.attachmentNote, grows: true)
            TapeRow {
                TapeField(label: "Reply to", text: $config.replyTargetLabel).help("The name on the message this replies to")
                TapeField(label: "Message ID", text: Binding($config.replyToMessageId, or: ""), prompt: "Automatic")
                    .help("The ID of the message this replies to")
            }
            TapeField(label: "Reply text", text: $config.replyTargetBody, grows: true)
                .help("The text of the message this replies to")
        }
    }
}

struct TapeHistoryRow: View {
    @Binding var entry: TapeHistory
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TapeRow {
                TapeField(label: "Name", text: $entry.displayName)
                TapeField(label: "Username", text: $entry.username)
            }
            TapeLabelled(label: "Message") { GrowingText(text: $entry.body, limit: 160).accessibilityLabel("Message") }
            HStack {
                TapeLabelled(label: "Minutes ago") {
                    TextField("Minutes ago", value: Binding(get: { entry.minutesAgo }, set: { entry.minutesAgo = max(1, $0) }),
                              format: .number).frame(width: 60)
                }
                Button("Remove", systemImage: "trash", role: .destructive, action: remove).labelStyle(.iconOnly)
            }
        }
        .padding(6).background(Palette.ground, in: .rect(cornerRadius: 5))
    }
}

struct TapeStepRow: View {
    @Binding var step: TapeStep
    let remove: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                TapeField(label: "Tool", text: $step.name)
                Toggle("Failed", isOn: Binding($step.isError, or: false)).toggleStyle(.checkbox).fixedSize()
                if let remove {
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove).labelStyle(.iconOnly)
                }
            }
            TapeField(label: "Input", text: $step.inputJson, grows: true)
            TapeLabelled(label: "Result") { GrowingText(text: $step.resultText, limit: 200).accessibilityLabel("Result") }
            TapeRow {
                TapeField(label: "Thinking", text: Binding($step.thinking, or: ""), grows: true)
                TapeField(label: "Says", text: Binding($step.assistantText, or: ""), grows: true)
            }
        }
        .padding(6).background(Palette.ground, in: .rect(cornerRadius: 5))
    }
}

struct TapeOutput: View {
    let model: TapeModel
    @State private var showCards = false

    var body: some View {
        VStack(spacing: 0) {
            // The word gives way to its symbol when Put Back leaves too little room for both.
            ViewThatFits(in: .horizontal) {
                TapeOutputBar(model: model, showCards: $showCards, short: false)
                TapeOutputBar(model: model, showCards: $showCards, short: true)
            }
            .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
            Palette.line.frame(height: 1)
            ProblemBar(text: model.problem)
            if showCards {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(model.result?.cards ?? []) { TapeCardRow(card: $0) }
                    }
                    .padding(8)
                }
                .background(Palette.ground)
            } else {
                ExactTextView(text: .constant(model.result?.text ?? ""), editable: false, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
                    .background(Color(nsColor: .textBackgroundColor))
            }
            Palette.line.frame(height: 1)
            if let result = model.result { TapeStatus(result: result) }
        }
    }
}

struct TapeOutputBar: View {
    let model: TapeModel
    @Binding var showCards: Bool
    let short: Bool

    var body: some View {
        HStack(spacing: 6) {
            Picker("View", selection: $showCards) {
                Text("Text").tag(false)
                Text("Cards").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer(minLength: 0)
            if let text = model.result?.text {
                Group {
                    SaveButton(title: "Save…", short: short) { model.saveToFile() }.help("Save the transcript as a file")
                    SendMenu(text: text, screen: .tape)
                    PutBackButton(text: text, screen: .tape)
                    Button("Copy") { Clipboard.copy(text) }.buttonStyle(.borderedProminent)
                }
                .fixedSize()
            }
        }
    }
}

struct TapeStatus: View {
    let result: TapeResult

    var body: some View {
        HStack(spacing: 12) {
            Text("\(result.records) records")
            Text("\(result.toolPairs) tool pairs")
            Text("about \(Int(result.tokens)) tokens")
            Spacer(minLength: 0)
            if result.brokenTools + result.brokenLinks == 0 {
                Label("All linked up", systemImage: "checkmark.circle")
            } else {
                Label("Broken links: \(result.brokenTools + result.brokenLinks)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Palette.problem)
            }
        }
        .font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.quiet).lineLimit(1)
        .padding(.horizontal, 8).frame(height: 22)
    }
}

struct TapeCardRow: View {
    let card: TapeCard

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Chip(emoji: Emoji.card(card.kind), text: card.badge).fixedSize()
                    Text(card.title).fontWeight(.medium).lineLimit(1).help(card.title)
                    Spacer(minLength: 0)
                    if let meta = card.meta {
                        Text(meta).font(.system(size: 11)).foregroundStyle(card.isError == true ? Palette.problem : Palette.quiet)
                    }
                }
                Text(verbatim: card.body).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            }
        }
    }
}

extension Binding where Value: Sendable {
    /// Edits an optional field as if it always had a value.
    init(_ source: Binding<Value?>, or empty: Value) {
        self.init(get: { source.wrappedValue ?? empty }, set: { source.wrappedValue = $0 })
    }
}
