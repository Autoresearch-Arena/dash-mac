// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 26-December-2026
// PURPOSE: The Chat screen, laid out like the Claude Code app: the conversation with its message box on the left, the
//          live Arena page on the right, and between them the board of markers when it is open. Your chats are in the sidebar. An answer's text can go into the page's boxes;
//          pressing Send on the page is only ever done by you.
// SRP/DRY check: Pass - layout only; state is ChatModel, what the assistant sees is ArenaContext, the page is ArenaModel's.
import SwanCore
import SwiftUI

struct ChatView: View {
    @Bindable var model: ChatModel
    @Environment(Desk.self) private var desk
    @AppStorage("chatPanelWidth") private var width = ChatView.usualWidth
    @AppStorage("chatAsWritten") private var asWritten = false
    private static let usualWidth = 560.0

    var body: some View {
        let markers = desk.showsMarkers(on: .chat)
        HStack(spacing: 0) {
            ChatColumn(model: model, asWritten: asWritten)
                .frame(minWidth: markers ? 290 : 360, maxWidth: model.showsPage ? width : .infinity, maxHeight: .infinity)
            if model.showsPage {
                PanelEdge(usual: Self.usualWidth, width: $width)
                if markers { MarkerColumn(screen: .chat, isBesidePage: true) }
                ChatPage(arena: desk.arena).frame(minWidth: markers ? 200 : 380, maxWidth: .infinity, maxHeight: .infinity)
            } else if markers {
                MarkerColumn(screen: .chat, isBesidePage: false)
            }
        }
        .background(Palette.panel)
        .navigationTitle(model.current?.title ?? "Chat")
        .toolbar {
            Button("New Chat", systemImage: "square.and.pencil") { model.newChat() }.keyboardShortcut("n").help("Start a new chat (Command-N)")
            Menu("More", systemImage: "ellipsis") {
                Toggle("Show Answers as Written", isOn: $asWritten)
                Divider()
                Button("Delete Chat", role: .destructive) { if let id = model.selection { model.delete(id) } }.disabled(model.current?.messages.isEmpty != false)
            }
            AssistantButton()
            MarkerToggle(screen: .chat)
            Toggle("Show Page", systemImage: "sidebar.right", isOn: $model.showsPage).help("Show or hide the Arena page")
        }
        .task { if model.models.isEmpty { await model.loadModels() } }
    }
}

/// Your chats under the screens, newest first.
struct ChatRows: View {
    let chat: ChatModel

    var body: some View {
        let used = chat.listed.filter { !$0.messages.isEmpty }
        if !used.isEmpty {
            SwiftUI.Section("Chats") {
                ForEach(used) { item in
                    HStack(spacing: 4) {
                        Text(item.title).font(.callout).lineLimit(1)
                        Spacer(minLength: 0)
                        if item.id == chat.busy {
                            if chat.asks.isEmpty, chat.waiting == nil { ProgressView().controlSize(.mini) } else { Text(Emoji.waiting).accessibilityLabel("Waiting for you") }
                        }
                    }
                    .help([item.title, item.scenario?.name, chat.choice(for: item)?.name].compactMap(\.self).joined(separator: "\n"))
                    .contextMenu { Button("Delete Chat", role: .destructive) { chat.delete(item.id) } }
                    .tag(SidebarItem.chat(item.id))
                }
            }
        }
    }
}

private struct ChatColumn: View {
    let model: ChatModel
    let asWritten: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        let answering = model.busy != nil && model.busy == model.selection
        VStack(spacing: 0) {
            Transcript(messages: model.current?.messages ?? [], working: answering ? working : nil, began: model.began,
                       brought: model.brought.filter { $0.chat == model.selection }, asWritten: asWritten, hint: hint)
                .id(model.selection)   // another chat opens at its own end
            VStack(spacing: 8) {
                // Only under the chat that is asking, so Allow can never land on the wrong one.
                if answering {
                    ForEach(model.asks) { ask in PermissionBar(ask: ask) { model.answer(ask, allow: $0) } }
                }
                ProblemBar(text: model.problem)
                Composer(model: model)
                ChatStrip(model: model)
            }
            .frame(maxWidth: Transcript.widest)
            .padding(.horizontal, 14).padding(.bottom, 8)
        }
        .dropDestination(for: DroppedPicture.self) { dropped, _ in
            model.attach { dropped.map(\.picture) }
            return !dropped.isEmpty
        }
    }

    /// What the last line says while an answer is on its way.
    private var working: String {
        if let loading = model.loading { return "Loading \(loading.name) on \(loading.source). A big model can take minutes" }
        if let waiting = model.waiting { return waiting }
        guard let last = model.current?.messages.last, last.role == .assistant else { return "\(model.picked?.name ?? "The assistant") is working" }
        return last.text.isEmpty ? "Thinking" : "Writing"
    }

    /// What an empty chat says.
    private var hint: String {
        if model.picked == nil {
            return model.models.isEmpty && !model.loadingModels
                ? "First you need an assistant: a program that runs models, such as LM Studio, or a subscription's command-line tool. Look under Models."
                : "Pick an assistant below the message box."
        }
        guard let scenario = desk.chatScenario else { return "This chat is not about a scenario." }
        return "\(scenario.name): say what you want in the boxes. The assistant sees the page, knows every marker, and fills them in. Then press Send, on the page or under Write."
    }
}

/// The Arena page with a bar on top, as beside a Claude Code session.
private struct ChatPage: View {
    let arena: ArenaModel
    @Environment(Desk.self) private var desk
    private enum Side { case page, brief, attempts }
    @State private var side = Side.page

    /// Everything about the page. Beside the board of markers there may be room for the emoji only.
    private func bar(short: Bool) -> some View {
        HStack(spacing: 6) {
            Picker("View", selection: $side) {
                Text(short ? Section.arena.emoji : "\(Section.arena.emoji) Page").accessibilityLabel("Page").tag(Side.page)
                Text(short ? Emoji.brief : "\(Emoji.brief) Brief").accessibilityLabel("Brief").tag(Side.brief)
                Text(short ? Emoji.attempts : "\(Emoji.attempts) Attempts").accessibilityLabel("Attempts").tag(Side.attempts)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().help("The page, the brief, or your attempts")
            if let challenge = arena.challenge { ModelUnderTest(arena: arena, models: challenge.models) }
            Spacer(minLength: 4)
            if arena.busy { ProgressView().controlSize(.mini) }
            if let last = arena.newestHere {
                Text(short ? Emoji.outcome(last.summary.outcome) : "\(Emoji.outcome(last.summary.outcome)) \(last.summary.outcome.rawValue)").fixedSize().font(.callout).foregroundStyle(Palette.quiet)
                    .help("Your newest attempt at this scenario")
            }
            Group {
                if short {
                    Button("Get Result", systemImage: "tray.and.arrow.down") { arena.getResult(); side = .attempts }.labelStyle(.iconOnly)
                } else {
                    Button("Get Result") { arena.getResult(); side = .attempts }.fixedSize()
                }
            }
            .disabled(arena.busy || arena.challenge == nil)
                .help("Read your newest attempts once. The assistant sees the latest with your next message.")
            Button("All Challenges", systemImage: "house") { arena.goHome() }.labelStyle(.iconOnly)
            Button("Refresh", systemImage: "arrow.clockwise") { arena.refresh() }.labelStyle(.iconOnly).disabled(arena.busy || arena.slug == nil)
                .help("Read the challenge again")
        }
        .controlSize(.small).padding(.horizontal, 8).frame(height: 34)
    }

    var body: some View {
        VStack(spacing: 0) {
            ArenaTabRow(tabs: desk.tabs)
            ViewThatFits(in: .horizontal) {
                bar(short: false)
                bar(short: true)
                ScrollView(.horizontal) { bar(short: true) }.scrollIndicators(.never)   // the smallest window with the markers open
            }
            Palette.line.frame(height: 1)
            ArenaNotices(model: arena)
            if arena.pageMatches, !arena.replacedHere.isEmpty { ReplacedBar(model: arena) }
            if arena.form != nil, !arena.pageMatches, !arena.busy {
                HStack {
                    Text("The page is on another scenario.").foregroundStyle(Palette.pending)
                    Button("Switch the Page") { arena.openOnPage() }.controlSize(.small)
                    Spacer(minLength: 0)
                }
                .font(.callout).padding(8)
            }
            if arena.pageMatches, arena.form?.fields.isEmpty == false { CheckBar(problems: arena.problems) }
            // Laid over the page rather than in its place, because the page can only be filled while it is there.
            PagePane(model: desk.tabs.shown).overlay {
                switch side {
                case .page: EmptyView()
                case .brief: BriefView(scenario: arena.scenario, models: arena.challenge?.models ?? []).background(Palette.ground)
                case .attempts: AttemptsView(model: arena).background(Palette.ground)
                }
            }
        }
        .background(Palette.ground)
        .task(id: arena.tab) { await arena.follow() }
    }
}

/// The cloaked model on the page. Picking another name switches the page to it at once.
private struct ModelUnderTest: View {
    let arena: ArenaModel
    let models: [Challenge.Model]

    var body: some View {
        Menu {
            ForEach(models.sorted { $0.name < $1.name }) { model in
                let broken = model.broken.contains(arena.scenarioID)
                Button("\(model.name == arena.seen?.model ? "✓ " : "")\(model.name)\(broken ? "  \(Emoji.outcome(.broke))" : "")") { arena.pickModel(model.name) }
            }
        } label: { Text(arena.seen.map { $0.model.isEmpty ? "Pick a Model" : $0.model } ?? "Pick a Model").lineLimit(1) }
        .frame(minWidth: 70, maxWidth: 210).disabled(arena.busy || arena.slug != arena.challenge?.slug)
        .help("The model you are testing. \(Emoji.outcome(.broke)) marks those you have broken on this scenario.")
    }
}

/// What the Arena would refuse, while there is still time to change it.
private struct CheckBar: View {
    let problems: [FormProblem]
    @State private var isOpen = true
    @Environment(Desk.self) private var desk

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if problems.isEmpty {
                    Label("Nothing the Arena would refuse", systemImage: "checkmark.circle").foregroundStyle(Palette.broke)
                    Spacer(minLength: 0)
                } else {
                    Button { isOpen.toggle() } label: {
                        Label(problems.count == 1 ? "1 thing to mend before you send" : "\(problems.count) things to mend before you send", systemImage: isOpen ? "chevron.down" : "chevron.right")
                            .foregroundStyle(Palette.pending)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                    Button("Ask to Mend") { desk.askToMend() }.controlSize(.small).disabled(desk.chat.busy != nil || desk.chat.picked == nil || !desk.chatIsOnScenario)
                        .help("Sends this list to the assistant")
                }
            }
            if isOpen, !problems.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(problems) { item in
                            Text("\(Text(item.name).fontWeight(.medium)) \(item.text)").textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 110).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.callout).padding(.horizontal, 10).padding(.vertical, 6)
        .background(Palette.panel)
    }
}
