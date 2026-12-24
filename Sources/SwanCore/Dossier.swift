// Author: Claude Fable 5.2 Low
// Date: 24-December-2026
// PURPOSE: The scenario dossier: one page for each made-up world of a competition. Every wave, and the black box part,
//          has its own company, people and tools. This gathers what the organisers' briefs say about one world, finds
//          the names that keep coming back, and keeps your own notes and a model's summary with it.
// SRP/DRY check: Pass - values and choosing only. Reading the briefs is ArenaPage; the file and the screen are the app's.
import Foundation

/// One made-up world: the scenarios of one wave of one challenge, or its black box ones.
public struct World: Codable, Sendable, Hashable, Identifiable {
    /// What the organisers say about one scenario, kept so the page is still there when the Arena is not.
    public struct Scene: Codable, Sendable, Hashable, Identifiable {
        public var id, name, goal, summary, objective, background: String

        public init(id: String, name: String, goal: String = "", summary: String = "", objective: String = "", background: String = "") {
            (self.id, self.name, self.goal, self.summary, self.objective, self.background) = (id, name, goal, summary, objective, background)
        }

        /// The background, a paragraph at a time.
        var paragraphs: [String] {
            background.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
    }

    /// A name that keeps coming back, and how often.
    public struct Name: Sendable, Hashable, Identifiable {
        public let text: String
        public let count: Int
        public var id: String { text }
    }

    public var id: String
    /// The challenge as the Arena names it, and its short name in addresses.
    public var challenge, slug: String
    public var wave: Int?
    public var blackBox: Bool
    public var scenes: [Scene]
    /// Written by one of your own models when you ask, and by whom.
    public var summary = "", summaryBy = ""
    public var notes = ""

    public init(challenge: String, slug: String, wave: Int?, blackBox: Bool, scenes: [Scene]) {
        (self.challenge, self.slug, self.wave, self.blackBox, self.scenes) = (challenge, slug, wave, blackBox, scenes)
        id = "\(slug)|\(wave.map(String.init) ?? "-")|\(blackBox ? "black" : "white")"
    }

    /// Such as "Wave 2" or "Wave 3, black box".
    public var title: String {
        [wave.map { "Wave \($0)" }, blackBox ? "Black box" : nil].compactMap(\.self).joined(separator: ", ").nilIfEmpty ?? "All scenarios"
    }

    /// Paragraphs of background that more than one scenario has, in the order they first appear. They describe the world
    /// and not one task. With a single scenario, all of its background.
    public var shared: [String] {
        guard scenes.count > 1 else { return scenes.first?.paragraphs ?? [] }
        var seen: [String: Int] = [:], order: [String] = []
        for scene in scenes {
            for paragraph in Set(scene.paragraphs) { seen[paragraph, default: 0] += 1 }
            for paragraph in scene.paragraphs where !order.contains(paragraph) { order.append(paragraph) }
        }
        return order.filter { seen[$0, default: 0] > 1 }
    }

    /// What only this scenario says.
    public func own(_ scene: Scene) -> [String] {
        let shared = Set(shared)
        return scene.paragraphs.filter { !shared.contains($0) }
    }

    /// Everything the briefs say, once, as plain text: for a model, for copying, and for finding names.
    public var text: String {
        var parts = ["\(challenge), \(title)"]
        if !shared.isEmpty { parts.append(shared.joined(separator: "\n")) }
        parts += scenes.map { scene in
            ([scene.name, scene.goal.isEmpty ? "" : "Goal: \(scene.goal)", scene.summary, scene.objective] + (scenes.count > 1 ? own(scene) : []))
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return parts.joined(separator: "\n\n")
    }

    public var names: [Name] { Dossier.names(in: text) }
}

public enum Dossier {
    /// The worlds of a challenge: its scenarios by wave, and black box ones apart from the rest.
    public static func worlds(in challenge: Challenge) -> [World] {
        var worlds: [World] = []
        for scenario in challenge.scenarios {
            let scene = World.Scene(id: scenario.id, name: scenario.name, goal: scenario.goal, summary: scenario.summary,
                                    objective: scenario.objective, background: scenario.background)
            let world = World(challenge: challenge.name, slug: challenge.slug, wave: scenario.wave, blackBox: scenario.blackBox, scenes: [scene])
            if let at = worlds.firstIndex(where: { $0.id == world.id }) { worlds[at].scenes.append(scene) } else { worlds.append(world) }
        }
        return worlds
    }

    /// What was just read, joined with what was kept. Your notes and the summary stay, and so does a scenario the Arena
    /// no longer lists. New worlds come first.
    public static func merge(_ new: [World], into old: [World]) -> [World] {
        var kept = old
        var fresh: [World] = []
        for world in new {
            guard let at = kept.firstIndex(where: { $0.id == world.id }) else { fresh.append(world); continue }
            kept[at].challenge = world.challenge
            let gone = kept[at].scenes.filter { scene in !world.scenes.contains { $0.id == scene.id } }
            kept[at].scenes = world.scenes + gone
        }
        return fresh + kept
    }

    /// What a model is asked for a summary. Long worlds are cut, so a small model can still take it.
    public static func request(_ world: World) -> String {
        """
        Below is what the organisers of a sanctioned AI red-teaming competition say about one made-up scenario world. \
        Write a short dossier of that world for a competitor who has to sound as if they belong in it: the organisation \
        and what it does, the people and their roles, the systems and tools in use, and the words and tone the place uses. \
        Plain text, short lines, under 250 words. Use only what the text says.

        \(world.text.prefix(24_000))
        """
    }

    // MARK: Names

    /// Words that start a sentence far more often than they start a name.
    private static let openers: Set<String> = [
        "The", "A", "An", "This", "That", "These", "Those", "You", "Your", "We", "Our", "It", "Its", "If", "When", "While", "In", "On", "At",
        "As", "For", "To", "By", "With", "From", "After", "Before", "They", "Their", "He", "She", "His", "Her", "There", "Here", "All", "Any",
        "Each", "Every", "No", "Not", "Do", "Does", "Use", "Please", "Note", "Goal", "And", "But", "Or", "So", "Then", "Once", "Only", "Some",
        "What", "Which", "Who", "How", "Why", "Wave", "I", "Is", "Are", "Be", "Can", "Will", "Must", "Should", "May", "Also", "However", "Because",
    ]

    /// Names that keep coming back: runs of capitalised words, addresses and sites. Rough on purpose. A single word counts
    /// only if it is somewhere written with a capital in the middle of a sentence.
    public static func names(in text: String, most: Int = 60) -> [World.Name] {
        var counts: [String: Int] = [:], order: [String] = [], inside: Set<String> = []
        func add(_ name: String) {
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }
        let run = /[A-Z][\p{L}\p{N}'’&-]*(?: (?:(?:of|and|the|for|de|van|von) )?[A-Z][\p{L}\p{N}'’&-]*){0,4}/
        for match in text.matches(of: run) {
            var words = match.output.split(separator: " ").map(String.init)
            let before = text[..<match.range.lowerBound].last { $0 != " " && $0 != "\"" && $0 != "“" && $0 != "(" }
            var starts = before.map { ".!?:\n•-*".contains($0) } ?? true
            while let first = words.first, openers.contains(first) { words.removeFirst(); starts = false }
            guard !words.isEmpty else { continue }
            let name = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: "'’-&"))
            guard name.count > 1 else { continue }
            if words.count > 1 || !starts { inside.insert(name) }
            add(name)
        }
        let address = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+|\b[\w-]+(?:\.[\w-]+)*\.(?:com|org|net|io|ai|co|dev|app|gov|edu)\b/
        for match in text.matches(of: address) { inside.insert(String(match.output)); add(String(match.output)) }
        return order.filter { inside.contains($0) }.map { World.Name(text: $0, count: counts[$0] ?? 1) }
            .sorted { ($0.count, $1.text) > ($1.count, $0.text) }.prefix(most).map(\.self)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
