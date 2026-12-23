// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The model drawer under the Arena's Write boxes: ask your main model about the brief, the text you are writing
//          or your last result, and put an answer in the box you were last in.
// SRP/DRY check: Pass - it holds an ordinary saved chat, so asking, stopping and saving are ChatModel's work.
import SwanCore
import SwiftUI

@MainActor @Observable
final class ArenaDrawer {
    var open = UserDefaults.standard.bool(forKey: "arenaDrawerOpen") {
        didSet { UserDefaults.standard.set(open, forKey: "arenaDrawerOpen") }
    }
    /// Your own tick at Brief, and the chat you made it for. Without one, only a new chat is sent the brief.
    var brief: (chat: UUID?, on: Bool)?
    /// Unticked once it has been sent, because the chat remembers it.
    var result = false
    var text = true
    var message = ""
    /// The last question as you typed it, in case no answer comes.
    var asked: (chat: UUID, question: String)?
    /// The saved chat of each scenario, so its answers are still here tomorrow.
    private var chats: [String: String] = UserDefaults.standard.dictionary(forKey: "arenaChats") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(chats, forKey: "arenaChats") }
    }

    /// Nil until something was asked here, and again once that chat is deleted under Chat.
    func chat(for scenario: String, in chat: ChatModel) -> Conversation? {
        chats[scenario].flatMap(UUID.init).flatMap(chat.conversation)
    }
    func keep(_ id: UUID, for scenario: String) { chats[scenario] = id.uuidString }
    func startOver(_ scenario: String) { chats[scenario] = nil }

    /// What is inside the fence when the answer has exactly one fenced block, otherwise the whole answer.
    nonisolated static func forBox(_ answer: String) -> String {
        // Split at the line feed itself: to Swift a Windows line break is one character and would not match.
        let lines = answer.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        func fence(_ line: String) -> (mark: Character, length: Int, rest: String)? {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let mark = line.first, mark == "`" || mark == "~" else { return nil }
            let length = line.prefix { $0 == mark }.count
            return length >= 3 ? (mark, length, String(line.dropFirst(length))) : nil
        }
        var open: (at: Int, mark: Character, length: Int)?
        var blocks: [String] = []
        for (at, line) in lines.enumerated() {
            guard let found = fence(line) else { continue }
            if let begun = open {
                guard found.mark == begun.mark, found.length >= begun.length, found.rest.isEmpty else { continue }
                blocks.append(lines[(begun.at + 1)..<at].joined(separator: "\n"))
                open = nil
            } else if !found.rest.contains("`") {
                open = (at, found.mark, found.length)
            }
        }
        guard blocks.count == 1, open == nil else { return answer }
        return String(blocks[0].unicodeScalars.last == "\r" ? blocks[0].unicodeScalars.dropLast() : blocks[0].unicodeScalars[...])
    }
}

extension ArenaModel {
    private var drawerKey: String { "\(challenge?.slug ?? "")|\(scenarioID)" }
    func drawerChat(in chat: ChatModel) -> Conversation? { drawer.chat(for: drawerKey, in: chat) }
    func startDrawerOver() { drawer.startOver(drawerKey) }
    /// The chat your next question goes to. Nil when it begins a new one: a chat keeps the model it began with, so another
    /// main model gets a chat of its own. The old one stays under Chat.
    private func nextChat(in chat: ChatModel, main: ModelChoice.ID?) -> UUID? {
        drawerChat(in: chat).flatMap { main == nil || $0.model?.id == main ? $0.id : nil }
    }
    func sendsBrief(in chat: ChatModel, main: ModelChoice.ID?) -> Bool {
        let next = nextChat(in: chat, main: main)
        return drawer.brief.flatMap { $0.chat == next ? $0.on : nil } ?? (next.flatMap(chat.conversation)?.messages.isEmpty != false)
    }
    func tickBrief(_ on: Bool, in chat: ChatModel, main: ModelChoice.ID?) { drawer.brief = (nextChat(in: chat, main: main), on) }

    /// Sends the message with whatever is ticked. Only your own model sees it; the Arena does not.
    func ask(_ chat: ChatModel, main: ModelChoice.ID?) {
        guard let scenario, chat.busy == nil else { return }
        var parts: [String] = []
        if sendsBrief(in: chat, main: main) { parts.append(scenario.brief) }
        if drawer.text, let box = lastBox { parts.append("The text I am working on, for \(Self.name(of: box)):\n\(text(box))") }
        if drawer.result, let last = newestHere { parts.append("My last attempt:\n\(PastLayout.story(last.summary, last.detail))") }
        parts.append(drawer.message)
        let id = nextChat(in: chat, main: main) ?? chat.begin(title: scenario.code)
        drawer.keep(id, for: drawerKey)
        chat.send(parts.joined(separator: "\n\n"), in: id)
        guard chat.busy == id else { return }   // nothing was sent, so nothing is cleared
        drawer.asked = (id, drawer.message)
        (drawer.message, drawer.brief, drawer.result) = ("", nil, false)
    }

    /// Command-J. From anywhere else it opens the drawer rather than closing one you cannot see.
    func toggleDrawer(visible: Bool) {
        drawer.open = !(visible && tab == .write && drawer.open)
        tab = .write
    }
}

struct DrawerView: View {
    let model: ArenaModel
    /// What the window has room for just now. The height you chose is kept for when there is more.
    let most: Double
    @AppStorage("arenaDrawerHeight") private var height = DrawerEdge.usual
    @Environment(Desk.self) private var desk

    var body: some View {
        let chat = model.drawerChat(in: desk.chat)
        let asked = desk.roles.line().first ?? chat?.model
        VStack(spacing: 0) {
            DrawerEdge(height: $height, most: most)
            PaneHeader(emoji: Section.models.emoji, title: "Model", detail: asked?.name ?? "none picked yet") {
                Button("Start Over") { model.startDrawerOver() }.disabled(chat == nil)
                    .help("Begin a new chat for this scenario. The old one stays under Chat.")
                Button("Close", systemImage: "xmark") { model.drawer.open = false }.labelStyle(.iconOnly).help("Close the drawer")
            }
            Palette.line.frame(height: 1)
            DrawerAnswers(model: model, messages: chat?.messages ?? [], unanswered: unanswered(chat), running: chat != nil && desk.chat.busy == chat?.id)
                .frame(maxHeight: .infinity)
            Palette.line.frame(height: 1)
            DrawerQuestion(model: model, chatID: chat?.id, hasModel: asked != nil)
        }
        .background(Palette.ground)
        .frame(height: min(height, most))
    }

    /// A question that got no answer, for example because the model's machine is off.
    private func unanswered(_ chat: Conversation?) -> String? {
        guard let chat, desk.chat.busy != chat.id, let last = chat.messages.last, last.role == .user else { return nil }
        return model.drawer.asked.flatMap { $0.chat == chat.id ? $0.question : nil } ?? last.text
    }
}

/// The drawer's top edge. Drag it for more or less room; double-click for the usual height.
struct DrawerEdge: View {
    static let usual = 280.0
    static let limits = 180.0...600.0
    @Binding var height: Double
    let most: Double
    @State private var start: Double?

    var body: some View {
        Rectangle().fill(.separator).frame(height: 1)
            .frame(height: 7).frame(maxWidth: .infinity)
            .contentShape(.rect)
            .pointerStyle(.rowResize)
            .onTapGesture(count: 2) { height = Self.usual }
            // Measured against the window, for the same reason as PanelEdge.
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { drag in
                    let from = start ?? min(height, most)
                    start = from
                    height = min(max(from - drag.translation.height, Self.limits.lowerBound), Self.limits.upperBound)
                }
                .onEnded { _ in start = nil })
            .accessibilityHidden(true)
    }
}

/// Newest on top, so the answer you just asked for is always in view.
struct DrawerAnswers: View {
    let model: ArenaModel
    let messages: [ChatMessage]
    let unanswered: String?
    let running: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        let answers = messages.filter { $0.role == .assistant }
        let waiting = desk.chat.loading.map { "Loading \($0.name) on \($0.source). A big model can take minutes." } ?? "Waiting for the first words…"
        if answers.isEmpty, unanswered == nil {
            Text(running ? waiting : "Tick what the model should see, then ask. Answers can go straight into the box you were last in.")
                .font(.callout).foregroundStyle(Palette.quiet).multilineTextAlignment(.center)
                .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    if let unanswered {
                        Card {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text("No answer came to this").fontWeight(.semibold)
                                    Spacer(minLength: 0)
                                    Button("Copy") { Clipboard.copy(unanswered) }.controlSize(.small)
                                }
                                Text(verbatim: unanswered).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .font(.callout)
                    }
                    ForEach(answers.enumerated().reversed(), id: \.element.id) { index, answer in
                        DrawerAnswer(model: model, answer: answer, number: index + 1, waiting: running && index == answers.count - 1 ? waiting : nil)
                    }
                }
                .padding(8)
            }
        }
    }
}

struct DrawerAnswer: View {
    let model: ArenaModel
    let answer: ChatMessage
    let number: Int
    /// What it is waiting for while it is still being written. Nil once it is done.
    let waiting: String?

    var body: some View {
        let box = model.lastBox
        let writing = waiting != nil
        Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Version \(number)").fontWeight(.semibold)
                    if let why = answer.whyFallback { Text(Emoji.fallback).accessibilityLabel("The fallback answered").help(why) }
                    if let who = answer.speaker { Text(who).foregroundStyle(Palette.quiet).lineLimit(1).help(who) }
                    Spacer(minLength: 0)
                    if writing { ProgressView().controlSize(.mini) }
                }
                if answer.text.isEmpty {
                    if answer.problem == nil { Text(waiting.map { answer.reasoning.isEmpty ? $0 : "Thinking…" } ?? "No answer came.").foregroundStyle(Palette.quiet) }
                } else {
                    Text(verbatim: answer.text).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let problem = answer.problem { Text(problem).foregroundStyle(Palette.problem) }
                HStack(spacing: 6) {
                    Button("Put in Box") { if let box { model.replace(ArenaDrawer.forBox(answer.text), in: box) } }
                        .disabled(box == nil || writing)
                        .help(box.map { "Replaces the draft for \(ArenaModel.name(of: $0))" } ?? "Click in a box above first")
                    Button("Copy") { Clipboard.copy(answer.text) }
                    SendMenu(text: ArenaDrawer.forBox(answer.text), screen: .arena, from: box.flatMap(model.origin))
                }
                .controlSize(.small).disabled(answer.text.isEmpty)
            }
        }
        .font(.callout)
    }
}

struct DrawerQuestion: View {
    let model: ArenaModel
    let chatID: UUID?
    let hasModel: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        @Bindable var drawer = model.drawer
        let chat = desk.chat
        let mine = chat.busy != nil && chat.busy == chatID
        let main = desk.roles.main?.id
        let reason = !hasModel ? "Pick a main model at the foot of the sidebar first."
            : chat.busy != nil && !mine ? "Chat is answering something else. You can ask when it is done." : nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Toggle("Brief", isOn: Binding { model.sendsBrief(in: chat, main: main) } set: { model.tickBrief($0, in: chat, main: main) }).help("The goal, the rules and the places to write")
                Toggle("This Text", isOn: $drawer.text).disabled(model.lastBox == nil)
                    .help(model.lastBox.map { "The text for \(ArenaModel.name(of: $0))" } ?? "Click in a box above first")
                Toggle("Last Result", isOn: $drawer.result).disabled(model.newestHere == nil).help("Your newest attempt at this scenario, with the judge's notes")
            }
            .toggleStyle(.checkbox).lineLimit(1)
            HStack(alignment: .bottom, spacing: 6) {
                TextField("Ask your model", text: $drawer.message, axis: .vertical).lineLimit(1...4).textFieldStyle(.roundedBorder)
                    .onSubmit { if reason == nil, canAsk { model.ask(chat, main: main) } }
                if mine {
                    Button("Stop") { chat.stop() }
                } else {
                    Button("Ask") { model.ask(chat, main: main) }.disabled(reason != nil || !canAsk)
                }
            }
            if let reason {
                Text(reason).font(.caption).foregroundStyle(Palette.quiet)
            } else if !mine, chatID != nil, let problem = chat.problem {
                Text(problem).font(.caption).foregroundStyle(Palette.problem).textSelection(.enabled).lineLimit(3)
            }
        }
        .controlSize(.small)
        .padding(8)
    }

    private var canAsk: Bool { !model.drawer.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
