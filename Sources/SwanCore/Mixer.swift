// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Decides which words of a message change, and into what: the ones you set by hand, and out of the rest as many
//          as the slider asks for. Used by the Mix screen.
// SRP/DRY check: Pass - choosing only. Changing a piece is the app's ChainRunner, with DashEngine and Scripts.
import Foundation

/// What a word turns into: one name from the Transform board, or several run one after another.
public struct Look: Codable, Sendable {
    public var steps: [ChainStep]
    public init(_ steps: [ChainStep]) { self.steps = steps }

    /// Stays as it is, whatever the slider says.
    public static let plain = Look([])
}

/// The same steps with the same settings. A step's own id only tells two places in a chain apart.
extension Look: Hashable {
    public static func == (one: Look, other: Look) -> Bool {
        one.steps.elementsEqual(other.steps) { $0.transform == $1.transform && $0.param == $1.param }
    }
    public func hash(into hasher: inout Hasher) {
        for step in steps { hasher.combine(step.transform); hasher.combine(step.param) }
    }
}

/// How the words you did not set by hand change. Nothing in it belongs to one message, so it can be saved and used again.
public struct Mix: Codable, Sendable, Hashable {
    /// Taken in turn, so each gets about as many words as the others.
    public var looks: [Look] = []
    /// The share of those words that changes, from 0 to 1.
    public var amount = 0.4
    /// Neighbours with the same look are changed as one piece, with the space between them.
    public var joins = false
    public init() {}
}

public struct SavedMix: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public var mix: Mix
    public var id: String { name }
    public init(name: String, mix: Mix) { (self.name, self.mix) = (name, mix) }
}

public struct MixWord: Sendable, Hashable {
    /// Where it is in the message, counted as the Mac's text boxes count.
    public let range: NSRange
    public let text: String
    /// Part of an address, a {{marker}} or an HTML tag. The slider leaves it alone; you can still set it by hand.
    public let isKept: Bool
    public init(range: NSRange, text: String, isKept: Bool) { (self.range, self.text, self.isKept) = (range, text, isKept) }
}

/// A piece of the message that is changed in one go: a word, or neighbours joined.
public struct MixRun: Sendable, Hashable {
    public let range: NSRange
    public let text: String
    public let look: Look
    /// The words in it, by number.
    public let words: ClosedRange<Int>
    public init(range: NSRange, text: String, look: Look, words: ClosedRange<Int>) {
        (self.range, self.text, self.look, self.words) = (range, text, look, words)
    }
}

public enum Mixer {
    /// The words of a message, in order. Spaces, punctuation and emoji are between them and never change.
    public static func words(in text: String) -> [MixWord] { [] }   // Stand-in

    /// The look of every word that has one, by its number. Raising the amount only adds words, and typing elsewhere in the
    /// message does not deal them out anew. Another `shuffle` picks others.
    public static func looks(for words: [MixWord], byHand: [Int: Look], mix: Mix, shuffle: Int) -> [Int: Look] { byHand }   // Stand-in

    /// The pieces to change, in order. Words that stay as they are have none.
    public static func runs(in text: String, words: [MixWord], looks: [Int: Look], joins: Bool) -> [MixRun] { [] }   // Stand-in

    /// What you set by hand, moved along with its words after the message was edited.
    public static func carry(_ byHand: [Int: Look], from old: [MixWord], to new: [MixWord]) -> [Int: Look] { [:] }   // Stand-in
}
