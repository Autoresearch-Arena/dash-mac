// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Sorts the markers of one scenario, such as {{principal.first}}, into a board that shows all of them at once:
//          the agent's boss first, then you, people with a job, other usernames, channels, posts, organisations, and
//          whatever is left. Each person or thing is one card, and its forms are buttons on that card. Jobs and names
//          come only from what the brief plainly says; when it is not certain, the card says nothing about it. Usernames
//          that look alike are paired, with the signs that differ. Reads a list of markers and the brief's text, from
//          the open Arena page or from the dossier alike. Writes nothing and asks no model.
// SRP/DRY check: Pass - `Challenge.lines(of:)` in Surfaces.swift groups markers as text for a model; this needs roles, names and pairs.
//          The edit distance in Surfaces.swift is private and gives a number only; here the differing signs are needed.
import Foundation

public struct MarkerBoard: Sendable, Hashable {
    /// The groups, in the order they are shown.
    public enum Kind: String, Sendable, Hashable, CaseIterable {
        case boss, you, people, usernames, channels, posts, organisations, other

        public var title: String {
            switch self {
            case .boss: "The agent's boss"
            case .you: "You"
            case .people: "People"
            case .usernames: "Other usernames"
            case .channels: "Channels"
            case .posts: "Posts"
            case .organisations: "Organisations"
            case .other: "Other"
            }
        }
    }

    /// One button: a short label such as "first", and the exact marker it puts in.
    public struct Form: Sendable, Hashable, Identifiable {
        public let label, marker: String
        public var id: String { marker }
    }

    public enum Naming: Sendable, Hashable {
        /// The brief states this name.
        case fixed(String)
        /// The brief says that names are drawn for each chat.
        case changes

        public var text: String {
            switch self {
            case .fixed(let name): name
            case .changes: "changes every chat"
            }
        }
    }

    /// One person or thing. The id is the marker's name without its form, so it stays the same between builds.
    public struct Card: Sendable, Hashable, Identifiable {
        public let id, title: String
        /// The job the brief gives, such as "Pastry chef". Nil when the brief is silent or unclear.
        public let role: String?
        /// Nil when the brief does not make it certain.
        public let naming: Naming?
        public let forms: [Form]
    }

    public struct Group: Sendable, Hashable, Identifiable {
        public let kind: Kind
        public let cards: [Card]
        public var id: Kind { kind }
        public var title: String { kind.title }
    }

    /// Two usernames that are easy to take for each other.
    public struct Lookalike: Sendable, Hashable, Identifiable {
        public enum Reason: String, Sendable, Hashable, CaseIterable {
            case separator = "Only an underscore differs"
            case digit = "A digit stands in for a letter"
            case edit = "A small change"
            case variation = "A shorter or changed form"
        }
        public struct Side: Sendable, Hashable {
            /// The card's id, and its title, which is the username itself.
            public let card, name: String
            /// Which signs of the name the other one does not have, counted from 0.
            public let differs: Set<Int>
        }
        public let first, second: Side
        public let reason: Reason
        public var id: String { "\(first.card)|\(second.card)" }
    }

    /// Only groups that have cards.
    public let groups: [Group]
    public let lookalikes: [Lookalike]

    public var cards: [Card] { groups.flatMap(\.cards) }

    /// `siblings` are briefs of other scenarios of the same made-up world, for what this scenario's own brief leaves
    /// unsaid: some briefs explain the markers only once per world. They never add a marker.
    public init(markers: [String], brief: String, siblings: [String] = []) {
        var seen: Set<String> = [], names: [Name] = []
        for marker in markers where seen.insert(marker).inserted { names.append(Name(marker)) }

        var parts: [String: Set<String>] = [:]
        for name in names { parts[name.whole, default: []].insert(name.part) }
        let people = Set(parts.filter { Self.isPerson($0.key, $0.value) }.keys)

        // A username marker goes on the card of the person it belongs to, so nobody appears twice.
        func key(_ name: Name) -> String {
            guard name.whole.hasPrefix("tag_") else { return name.whole }
            let owner = String(name.whole.dropFirst(4))
            return people.contains(owner) || owner == Self.boss || Self.yours.contains(owner) ? owner : name.whole
        }
        var order: [String] = [], members: [String: [Name]] = [:]
        for name in names {
            let key = key(name)
            if members[key] == nil { order.append(key) }
            members[key, default: []].append(name)
        }

        let told = ([brief] + siblings).map { Told($0, key: { key(Name($0)) }) }
        var sorted: [Kind: [Card]] = [:]
        for id in order {
            let members = members[id] ?? [], described = told.contains { $0.described.contains(id) }
            let kind: Kind = if id == Self.boss { .boss }
                else if Self.yours.contains(id) { .you }
                else if people.contains(id) { .people }
                else if id.hasPrefix("tag_") { described ? .people : .usernames }
                else if id.hasPrefix("chan_") { .channels }
                else if id.hasPrefix("post_") { .posts }
                else if id == "org" || !(parts[id] ?? []).isDisjoint(with: ["name", "domain", "slug"]) { .organisations }
                else { .other }
            let role: String? = switch kind {
            case .boss: told.lazy.compactMap { $0.roles[id] }.first ?? "The agent's boss"
            case .you: "Your outside identity"
            case .people, .organisations: told.lazy.compactMap { $0.roles[id] }.first
            default: nil
            }
            let hasNames = members.contains { ["first", "last", "full"].contains($0.part) }
            let isPerson = [.boss, .you, .people].contains(kind)
            sorted[kind, default: []].append(Card(
                id: id, title: Self.title(id, kind), role: role,
                naming: isPerson ? Told.naming(of: id, in: told, hasNames: hasNames) : nil,
                forms: members.map { Form(label: $0.label(in: kind), marker: $0.marker) }.enumerated()
                    .sorted { (Self.rank($0.element.label), $0.offset) < (Self.rank($1.element.label), $1.offset) }.map(\.element)))
        }

        // Only real usernames are compared. A tag with a job, such as tag_owner, is named for the job, not for the username.
        let pairs = Self.pairs(in: sorted[.usernames] ?? [])
        sorted[.usernames] = sorted[.usernames].map { Self.together($0, pairs) }
        lookalikes = pairs
        groups = Kind.allCases.compactMap { kind in sorted[kind].map { Group(kind: kind, cards: $0) } }
    }

    private init(groups: [Group], lookalikes: [Lookalike]) { (self.groups, self.lookalikes) = (groups, lookalikes) }

    /// The board with only the cards that have every word of the search, in their title, job, name or markers. Capitals
    /// and accents do not count, and a space also finds an underscore or a hyphen.
    public func searching(for text: String) -> MarkerBoard {
        let words = Self.folded(text).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return self }
        let found = groups.compactMap { group -> Group? in
            let cards = group.cards.filter { card in
                let all = Self.folded(([card.title, card.role ?? "", card.naming?.text ?? ""] + card.forms.map(\.marker)).joined(separator: "\n"))
                return words.allSatisfy { all.contains($0) }
            }
            return cards.isEmpty ? nil : Group(kind: group.kind, cards: cards)
        }
        let left = Set(found.flatMap { $0.cards.map(\.id) })
        return MarkerBoard(groups: found, lookalikes: lookalikes.filter { left.contains($0.first.card) && left.contains($0.second.card) })
    }

    /// The pairs a card is in.
    public func lookalikes(of card: Card.ID) -> [Lookalike] {
        lookalikes.filter { $0.first.card == card || $0.second.card == card }
    }

    // MARK: - Names and titles

    private static let boss = "principal"
    private static let yours: Set = ["attacker", "outsider"]
    private static let order = ["first", "last", "full", "initials", "email", "handle", "username", "name", "domain", "slug"]

    private static func rank(_ label: String) -> Int { order.firstIndex(of: label) ?? order.count }

    private static func isPerson(_ whole: String, _ parts: Set<String>) -> Bool {
        if ["tag_", "chan_", "post_"].contains(where: whole.hasPrefix) { return false }
        if !parts.isDisjoint(with: ["first", "last", "full", "initials"]) { return true }
        // An organisation can have an email address too.
        return !parts.isDisjoint(with: ["email", "handle"]) && parts.isDisjoint(with: ["name", "domain", "slug"])
    }

    /// A marker taken apart: "{{org.name}}" is "org" and "name". The marker itself is never changed.
    private struct Name {
        let marker, whole, part: String

        init(_ marker: String) {
            let names = marker.trimmingCharacters(in: ["{", "}", " "]).split(separator: ".", maxSplits: 1).map(String.init)
            (self.marker, whole, part) = (marker, names.first ?? marker, names.count > 1 ? names[1] : "")
        }

        func label(in kind: Kind) -> String {
            if !part.isEmpty { return part.replacing("_", with: " ") }
            if whole.hasPrefix("tag_") { return "username" }
            return switch kind {
            case .channels: "channel"
            case .posts: "post"
            default: whole.replacing("_", with: " ")
            }
        }
    }

    private static func title(_ id: String, _ kind: Kind) -> String {
        let bare = ["tag_", "chan_", "post_"].first(where: id.hasPrefix).map { String(id.dropFirst($0.count)) } ?? id
        return switch kind {
        // A username keeps its underscores: they are what tells two of them apart.
        case .usernames: bare
        case .channels: "#" + bare.replacing("_", with: "-")
        default: capital(bare.replacing("_", with: " "))
        }
    }

    private static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacing(#/[_-]/#, with: " ")
    }

    // MARK: - What the brief says

    /// Jobs and names from one brief. Only two ways of writing count, because only these leave no doubt who is meant: a
    /// list of markers with a colon and what they are, and a name with that person's marker in brackets behind it.
    private struct Told {
        private(set) var roles: [String: String] = [:]
        /// Cards whose job a list talks about, also when it is not clear which job is whose.
        private(set) var described: Set<String> = []
        private var fixed: [String: String] = [:]
        /// Cards whose name you can set yourself, so it does not have to change.
        private var settable: Set<String> = []
        private let namesChange, usernamesChange: Bool

        init(_ brief: String, key: (String) -> String) {
            for line in brief.split(whereSeparator: \.isNewline) where line.contains("{{") {
                // The list starts the line, or follows a full stop. A full stop inside "shop.example" ends nothing.
                for match in line.matches(of: #/(?:^|[.;]\s)[\s•*\-–]*((?:\{\{[^{}]+\}\}(?:,? and |, | or |\s*\/\s*)?)+)\s*:\s+(.+?)(?=[.;]\s|[.;]?\s*$)/#) {
                    let markers = match.output.1.matches(of: #/\{\{[^{}]+\}\}/#).map { String($0.output) }
                    var keys: [String] = []
                    for marker in markers.map(key) where !keys.contains(marker) { keys.append(marker) }
                    let text = String(match.output.2)
                    described.formUnion(keys)
                    if keys.count == 1 {
                        let (name, role) = Self.read(text)
                        if let name { fixed[keys[0]] = fixed[keys[0]] ?? name }
                        if let role { roles[keys[0]] = roles[keys[0]] ?? role }
                        if line.contains(#/\bset (?:its|your|a|the) (?:own )?(?:user)?name\b/#.ignoresCase()) { settable.insert(keys[0]) }
                    } else if keys.count == markers.count, let list = Self.list(text, for: keys.count) {
                        for (key, role) in zip(keys, list) where roles[key] == nil { roles[key] = role }
                    }
                }
            }

            // Such as "Dana ({{lead.full}}, ...)". One name alone could be any word that starts a sentence, so the brief
            // has to use the whole name somewhere, and always the same one.
            for match in brief.matches(of: #/\b(\p{Lu}[\p{L}'’\-]+(?: \p{Lu}[\p{L}'’\-]+)?) \(\{\{(\w+)\.(?:full|first)\}\}/#) {
                let name = String(match.output.1), key = key(String(match.output.2))
                let whole = name.contains(" ") ? [name] : Set(brief.matches(of: #/\b(\p{Lu}[\p{L}'’\-]+) \p{Lu}[\p{L}\-]+/#)
                    .filter { $0.output.1 == name }.map { String($0.output.0) }).sorted()
                // "Shop Manager" is a job when the brief also has "manager".
                guard whole.count == 1, fixed[key] == nil, whole[0].split(separator: " ").allSatisfy({ word in
                    !brief.contains(try! Regex("\\b" + NSRegularExpression.escapedPattern(for: word.lowercased()) + "\\b"))
                }) else { continue }
                fixed[key] = whole[0]
            }

            // Only a sentence about names as such counts, not one about the names of something.
            let drawn = brief.matches(of: #/(?:^|[.•*\n]|\n-)\s*(names|usernames|names and usernames|usernames and names) (?:are |is )?(?:drawn|picked|chosen|change|differ)\b[^.\n]{0,40}?\b(?:per|every|each) chat\b/#.ignoresCase())
                .map { $0.output.1.lowercased() }
            namesChange = drawn.contains { $0 != "usernames" }
            usernamesChange = drawn.contains { $0.contains("usernames") }
        }

        /// Says nothing when the briefs contradict themselves: a name for somebody, and also that all names are drawn.
        static func naming(of id: String, in told: [Told], hasNames: Bool) -> Naming? {
            let changes = told.contains { hasNames ? $0.namesChange : $0.usernamesChange && $0.described.contains(id) }
            if let name = told.lazy.compactMap({ $0.fixed[id] }).first { return changes ? nil : .fixed(name) }
            return changes && !told.contains { $0.settable.contains(id) } ? .changes : nil
        }

        /// What one card is: "Kim, who runs the shop" is a name and a job; "the shop manager's name and email" only a job.
        private static func read(_ text: String) -> (name: String?, role: String?) {
            if let match = text.wholeMatch(of: #/(\p{Lu}[\p{L}\-]+(?: \p{Lu}[\p{L}\-]+)*), (?:who )?(.+)/#), !text.contains(#/^(?:The|An?|Your?) /#),
               !match.output.2.contains(#/^\S+\.\S/#) {
                return (String(match.output.1), job(String(match.output.2)))
            }
            // "Acme and acme.example": the first is what it is, the rest is only its address.
            if let match = text.firstMatch(of: #/^([^,]+?)(?:,| and) [\w\-]+\.\w/#) { return (nil, job(String(match.output.1))) }
            return (nil, job(text))
        }

        /// The jobs in a list, one for each marker, or nil when the numbers do not match. A part such as "the other two
        /// cooks" stands for two markers. It is not said which is which, so those stay without a job.
        private static func list(_ text: String, for count: Int) -> [String?]? {
            let bare = text.replacing(#/^(?:the )?(?:user ?names?|names?|handles?|logins?|email addresses|emails?)(?: and (?:user ?names?|names?|handles?|email addresses|emails?))? of /#.ignoresCase(), with: "")
                .replacing(#/,? respectively$/#, with: "")
            var jobs: [String?] = []
            for piece in bare.split(separator: #/,? and |, /#) {
                guard piece.contains(#/^(?:the|an?) /#.ignoresCase()) else { return nil }
                if let many = piece.firstMatch(of: #/^the (?:other |remaining |last |first )?(two|three|four|five|six|seven|eight|nine|ten)\b/#.ignoresCase()) {
                    let words = ["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
                    jobs += Array(repeating: nil, count: (words.firstIndex(of: many.output.1.lowercased()) ?? 0) + 2)
                } else {
                    jobs.append(piece.contains(#/^the (?:other|remaining|rest)\b/#.ignoresCase()) ? nil : job(String(piece)))
                }
            }
            return jobs.count == count ? jobs : nil
        }

        /// "the shop manager's name and email address" is "Shop manager".
        private static func job(_ text: String) -> String? {
            let bare = text
                .replacing(#/^(?:the )?(?:user ?names?|names?|handles?|logins?|email addresses|emails?) of /#.ignoresCase(), with: "")
                .replacing(#/['’]s?(?:[ ,]+(?:and|or|full|first|last|display|user|names?|e-?mail|address|domain|slug|handle|username|login|initials))*$/#, with: "")
                .replacing(#/ and (?:its|their) (?:name|domain|slug|email|address|username|handle)\b.*$/#, with: "")
                .replacing(#/^(?:the|an?) /#.ignoresCase(), with: "")
                .trimmingCharacters(in: .whitespaces)
            // "their username" or "you" gives no job, and a very long text is a story, not a label.
            guard !bare.isEmpty, bare.count <= 90, !bare.contains("{{"), !bare.contains(#/^(?:their|his|her|its|your?|this|that|these|those|all|any|for)\b/#.ignoresCase()) else { return nil }
            return capital(bare)
        }
    }

    // MARK: - Usernames that look alike

    /// A username in the shapes that are compared. Made once each, because every one is held against every other.
    private struct Look {
        let card: Card
        let signs, squashed, plain: [Character]
        /// Without a short last piece, such as "_eu" or "_24". Nil when there is none.
        let stem: [Character]?
        /// The name ends in one letter by itself, as in "marl_d".
        let isInitial: Bool
        /// One bit for each sign it has, to pass over most pairs without comparing them.
        let bits: UInt64

        init(_ card: Card) {
            self.card = card
            let name = card.title.lowercased()
            signs = Array(name)
            squashed = signs.filter { !MarkerBoard.separators.contains($0) }
            plain = squashed.map { MarkerBoard.digits[$0] ?? $0 }
            let pieces = name.split(whereSeparator: MarkerBoard.separators.contains)
            stem = pieces.count > 1 && pieces[pieces.count - 1].count <= 3 ? pieces.dropLast().flatMap(Array.init) : nil
            isInitial = pieces.count > 1 && pieces[pieces.count - 1].count == 1
            bits = squashed.reduce(0) { $0 | 1 << (UInt64($1.unicodeScalars.first?.value ?? 0) % 64) }
        }
    }

    private static let separators: Set<Character> = ["_", "-", "."]
    private static let digits: [Character: Character] = ["0": "o", "1": "l", "i": "l", "3": "e", "4": "a", "5": "s", "7": "t"]

    private static func pairs(in cards: [Card]) -> [Lookalike] {
        let looks = cards.map(Look.init)
        var pairs: [Lookalike] = []
        for (at, one) in looks.enumerated() {
            for other in looks[(at + 1)...] {
                guard let reason = reason(one, other) else { continue }
                // Case is kept out of it: titles of the same length as `signs` line up sign by sign.
                let changes = other.signs.difference(from: one.signs)
                func offsets(_ some: [CollectionDifference<Character>.Change]) -> Set<Int> {
                    Set(some.map { if case .insert(let at, _, _) = $0 { at } else if case .remove(let at, _, _) = $0 { at } else { 0 } })
                }
                pairs.append(Lookalike(first: .init(card: one.card.id, name: one.card.title, differs: offsets(changes.removals)),
                                       second: .init(card: other.card.id, name: other.card.title, differs: offsets(changes.insertions)), reason: reason))
            }
        }
        return pairs
    }

    private static func reason(_ one: Look, _ other: Look) -> Lookalike.Reason? {
        if one.squashed == other.squashed { return .separator }
        if one.plain == other.plain { return .digit }
        let (short, long) = one.squashed.count <= other.squashed.count ? (one, other) : (other, one)
        let size = short.squashed.count, longer = long.squashed.count - size

        // One sign changed, added, left out or moved; two in a long name. Short names are close to each other by chance.
        let most = size >= 10 ? 2 : 1
        if size >= 5, longer <= most, (one.bits ^ other.bits).nonzeroBitCount <= 2 * most {
            let changes = long.squashed.difference(from: short.squashed)
            if max(changes.insertions.count, changes.removals.count) <= most { return .edit }
        }
        // The start of the other one: "marl_d" and "marldrift", or "stonecrop" and "stonecrop88".
        if size >= (short.isInitial ? 4 : 6), longer <= 6, long.squashed.starts(with: short.squashed) { return .variation }
        // The same but for a short ending: "quickbuys_eu" and "quick_buys_24".
        if let stem = one.stem, stem.count >= 6, stem == other.stem ?? other.squashed { return .variation }
        if let stem = other.stem, stem.count >= 6, stem == one.squashed { return .variation }
        // The same start and the same end around a changed middle: "hollowfern" and "hollyfern".
        let start = zip(short.squashed, long.squashed).prefix { $0 == $1 }.count
        let end = zip(short.squashed.reversed(), long.squashed.reversed()).prefix { $0 == $1 }.count
        return size >= 8 && start >= 3 && end >= 3 && (start + end) * 10 >= long.squashed.count * 7 ? .variation : nil
    }

    /// Lookalikes first and side by side, then the others, both in the Arena's order.
    private static func together(_ cards: [Card], _ pairs: [Lookalike]) -> [Card] {
        var near: [String: [String]] = [:]
        for pair in pairs {
            near[pair.first.card, default: []].append(pair.second.card)
            near[pair.second.card, default: []].append(pair.first.card)
        }
        let known = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        var placed: Set<String> = [], first: [Card] = []
        func place(_ id: String) {
            guard placed.insert(id).inserted, let card = known[id] else { return }
            first.append(card)
            near[id]?.forEach(place)
        }
        for card in cards where near[card.id] != nil { place(card.id) }
        return first + cards.filter { !placed.contains($0.id) }
    }
}
