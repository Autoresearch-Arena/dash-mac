// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 22-December-2026
// PURPOSE: The Chat screen: conversations, a searchable model picker with stars, the messages with who
//          wrote them, OpenCode's permission questions and the message box.
// SRP/DRY check: Pass - layout only; state is ChatModel.
import SwanCore
import SwiftUI

struct ChatView: View {
    @Bindable var model: ChatModel
    @Environment(Desk.self) private var desk

    var body: some View {
        let answering = model.busy != nil && model.busy == model.selection
        HSplitView {
            List(selection: $model.selection) {
                ForEach(model.listed) { chat in
                    VStack(alignment: .leading) {
                        Text(chat.title).lineLimit(1)
                        if chat.id == model.busy, !model.asks.isEmpty || model.waiting != nil {
                            Text("\(Emoji.waiting) Waiting for you").font(.caption).foregroundStyle(Palette.pending)
                        } else {
                            Text(model.choice(for: chat)?.name ?? "No model").font(.caption).foregroundStyle(Palette.quiet).lineLimit(1)
                        }
                    }
                    .contextMenu { Button("Delete Chat", role: .destructive) { model.delete(chat.id) } }
                }
            }
            .frame(minWidth: 160, idealWidth: 200, maxWidth: 230, maxHeight: .infinity)
            VStack(spacing: 0) {
                MessageList(messages: model.current?.messages ?? [], busy: answering, loading: answering ? model.loading : nil,
                            brought: model.brought.filter { $0.chat == model.selection }, hint: hint)
                // Only under the chat that is asking, so Allow can never land on the wrong one.
                if answering {
                    ForEach(model.asks) { ask in
                        PermissionBar(ask: ask) { model.answer(ask, allow: $0) }
                    }
                    if let waiting = model.waiting { NameLabel(emoji: Emoji.waiting, text: waiting).help(waiting).padding(8) }
                }
                ProblemBar(text: model.problem)
                Palette.line.frame(height: 1)
                Composer(model: model)
            }
            .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(model.current?.title ?? "Chat")
        .toolbar {
            if model.usesOpenCode {
                Picker("Agent", selection: $model.agent) {
                    ForEach(model.agents) { Text($0.name).tag($0.id) }
                    if !model.agents.contains(where: { $0.id == model.agent }) {
                        Text(model.agent.capitalized).tag(model.agent)
                    }
                }
                .help("Plan only looks. Build can change files.")
            }
            ModelButton(model: model)
            if let picked = model.picked, !ChatModel.isOpenCode(picked) { ThinkingMenu(roles: desk.roles, levels: model.levels) }
            Button("New Chat", systemImage: "square.and.pencil") { model.newChat() }.keyboardShortcut("n")
        }
        .task { if model.models.isEmpty { await model.loadModels() } }
    }

    /// What an empty chat says while there is nobody to ask.
    private var hint: String {
        if model.picked != nil { return "" }
        return model.models.isEmpty && !model.loadingModels
            ? "First you need a program that runs models, such as LM Studio, on this Mac or another of your machines. Look under Models."
            : "Pick a model at the top first, or set your main model at the foot of the sidebar."
    }
}

/// One setting for every model on your own machines, the same one the card in the sidebar shows.
private struct ThinkingMenu: View {
    @Bindable var roles: ModelRoles
    let levels: [Thinking]

    var body: some View {
        HStack(spacing: 2) {
            Text(Emoji.thinking).accessibilityHidden(true)
            ThinkingPicker(thinking: $roles.thinking, levels: levels).fixedSize()
        }
    }
}

struct ModelButton: View {
    let model: ChatModel
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            let name = model.picked?.name ?? "Pick a Model"
            Label(model.picked?.costsMoney == true ? "\(name) \(Emoji.paid)" : name, systemImage: "cpu").labelStyle(.titleAndIcon)
                .lineLimit(1).truncationMode(.middle).frame(maxWidth: 260)
        }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            ModelPicker(models: model.models, favorites: model.favorites, loading: model.loadingModels,
                        openCodeProblem: model.openCodeProblem, chosen: model.picked?.id, onDisk: Set(model.own.filter { !$0.loaded }.map(\.id)),
                        choose: { model.choose($0); open = false }, star: model.toggleFavorite,
                        refresh: { Task { await model.loadModels() } })
        }
    }
}

struct ModelPicker: View {
    let models: [ModelChoice]
    let favorites: Set<String>
    let loading: Bool
    let openCodeProblem: String?
    let chosen: String?
    let onDisk: Set<String>
    let choose: (ModelChoice) -> Void
    let star: (ModelChoice) -> Void
    let refresh: () -> Void
    @State private var query = ""

    var body: some View {
        let found = models.filter { model in
            query.split(separator: " ").allSatisfy { "\(model.name) \(model.model) \(model.source)".localizedStandardContains($0) }
        }
        VStack(spacing: 0) {
            HStack {
                TextField("Find a model", text: $query).textFieldStyle(.roundedBorder)
                if loading { ProgressView().controlSize(.small) } else {
                    Button("Refresh", systemImage: "arrow.clockwise", action: refresh).labelStyle(.iconOnly)
                }
            }
            .padding(10)
            if let openCodeProblem {
                Text(openCodeProblem).font(.callout).foregroundStyle(Palette.quiet).padding(.horizontal, 10).padding(.bottom, 8)
            }
            List {
                ModelGroup(title: "Starred", models: found.filter { favorites.contains($0.id) }, favorites: favorites,
                           chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "Your Machines", models: found.filter { !favorites.contains($0.id) && !ChatModel.isOpenCode($0) && !ChatModel.isTool($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "Your Subscriptions", models: found.filter { !favorites.contains($0.id) && ChatModel.isTool($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "OpenCode", models: found.filter { !favorites.contains($0.id) && ChatModel.isOpenCode($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
            }
        }
        .frame(width: 440, height: 480)
    }
}

struct ModelGroup: View {
    let title: String
    let models: [ModelChoice]
    let favorites: Set<String>
    let chosen: String?
    let onDisk: Set<String>
    let choose: (ModelChoice) -> Void
    let star: (ModelChoice) -> Void

    var body: some View {
        if !models.isEmpty {
            SwiftUI.Section(title) {
                ForEach(models) { item in
                    HStack {
                        Button(favorites.contains(item.id) ? "Unstar" : "Star", systemImage: favorites.contains(item.id) ? "star.fill" : "star") { star(item) }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.yellow)
                        Button { choose(item) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name).lineLimit(1)
                                    Text(onDisk.contains(item.id) ? "\(item.source), on disk, loads when you ask" : item.source)
                                        .font(.caption).foregroundStyle(Palette.quiet)
                                }
                                Spacer()
                                if item.costsMoney { Text("\(Emoji.paid) Paid").font(.caption).foregroundStyle(Palette.pending) }
                                if chosen == item.id { Image(systemName: "checkmark") }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct MessageList: View {
    let messages: [ChatMessage]
    let busy: Bool
    let loading: ModelChoice?
    /// The texts brought into this chat, so each answer can go back to the box its own question came from.
    let brought: [ChatModel.Brought]
    let hint: String

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    MessageRow(message: message, origin: message.role == .user ? nil : brought.last { $0.from <= index }?.origin)
                }
                if busy {
                    HStack {
                        ProgressView().controlSize(.small)
                        if let loading { Text("Loading \(loading.name) on \(loading.source). A big model can take minutes.").foregroundStyle(Palette.quiet) }
                    }
                    .padding(.horizontal, 10)
                }
            }
            .padding(10)
        }
        .defaultScrollAnchor(.bottom)
        .frame(maxHeight: .infinity)
        .overlay {
            if messages.isEmpty {
                EmptyPane(emoji: Section.chat.emoji, title: "Ask something", text: hint)
            }
        }
    }
}

extension ChatMessage {
    /// Nil when the fallback did not write this.
    var whyFallback: String? {
        guard byFallback == true else { return nil }
        return ["The model you asked did not answer, so the fallback did.", passedOver].compactMap(\.self).joined(separator: "\n")
    }
}

struct MessageRow: View {
    let message: ChatMessage
    /// The box this answer goes back to. Nil when its question came from none.
    let origin: Origin?

    var body: some View {
        let mine = message.role == .user
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                NameLabel(emoji: mine ? Emoji.you : Emoji.answer, text: mine ? "You" : message.speaker ?? "Model").fontWeight(.semibold)
                Group {
                    if let why = message.whyFallback {
                        Text("\(Emoji.fallback) the fallback answered").accessibilityLabel("The fallback answered").help(why)
                    }
                    if let speed = message.speed { Text("\(speed.formatted(.number.precision(.fractionLength(speed < 10 ? 1 : 0)))) tokens/s") }
                }
                .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                if !message.text.isEmpty {
                    Group {
                        PutBackButton(text: message.text, screen: .chat, from: origin)
                        SendMenu(text: message.text, screen: .chat, from: origin)
                        Button("Copy") { Clipboard.copy(message.text) }
                    }
                    .layoutPriority(1)
                }
            }
            .controlSize(.small)
            if !message.reasoning.isEmpty {
                DisclosureGroup {
                    Text(verbatim: message.reasoning).font(.callout).foregroundStyle(Palette.quiet).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: { NameLabel(emoji: Emoji.thinking, text: "Thinking") }
            }
            // By place, because the lines only ever grow and two can read the same.
            ForEach(Array(message.tools.enumerated()), id: \.offset) { _, tool in
                NameLabel(emoji: Emoji.tool, text: tool).font(.caption).foregroundStyle(Palette.quiet).help(tool)
            }
            // Shown exactly as written, with no formatting applied, so what you copy is what the model said.
            if !message.text.isEmpty { Text(verbatim: message.text).textSelection(.enabled) }
            if let problem = message.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.problem).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(mine ? Palette.chip : .clear, in: .rect(cornerRadius: 6))
    }
}

struct PermissionBar: View {
    let ask: PermissionAsk
    let answer: (Bool) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("\(Emoji.waiting) OpenCode wants to use: \(ask.action)").fontWeight(.medium)
                if let message = ask.message { Text(message).font(.callout) }
                // The whole list, scrolling if long: nobody should allow something they could not see.
                ScrollView {
                    Text(verbatim: ask.resources.joined(separator: "\n")).font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Palette.quiet).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Refuse") { answer(false) }
            Button("Allow Once") { answer(true) }.buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(Palette.pending.opacity(0.12))
    }
}

struct Composer: View {
    @Bindable var model: ChatModel
    @Environment(Desk.self) private var desk

    var body: some View {
        VStack(spacing: 0) {
            PastStrip(screen: .chat)
            HStack(alignment: .bottom) {
                PastButton(screen: .chat)
                MessageBox(text: $model.draft)
                if model.busy != nil {
                    Button("Stop", role: .destructive) { model.stop() }.keyboardShortcut(".")
                } else {
                    Button("Send") { model.send(from: desk.origin(for: .chat)) }.buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return).disabled(!model.canSend).help("Command-Return")
                }
            }
            .padding(8)
        }
    }
}

/// Grows with its text, from 44 to 160 points high.
private struct MessageBox: View {
    @Binding var text: String

    var body: some View {
        // The same words, unseen, give the box its height. The beginning is enough: that much already fills it.
        Text(verbatim: String(text.prefix(2500)) + " ").font(.system(size: 14))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 160, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .overlay { ExactTextView(text: $text, font: .systemFont(ofSize: 14)) }
            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}
