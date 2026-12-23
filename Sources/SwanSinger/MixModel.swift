// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: State behind the Mix screen: one message, the words you set by hand, the mix the slider deals out over the rest,
//          the mixed text, and the mixes you saved by name. All of it is remembered between launches.
// SRP/DRY check: Pass - which words change is SwanCore's Mixer, changing them is ChainRunner, the names are TransformModel's.
import AppKit
import SwanCore
import Observation

/// A piece that changed: where it was in the message, and where it is in the mixed text.
struct MixChange: Hashable, Sendable {
    let before, after: NSRange
    let isByHand: Bool
}

@MainActor @Observable
final class MixModel {
    var input = ""   // Stand-in
    private(set) var words: [MixWord] = []
    /// The words the next click on a name works on, by number. Empty while The Rest is lit.
    private(set) var lit: Set<Int> = []
    private(set) var byHand: [Int: Look] = [:]
    private(set) var mix = Mix()
    private(set) var saved: [SavedMix] = []

    private(set) var output = ""
    private(set) var changes: [MixChange] = []
    private(set) var problem: String?

    /// The filter box over the names, and what it finds. Nil while the box is empty.
    var query = ""   // Stand-in
    private(set) var matches: Set<String>?

    /// The window's own, so Undo in the Edit menu reaches the mix.
    @ObservationIgnored weak var undo: UndoManager?
    /// Has the names, and the engine that runs them.
    let transform: TransformModel

    init(transform: TransformModel) { self.transform = transform }

    func start() async { await transform.start() }   // Stand-in

    // MARK: Lighting

    /// Lights every word these places touch. A place without length is the insertion point after a click.
    func light(_ places: [NSRange]) {}   // Stand-in
    func lightRest() { lit = [] }

    // MARK: Changing the words that are lit

    /// The look the lit words share. Nil when they differ, have none, or no word is lit.
    var litLook: Look? { nil }   // Stand-in
    var litIsByHand: Bool { lit.contains { byHand[$0] != nil } }
    func keepPlain() {}   // Stand-in
    /// Back to whatever the slider says.
    func letGo() {}   // Stand-in
    /// Gives the lit words, or The Rest, the whole chain that is on the Transform screen now.
    func useChain() {}   // Stand-in

    // MARK: The rest

    /// How many words the slider may change, and how many it does.
    var counts: (changed: Int, free: Int) { (0, 0) }   // Stand-in
    func setAmount(_ amount: Double) { mix.amount = amount }   // Stand-in
    func setJoins(_ joins: Bool) { mix.joins = joins }   // Stand-in
    func remove(_ look: Look) {}   // Stand-in
    /// Other words, same mix.
    func shuffle() {}   // Stand-in
    /// Every word plain again and nothing in The Rest. The message and the saved mixes stay.
    func clear() {}   // Stand-in

    // MARK: A name's own setting

    /// The setting of the last step in the look that was picked last, if it has one.
    var setting: (param: TransformParam, value: String)? { nil }   // Stand-in
    func setParam(_ value: String) {}   // Stand-in

    // MARK: Saved mixes

    /// What Save Mix offers as a name, such as "Cyrillic + Greek, 40%".
    var suggestedName: String { "" }   // Stand-in
    /// False when there is nothing to save.
    var canSave: Bool { false }   // Stand-in
    /// Saves the mix under this name, over an older one of the same name.
    func save(as name: String) {}   // Stand-in
    func use(_ saved: SavedMix) {}   // Stand-in
    func forget(_ saved: SavedMix) {}   // Stand-in

    /// How a look is called on screen, such as "Cyrillic" or "Greek > reverse".
    func name(of look: Look) -> String { look.steps.map(transform.label(for:)).joined(separator: " > ") }
    /// Its first name's group, for the emoji.
    func group(of look: Look) -> String { look.steps.first.map(transform.group(of:)) ?? "" }
}

extension MixModel: BoardOwner {
    var board: [BoardGroup] { transform.board }
    /// The names in use by whatever is lit.
    var current: Set<String> { [] }   // Stand-in
    var firstMatch: String? { nil }   // Stand-in
    func isFaint(_ id: String) -> Bool { matches.map { !$0.contains(id) } ?? false }
    /// Gives the lit words this name. With The Rest lit it adds the name there, or takes it out again. `adding` puts the
    /// name after what is there already, as another step.
    func pick(_ id: String, adding: Bool) {}   // Stand-in
}

extension MixModel: TextScreen {
    func take(_ text: String) { input = text }   // Stand-in
    func take(_ past: PastInHand) {}   // Stand-in
    var isUntouched: Bool { input.isEmpty }   // Stand-in
}
