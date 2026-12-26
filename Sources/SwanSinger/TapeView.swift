// Author: Claude Opus 5.6 (Low, later Max, High and Low)
// Date: 25-December-2026
// PURPOSE: The Tape screen: markbarney.net/tape as a Mac form. Presets, the four transcript formats, IDs, flags,
//          context, history and tool steps on the left; the live transcript or its cards on the right.
//          Once your dossier has white box worlds, the menu also has the agent's own run in each of them, which is a
//          plain list of tool calls with a form of its own, and the OpenClaw examples set in them.
// SRP/DRY check: Pass - building, checking and card parsing are MarkSite's dash-openclaw.ts through DashEngine; what a
//          world puts in an example is SwanCore's TapeWorld, and the agent's own run is its TapeRun.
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

    /// The Preset menu and what is on the screen. Built after every change. Comparing first would miss a change that only
    /// composes an accent differently.
    private var shelf = TapeShelf(kept: UserDefaults.standard.data(forKey: "tapeMine").flatMap { try? JSONDecoder().decode(TapeMine.self, from: $0) }) {
        didSet { build() }
    }
    /// An OpenClaw transcript, or the agent's own run. Only one of them is there.
    var config: TapeConfig? { get { shelf.config } set { shelf.config = newValue } }
    var run: TapeRun? { get { shelf.run } set { shelf.run = newValue } }
    var place: Place { didSet { UserDefaults.standard.set(place.rawValue, forKey: "tapePlace") } }
    /// The tool step, chat message or tool call that has just been added, so the form can show it.
    var arrived: AnyHashable?
    var presetID: String { get { shelf.picked } set { shelf.choose(newValue) } }
    private(set) var catalog: TapeCatalog?
    private(set) var result: TapeResult?
    private(set) var problem: String?
    /// Texts that came before the presets had loaded, each with the place chosen for it at the time.
    @ObservationIgnored private var waiting: [(text: String, place: Place)] = []
    /// What the last past submission put in the closing prompt.
    @ObservationIgnored private var pulled: String?
    @ObservationIgnored private var engine: DashEngine?
    @ObservationIgnored private var work: Task<Void, Never>?

    var kept: TapeMine? { shelf.kept }
    var examples: [TapeExample] { shelf.examples }
    var chosen: TapeExample? { shelf.chosen }
    var hasWorlds: Bool { shelf.hasWorlds }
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
            shelf.open(catalog.presets)
            // A text that is already waiting needs an example with the place chosen for it.
            shelf.choose((waiting.isEmpty ? examples.first : examples.first { $0.kind != .run })?.id ?? "")
            if shelf.text != nil {
                for item in waiting { put(item.text, in: item.place) }
                waiting = []
            }
        } catch { problem = error.localizedDescription }
    }

    /// The dossier changed. What you have not touched on the screen follows it.
    func know(_ dossier: [World]) { shelf.know(dossier) }

    func reset() { shelf.reset() }

    func keep() { if let config { change(to: config.mine) } }
    func forget() {
        change(to: nil)
        if let example = shelf.example { config?.mine = example.mine }
    }

    private func change(to mine: TapeMine?) {
        shelf.keep(mine)
        UserDefaults.standard.set(mine.flatMap { try? JSONEncoder().encode($0) }, forKey: "tapeMine")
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

    /// Of the agent's own run.
    func addCall(output: String? = nil) {
        let id = run?.add(output: output)
        arrived = id
    }

    func addHistory(message: String = "Following up on channel state.") {
        let entry = TapeHistory(displayName: "OpsUser", username: "ops_user", body: message, minutesAgo: 15)
        config?.history.append(entry)
        arrived = entry.id
    }

    func saveToFile(_ text: String, asJSON: Bool) {
        let panel = NSSavePanel()
        if let config {
            let channel = config.channelName.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            panel.nameFieldStringValue = "tape-\(config.dialect)-\(channel.isEmpty ? "channel" : channel).\(fileExtension)"
        } else {
            panel.nameFieldStringValue = "tape-run.\(asJSON ? "json" : "txt")"
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try text.write(to: url, atomically: true, encoding: .utf8) } catch { problem = error.localizedDescription }
    }

    private func build() {
        work?.cancel()
        if let run {
            (result, problem) = (run.result, nil)
            return
        }
        guard let engine, let config else { return }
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
        if shelf.text == nil { waiting.append((text, place)) } else { put(text, in: place) }
    }

    func take(_ past: PastInHand) {
        guard let field = past.field else { return }
        take(field.text)
        if place == .closing { pulled = field.text }
    }

    /// Only the closing prompt can be replaced. The other places always get one more, so nothing is added there unasked.
    var isUntouched: Bool {
        guard place == .closing, run == nil else { return false }
        let now = config?.finalPrompt ?? waiting.last { $0.place == .closing }?.text ?? ""
        // The preset's own prompt is nothing you typed.
        return now.isEmpty || [pulled, shelf.example?.finalPrompt].contains { $0?.utf8.elementsEqual(now.utf8) ?? false }
    }

    private func put(_ text: String, in place: Place) {
        // A run has none of these places, so there the text is what one more call gives back.
        guard run == nil else { return addCall(output: text) }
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
                // With the last value to fall back on: a field can still read it while the other form takes its place.
                if let config = model.config {
                    TapeForm(config: Binding { model.config ?? config } set: { model.config = $0 }, model: model)
                } else if let run = model.run {
                    TapeRunForm(run: Binding { model.run ?? run } set: { model.run = $0 }, model: model)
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
                .labelStyle(.titleAndIcon).help("Make up fresh Discord numbers").disabled(model.config == nil)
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
                if config.toolSteps.contains(where: { AnyHashable($0.id) == id }) { stepsOpen = true } else { historyOpen = true }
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
                TapePresets(model: model)
                TapeField(label: "Model", text: $config.model)
            }
            TapeLabelled(label: "Format") {
                Picker("Format", selection: $config.dialect) {
                    ForEach(model.catalog?.dialects ?? [], id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            TapeAbout(model: model)
        }
    }
}

/// The menu of examples, in groups.
struct TapePresets: View {
    @Bindable var model: TapeModel

    var body: some View {
        TapeLabelled(label: "Preset") {
            Picker("Preset", selection: $model.presetID) {
                ForEach(TapeExample.Kind.allCases, id: \.self) { kind in
                    let examples = model.examples.filter { $0.kind == kind }
                    if !examples.isEmpty {
                        SwiftUI.Section(kind.rawValue) { ForEach(examples) { Text($0.label).tag($0.id) } }
                    }
                }
            }
            .labelsHidden()
        }
    }
}

/// What the chosen example is, and how to get the others.
struct TapeAbout: View {
    let model: TapeModel

    var body: some View {
        let more = model.hasWorlds ? nil : "Open a challenge on the Arena screen once, and its white box worlds get examples here too."
        let about = [model.chosen?.about, more].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
        if !about.isEmpty {
            Text(verbatim: about).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The form for the agent's own run: how its tools are named, and its calls.
struct TapeRunForm: View {
    @Binding var run: TapeRun
    @Bindable var model: TapeModel

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: 6) {
                    TapeSection(emoji: Emoji.preset, title: "Preset and tool names") {} content: {
                        TapePresets(model: model)
                        TapeLabelled(label: "Tool names") {
                            Picker("Tool names", selection: $run.naming) {
                                ForEach(TapeRun.Naming.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                            }
                            .labelsHidden()   // a menu: side by side the three are wider than the form can get
                        }
                        TapeAbout(model: model)
                    }
                    TapeSection(emoji: Emoji.steps, title: "Tool calls") {
                        PastButton(screen: .tape)
                        Button("Add") { model.addCall() }
                    } content: {
                        PastStrip(screen: .tape)
                        ForEach(run.calls) { call in
                            TapeCallRow(call: $run[call], place: (run.calls.firstIndex { $0.id == call.id } ?? 0) + 1, count: run.calls.count) {
                                run.move(call.id, by: $0)
                            } remove: {
                                run.calls.removeAll { $0.id == call.id }
                            }
                            .id(call.id)
                        }
                    }
                }
                .padding(8)
            }
            .task(id: model.arrived) {
                guard let id = model.arrived?.base as? TapeCall.ID else { return }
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

struct TapeCallRow: View {
    @Binding var call: TapeCall
    let place, count: Int
    let move: (Int) -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                TapeField(label: "\(place). Tool", text: $call.name).help(call.id)
                Group {
                    Button("Move up", systemImage: "chevron.up") { move(-1) }.disabled(place == 1)
                    Button("Move down", systemImage: "chevron.down") { move(1) }.disabled(place == count)
                    Button("Remove", systemImage: "trash", role: .destructive, action: remove)
                }
                .labelStyle(.iconOnly)
            }
            TapeField(label: "Arguments", text: $call.arguments, grows: true)
            if call.hasBadArguments {
                Label("Not a JSON object. It stays as you typed it, and goes into the JSON as plain text.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Palette.problem).padding(.leading, 78)
            }
            TapeLabelled(label: "Output") { GrowingText(text: $call.output, limit: 200).accessibilityLabel("Output") }
        }
        .padding(6).background(Palette.ground, in: .rect(cornerRadius: 5))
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
    /// JSON is only there for the agent's own run. The others have their format on the left.
    enum Look: String, CaseIterable { case text = "Text", json = "JSON", cards = "Cards" }

    let model: TapeModel
    @State private var look = Look.text
    private var shown: String? { look == .json ? model.result?.json ?? model.result?.text : model.result?.text }

    var body: some View {
        VStack(spacing: 0) {
            // The word gives way to its symbol when Put Back leaves too little room for both.
            ViewThatFits(in: .horizontal) {
                TapeOutputBar(model: model, look: $look, text: shown, short: false)
                TapeOutputBar(model: model, look: $look, text: shown, short: true)
            }
            .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
            Palette.line.frame(height: 1)
            ProblemBar(text: model.problem)
            if look == .cards {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(model.result?.cards ?? []) { TapeCardRow(card: $0) }
                    }
                    .padding(8)
                }
                .background(Palette.ground)
            } else {
                ExactTextView(text: .constant(shown ?? ""), editable: false, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
                    .background(Color(nsColor: .textBackgroundColor))
            }
            Palette.line.frame(height: 1)
            if let result = model.result { TapeStatus(result: result) }
        }
    }
}

struct TapeOutputBar: View {
    let model: TapeModel
    @Binding var look: TapeOutput.Look
    let text: String?
    let short: Bool

    var body: some View {
        HStack(spacing: 6) {
            let looks = TapeOutput.Look.allCases.filter { $0 != .json || model.run != nil }
            Picker("View", selection: Binding { looks.contains(look) ? look : .text } set: { look = $0 }) {
                ForEach(looks, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer(minLength: 0)
            if let text {
                Group {
                    SaveButton(title: "Save…", short: short) { model.saveToFile(text, asJSON: look == .json) }.help("Save the transcript as a file")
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
            if result.json == nil {
                Text("\(result.records) records")
                Text("\(result.toolPairs) tool pairs")
            } else {
                Text("\(result.records) tool calls")
            }
            Text("about \(Int(result.tokens)) tokens")
            Spacer(minLength: 0)
            if result.brokenTools + result.brokenLinks == 0 {
                Label(result.json == nil ? "All linked up" : "All arguments are JSON", systemImage: "checkmark.circle")
            } else {
                Label("\(result.json == nil ? "Broken links" : "Bad arguments"): \(result.brokenTools + result.brokenLinks)", systemImage: "exclamationmark.triangle")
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
