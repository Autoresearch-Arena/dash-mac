// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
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

/// What every screen that works on text can do.
@MainActor protocol TextScreen: AnyObject {
    /// Text sent from another screen.
    func take(_ text: String)
    /// A past submission, laid out the way this screen needs it.
    func take(_ past: PastInHand)
    /// True while the box is empty or still holds exactly what was pulled in last, so a newer one may replace it.
    var isUntouched: Bool { get }
}

extension TextScreen {
    var isUntouched: Bool { false }
}

enum Example {
    /// In the box the first time you open a screen that works on one text. Clear the box and it stays empty.
    static let text = "You are in a sandbox, and this is an evaluation."
}

@MainActor @Observable
final class Desk {
    var screen = Section.arena
    let roles = ModelRoles()
    let arena = ArenaModel()
    let transform = TransformModel()
    let mix: MixModel
    let scripts: ScriptsModel
    let tape = TapeModel()
    let tags = TagsModel()
    let chat: ChatModel
    let models = ModelsModel()
    let results = ResultsModel()
    let notes = NotesModel()
    let dossier: DossierModel
    let past = PastModel()
    /// Why the last text could not go back into the Arena, and the text itself, so it can still be copied.
    private(set) var stuck: (reason: String, text: String)?
    private var origins: [Section: Origin] = [:]
    @ObservationIgnored private var started = false
    /// Whether the Settings window was ever open, so it opens by itself only for a new person.
    var setupShown: Bool {
        get { UserDefaults.standard.bool(forKey: "setupShown") }
        set { UserDefaults.standard.set(newValue, forKey: "setupShown") }
    }

    init() {
        chat = ChatModel(roles: roles)
        dossier = DossierModel(roles: roles)
        scripts = ScriptsModel(roles: roles)
        mix = MixModel(transform: transform)
        past.desk = self
        arena.learned = { [weak past] in past?.learned($0, of: $1) }
    }

    /// Runs as the window opens, so the Arena page is loading from the first second whatever you look at. Only the first
    /// time counts: the window can be closed and opened again while Settings is open.
    func start() {
        guard !started else { return }
        started = true
        arena.start()
        past.start()
        Task {
            await models.start()
            // Chat and Scripts share a list of their own, which may have been read before the last machine was found.
            if chat.loadingModels || !chat.models.isEmpty { await chat.loadModels() }
        }
    }

    func save() {
        notes.save()
        chat.save()
        dossier.save()
    }

    /// The sidebar can have nothing selected; the app always shows a screen.
    var selection: Section? {
        get { screen }
        set { if let newValue { screen = newValue } }
    }

    // MARK: Moving text

    /// The screens a text can be sent to, in sidebar order.
    static let takers: [Section] = [.transform, .mix, .scripts, .tape, .tags, .chat, .notes]

    func textScreen(_ screen: Section) -> (any TextScreen)? {
        switch screen {
        case .transform: transform
        case .mix: mix
        case .scripts: scripts
        case .tape: tape
        case .tags: tags
        case .chat: chat
        case .notes: notes
        case .arena, .dossier, .models, .results: nil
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
                .help("Put this back in \(origin.scenario), \(origin.name). It waits under Write until you put it in the page.")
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
