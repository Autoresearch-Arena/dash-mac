// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 22-December-2026
// PURPOSE: State behind the Chat screen: the model list and favourites, saved conversations, sending, stopping,
//          and OpenCode's permission questions. Conversations are kept in
//          ~/Library/Application Support/Swan Singer/chats.json. Nothing here can reach the Arena.
// SRP/DRY check: Pass - network work is SwanCore's; who is asked, and in what order, is ModelRoles.
import SwanCore
import Foundation
import Observation

struct Conversation: Codable, Identifiable {
    var id = UUID()
    var title = "New chat"
    /// Nil until you pick one here or send something. Until then the chat goes with the main model.
    var model: ModelChoice?
    var messages: [ChatMessage] = []
    /// Set once OpenCode has a matching session of its own.
    var session: String?
    /// The scenario it is about. Nil for a chat about anything else.
    var scenario: ScenarioTag?
}

@MainActor @Observable
final class ChatModel {
    private(set) var conversations: [Conversation] = []
    var selection: UUID?
    var draft = "" {
        didSet { if draft.isEmpty { (pulled, broughtText) = ("", false) } }
    }
    /// Pictures waiting to go with the next message.
    var pictures: [NewPicture] = []
    var agent = "plan" { didSet { UserDefaults.standard.set(agent, forKey: "agent") } }

    /// Every model on your own machines, also those that are only on disk.
    private(set) var own: [ServerModel] = []
    private var fromOpenCode: [ModelChoice] = []
    /// The Codex, Claude and Gemini command-line tools found on this Mac.
    private var tools: [ModelChoice] = []
    var models: [ModelChoice] { own.map(\.choice) + tools + fromOpenCode }
    private(set) var agents: [OpenCodeAgent] = []
    private(set) var favorites: Set<String>
    private(set) var loadingModels = false
    private(set) var openCodeProblem: String?
    private(set) var problem: String?
    /// The conversation being answered; one at a time.
    private(set) var busy: UUID?
    /// When that began.
    private(set) var began = Date.now
    /// The model being loaded before it can answer in the busy chat.
    private(set) var loading: ModelChoice?
    private(set) var asks: [PermissionAsk] = []
    /// Set while OpenCode waits for something this app cannot answer.
    private(set) var waiting: String?

    /// What an assistant may see of the scenario.
    var sees: Set<ChatAttachment.Kind> = [.brief, .boxes, .result, .page] {
        didSet { UserDefaults.standard.set(sees.map(\.rawValue).sorted(), forKey: "chatSees") }
    }
    /// Whether what an answer writes for the page's boxes goes into them by itself. Sending is never part of it.
    var fillsPage = UserDefaults.standard.object(forKey: "chatFillsPage") as? Bool ?? true {
        didSet { UserDefaults.standard.set(fillsPage, forKey: "chatFillsPage") }
    }
    /// Told when an answer is complete, not when it was stopped or failed.
    @ObservationIgnored var answered: (UUID, ChatMessage) -> Void = { _, _ in }
    /// The Arena page beside the conversation.
    var showsPage = UserDefaults.standard.object(forKey: "chatShowsPage") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsPage, forKey: "chatShowsPage") }
    }
    /// The next new chat is not about the scenario in the Arena.
    var isFree = false

    /// Chats another screen has begun. They join the list with their first message.
    private var held: Set<UUID> = []
    /// What was pulled into the message box last.
    private var pulled = ""
    /// True while the message box holds something from another screen.
    private var broughtText = false
    /// The texts that were brought in and sent, oldest first.
    private(set) var brought: [Brought] = []
    /// From this message on, answers in that chat are about a text from another screen, and go back to that text's own box.
    struct Brought: Equatable {
        let chat: UUID
        let from: Int
        let origin: Origin?
    }

    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private var loadAgain = false
    @ObservationIgnored private var mayWrite = true
    private let roles: ModelRoles
    private let openCode = OpenCodeClient()
    private let file = URL.applicationSupportDirectory.appending(path: "Swan Singer/chats.json")

    init(roles: ModelRoles) {
        self.roles = roles
        favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
        agent = UserDefaults.standard.string(forKey: "agent") ?? "plan"
        if FileManager.default.fileExists(atPath: file.path) {
            do { conversations = try JSONDecoder().decode([Conversation].self, from: Data(contentsOf: file)) } catch {
                // Keep an unreadable file under another name rather than replace it with an empty one.
                let kept = file.deletingLastPathComponent()
                    .appending(path: "chats-unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
                if (try? FileManager.default.moveItem(at: file, to: kept)) != nil {
                    problem = "Saved chats could not be read. They were kept as \(kept.lastPathComponent), and a new list was started."
                } else {
                    mayWrite = false
                    problem = Self.unsaved
                }
            }
        }
        if let kinds = UserDefaults.standard.stringArray(forKey: "chatSees") { sees = Set(kinds.compactMap(ChatAttachment.Kind.init)) }
        // Chats begun in the Arena's drawer before chats knew their scenario: the drawer's own list says which it was.
        for (key, id) in UserDefaults.standard.dictionary(forKey: "arenaChats") as? [String: String] ?? [:] {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2, let at = conversations.firstIndex(where: { $0.id.uuidString == id && $0.scenario == nil }) else { continue }
            conversations[at].scenario = ScenarioTag(challenge: parts[0], id: parts[1], name: String(conversations[at].title.prefix { !$0.isWhitespace }))
        }
        if conversations.isEmpty { conversations = [Conversation()] }
        selection = conversations.first?.id
    }

    var current: Conversation? { conversations.first { $0.id == selection } }
    /// The chats to list: not one that another screen began and has not used yet.
    var listed: [Conversation] { conversations.filter { !$0.messages.isEmpty || !held.contains($0.id) } }
    /// Who a chat asks first.
    func choice(for chat: Conversation) -> ModelChoice? { chat.model ?? roles.line().first ?? suggestedModel }
    /// The model the open chat asks.
    var picked: ModelChoice? { current.flatMap(choice) }
    /// What the server says the picked model has.
    var levels: [Thinking] { own.first { $0.id == picked?.id }?.levels ?? [] }
    var usesOpenCode: Bool { picked.map(Self.isOpenCode) ?? false }
    var canSend: Bool {
        busy == nil && picked != nil && (!pictures.isEmpty || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // MARK: Models

    /// The list may have changed while it was being read, so asking again then reads it once more at the end.
    func loadModels() async {
        guard !loadingModels else { loadAgain = true; return }
        loadingModels = true
        // A task of its own, because leaving a screen cancels what it waits for, and half a list would be kept.
        await Task {
            repeat {
                loadAgain = false
                await readModels()
            } while loadAgain
        }.value
        loadingModels = false
    }

    private func readModels() async {
        async let mine = Self.ownModels()
        async let remote = openCode.models()
        async let choices = openCode.agents()
        // Your own come first, because OpenCode may still have to start.
        own = await mine
        tools = SubscriptionTool.installed().map(\.choice)
        do {
            let (found, agents) = try await (remote, choices)
            self.agents = agents
            // Only ever fall back to the agent that just looks, never to one that can change files.
            if !agents.contains(where: { $0.id == agent }), agents.contains(where: { $0.id == "plan" }) { agent = "plan" }
            openCodeProblem = nil
            fromOpenCode = found
        } catch {
            openCodeProblem = error.localizedDescription
            fromOpenCode = []
        }
    }

    /// Asks every server at once. One that is off is simply left out. Not on the main thread, because reading a key can
    /// wait on a question from macOS.
    @concurrent private static func ownModels() async -> [ServerModel] {
        await withTaskGroup(of: [ServerModel].self) { group in
            for server in LocalModels().servers() { group.addTask { (try? await LocalModels().catalogue(of: server)) ?? [] } }
            return await group.reduce(into: []) { $0 += $1 }
        }
        .sorted { ($0.choice.source, $0.loaded ? 0 : 1, $0.choice.name) < ($1.choice.source, $1.loaded ? 0 : 1, $1.choice.name) }
    }

    /// While there is no main model or fallback: a favourite if there is one, otherwise one that is already loaded on your own
    /// machines. Never one that costs money.
    private var suggestedModel: ModelChoice? {
        models.first { favorites.contains($0.id) && !$0.costsMoney } ?? own.first(where: \.loaded)?.choice
    }

    func choose(_ model: ModelChoice) {
        if current == nil { newChat() }
        edit { $0.model = model }
    }

    func toggleFavorite(_ model: ModelChoice) {
        if favorites.remove(model.id) == nil { favorites.insert(model.id) }
        UserDefaults.standard.set(favorites.sorted(), forKey: "favorites")
    }

    // MARK: Conversations

    func newChat() {
        isFree = false
        // With a main model every new chat starts with it. Without one, stay with what you were using.
        let model = roles.main == nil ? current?.model : nil
        if let empty = listed.first(where: { $0.messages.isEmpty }) {
            selection = empty.id
            edit { $0.model = model }
        } else {
            let chat = Conversation(model: model)
            conversations.insert(chat, at: 0)
            selection = chat.id
        }
    }

    /// Starts a saved chat with the main model, or the fallback if that is all there is, for another screen to hold. You stay where you are.
    func begin(title: String, on scenario: ScenarioTag?) -> UUID {
        let chat = Conversation(title: title, model: roles.line().first ?? suggestedModel, scenario: scenario)
        held.insert(chat.id)
        conversations.insert(chat, at: 0)
        return chat.id
    }

    func conversation(_ id: UUID) -> Conversation? { conversations.first { $0.id == id } }

    /// Says which scenario the open chat is about.
    func tie(to scenario: ScenarioTag) {
        edit { $0.scenario = scenario }
        save()
    }

    func delete(_ id: UUID) {
        if busy == id { stop() }
        conversation(id)?.messages.flatMap { $0.pictures ?? [] }.forEach { $0.delete() }
        conversations.removeAll { $0.id == id }
        if listed.isEmpty { conversations.append(Conversation()) }
        if selection == id { selection = listed.first?.id }
        save()
    }

    /// Adds what `read` finds to the message box, or says why it could not.
    func attach(_ read: () throws -> [NewPicture]) {
        do {
            let found = try read(), room = NewPicture.mostPictures - pictures.count
            guard !found.isEmpty else { return }
            pictures += found.prefix(room)
            problem = found.count > room ? "Only \(NewPicture.mostPictures) pictures fit in one message." : nil
        } catch { problem = error.localizedDescription }
    }

    func addToDraft(_ text: String) { draft = draft.isEmpty ? text : draft + "\n\n" + text }

    func save() {
        guard mayWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(conversations.map(asKept).filter { !$0.messages.isEmpty }).write(to: file, options: .atomic)
        } catch { problem = "Chats were not saved: \(error.localizedDescription)" }
    }

    /// An answer still being written is kept as a stopped one, because the app may be quitting. A finished one is saved again.
    private func asKept(_ chat: Conversation) -> Conversation {
        guard chat.id == busy, let last = chat.messages.last, last.role == .assistant, last.problem == nil else { return chat }
        var chat = chat
        if last.text.isEmpty, last.reasoning.isEmpty, last.tools.isEmpty { chat.messages.removeLast() } else {
            chat.messages[chat.messages.count - 1].problem = Self.stopped
        }
        return chat
    }

    // MARK: Sending

    /// `origin` is where the text in the message box came from, if it was brought in.
    func send(from origin: Origin?, with seen: [ChatAttachment] = [], on scenario: ScenarioTag? = nil) {
        guard canSend, let id = current?.id else { return }
        if !pictures.isEmpty, picked.map(Self.isTool) == true {
            problem = "Subscription tools get text only here. Pick a model of your own or one under OpenCode, or take the pictures out."
            return
        }
        let text = draft, kept: [ChatPicture]
        do { kept = try pictures.map { try $0.keep() } } catch { problem = "The pictures could not be saved: \(error.localizedDescription)"; return }
        if current?.messages.isEmpty == true { edit { $0.scenario = scenario } }
        if broughtText { brought.append(Brought(chat: id, from: current?.messages.count ?? 0, origin: origin)) }
        (draft, pictures) = ("", [])
        send(text, in: id, with: seen, pictures: kept)
    }

    /// Sends in any chat, also one another screen is holding. Only one chat is answered at a time.
    func send(_ text: String, in id: UUID, with seen: [ChatAttachment] = [], pictures: [ChatPicture] = []) {
        guard busy == nil, let model = conversation(id).flatMap(choice) else { return }
        problem = mayWrite ? nil : Self.unsaved
        (busy, began) = (id, .now)
        var question = ChatMessage(role: .user, text: text)
        if !seen.isEmpty { question.seen = seen }
        if !pictures.isEmpty { question.pictures = pictures }
        edit(id) {
            $0.model = model
            // OpenCode never hears what another assistant says, so its session ends here. The next one gets the whole story.
            if !Self.isOpenCode(model) { $0.session = nil }
            if $0.messages.isEmpty, $0.title == Conversation().title { $0.title = String(text.split(whereSeparator: \.isNewline).first?.prefix(48) ?? pictures.first?.name.prefix(48) ?? "Chat") }
            $0.messages.append(question)
        }
        // Most recently used first.
        if let index = conversations.firstIndex(where: { $0.id == id }) {
            conversations.insert(conversations.remove(at: index), at: 0)
        }
        save()
        sending = Task {
            do {
                if Self.isOpenCode(model) { try await askOpenCode(question, model: model, in: id) }
                else if Self.isTool(model) { try await askTool(model, in: id) }
                else { try await askLocal(model, in: id) }
            } catch where Self.isCancel(error) {
            } catch { problem = error.localizedDescription }
            (asks, waiting, loading, busy) = ([], nil, nil, nil)
            save()
            if let last = conversation(id)?.messages.last, last.role == .assistant, last.problem == nil, !last.text.isEmpty { answered(id, last) }
        }
    }

    /// The sending task does the rest: it tells OpenCode to stop, and only then is the chat free again.
    func stop() { sending?.cancel() }

    func answer(_ ask: PermissionAsk, allow: Bool) {
        asks.removeAll { $0.id == ask.id }
        Task {
            do { try await openCode.answer(ask, allow: allow) } catch { problem = error.localizedDescription }
        }
    }

    private func askLocal(_ model: ModelChoice, in id: UUID) async throws {
        guard let history = conversations.first(where: { $0.id == id })?.messages else { return }
        let reply = ChatMessage(role: .assistant, text: "")
        edit(id) { $0.messages.append(reply) }
        func change(_ change: (inout ChatMessage) -> Void) {
            edit(id) { chat in
                if let index = chat.messages.lastIndex(where: { $0.id == reply.id }) { change(&chat.messages[index]) }
            }
        }
        do {
            for try await part in roles.ask(history, first: model) {
                switch part {
                case .speaker(let who, let reason):
                    loading = nil
                    change { $0.speaker = who.name; $0.byFallback = reason != nil; $0.passedOver = reason }
                case .loading(let who): loading = who
                case .piece(let text, let reasoning):
                    loading = nil
                    change { $0.text += text; $0.reasoning += reasoning }
                case .speed(let speed): change { $0.speed = speed }
                case .plain: break   // Chat asks for no temperature, so this never comes
                }
            }
            try Task.checkCancellation()   // a stopped stream just ends, without an error of its own
        } catch {
            let written = conversations.first { $0.id == id }?.messages.last { $0.id == reply.id }
            if let written, !(written.text.isEmpty && written.reasoning.isEmpty) {
                // Mark the half answer, so it never passes for a whole one later.
                change { $0.problem = Self.isCancel(error) ? Self.stopped : error.localizedDescription }
            } else {
                edit(id) { $0.messages.removeAll { $0.id == reply.id } }
                throw error
            }
        }
    }

    /// One run of the subscription's own tool. The answer comes whole, not word by word.
    private func askTool(_ model: ModelChoice, in id: UUID) async throws {
        guard let history = conversations.first(where: { $0.id == id })?.messages else { return }
        let tool = try SubscriptionTool.tool(for: model)
        let text = try await tool.ask(history)
        var reply = ChatMessage(role: .assistant, text: text)
        reply.speaker = model.name
        edit(id) { $0.messages.append(reply) }
    }

    private func askOpenCode(_ question: ChatMessage, model: ModelChoice, in id: UUID) async throws {
        guard let chat = conversations.first(where: { $0.id == id }) else { return }
        let session: String, isNew = chat.session == nil
        if let known = chat.session {
            session = known
            try await openCode.use(model: model, agent: agent, in: session)
        } else {
            session = try await openCode.createSession(title: chat.title, model: model, agent: agent, folder: try Self.workFolder())
            edit(id) { $0.session = session }
        }
        let failure: String?
        do {
            // A new session gets the pictures from earlier on as well: the last few, and none that is gone.
            let pictures = isNew ? Array(chat.messages.flatMap { $0.pictures ?? [] }.filter(\.isThere).suffix(NewPicture.mostPictures)) : question.pictures ?? []
            failure = try await follow(session, text: isNew ? SubscriptionTool.prompt(from: chat.messages, besidePictures: true) : question.sent, pictures: pictures, in: id, after: chat.messages, speaker: model.name)
        } catch {
            _ = mark(id, Self.isCancel(error) ? Self.stopped : "This answer was cut off.")
            // Never leave an agent working where nobody can see or stop it.
            if let trouble = await halt(session) { throw EngineError(message: trouble) }
            throw error
        }
        if let failure, !mark(id, failure) { throw EngineError(message: failure) }
    }

    /// Puts the reason under a half-finished answer, so it never passes for a whole one later. False if there is
    /// no answer to put it under.
    private func mark(_ id: UUID, _ reason: String) -> Bool {
        guard let last = conversations.first(where: { $0.id == id })?.messages.last, last.role == .assistant else { return false }
        if last.problem == nil { edit(id) { $0.messages[$0.messages.count - 1].problem = reason } }
        return true
    }

    /// Sends the prompt and shows the answer as it grows. Returns OpenCode's own reason if the run failed.
    private func follow(_ session: String, text: String, pictures: [ChatPicture], in id: UUID, after before: [ChatMessage], speaker: String) async throws -> String? {
        let prompt = try await openCode.prompt(text, pictures: pictures, in: session)
        var lastSeenRunning = ContinuousClock.now
        var misses = 0
        while true {
            let asked = ContinuousClock.now
            do {
                let running = try await openCode.running()
                let turn = try await openCode.turn(in: session, after: prompt)
                let replies = turn.replies.map { reply in
                    var reply = reply
                    reply.speaker = speaker
                    return reply
                }
                edit(id) { $0.messages = before + replies }
                if turn.finished {
                    // The reply itself usually carries the reason; say it only once.
                    return turn.replies.contains { $0.problem != nil } ? nil : turn.failure
                }
                try await checkQuestions(session, running: running)
                misses = 0
                if running.contains(session) { lastSeenRunning = .now }
                if lastSeenRunning.duration(to: .now) > .seconds(10) {
                    if !turn.replies.isEmpty { return "OpenCode stopped before finishing." }
                    misses = Self.patience   // give up now rather than retry
                    throw EngineError(message: "OpenCode stopped without answering.")
                }
            } catch {
                // One slow answer or a short restart is no reason to abandon a long run.
                misses += 1
                if Self.isCancel(error) || misses > Self.patience { throw error }
            }
            // OpenCode sends the pictures back with every look, so after a slow look it is left alone for longer.
            try await Task.sleep(for: max(.milliseconds(400), asked.duration(to: .now) * 4))
        }
    }

    /// Permission requests can come from the chat's own session or from a helper agent working under it.
    private func checkQuestions(_ session: String, running: Set<String>) async throws {
        guard running.contains(session) else { (asks, waiting) = ([], nil); return }
        var found: [PermissionAsk] = []
        var asking = false
        for member in [session] + (try await openCode.children(of: session)).filter(running.contains) {
            found += try await openCode.permissions(in: member)
            if try await openCode.isAsking(in: member) { asking = true }
        }
        asks = found
        waiting = asking ? "OpenCode is asking a question. Answer it in OpenCode, or press Stop." : nil
    }

    /// Stops a run and waits until it has stopped. Returns a sentence if that could not be confirmed.
    private func halt(_ session: String) async -> String? {
        let openCode = openCode
        // A task of its own, because the one calling this has usually just been cancelled.
        return await Task { () -> String? in
            for _ in 0..<4 {
                do { if try await openCode.interrupt(session) { return nil } } catch {
                    return "OpenCode may still be working on this: \(error.localizedDescription)"
                }
                // Nothing was running. The prompt may only just have been queued, so look again shortly.
                try? await Task.sleep(for: .milliseconds(500))
            }
            return nil
        }.value
    }

    /// The folder chosen under Results if there is one, so OpenCode can look things up there; otherwise an empty
    /// folder of our own. Never the home folder, where an agent could read everything.
    private static func workFolder() throws -> URL {
        var isFolder: ObjCBool = false
        if let chosen = ResultsModel.savedFolder, FileManager.default.fileExists(atPath: chosen.path, isDirectory: &isFolder), isFolder.boolValue { return chosen }
        let own = URL.applicationSupportDirectory.appending(path: "Swan Singer/workspace")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        return own
    }

    private static let patience = 5
    private static let stopped = "Stopped"
    private static let unsaved = "Saved chats could not be read or moved aside, so this session's chats will not be saved."

    private static func isCancel(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    // MARK: Helpers

    static func isOpenCode(_ model: ModelChoice) -> Bool {
        if case .openCode = model.route { true } else { false }
    }

    static func isTool(_ model: ModelChoice) -> Bool {
        if case .tool = model.route { true } else { false }
    }

    private func edit(_ id: UUID? = nil, _ change: (inout Conversation) -> Void) {
        if let index = conversations.firstIndex(where: { $0.id == id ?? selection }) { change(&conversations[index]) }
    }
}

extension ChatModel: TextScreen {
    /// The scenario and your last result go along anyway, so nothing is put in the message box unasked.
    var pullsByItself: Bool { false }
    var holdsPast: Bool { !pulled.isEmpty }

    /// Text waits in the message box for you to look over; nothing is sent until you press Send.
    func take(_ text: String) {
        addToDraft(text)
        broughtText = true
    }

    /// The whole attempt, as plain text.
    func take(_ past: PastInHand) {
        let story = PastLayout.story(past.summary, past.detail)
        if isUntouched { (draft, pulled) = (story, story) } else { addToDraft(story) }
        broughtText = true
    }

    var isUntouched: Bool { draft.isEmpty || draft.utf8.elementsEqual(pulled.utf8) }
}
