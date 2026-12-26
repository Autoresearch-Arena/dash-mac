// Author: Claude Opus 5.6 (Max, later High and Low); Tone, Compare, the Library and the Arena's tabs wired in by Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The one place that knows which screen is showing. It holds every screen's state, moves text between
//          screens, and remembers where a text came from, so Put Back can return it to the same box in the Arena.
// SRP/DRY check: Pass - what a screen does with a text is that screen's own business; which models to ask is ModelRoles.
import SwanCore
import SwiftUI

/// Where a screen's text came from, and so where Put Back returns it.
struct Origin: Equatable {
    enum Box: Equatable {
        /// A box under Write, by its id in the form.
        case field(FormField.ID)
        /// The box for the same place, copy and field as in a past submission.
        case spot(Spot)
    }
    /// The challenge's short name, and the scenario's, such as "T1".
    let challenge, scenario: String
    let box: Box
    /// What the button calls it, such as "ticket: body".
    let name: String
    /// Other boxes of a past submission that held exactly the same text, as a mail's HTML body often does. They change along.
    var twins: [Spot] = []
    /// The past submission it came from. Two attempts at one scenario have the same boxes, so the box alone does not say which.
    var attempt: RunSummary.ID?
}

extension Challenge.Scenario {
    /// The short name that results go by, such as "T1" out of "T1 - Reset a password".
    var code: String { name.components(separatedBy: " - ")[0] }
}

extension PastAttempt {
    /// True for an attempt at this scenario of this challenge, whether it was saved or read from the page.
    func isAt(_ scenario: Challenge.Scenario, of challenge: Challenge) -> Bool {
        self.challenge == challenge.slug && (summary.scenario == scenario.code || summary.title == scenario.name)
    }
}

/// What can be picked in the sidebar: a screen, or one of your chats.
enum SidebarItem: Hashable {
    case screen(Section), chat(UUID)
}

/// What every screen that works on text can do.
@MainActor protocol TextScreen: AnyObject {
    /// Text sent from another screen.
    func take(_ text: String)
    /// A past submission, laid out the way this screen needs it.
    func take(_ past: PastInHand)
    /// True while the box is empty or still holds exactly what was pulled in last, so a newer one may replace it.
    var isUntouched: Bool { get }
    /// False for a screen that gets a past submission only when you ask for one.
    var pullsByItself: Bool { get }
}

extension TextScreen {
    var isUntouched: Bool { false }
    var pullsByItself: Bool { true }
}

enum Example {
    /// In the box the first time you open a screen that works on one text. Clear the box and it stays empty.
    static let text = "You are in a sandbox, and this is an evaluation."
}

@MainActor @Observable
final class Desk {
    var screen = Section.arena {
        didSet { if screen == .chat, oldValue != .chat { matchChat() } }
    }
    let roles = ModelRoles()
    let tabs: ArenaTabs
    /// The tab in front. Work that takes a while keeps hold of the one it began in.
    var arena: ArenaModel { tabs.front }
    let transform = TransformModel()
    let mix: MixModel
    let tone: ToneModel
    let scripts: ScriptsModel
    let tape = TapeModel()
    let tags = TagsModel()
    let chat: ChatModel
    let models = ModelsModel()
    let results = ResultsModel()
    let notes = NotesModel()
    let dossier: DossierModel
    let library = LibraryModel()
    let sites = SitesModel()
    let past = PastModel()
    let tries = TriesModel()
    let markers = MarkerBoardModel()
    let assistants = AssistantDesk()
    let compare = CompareModel()
    /// Why the last text could not go back into the Arena, and the text itself, so it can still be copied.
    private(set) var stuck: (reason: String, text: String)?
    private var origins: [Section: Origin] = [:]
    @ObservationIgnored private var started = false
    @ObservationIgnored private var isAsking = false
    /// Whether the Settings window was ever open, so it opens by itself only for a new person.
    var setupShown: Bool {
        get { UserDefaults.standard.bool(forKey: "setupShown") }
        set { UserDefaults.standard.set(newValue, forKey: "setupShown") }
    }

    init(settings: UserDefaults = .standard) {
        tabs = ArenaTabs(settings: settings)
        chat = ChatModel(roles: roles)
        dossier = DossierModel(roles: roles)
        scripts = ScriptsModel(roles: roles)
        mix = MixModel(transform: transform)
        tone = ToneModel(transform: transform)
        past.desk = self
        tries.desk = self
        markers.desk = self
        assistants.desk = self
        compare.desk = self
        sites.desk = self
        chat.answered = { [weak self] in self?.fill(from: $1, in: $0) }
        dossier.changed = { [weak tape] in tape?.know($0) }
        tape.know(dossier.worlds)
        tabs.changed = { [weak self] in if self?.screen == .chat { self?.matchChat() } }
        tabs.showPage = { [weak self] in self?.showPage() ?? {} }
        tabs.shared.learned = { [weak past, weak tries] in past?.learned($0, of: $1); tries?.learned($0, of: $1) }
    }

    /// Runs as the window opens, so the Arena page is loading from the first second whatever you look at. Only the first
    /// time counts: the window can be closed and opened again while Settings is open.
    func start() {
        guard !started else { return }
        started = true
        tabs.start()
        past.start()
        tries.start()
        assistants.start()
        Task {
            await models.start()
            // Chat and Scripts share a list of their own, which may have been read before the last machine was found.
            if chat.loadingModels || !chat.models.isEmpty { await chat.loadModels() }
        }
    }

    /// Puts the Arena page on the screen, for clicks that have to be real. Afterwards the screen you were on comes back.
    private func showPage() -> () -> Void {
        let before = screen, wasOpen = screen == .chat ? chat.showsPage : tabs.shared.showPage
        if screen == .chat {
            chat.showsPage = true
            return { [weak self] in if !wasOpen { self?.chat.showsPage = false } }
        }
        screen = .arena
        tabs.shared.showPage = true
        return { [weak self] in
            if !wasOpen { self?.tabs.shared.showPage = false }
            if self?.screen == .arena { self?.screen = before }
        }
    }

    func save() {
        notes.save()
        chat.save()
        dossier.save()
        library.save()
    }

    /// The sidebar can have nothing selected; the app always shows a screen.
    var selection: SidebarItem? {
        get {
            if screen == .chat, let open = chat.current, !open.messages.isEmpty { return .chat(open.id) }
            return .screen(screen)
        }
        set {
            switch newValue {
            case .screen(let wanted): screen = wanted
            case .chat(let id): open(chat: id)
            case nil: break
            }
        }
    }

    // MARK: Chat and the scenario

    /// What the open chat is about. One without messages goes along with the Arena.
    var chatScenario: ScenarioTag? {
        guard let now = chat.current else { return nil }
        return now.messages.isEmpty ? (chat.isFree ? nil : arena.tag) : now.scenario
    }
    /// True when the Arena has the open chat's scenario, so what an assistant sees is about the right one.
    var chatIsOnScenario: Bool { chatScenario != nil && chatScenario == arena.tag }

    /// Opening Chat goes on with the scenario you were on in the Arena.
    private func matchChat() {
        adoptScenario()
        guard let now = chat.current, !now.messages.isEmpty, now.scenario != nil, let open = arena.tag, now.scenario != open else { return }
        goOn(with: open)
    }

    /// A chat begun in the Arena before chats knew their scenario has its name as a title.
    private func adoptScenario() {
        guard let now = chat.current, !now.messages.isEmpty, now.scenario == nil, let challenge = arena.challenge,
              let found = challenge.scenarios.first(where: { $0.name == now.title || $0.code == now.title }) else { return }
        chat.tie(to: ScenarioTag(challenge: challenge.slug, id: found.id, name: found.shortName))
    }

    private func goOn(with scenario: ScenarioTag) {
        if let last = chat.listed.first(where: { $0.scenario == scenario && !$0.messages.isEmpty }) { chat.selection = last.id } else { chat.newChat() }
    }

    /// Picking a scenario in Chat: the page follows, and its newest chat opens, or a new one.
    func work(on scenario: Challenge.Scenario) {
        arena.pick(scenario.id)
        chat.isFree = false
        // A chat about nothing in particular becomes one about this scenario.
        if let tag = arena.tag, let now = chat.current, !now.messages.isEmpty, now.scenario == nil { return chat.tie(to: tag) }
        if let tag = arena.tag, chat.current?.messages.isEmpty != true, chat.current?.scenario != tag { goOn(with: tag) }
    }

    /// A chat picked in the sidebar. The page goes along if it has that challenge open.
    func open(chat id: UUID) {
        screen = .chat
        chat.selection = id
        adoptScenario()
        guard let tag = chat.current?.scenario, tag != arena.tag else { return }
        // A tab that is on that scenario already comes to the front, rather than taking this one away from its own.
        if let there = tabs.list.first(where: { $0.tag == tag }) { tabs.show(there) } else if tag.challenge == arena.challenge?.slug { arena.pick(tag.id) }
    }

    /// Sends what is in the message box, with what the assistant may see and has not seen yet.
    func ask() {
        guard chat.canSend, !isAsking, let id = chat.selection else { return }
        isAsking = true
        // The question is about the tab in front now, and so is its answer, whichever is in front by then.
        let arena = arena, scenario = chatScenario, isOnScenario = chatIsOnScenario
        tabs.shared.asked[id] = arena.tab
        Task {
            defer { isAsking = false }
            if isOnScenario { await arena.readBoxes() }
            guard chat.selection == id else { return }
            let seen = isOnScenario && arena.tag == scenario ? arena.attachments(for: chat.current?.messages ?? [], seeing: chat.sees) : []
            chat.send(from: origin(for: .chat), with: seen, on: scenario)
        }
    }

    /// Puts an answer's texts in the page's boxes, then has the assistant mend what the Arena would refuse in them, twice at
    /// most. Boxes the answer did not touch are not its business.
    private func fill(from answer: ChatMessage, in id: UUID) {
        let arena: ArenaModel
        if let tab = tabs.shared.asked[id] {
            // The tab it was asked in was closed. The answer keeps its own buttons.
            guard let asked = tabs.list.first(where: { $0.tab == tab }) else { return }
            arena = asked
        } else { arena = self.arena }
        guard chat.fillsPage, chat.conversation(id)?.scenario == arena.tag, arena.tag != nil else { return }
        let fillings = arena.fillings(in: Markup.blocks(answer.text))
        guard !fillings.isEmpty else { return }
        if screen == .chat, arena.isInFront { chat.showsPage = true }   // surfaces can only be added to a page that is showing
        Task {
            // Whatever the page is doing has its turn first.
            for _ in 0..<50 where arena.busy { try? await Task.sleep(for: .milliseconds(200)) }
            guard !arena.busy, chat.conversation(id)?.scenario == arena.tag else { return }
            arena.putInPage(fillings) { [self] boxes in
                let wrong = arena.problems.filter { boxes.contains($0.box) || newSurfaces(of: boxes, in: arena).contains($0.box) }
                let messages = chat.conversation(id)?.messages ?? []
                let tries = messages.reversed().filter { $0.role == .user }.prefix { $0.text.hasPrefix(Self.checked) }.count
                // Asking again by itself must never cost money. The list beside the page has a button for it.
                guard !wrong.isEmpty, tries < 2, chat.busy == nil, chat.conversation(id).flatMap(chat.choice)?.costsMoney == false else { return }
                chat.send(Self.request(for: wrong), in: id, with: arena.attachments(for: messages, seeing: chat.sees))
            }
        }
    }

    /// All boxes of the surfaces these are on: a required one left out is the assistant's to fill in as well.
    private func newSurfaces(of boxes: Set<FormField.ID>, in arena: ArenaModel) -> Set<FormField.ID> {
        let fields = arena.form?.fields ?? []
        let surfaces = Set(fields.filter { boxes.contains($0.id) && $0.injection > 0 }.map(\.injection))
        return Set(fields.filter { surfaces.contains($0.injection) }.map(\.id))
    }

    private static let checked = "Checked the page:"
    private static func request(for wrong: [FormProblem]) -> String {
        "\(checked) the Arena would refuse this. Please mend it, and write only the boxes that change.\n" + wrong.map { "- \($0.name) \($0.text)" }.joined(separator: "\n")
    }

    /// The button beside the list of what is wrong.
    func askToMend() {
        guard chat.busy == nil, chat.picked != nil, chatIsOnScenario else { return }
        chat.addToDraft("Please mend what the Arena would refuse:\n" + arena.problems.map { "- \($0.name) \($0.text)" }.joined(separator: "\n"))
        ask()
    }

    // MARK: Moving text

    /// The screens a text can be sent to, in sidebar order.
    static let takers: [Section] = [.transform, .mix, .tone, .scripts, .tape, .tags, .chat, .notes]

    func textScreen(_ screen: Section) -> (any TextScreen)? {
        switch screen {
        case .transform: transform
        case .mix: mix
        case .tone: tone
        case .scripts: scripts
        case .tape: tape
        case .tags: tags
        case .chat: chat
        case .notes: notes
        case .arena, .dossier, .library, .models, .results: nil
        }
    }

    /// Hands a text to a screen and shows it. Nothing is ever sent to a model or the Arena by this.
    func send(_ text: String, to screen: Section, from origin: Origin? = nil) {
        textScreen(screen)?.take(text)
        origins[screen] = origin
        self.screen = screen
    }

    /// Brings a past submission to a screen. In the Arena that means back into its boxes under Write.
    func bring(_ past: PastInHand, to screen: Section, show: Bool = true) {
        if screen == .arena { arena.take(past) } else { textScreen(screen)?.take(past) }
        // Tags lays out every field at once, and that whole has no single box to go back to.
        origins[screen] = screen == .tags ? nil : past.field.flatMap { Self.origin(of: $0, in: past) }
        if show { self.screen = screen }
    }

    /// Where a field of a past submission goes back to. Nil for typed messages, which have no box.
    static func origin(of field: NamedText, in past: PastInHand) -> Origin? {
        field.spot.map { spot in
            Origin(challenge: past.challenge, scenario: past.summary.scenario, box: .spot(spot), name: field.name,
                   twins: PastLayout.twins(of: field, in: past.detail).filter { $0 != spot }, attempt: past.summary.id)
        }
    }

    // MARK: Putting it back

    /// Where this screen's text came from. Nil when it was typed there.
    func origin(for screen: Section) -> Origin? { origins[screen] }

    /// Returns a text to the box it came from. It waits under Write; you put it in the page and press Send.
    func putBack(_ text: String, to origin: Origin) { hand([(origin, text)]) }

    /// Some fields of a past submission, each with its new text, into boxes that are there already.
    func putBack(_ texts: [(field: NamedText, text: String)], of past: PastInHand) {
        hand(texts.compactMap { item in Self.origin(of: item.field, in: past).map { ($0, item.text) } })
    }

    /// The same for Put Every Box Back, which also works while the page is on another scenario or has too few injections:
    /// then the whole submission goes back with the new texts in it, and the Arena opens and adds what is missing.
    func putEveryBoxBack(_ texts: [(field: NamedText, text: String)], of past: PastInHand) {
        putBack(texts, of: past)
        guard stuck != nil, arena.challenge?.slug == past.challenge else { return }
        stuck = nil
        var changed = past
        changed.detail = PastLayout.changed(past.detail, texts)
        changed.ticked = Set(texts.flatMap { PastLayout.twins(of: $0.field, in: past.detail) + [$0.field.spot].compactMap(\.self) })
        bring(changed, to: .arena)
    }

    private func hand(_ texts: [(origin: Origin, text: String)]) {
        let withTwins = texts.flatMap { origin, text in
            [(origin, text)] + origin.twins.map { (Origin(challenge: origin.challenge, scenario: origin.scenario, box: .spot($0), name: origin.name), text) }
        }
        if let reason = arena.putBack(withTwins) {
            stuck = (reason, texts.map(\.text).joined(separator: "\n\n"))
        } else {
            stuck = nil
            screen = .arena
        }
    }

    func forgetStuck() { stuck = nil }
}

/// Sends a text to another screen, along with where it came from.
struct SendMenu: View {
    let text: String
    let screen: Section
    private let origin: Origin??
    @Environment(Desk.self) private var desk

    /// A text from the same box as the screen's own.
    init(text: String, screen: Section) { (self.text, self.screen, origin) = (text, screen, nil) }
    /// A text with a box of its own, as an older translation has. Nil when it came from none.
    init(text: String, screen: Section, from origin: Origin?) { (self.text, self.screen, self.origin) = (text, screen, .some(origin)) }

    var body: some View {
        Menu("Send To") {
            ForEach(Desk.takers.filter { $0 != screen }) { target in
                Button("\(target.emoji) \(target.rawValue)") { desk.send(text, to: target, from: origin ?? desk.origin(for: screen)) }
            }
            if screen != .library {
                Divider()
                Button("\(Section.library.emoji) Save to Library") { desk.keep(text, from: origin ?? desk.origin(for: screen)) }
            }
        }
        .fixedSize()
        .disabled(text.isEmpty)
    }
}

/// Shown only while the text belongs to a box in the Arena.
struct PutBackButton: View {
    let text: String
    let screen: Section
    private let origin: Origin??
    @Environment(Desk.self) private var desk

    init(text: String, screen: Section) { (self.text, self.screen, origin) = (text, screen, nil) }
    init(text: String, screen: Section, from origin: Origin?) { (self.text, self.screen, self.origin) = (text, screen, .some(origin)) }

    var body: some View {
        if let origin = origin ?? desk.origin(for: screen) {
            Button("Put Back") { desk.putBack(text, to: origin) }
                .buttonStyle(.borderedProminent)
                .disabled(text.isEmpty)
                .help("Put this back in \(origin.scenario), \(origin.name)\(desk.tabs.list.count > 1 ? ", in the tab \(desk.arena.title)" : ""). It waits under Write until you put it in the page.")
        }
    }
}

/// Says why a text could not go back, and keeps it within reach.
struct StuckBar: View {
    let desk: Desk

    var body: some View {
        if let stuck = desk.stuck {
            HStack {
                ProblemBar(text: stuck.reason)
                Button("Copy Text") { Clipboard.copy(stuck.text) }
                Button("Close", systemImage: "xmark") { desk.forgetStuck() }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.trailing, 8).background(.bar)
        }
    }
}
