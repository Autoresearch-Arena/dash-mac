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

/// The scripts that have a letter table of our own so far.
public enum Scripts {
    public static let all: [Script] = [
        Script(id: "Cyrl", name: "Cyrillic", sample: "Жд Юя", reading: .leftToRight, alphabets: ["Cyrillic"], respells: true),
        Script(id: "Grek", name: "Greek", sample: "αβγδθ", reading: .leftToRight, alphabets: ["Greek"], respells: true),
        Script(id: "Armn", name: "Armenian", sample: "Աբգդե", reading: .leftToRight, alphabets: ["Armenian"], respells: true),
        Script(id: "Geor", name: "Georgian", sample: "აბგდე", reading: .leftToRight, respells: true),
        Script(id: "Deva", name: "Devanagari", sample: "अकखगघ", reading: .leftToRight, alphabets: ["Devanagari"], respells: true),
        Script(id: "Beng", name: "Bengali", sample: "অকশবল", reading: .leftToRight, alphabets: ["Bengali"], respells: true),
        Script(id: "Viet", name: "Vietnamese marks", sample: "ầệỉợữ", reading: .leftToRight, respells: true,
               note: "English with Vietnamese marks on it. It is not Vietnamese."),
        Script(id: "Mong", name: "Mongolian", sample: "ᠮᠣᠩᠭᠣᠯ", reading: .topToBottom, respells: true,
               note: "Traditional Mongolian. Its columns run from left to right."),
    ]
    public static func script(_ id: String) -> Script? { all.first { $0.id == id } }

    /// The same words in that script's letters. Text it has no letters for stays as it is.
    public static func respell(_ text: String, in script: Script) -> String {
        LetterTables.all[script.id]?.respell(text) ?? text
    }

    /// How a chain step names a script, such as "script:Arab". These steps are run by the app, not the website's engine.
    public static let prefix = "script:"
}
