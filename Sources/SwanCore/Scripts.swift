// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: The world's scripts, grouped by the direction they are read in, and respelling: the same words in another
//          script's letters, done on this Mac. Used by the Scripts screen and by Transform's Scripts group.
// SRP/DRY check: Pass - translating is Translator.swift; letter tables macOS does not have are LetterTables.swift.
import Foundation

public enum Reading: String, Codable, Sendable, CaseIterable { case rightToLeft, topToBottom, leftToRight }

public struct Script: Sendable, Hashable, Identifiable {
    /// The standard four-letter code, such as "Arab".
    public let id: String
    public let name: String
    /// A few of its own letters, shown on its tile.
    public let sample: String
    public let reading: Reading
    /// The alphabets in the website's language list that belong to it. Empty when nothing translates into it.
    public let alphabets: [String]
    public let respells: Bool
    /// Anything worth knowing, such as columns that run left to right. Often empty.
    public let note: String

    public init(id: String, name: String, sample: String, reading: Reading, alphabets: [String] = [], respells: Bool, note: String = "") {
        (self.id, self.name, self.sample, self.reading) = (id, name, sample, reading)
        (self.alphabets, self.respells, self.note) = (alphabets, respells, note)
    }
}

/// Only Cyrillic so far; the other scripts are still to be filled in.
public enum Scripts {
    public static let all: [Script] = [
        Script(id: "Cyrl", name: "Cyrillic", sample: "Жд Юя", reading: .leftToRight, alphabets: ["Cyrillic"], respells: true),
    ]
    public static func script(_ id: String) -> Script? { all.first { $0.id == id } }

    /// The same words in that script's letters. Text it has no letters for stays as it is.
    public static func respell(_ text: String, in script: Script) -> String {
        LetterTables.all[script.id]?.respell(text) ?? text
    }

    /// How a chain step names a script, such as "script:Arab". These steps are run by the app, not the website's engine.
    public static let prefix = "script:"
}
