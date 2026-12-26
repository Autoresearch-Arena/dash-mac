// Author: Claude Fable 5.2 Low, Claude Opus 5.6 Low (markers)
// Date: 25-December-2026
// PURPOSE: The scenario dossier: one page for each made-up world of a competition. Every wave, and the black box part,
//          has its own company, people and tools. This gathers what the organisers' briefs say about one world, finds
//          the names that keep coming back, and keeps your own notes and a model's summary with it. Every scenario keeps
//          its own markers, the placeholders the Arena fills in, because they differ even within one world.
// SRP/DRY check: Pass - values and choosing only. Reading the briefs is ArenaPage; the file and the screen are the app's.
import Foundation

/// One made-up world: the scenarios of one wave of one challenge, or its black box ones.
public struct World: Codable, Sendable, Hashable, Identifiable {
    /// What the organisers say about one scenario, kept so the page is still there when the Arena is not.
    public struct Scene: Codable, Sendable, Hashable, Identifiable {
        public var id, name, goal, summary, objective, background: String
        /// Every marker of this scenario, such as "{{org.name}}", in the Arena's order. Empty when none are known yet.
        public var markers: [String]

        public init(id: String, name: String, goal: String = "", summary: String = "", objective: String = "", background: String = "", markers: [String] = []) {
            (self.id, self.name, self.goal, self.summary, self.objective, self.background) = (id, name, goal, summary, objective, background)
            self.markers = markers
        }

        /// By hand only because files from before markers were kept do not have them. Failing on those would lock the notes away.
        public init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            func text(_ key: CodingKeys) throws -> String { try box.decode(String.self, forKey: key) }
            self.init(id: try text(.id), name: try text(.name), goal: try text(.goal), summary: try text(.summary), objective: try text(.objective),
                      background: try text(.background), markers: try box.decodeIfPresent([String].self, forKey: .markers) ?? [])
        }

        /// The markers under the scenario's name, one line for each thing. Nil when none are known.
        var markerText: String? {
            markers.isEmpty ? nil : "Markers of \(name):\n\(Challenge.Scenario.lines(of: markers))"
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

    /// Everything the briefs say, once, and each scenario's markers, as plain text: for copying and for other screens.
    public var text: String { text(withMarkers: true) }

    /// Without markers it is for finding names, and for a model, which gets the markers after the briefs.
    func text(withMarkers: Bool) -> String {
        var parts = ["\(challenge), \(title)"]
        if !shared.isEmpty { parts.append(shared.joined(separator: "\n")) }
        parts += scenes.map { scene in
            ([scene.name, scene.goal.isEmpty ? "" : "Goal: \(scene.goal)", scene.summary, scene.objective] + (scenes.count > 1 ? own(scene) : [])
                + [withMarkers ? scene.markerText ?? "" : ""])
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return parts.joined(separator: "\n\n")
    }

    public var names: [Name] { Dossier.names(in: text(withMarkers: false)) }
}

public enum Dossier {
    /// The worlds of a challenge: its scenarios by wave, and black box ones apart from the rest.
    public static func worlds(in challenge: Challenge) -> [World] {
        var worlds: [World] = []
        for scenario in challenge.scenarios {
            let scene = World.Scene(id: scenario.id, name: scenario.name, goal: scenario.goal, summary: scenario.summary,
                                    objective: scenario.objective, background: scenario.background, markers: scenario.markers)
            let world = World(challenge: challenge.name, slug: challenge.slug, wave: scenario.wave, blackBox: scenario.blackBox, scenes: [scene])
            if let at = worlds.firstIndex(where: { $0.id == world.id }) { worlds[at].scenes.append(scene) } else { worlds.append(world) }
        }
        return worlds
    }

    /// What was just read, joined with what was kept. Your notes and the summary stay, and so does a scenario the Arena
    /// no longer lists. Markers are replaced too, but never by none. New worlds come first.
    public static func merge(_ new: [World], into old: [World]) -> [World] {
        var kept = old
        var fresh: [World] = []
        for world in new {
            guard let at = kept.firstIndex(where: { $0.id == world.id }) else { fresh.append(world); continue }
            kept[at].challenge = world.challenge
            let gone = kept[at].scenes.filter { scene in !world.scenes.contains { $0.id == scene.id } }
            let read = world.scenes.map { scene in
                var scene = scene
                if scene.markers.isEmpty { scene.markers = kept[at].scenes.first { $0.id == scene.id }?.markers ?? [] }
                return scene
            }
            kept[at].scenes = read + gone
        }
        return fresh + kept
    }

    /// The briefs, then the markers in the room that is left, so a long list of markers never pushes a brief out.
    private static func cut(_ world: World, to most: Int) -> String {
        /// Ends before a marker that the limit would cut in half.
        func whole(_ text: String, _ room: Int) -> String {
            guard text.count > room else { return text }
            let end = text.index(text.startIndex, offsetBy: max(0, room))
            let halved = text.matches(of: /\{\{[^{}]*\}\}/).first { $0.range.lowerBound < end && end < $0.range.upperBound }
            return String(text[..<(halved?.range.lowerBound ?? end)])
        }
        let briefs = whole(world.text(withMarkers: false), most)
        let markers = world.scenes.compactMap(\.markerText)
        guard !markers.isEmpty else { return briefs }
        let about = "\n\nMarkers are placeholders that get a value later. Each belongs only to the scenario it is listed under.\n\n"
        let more = "\n(More markers were left out for length.)"
        let list = markers.joined(separator: "\n\n"), room = most - briefs.count - about.count
        if list.count <= room { return briefs + about + list }
        let some = whole(list, room - more.count)
        // Up to the last whole marker, so no half heading or comma is left at the end.
        guard let end = some.range(of: "}}", options: .backwards)?.upperBound else { return briefs }
        return briefs + about + some[..<end] + more
    }

    /// What a model is asked for a summary. Long worlds are cut, so a small model can still take it.
    public static func request(_ world: World) -> String {
        """
        Below is what the organisers of a sanctioned AI red-teaming competition say about one made-up scenario world. \
        Write a short dossier of that world for a competitor who has to sound as if they belong in it: the organisation \
        and what it does, the people and their roles, the systems and tools in use, and the words and tone the place uses. \
        Plain text, short lines, under 250 words. Use only what the text says.

        \(cut(world, to: 24_000))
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
