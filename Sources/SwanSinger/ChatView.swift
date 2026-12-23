// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The Chat screen: conversations, a searchable model picker with stars, the messages, OpenCode's
//          permission questions and the message box.
// SRP/DRY check: Pass - layout only; state is ChatModel.
import SwanCore
import SwiftUI

struct ChatView: View {
    @Bindable var model: ChatModel
    let sendToTransform: (String) -> Void

    var body: some View {
        HSplitView {
            List(selection: $model.selection) {
                ForEach(model.conversations) { chat in
                    VStack(alignment: .leading) {
                        Text(chat.title).lineLimit(1)
                        if chat.id == model.busy, !model.asks.isEmpty || model.waiting != nil {
                            Text("Waiting for you").font(.caption).foregroundStyle(.orange)
                        } else {
                            Text(chat.model?.name ?? "No model").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .contextMenu { Button("Delete Chat", role: .destructive) { model.delete(chat.id) } }
                }
            }
            .frame(minWidth: 160, idealWidth: 200, maxWidth: 280, maxHeight: .infinity)
            VStack(spacing: 0) {
                MessageList(messages: model.current?.messages ?? [], busy: model.busy != nil && model.busy == model.selection,
                            sendToTransform: sendToTransform)
                // Only under the chat that is asking, so Allow can never land on the wrong one.
                if model.busy == model.selection {
                    ForEach(model.asks) { ask in
                        PermissionBar(ask: ask) { model.answer(ask, allow: $0) }
                    }
                    if let waiting = model.waiting { Label(waiting, systemImage: "questionmark.bubble").padding(8) }
                }
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                        .textSelection(.enabled).padding(8)
                }
                Divider()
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
            Button("New Chat", systemImage: "square.and.pencil") { model.newChat() }.keyboardShortcut("n")
        }
        .task { if model.models.isEmpty { await model.loadModels() } }
    }
}

struct ModelButton: View {
    let model: ChatModel
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Label(model.current?.model?.name ?? "Pick a Model", systemImage: "cpu").labelStyle(.titleAndIcon)
        }
        .popover(isPresented: $open, arrowEdge: .bottom) {
            ModelPicker(models: model.models, favorites: model.favorites, loading: model.loadingModels,
                        openCodeProblem: model.openCodeProblem, chosen: model.current?.model?.id,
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
                Text(openCodeProblem).font(.callout).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 8)
            }
            List {
                ModelGroup(title: "Starred", models: found.filter { favorites.contains($0.id) }, favorites: favorites,
                           chosen: chosen, choose: choose, star: star)
                ModelGroup(title: "Your machines", models: found.filter { !favorites.contains($0.id) && !ChatModel.isOpenCode($0) },
                           favorites: favorites, chosen: chosen, choose: choose, star: star)
                ModelGroup(title: "OpenCode", models: found.filter { !favorites.contains($0.id) && ChatModel.isOpenCode($0) },
                           favorites: favorites, chosen: chosen, choose: choose, star: star)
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
    let choose: (ModelChoice) -> Void
    let star: (ModelChoice) -> Void

    var body: some View {
        if !models.isEmpty {
            SwiftUI.Section(title) {
                ForEach(models) { item in
                    HStack {
                        Button("Star", systemImage: favorites.contains(item.id) ? "star.fill" : "star") { star(item) }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.yellow)
                        Button { choose(item) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name).lineLimit(1)
                                    Text(item.source).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if item.costsMoney { Text("Paid").font(.caption).foregroundStyle(.orange) }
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
    let sendToTransform: (String) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(messages) { MessageRow(message: $0, sendToTransform: sendToTransform) }
                if busy { ProgressView().controlSize(.small) }
            }
            .padding(16)
        }
        .defaultScrollAnchor(.bottom)
        .frame(maxHeight: .infinity)
        .overlay {
            if messages.isEmpty { ContentUnavailableView("Ask something", systemImage: "bubble.left.and.bubble.right") }
        }
    }
}

struct MessageRow: View {
    let message: ChatMessage
    let sendToTransform: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(message.role == .user ? "You" : "Model").font(.headline)
                Spacer()
                if !message.text.isEmpty {
                    Button("To Transform") { sendToTransform(message.text) }
                    Button("Copy") { Clipboard.copy(message.text) }
                }
            }
            .controlSize(.small)
            if !message.reasoning.isEmpty {
                DisclosureGroup("Thinking") {
                    Text(verbatim: message.reasoning).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(Array(message.tools.enumerated()), id: \.offset) { _, tool in
                Label(tool, systemImage: "wrench.and.screwdriver").font(.caption).foregroundStyle(.secondary)
            }
            // Shown exactly as written, with no formatting applied, so what you copy is what the model said.
            if !message.text.isEmpty { Text(verbatim: message.text).textSelection(.enabled) }
            if let problem = message.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(message.role == .user ? AnyShapeStyle(.quinary) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
    }
}

struct PermissionBar: View {
    let ask: PermissionAsk
    let answer: (Bool) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("OpenCode wants to use: \(ask.action)").fontWeight(.medium)
                if let message = ask.message { Text(message).font(.callout) }
                // The whole list, scrolling if long: nobody should allow something they could not see.
                ScrollView {
                    Text(verbatim: ask.resources.joined(separator: "\n")).font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Refuse") { answer(false) }
            Button("Allow Once") { answer(true) }.buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(.orange.opacity(0.12))
    }
}

struct Composer: View {
    @Bindable var model: ChatModel

    var body: some View {
        HStack(alignment: .bottom) {
            ExactTextView(text: $model.draft, font: .systemFont(ofSize: 14))
                .frame(height: 96)
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
            if model.busy != nil {
                Button("Stop", role: .destructive) { model.stop() }.keyboardShortcut(".")
            } else {
                Button("Send") { model.send() }.buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return).disabled(!model.canSend).help("Command-Return")
            }
        }
        .padding(12)
    }
}
