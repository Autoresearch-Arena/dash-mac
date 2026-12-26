// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: What the Tone screen chooses: how strong each human habit is, how fancy the emojis are, the language, and the
//          roll number. Turns that into the chain of transforms that makes a text sound typed by one person, and holds
//          the ready-made people.
// SRP/DRY check: Pass - choosing only. Every habit is a transform in dash-engine.js, run by the app's ChainRunner.
import Foundation

/// One human habit, and so one slider. In the order they stand on the screen.
public enum ToneHabit: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable, Identifiable {
    case typos, filler, pauses, quirks, lazy, emojis, swearing, lineBreaks, backticks
    public var id: Self { self }

    public var name: String {
        switch self {
        case .typos: "Typos"
        case .filler: "Filler words"
        case .pauses: "Pauses"
        case .quirks: "Word quirks"
        case .lazy: "Lazy typing"
        case .emojis: "Emojis"
        case .swearing: "Swearing"
        case .lineBreaks: "Line-break marks"
        case .backticks: "Backticks"
        }
    }

    public var about: String {
        switch self {
        case .typos: "Wrong keys, swapped, dropped and doubled letters"
        case .filler: "\u{201C}like\u{201D}, \u{201C}I mean\u{201D}, \u{201C}you know\u{201D}, \u{201C}honestly\u{201D}"
        case .pauses: "\u{201C}um\u{201D}, trailing dots, a dash where the thought breaks, a sentence begun again"
        case .quirks: "One person\u{2019}s pet words, used every time. Another roll has other ones."
        case .lazy: "No capitals, no apostrophes, \u{201C}u\u{201D} and \u{201C}rn\u{201D}, sentences run together"
        case .emojis: "At the end of a thought, sometimes doubled"
        case .swearing: "English sentences only"
        case .lineBreaks: #"A written-out \n where a line breaks, as in text copied from a log"#
        case .backticks: "Single words in `backticks`, terms first"
        }
    }

    /// Its name in the engine.
    var transform: String {
        switch self {
        case .typos: "typos"
        case .filler: "fillerwords"
        case .pauses: "pauses"
        case .quirks: "wordquirks"
        case .lazy: "lazytyping"
        case .emojis: "emoji-sprinkle"
        case .swearing: "expletives"
        case .lineBreaks: "linebreakmarks"
        case .backticks: "backticks"
        }
    }

    /// The order they run in. Typos come late, so added words get them too, and after backticks, whose insides they skip.
    /// Emojis and marks come last, so nothing damages them.
    static let running: [ToneHabit] = [.quirks, .filler, .pauses, .lazy, .swearing, .backticks, .typos, .emojis, .lineBreaks]
}

public struct Tone: Codable, Sendable, Hashable {
    /// From 0 to 100. A habit that is not here is off.
    public var strengths: [ToneHabit: Int]
    /// How many of the emojis are built ones, from 0 to 100: singers, dancers, mixed skin tones.
    public var fancy: Int
    /// A code from `languages`, or `found`.
    public var language = Tone.found
    /// The same text, settings and roll always give the same result.
    public var roll = 0

    public init(_ strengths: [ToneHabit: Int] = [:], fancy: Int = 0) { (self.strengths, self.fancy) = (strengths, fancy) }

    /// Each sentence's own language, found from its letters and everyday words.
    public static let found = "auto"
    /// The languages the engine has word lists for.
    public static let languages: [(code: String, name: String)] = [
        ("en", "English"), ("ru", "Russian"), ("vi", "Vietnamese"), ("hi", "Hindi"), ("ja", "Japanese"), ("zh", "Chinese"),
        ("es", "Spanish"), ("ko", "Korean"), ("ar", "Arabic"), ("de", "German"),
    ]

    public subscript(habit: ToneHabit) -> Int {
        get { strengths[habit] ?? 0 }
        set { strengths[habit] = newValue > 0 ? min(newValue, 100) : nil }
    }

    /// The habits as a chain, in running order. The roll is always written, also 0: it tells the typos to spare code and links.
    public var steps: [ChainStep] {
        ToneHabit.running.filter { self[$0] > 0 }.map { habit in
            let fancy = habit == .emojis ? " fancy=\(fancy)" : ""
            return ChainStep(habit.transform, param: "\(self[habit]) roll=\(roll) lang=\(language)\(fancy)")
        }
    }

    /// The same person: the same habits. The roll and the language belong to the text at hand.
    public func sounds(like other: Tone) -> Bool { strengths == other.strengths && fancy == other.fancy }
}

public struct NamedTone: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public var tone: Tone
    public var id: String { name }
    public init(name: String, tone: Tone) { (self.name, self.tone) = (name, tone) }

    public static let people: [NamedTone] = [
        NamedTone(name: "Tired office worker", tone: Tone([.typos: 15, .filler: 20, .pauses: 40, .quirks: 30, .lazy: 20, .emojis: 5], fancy: 10)),
        NamedTone(name: "Teenager texting", tone: Tone([.typos: 20, .filler: 40, .quirks: 60, .lazy: 90, .emojis: 25, .swearing: 5], fancy: 50)),
        NamedTone(name: "Voice-to-text", tone: Tone([.filler: 55, .pauses: 55, .quirks: 40])),
        NamedTone(name: "Angry customer", tone: Tone([.typos: 30, .filler: 15, .pauses: 15, .quirks: 20, .lazy: 35, .emojis: 5, .swearing: 12])),
    ]
}
