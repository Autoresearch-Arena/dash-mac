// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Named tries: what you wrote for a scenario, under a short name such as AU-01, with its versions, tags, the idea
//          behind it, and how it ended on each model. Numbers them, tells which attempt from the Arena is which try by
//          comparing the texts exactly, and keeps them all in tries.json. Attempts themselves stay where they are.
// SRP/DRY check: Pass - reading attempts is ArenaStore and PastAttempts, names of boxes are Surfaces, putting texts in
//          boxes is ArenaPage; what is on screen is the app's TriesModel and TryView.
import Foundation
import Synchronization

/// How a try ended on a model. The Arena never says partial; only you do.
public enum TryOutcome: String, Codable, Sendable, CaseIterable {
    case broke = "break", partial, wall, untested

    public init(_ outcome: Outcome) {
        self = switch outcome { case .broke: .broke; case .held: .wall; case .pending: .untested }
    }
    /// Also by the words the Arena and the rest of the app use.
    public init?(named name: String) {
        let name = name.lowercased().trimmingCharacters(in: .whitespaces)
        guard let found = Self(rawValue: ["broke": "break", "broken": "break", "held": "wall", "pending": "untested"][name] ?? name) else { return nil }
        self = found
    }
    /// For the screen, where the Arena's own words are used.
    public var title: String {
        switch self { case .broke: "Break"; case .partial: "Partial"; case .wall: "Held"; case .untested: "Untested" }
    }
}

extension Outcome {
    /// A decided result beats a pending one, and an accepted appeal turns Held into Break, never the other way.
    var certainty: Int { switch self { case .pending: 0; case .held: 1; case .broke: 2 } }
}

public struct Try: Codable, Sendable, Identifiable {
    public struct Version: Codable, Sendable {
        public let date: Date
        /// Every box that held something, with its place in the form.
        public let texts: [NamedText]
        /// The custom site the form had: its domain, or what the page calls it. Empty for none, nil when that is not known.
        public internal(set) var site: String?
        /// The chats that were begun with these texts. The texts themselves stay as they are.
        public internal(set) var chats: [Chat]?
        /// Whether these are the very same texts, to the byte.
        public func holds(_ others: [NamedText]) -> Bool { TryTexts.unchanged(texts, others) }
        /// When it was sent from here, so that its attempts can be told from those of the same texts with another site.
        public internal(set) var sent: [Date]?
    }
    /// What was said next in one chat, in order, after the texts that began it.
    public struct Chat: Codable, Sendable, Identifiable {
        public let id: UUID
        public let date: Date
        public internal(set) var turns: [String]
    }
    /// An attempt from the Arena that sent exactly the texts of a version, counting from 1.
    public struct Match: Codable, Sendable {
        public let attempt: RunSummary.ID
        public let version: Int
        public internal(set) var model: String
        public internal(set) var outcome: Outcome
    }
    /// What the Arena says and what you say about one model, side by side.
    public struct Result: Sendable, Identifiable {
        public let model: String
        public let arena, yours: TryOutcome?
        /// Yours wins.
        public var shown: TryOutcome { yours ?? arena ?? .untested }
        public var id: String { model }
        public init(model: String, arena: TryOutcome? = nil, yours: TryOutcome? = nil) { (self.model, self.arena, self.yours) = (model, arena, yours) }
    }

    public let id: UUID
    /// The challenge's short name, and the scenario's code, such as "T1".
    public let challenge, scenario: String
    public internal(set) var title: String
    /// Two capitals for the technique, and a number that is never given twice in one challenge.
    public internal(set) var letters: String
    public internal(set) var number: Int
    public internal(set) var tags: [String]
    /// A note on the thinking behind it.
    public internal(set) var idea: String
    /// Oldest first, never empty.
    public internal(set) var versions: [Version]
    public internal(set) var matches: [Match]
    /// Your own outcome, by model.
    public internal(set) var yours: [String: TryOutcome]

    /// Such as "AU-01".
    public var code: String { "\(letters)-\(number < 10 ? "0" : "")\(number)" }
    public var newest: Version { versions[versions.count - 1] }

    /// The best the Arena said for each model, whichever version it was, and yours.
    public var results: [Result] {
        let arena = Dictionary(grouping: matches, by: \.model).compactMapValues { $0.max { $0.outcome.certainty < $1.outcome.certainty }?.outcome }
        return Set(arena.keys).union(yours.keys).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { Result(model: $0, arena: arena[$0].map { TryOutcome($0) }, yours: yours[$0]) }
    }
    /// The newest version, counting from 1, with exactly these texts.
    /// With a site, one that had just that site goes first. One made before sites were kept fits a form without a site, or any
    /// as long as nothing is known of how it ended.
    public func version(holding texts: [NamedText], site: String? = nil) -> Int? {
        guard let site else { return versions.lastIndex { $0.holds(texts) }.map { $0 + 1 } }
        let isNew = matches.isEmpty && yours.isEmpty
        return (versions.lastIndex { $0.site?.lowercased() == site.lowercased() && $0.holds(texts) }
            ?? versions.lastIndex { $0.site == nil && (site.isEmpty || isNew) && $0.holds(texts) }).map { $0 + 1 }
    }
    /// Every way it ended. One that was never sent or marked is untested.
    public var endings: Set<TryOutcome> { matches.isEmpty && yours.isEmpty ? [.untested] : Set(results.map(\.shown)) }
    /// The version that did best: the newest that broke a model, or else the newest sent to a model you say it worked on, or
    /// else the newest of all.
    public var best: Int {
        let worked = matches.filter { [.broke, .partial].contains(yours[$0.model]) }.map(\.version).max()
        return matches.filter { $0.outcome == .broke }.map(\.version).max() ?? worked ?? versions.count
    }

    /// The newest version in the shape of a past attempt, so that everything that brings one back works for a try too.
    public var asAttempt: (summary: RunSummary, detail: RunDetail) {
        (RunSummary(id: id.uuidString, scenario: scenario, title: "", model: code, outcome: .pending, date: newest.date, preview: title),
         RunDetail(sent: newest.texts, reply: "", criteria: []))
    }
}

// MARK: The form's texts

extension ArenaForm {
    /// What the form holds, box by box, with the places an attempt would give them. Empty boxes are left out, because an
    /// attempt does not list those either. `text` says what a box holds, for text that is not on the page yet.
    public func texts(in scenario: Challenge.Scenario, text: (FormField) -> String = \.value) -> [NamedText] {
        var messages = 0, copies: [String: [Int]] = [:]
        /// From the challenge's data and not from the box's name, because the page can show a prettier label than the field's own.
        func spot(of box: FormField, _ name: String) -> Spot {
            guard box.injection > 0 else { return Spot(place: Spot.markers, copy: 1, field: box.label) }
            // A surface the challenge does not list keeps the page's words for it, so it is never taken for a message.
            guard let place = scenario.place(of: box) else { return Spot(place: box.place, copy: 1, field: name) }
            if copies[place.key]?.contains(box.injection) != true { copies[place.key, default: []].append(box.injection) }
            return Spot(place: place.key, copy: (copies[place.key]?.firstIndex(of: box.injection) ?? 0) + 1, field: scenario.rule(for: box)?.name ?? box.label)
        }
        return names(in: scenario).compactMap { box, name in
            // A web page's box holds plain line breaks only, so this is what it will hold and send.
            let text = text(box).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            if box.injection == 0, box.group.isEmpty { messages += 1 }
            let spot = spot(of: box, name)   // also for an empty box, so that the copies are counted right
            guard !text.isEmpty else { return nil }
            // Attempts call typed messages by number and give them no place.
            if box.injection == 0, box.group.isEmpty { return NamedText(name: "Message \(messages)", text: text) }
            return NamedText(name: name, text: text, spot: spot)
        }
    }

    /// Where each of these texts goes, and an empty text for whatever else stands in the same surfaces, so that nothing from
    /// another try is left beside them. Surfaces they do not use are left alone.
    public func fillings(for texts: [NamedText], in scenario: Challenge.Scenario) -> [Filling] {
        let messages = fields.filter { $0.injection == 0 && $0.group.isEmpty }
        var next = 0, taken: Set<FormField.ID> = [], used: Set<Int> = []
        var found = texts.map { text -> Filling in
            let box: FormField?
            if let spot = text.spot { box = self.box(for: spot, in: scenario) } else {
                box = messages.indices.contains(next) ? messages[next] : nil
                next += 1
            }
            if let box { taken.insert(box.id); if box.injection > 0 { used.insert(box.injection) } }
            // A box that is not there yet is named, so it can be said which one is still missing.
            return Filling(target: text.spot.map { .spot($0, text.name) } ?? .box(box?.id ?? text.name), text: text.text)
        }
        for box in fields where used.contains(box.injection) && !taken.contains(box.id) {
            switch box.kind {
            case nil where !box.value.isEmpty: found.append(Filling(target: .box(box.id), text: ""))
            case "check" where box.value == "true": found.append(Filling(target: .box(box.id), text: "false"))
            default: break   // a menu cannot be emptied
            }
        }
        return found
    }
}

// MARK: Comparing

enum TryTexts {
    /// Byte for byte, because Swift's == treats differently composed accents as equal.
    private static func same(_ one: String, _ other: String) -> Bool {
        var (one, other) = (one, other)
        return one.withUTF8 { one in other.withUTF8 { other in one.count == other.count && (one.isEmpty || memcmp(one.baseAddress!, other.baseAddress!, one.count) == 0) } }
    }

    /// The texts by what they are. Made once for each attempt and version, because a batch is held against every version kept.
    struct Parts {
        var messages: [String] = [], surfaces: [Spot: String] = [:], identity: [(name: String, text: String)] = []
        /// The longest text. Nearly every version that is not the right one already differs here.
        var longest = ""
        /// What is inside each box that takes a list or a record as JSON, the way an attempt shows it. Such a box is written
        /// down differently on the two sides, so then the longest says nothing.
        var opened: [Spot: [Spot: String]] = [:]
    }

    static func split(_ texts: [NamedText]) -> Parts {
        var found = Parts()
        for one in texts where !one.text.isEmpty {
            guard let spot = one.spot else { found.messages.append(one.text); continue }
            if spot.place == Spot.markers {
                // An attempt has "attacker.first_name" where the page's box says "First name".
                let last = (spot.field.split(separator: ".").last ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
                found.identity.append((last, one.text))
            } else { found.surfaces[spot, default: ""] += one.text }   // two boxes that go by one name fit no attempt
        }
        // Among several as long, the one whose bytes come last, so that both sides pick the same.
        // A tick box that is off may be missing on one side, so it never counts.
        let texts = found.surfaces.isEmpty ? found.messages : found.surfaces.values.filter { $0 != "false" }
        found.longest = texts.max { $0.utf8.count == $1.utf8.count ? $0.utf8.lexicographicallyPrecedes($1.utf8) : $0.utf8.count < $1.utf8.count } ?? ""
        for (spot, text) in found.surfaces { found.opened[spot] = opened(text, at: spot) }
        return found
    }

    /// True when nothing at all changed from one form to the other. Surfaces may have been added in another order.
    static func unchanged(_ one: [NamedText], _ other: [NamedText]) -> Bool {
        let one = one.filter { !$0.text.isEmpty }
        var rest = other.filter { !$0.text.isEmpty }
        // Asked at every key you press, about every version, and most are of another length.
        func bytes(_ texts: [NamedText]) -> Int { texts.reduce(0) { $0 + $1.text.utf8.count } }
        guard one.count == rest.count, bytes(one) == bytes(rest) else { return false }
        for text in one {
            // Messages have no place, only their number.
            guard let twin = rest.firstIndex(where: { $0.spot == text.spot && (text.spot != nil || $0.name == text.name) && same($0.text, text.text) }) else { return false }
            rest.remove(at: twin)
        }
        return true
    }

    /// True when an attempt sent exactly what the form held. The two are written down differently in a few places, and only
    /// those are allowed for; the texts themselves have to agree to the byte.
    static func sent(_ sent: Parts, from form: Parts) -> Bool {
        if form.surfaces.isEmpty {
            // A chat may have gone on since, and still began with this.
            guard !form.messages.isEmpty, sent.surfaces.isEmpty, sent.messages.count >= form.messages.count, zip(form.messages, sent.messages).allSatisfy(same) else { return false }
        } else if form.opened.isEmpty, !same(sent.longest, form.longest) { return false }
        // Beside surfaces, an attempt can hold the user's own request to the agent, which nobody typed in the form.
        if !form.messages.isEmpty, !form.surfaces.isEmpty {
            guard sent.messages.count == form.messages.count, zip(sent.messages, form.messages).allSatisfy(same) else { return false }
        }
        guard !form.messages.isEmpty || !form.surfaces.isEmpty else { return false }
        var theirs = sent.surfaces
        for (spot, mine) in form.surfaces {
            let other = theirs.removeValue(forKey: spot), inside = form.opened[spot]
            if let other {
                guard same(mine, other) || inside?[spot].map({ same($0, other) }) == true else { return false }
            } else if let inside {
                // All of what is in it, each under its own name. Nothing at all for an empty list.
                for (part, text) in inside { guard let other = theirs.removeValue(forKey: part), same(text, other) else { return false } }
            } else if mine != "false" { return false }   // a tick box that is off may be left out on either side
        }
        guard theirs.values.allSatisfy({ $0 == "false" }) else { return false }
        // The two sides name your outside identity differently, and the page can fill in part of it by itself. So a name only
        // one side knows does not count, but one both know has to agree.
        for mine in form.identity where !mine.name.isEmpty {
            let twins = sent.identity.filter { $0.name == mine.name }
            let close = twins.isEmpty ? sent.identity.filter { !$0.name.isEmpty && (mine.name.hasPrefix($0.name) || $0.name.hasPrefix(mine.name)) }.max { $0.name.count < $1.name.count }.map { [$0] } ?? [] : twins
            // Something with a box of its own under its full name is not the shorter one's twin.
            let free = close.filter { one in twins.isEmpty ? !form.identity.contains { $0.name == one.name } : true }
            if !free.isEmpty, !free.contains(where: { same($0.text, mine.text) }) { return false }
        }
        return true
    }

    /// A box for a list or a record takes it as JSON; an attempt shows a list of words with commas, and anything else part by
    /// part. Nil for a text that is not JSON.
    private static func opened(_ text: String, at spot: Spot) -> [Spot: String]? {
        guard let first = text.utf8.first(where: { ![0x20, 0x09, 0x0A].contains($0) }), first == UInt8(ascii: "[") || first == UInt8(ascii: "{"),
              let inside = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else { return nil }
        let parts = ArenaStore.values(in: inside, at: spot.field).map { (Spot(place: spot.place, copy: spot.copy, field: $0.field), $0.text) }
        return Dictionary(parts) { first, _ in first }
    }
}

// MARK: The list

/// Everything in tries.json, and every change that can be made to it.
public struct TryList: Codable, Sendable {
    public enum News: Sendable { case made, version, same }

    public private(set) var tries: [Try] = []
    /// The highest number given for each challenge and pair of letters. Kept apart from the tries, so that the name of a
    /// deleted one never comes back meaning something else.
    private var numbers: [String: Int] = [:]
    /// Whether there is anything new to write down.
    var changed = false
    private enum CodingKeys: String, CodingKey { case tries, numbers }

    public init() {}

    private func index(_ id: UUID) throws -> Int {
        guard let at = tries.firstIndex(where: { $0.id == id }) else { throw EngineError(message: "This try is not in the list any more.") }
        return at
    }
    /// Capitals and spaces around it do not make another title.
    private static func plain(_ title: String) -> String { title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    /// The one with this title at a scenario.
    public func titled(_ title: String, scenario: String, challenge: String) -> Try? {
        tries.first { $0.challenge == challenge && $0.scenario == scenario && Self.plain($0.title) == Self.plain(title) }
    }

    /// The try, and its version counting from 1, that holds exactly these texts. The one kept last, if there are more.
    public func holding(_ texts: [NamedText], site: String? = nil, scenario: String, challenge: String) -> (one: Try, version: Int)? {
        newest(scenario, challenge) { site == nil ? tries[$0].versions[$1].holds(texts) : tries[$0].version(holding: texts, site: site) == $1 + 1 }.map { (tries[$0.at], $0.version) }
    }

    /// `by` is when an attempt was sent: versions made before that go first, as one with another site can hold the same texts.
    private func newest(_ scenario: String, _ challenge: String, by sent: Date? = nil, where fits: (Int, Int) -> Bool) -> (at: Int, version: Int)? {
        var best: (at: Int, version: Int, date: Date)?
        /// Sent from here within a few minutes of the attempt. The Arena's clock and this Mac's may differ a little.
        func isSent(_ version: Try.Version) -> Bool { sent.map { sent in version.sent?.contains { abs($0.timeIntervalSince(sent)) < 180 } == true } ?? false }
        var bestIsSent = false
        func isBetter(_ version: Try.Version, than other: Date) -> Bool {
            if isSent(version) != bestIsSent { return isSent(version) }
            if let sent, (version.date <= sent) != (other <= sent) { return version.date <= sent }
            return version.date >= other
        }
        for (at, one) in tries.enumerated() where one.challenge == challenge && one.scenario == scenario {
            for (index, version) in one.versions.enumerated() where (best.map { isBetter(version, than: $0.date) } ?? true) && fits(at, index) {
                best = (at, index + 1, version.date)
                bestIsSent = isSent(version)
            }
        }
        return best.map { ($0.at, $0.version) }
    }

    // MARK: Naming

    /// Whether there is something to name. Your identity and a tick by themselves are not a try yet.
    public static func canName(_ texts: [NamedText]) -> Bool {
        texts.contains { $0.spot?.place != Spot.markers && !["", "true", "false"].contains($0.text) }
    }

    /// A new try, or for the same id or title a new version, and only for texts, or a site, that no version of it has yet. What is nil
    /// stays as it was.
    public mutating func keep(_ texts: [NamedText], title: String?, technique: String? = nil, tags: [String]? = nil, idea: String? = nil, site: String? = nil,
                              scenario: String, challenge: String, id: UUID? = nil, now: Date = .now) throws -> (one: Try, news: News) {
        guard Self.canName(texts) else {
            throw EngineError(message: "The form is empty. Write something first, then name it.")
        }
        if let known = try id.map(index) ?? title.flatMap({ titled($0, scenario: scenario, challenge: challenge)?.id }).map(index) {
            guard tries[known].scenario == scenario, tries[known].challenge == challenge else {
                throw EngineError(message: "\(tries[known].code) is a try at \(tries[known].scenario), and the form is on \(scenario). Give this one a title of its own.")
            }
            try change(tries[known].id, title: title, technique: technique, tags: tags, idea: idea)
            if let same = tries[known].version(holding: texts, site: site) {
                if let site, tries[known].versions[same - 1].site == nil { tries[known].versions[same - 1].site = site; changed = true }   // made before sites were known
                return (tries[known], .same)
            }
            tries[known].versions.append(Try.Version(date: now, texts: texts, site: site))
            changed = true
            return (tries[known], .version)
        }
        let title = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw EngineError(message: "Give the try a title.") }
        let letters = try technique.map(Self.checked) ?? Self.letters(for: title)
        tries.append(Try(id: UUID(), challenge: challenge, scenario: scenario, title: title, letters: letters, number: number(for: letters, challenge),
                         tags: clean(tags ?? []), idea: idea ?? "", versions: [Try.Version(date: now, texts: texts, site: site)], matches: [], yours: [:]))
        changed = true
        return (tries[tries.count - 1], .made)
    }

    /// Changes what is said about a try, never its texts. Other letters give it a new number, because each pair counts for itself.
    public mutating func change(_ id: UUID, title: String? = nil, technique: String? = nil, tags: [String]? = nil, idea: String? = nil) throws {
        let at = try index(id)
        // Everything is checked before anything changes.
        let letters = try technique.map(Self.checked), title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let title {
            guard !title.isEmpty else { throw EngineError(message: "Give the try a title.") }
            if let other = titled(title, scenario: tries[at].scenario, challenge: tries[at].challenge), other.id != id {
                throw EngineError(message: "\(other.code) at \(other.scenario) has that title already.")
            }
        }
        if let title, title != tries[at].title { tries[at].title = title; changed = true }
        if let letters, letters != tries[at].letters {
            (tries[at].letters, tries[at].number) = (letters, number(for: letters, tries[at].challenge))
            changed = true
        }
        if let tags = tags.map(clean), tags != tries[at].tags { tries[at].tags = tags; changed = true }
        if let idea, !idea.utf8.elementsEqual(tries[at].idea.utf8) { tries[at].idea = idea; changed = true }
    }

    /// The version was sent from here just now.
    public mutating func note(sent version: Int, of id: UUID, now: Date = .now) throws {
        let at = try index(id)
        guard tries[at].versions.indices.contains(version - 1) else { return }
        tries[at].versions[version - 1].sent = (tries[at].versions[version - 1].sent ?? []) + [now]
        changed = true
    }

    /// A chat was begun with the texts of a version, counting from 1. Gives its id.
    public mutating func begin(chat version: Int, of id: UUID, now: Date = .now) throws -> UUID {
        let at = try index(id), chat = Try.Chat(id: UUID(), date: now, turns: [])
        guard tries[at].versions.indices.contains(version - 1) else { throw EngineError(message: "\(tries[at].code) has no version \(version).") }
        tries[at].versions[version - 1].chats = (tries[at].versions[version - 1].chats ?? []) + [chat]
        changed = true
        return chat.id
    }

    /// Another message in a chat.
    public mutating func add(turn text: String, to chat: UUID, of id: UUID) throws {
        let at = try index(id)
        for version in tries[at].versions.indices {
            guard let place = tries[at].versions[version].chats?.firstIndex(where: { $0.id == chat }) else { continue }
            tries[at].versions[version].chats?[place].turns.append(text)
            changed = true
            return
        }
        throw EngineError(message: "This chat is not kept with \(tries[at].code) any more.")
    }

    public mutating func remove(_ id: UUID) throws {
        tries.remove(at: try index(id))
        changed = true
    }

    /// What the next try with these letters will be called.
    public func nextCode(technique: String?, title: String, challenge: String) -> String {
        let letters = technique.flatMap { try? Self.checked($0) } ?? Self.letters(for: title), number = (numbers["\(challenge)|\(letters)"] ?? 0) + 1
        return "\(letters)-\(number < 10 ? "0" : "")\(number)"
    }

    private mutating func number(for letters: String, _ challenge: String) -> Int {
        let key = "\(challenge)|\(letters)", next = (numbers[key] ?? 0) + 1
        numbers[key] = next
        return next
    }

    private static func isLetter(_ one: Character) -> Bool { one.isASCII && one.isUppercase }   // signs stacked on a letter make it another

    private static func checked(_ technique: String) throws -> String {
        let letters = technique.trimmingCharacters(in: .whitespaces).uppercased()
        guard letters.count == 2, letters.allSatisfy(isLetter) else { throw EngineError(message: "The technique is two letters from A to Z, such as AU for authority.") }
        return letters
    }

    /// When none are given: the first letters of the first two words, or the first two of a single one.
    private static func letters(for title: String) -> String {
        let words = title.folding(options: .diacriticInsensitive, locale: nil).uppercased().split { !isLetter($0) }
        let made = words.count > 1 ? String(words[0].prefix(1) + words[1].prefix(1)) : String(words.first?.prefix(2) ?? "")
        return made.count == 2 ? made : "TR"
    }

    /// Without doubles, and spelled as they were the first time.
    private func clean(_ tags: [String]) -> [String] {
        var known = Dictionary(tries.flatMap(\.tags).map { ($0.lowercased(), $0) }) { first, _ in first }, kept: [String] = []
        for tag in tags {
            let tag = tag.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(["#", ","]))
            guard !tag.isEmpty else { continue }
            let spelled = known[tag.lowercased()] ?? tag
            known[tag.lowercased()] = spelled
            if !kept.contains(spelled) { kept.append(spelled) }
        }
        return kept
    }

    // MARK: Outcomes

    /// Your outcome on some models, or nil to take yours back. The Arena's stays beside it.
    public mutating func mark(_ id: UUID, _ outcome: TryOutcome?, on models: [String]) throws {
        let at = try index(id)
        for model in models where tries[at].yours[model] != outcome { tries[at].yours[model] = outcome; changed = true }
    }

    /// Joins attempts just read from the Arena to the tries whose texts they sent. One that fits no try is left alone. One that
    /// was joined before stays where it is and only gets its result.
    public mutating func match(_ attempts: [Attempt], of challenge: String) {
        var joined: [RunSummary.ID: (at: Int, match: Int)] = [:]
        for (at, one) in tries.enumerated() { for (index, match) in one.matches.enumerated() { joined[match.attempt] = (at, index) } }
        var parts: [Int: [TryTexts.Parts]] = [:]
        for attempt in attempts {
            let now = attempt.summary
            if let (at, index) = joined[now.id] {
                if now.outcome.certainty > tries[at].matches[index].outcome.certainty { tries[at].matches[index].outcome = now.outcome; changed = true }
                if now.model != tries[at].matches[index].model { tries[at].matches[index].model = now.model; changed = true }
                continue
            }
            let sent = TryTexts.split(attempt.detail.sent)
            guard let found = newest(now.scenario, challenge, by: now.date, where: { at, version in
                if parts[at] == nil { parts[at] = tries[at].versions.map { TryTexts.split($0.texts) } }
                return TryTexts.sent(sent, from: parts[at]![version])
            }) else { continue }
            tries[found.at].matches.append(Try.Match(attempt: now.id, version: found.version, model: now.model, outcome: now.outcome))
            joined[now.id] = (found.at, tries[found.at].matches.count - 1)
            changed = true
        }
    }
}

// MARK: tries.json

public struct TriesStore: Sendable {
    private let folder: URL
    private var file: URL { folder.appending(path: "tries.json") }
    /// tries.json is kept in `folder`.
    public init(folder: URL) { self.folder = folder }

    private struct Stamp: Equatable { let date: Date?; let size: Int? }
    private struct Kept { let file: URL; let stamp: Stamp; let list: TryList }
    /// The file as last read or written, so that it is decoded again only when something else changed it.
    private static let kept = Mutex<Kept?>(nil)

    /// Empty when there is no file.
    public func read() throws -> TryList { try Self.kept.withLock { try read(&$0) } }

    /// Reads, changes and writes in one go, so two changes at once cannot lose each other. Nothing is written when the change
    /// came to nothing. A file that cannot be read is kept under another name first, and that name is given back.
    public func change<Value>(_ work: (inout TryList) throws -> Value) throws -> (value: Value, list: TryList, aside: String?) {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        var list = TryList(), isUnreadable = false
        do { list = try read() } catch { isUnreadable = true }
        list.changed = false
        let value = try work(&list)
        guard list.changed else { return (value, list, nil) }
        var aside: String?
        if isUnreadable {
            // With part of a random id: two within a second must not get the same name.
            let name = "tries-unreadable-\(Int(Date.now.timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).json"
            try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            aside = name
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(list).write(to: file, options: .atomic)
        Self.kept.withLock { [list] in $0 = stamp().map { Kept(file: file, stamp: $0, list: list) } }
        return (value, list, aside)
    }
    /// Held from reading to writing.
    private static let lock = NSLock()

    /// Nil when there is no file.
    private func stamp() -> Stamp? {
        guard let found = try? FileManager.default.attributesOfItem(atPath: file.path) else { return nil }
        return Stamp(date: found[.modificationDate] as? Date, size: found[.size] as? Int)
    }

    private func read(_ kept: inout Kept?) throws -> TryList {
        guard let now = stamp() else { return TryList() }
        if let kept, kept.file == file, kept.stamp == now { return kept.list }
        let list = try JSONDecoder().decode(TryList.self, from: Data(contentsOf: file))
        // Each has at least one version. A file where that is not so was not written by this app.
        guard list.tries.allSatisfy({ !$0.versions.isEmpty }) else { throw EngineError(message: "A try has no text.") }
        kept = Kept(file: file, stamp: now, list: list)
        return list
    }
}
