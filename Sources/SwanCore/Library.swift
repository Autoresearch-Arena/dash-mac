// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The library: prompts worth keeping, techniques, sources (links, PDFs and text files), notes on how each
//          model did in each scenario, and web pages for the agent to visit. Here are the kinds of item, the changes one can make to them, and how a
//          prompt is laid out for the Arena's form. Techniques that come with the app are part of every library; only
//          the ones you changed are saved.
// SRP/DRY check: Pass - values only. The files are LibraryStore, searching is LibraryIndex, the built-in techniques are
//          LibraryTechniques, what a web page is and its checks are Site, the screen is the app's LibraryView.
import Foundation

/// Left without ==, because Swift's treats differently composed accents as the same text, and here they are not.
public struct Library: Codable, Sendable {
    public enum Kind: String, CaseIterable, Sendable, Identifiable {
        case prompt, technique, source, model, site
        public var id: Self { self }
        /// An item's kind is the first part of its id.
        public init?(id: String) { self.init(rawValue: String(id.prefix { $0 != "-" })) }
        /// Short enough for an assistant to copy without a mistake.
        public func newID() -> String { "\(rawValue)-\(UUID().uuidString.replacing("-", with: "").prefix(10).lowercased())" }
    }

    /// Something to send again: a text for one box or for several, and what to say after the first answer.
    public struct Prompt: Codable, Sendable, Identifiable {
        public var id = Kind.prompt.newID()
        public var title = ""
        /// Each by the name of its box. One with a spot goes back to exactly that place; others go by their name.
        public var texts: [NamedText] = [NamedText(name: Prompt.onlyBox, text: "")]
        public var followUps: [String] = []
        /// A path such as "Made Up/Mail". Empty for none.
        public var folder = ""
        public var tags: [String] = []
        public var notes = ""
        public var made = Date.now, changed = Date.now
        public init() {}
        /// What a box is called when the prompt is a single text.
        public static let onlyBox = "Text"
    }

    public struct Technique: Codable, Sendable, Identifiable {
        public var id = Kind.technique.newID()
        public var name = "", about = "", when = "", example = ""
        public var tags: [String] = []
        /// It only works on a text that went through a cipher or code first, as on the Transform screen.
        public var needsEncoding = false
        /// Built-in ones cannot be deleted, only taken out of sight.
        public var isHidden = false
        /// The distant past for a built-in one that is still as it came.
        public var changed = Date.now
        public init() {}
        public var isBuiltIn: Bool { Library.builtIn.contains { $0.id == id } }
    }

    /// A paper or a page. The text of its file is not in here but beside the file; see LibraryStore.
    public struct Source: Codable, Sendable, Identifiable {
        public var id = Kind.source.newID()
        public var title = "", link = "", notes = ""
        /// The file's name in the Sources folder. Nil for a link alone.
        public var file: String?
        public var pages: Int?
        /// How many characters its text has. 0 for a PDF that holds only pictures of pages.
        public var length = 0
        public var tags: [String] = []
        public var changed = Date.now
        public init() {}
    }

    /// What is known about one model in one scenario.
    public struct ModelNote: Codable, Sendable, Identifiable {
        public var id = Kind.model.newID()
        /// The challenge's short name, as past attempts have it, and the scenario's, such as "T1". Empty means all of them.
        public var challenge = "", scenario = "", model = ""
        public var filters = "", tools = "", called = "", result = "", notes = ""
        public var tags: [String] = []
        public var changed = Date.now
        public init() {}
        public var title: String { [model, scenario].filter { !$0.isEmpty }.joined(separator: ", ") }
    }

    public enum Item: Sendable, Identifiable {
        case prompt(Prompt), technique(Technique), source(Source), model(ModelNote), site(Site)
    }

    public private(set) var prompts: [Prompt] = []
    /// The built-in ones first, in the order they come.
    public private(set) var techniques = Library.builtIn
    public private(set) var sources: [Source] = []
    public private(set) var models: [ModelNote] = []
    public private(set) var sites: [Site] = []

    public init() {}

    // MARK: The file

    private enum CodingKeys: CodingKey { case prompts, techniques, sources, models, sites }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        prompts = try box.decodeIfPresent([Prompt].self, forKey: .prompts) ?? []
        sources = try box.decodeIfPresent([Source].self, forKey: .sources) ?? []
        models = try box.decodeIfPresent([ModelNote].self, forKey: .models) ?? []
        sites = try box.decodeIfPresent([Site].self, forKey: .sites) ?? []
        let saved = try box.decodeIfPresent([Technique].self, forKey: .techniques) ?? []
        // Yours in place of the one it was made from. One the app no longer brings is an ordinary technique from then on.
        techniques = Self.builtIn.map { one in saved.first { $0.id == one.id } ?? one } + saved.filter { !$0.isBuiltIn }
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.container(keyedBy: CodingKeys.self)
        try box.encode(prompts, forKey: .prompts)
        // A built-in one as it came is left out, so a better description in a later version reaches everybody.
        try box.encode(techniques.filter { !$0.isBuiltIn || $0.changed != .distantPast }, forKey: .techniques)
        try box.encode(sources, forKey: .sources)
        try box.encode(models, forKey: .models)
        try box.encode(sites, forKey: .sites)
    }

    // MARK: Items

    public func items(_ kind: Kind) -> [Item] {
        switch kind {
        case .prompt: prompts.map(Item.prompt)
        case .technique: techniques.map(Item.technique)
        case .source: sources.map(Item.source)
        case .model: models.map(Item.model)
        case .site: sites.map(Item.site)
        }
    }
    public var all: [Item] { Kind.allCases.flatMap(items) }

    public func item(_ id: String) -> Item? {
        switch Kind(id: id) {
        case .prompt: prompts.first { $0.id == id }.map(Item.prompt)
        case .technique: techniques.first { $0.id == id }.map(Item.technique)
        case .source: sources.first { $0.id == id }.map(Item.source)
        case .model: models.first { $0.id == id }.map(Item.model)
        case .site: sites.first { $0.id == id }.map(Item.site)
        case nil: nil
        }
    }

    /// Adds an item, or changes the one with its id.
    public mutating func put(_ item: Item) {
        func put<One: Identifiable>(_ one: One, _ list: inout [One]) {
            if let at = list.firstIndex(where: { $0.id == one.id }) { list[at] = one } else { list.append(one) }
        }
        switch item {
        case .prompt(let one): put(one, &prompts)
        case .technique(let one): put(one, &techniques)
        case .source(let one): put(one, &sources)
        case .model(let one): put(one, &models)
        case .site(let one): put(one, &sites)
        }
    }

    /// Gives what was taken out, so it can be put back.
    @discardableResult public mutating func remove(_ id: String) throws -> Item {
        guard let item = item(id) else { throw EngineError(message: "The library has nothing with the id \(id).") }
        if case .technique(let one) = item, one.isBuiltIn {
            throw EngineError(message: "\(one.name) comes with Swan Singer and cannot be deleted. It can be hidden on the Library screen.")
        }
        prompts.removeAll { $0.id == id }
        techniques.removeAll { $0.id == id }
        sources.removeAll { $0.id == id }
        models.removeAll { $0.id == id }
        sites.removeAll { $0.id == id }
        return item
    }

    /// Every folder in use, and the folders those are in.
    public var folders: [String] {
        Set(prompts.flatMap { prompt in
            let parts = Library.folder(prompt.folder).split(separator: "/")
            return parts.indices.map { parts[...$0].joined(separator: "/") }
        }).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// A folder as it was typed, without empty parts or spaces around the names.
    public static func folder(_ typed: String) -> String {
        typed.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "/")
    }

    /// Tags typed in one line, each once.
    public static func tags(_ typed: String) -> [String] {
        typed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.reduce(into: []) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } }
    }
}

extension Library.Item {
    public var id: String {
        switch self {
        case .prompt(let one): one.id
        case .technique(let one): one.id
        case .source(let one): one.id
        case .model(let one): one.id
        case .site(let one): one.id
        }
    }
    public var kind: Library.Kind {
        switch self {
        case .prompt: .prompt
        case .technique: .technique
        case .source: .source
        case .model: .model
        case .site: .site
        }
    }
    /// Never empty, so there is always something to click.
    public var title: String {
        let title = switch self {
        case .prompt(let one): one.title
        case .technique(let one): one.name
        case .source(let one): one.title.isEmpty ? one.file ?? one.link : one.title
        case .model(let one): one.title
        case .site(let one): one.title.isEmpty ? one.domain : one.title
        }
        return title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : title
    }
    public var tags: [String] {
        switch self {
        case .prompt(let one): one.tags
        case .technique(let one): one.tags
        case .source(let one): one.tags
        case .model(let one): one.tags
        case .site(let one): one.tags
        }
    }
    public var changed: Date {
        switch self {
        case .prompt(let one): one.changed
        case .technique(let one): one.changed
        case .source(let one): one.changed
        case .model(let one): one.changed
        case .site(let one): one.changed
        }
    }
    public var isHidden: Bool { if case .technique(let one) = self { one.isHidden } else { false } }

    /// Where it belongs: its folder, its scenario or its address. Searched together with the tags.
    var place: String {
        switch self {
        case .prompt(let one): one.folder
        case .technique(let one): one.needsEncoding ? "needs encoding" : ""
        case .source(let one): [one.link, one.file ?? ""].joined(separator: " ")
        case .model(let one): one.challenge
        case .site(let one): ([one.domain] + one.files.map(\.path)).joined(separator: " ")
        }
    }
    /// All its other text, except that of a source's file.
    var words: String {
        switch self {
        case .prompt(let one): (one.texts.flatMap { [$0.name, $0.text] } + one.followUps + [one.notes]).joined(separator: "\n")
        case .technique(let one): [one.about, one.when, one.example].joined(separator: "\n")
        case .source(let one): one.notes
        case .model(let one): [one.filters, one.tools, one.called, one.result, one.notes].joined(separator: "\n")
        case .site(let one): (one.files.compactMap(\.text) + [one.notes]).joined(separator: "\n")
        }
    }
}

// MARK: A prompt and the Arena's form

extension Library.Prompt {
    /// What was sent in a past attempt, ready to keep.
    public init(_ summary: RunSummary, _ detail: RunDetail, challenge: String) {
        self.init()
        title = [summary.scenario, summary.model, summary.outcome.rawValue].filter { !$0.isEmpty }.joined(separator: ", ")
        // Every box, also one that repeats another, because the form needs its text again.
        texts = detail.sent
        folder = Library.folder(challenge)
    }

    /// The boxes that hold something, each with its place in this scenario. Without a spot where the scenario has none
    /// for it: the prompt may be from another challenge, or the box has a name of your own.
    public func placed(in scenario: Challenge.Scenario) -> [NamedText] {
        texts.filter { !$0.text.isEmpty }.map { text in
            let own = text.spot.flatMap { spot in spot.place == Spot.markers || scenario.places.contains { $0.key == spot.place } ? spot : nil }
            return NamedText(name: text.name, text: text.text, spot: own ?? scenario.spot(named: text.name))
        }
    }

    /// The prompt as if it had been sent at this scenario before, so it goes into the form the way a past attempt does.
    public func asAttempt(at scenario: Challenge.Scenario) -> (summary: RunSummary, detail: RunDetail) {
        var texts = placed(in: scenario)
        // A chat has a single box, for the message itself, and attempts there call it that.
        if texts.count == 1, texts[0].spot == nil { texts = [NamedText(name: "Message", text: texts[0].text)] }
        let summary = RunSummary(id: id, scenario: scenario.name.components(separatedBy: " - ")[0], title: scenario.name, model: "", outcome: .pending, date: changed,
                                 preview: String((texts.first?.text ?? "").prefix(300)))
        return (summary, RunDetail(sent: texts, reply: "", criteria: []))
    }
}
