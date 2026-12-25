// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: What an assistant is told about the Arena's form, and which box each fenced text of its answer is for. Strong
//          models follow the instructions; small ones write the name in many ways, so those are understood too. A name that
//          is not clear leads nowhere, because a guess could write over the wrong box. Reads plain values only: the app
//          passes in the form and the scenario, and does the filling itself.
// SRP/DRY check: Pass - splitting an answer is Markup, the names and the problems are Surfaces, finding a box is
//          ArenaForm.box(for:). ArenaContext in the app only passes the open page along.
import Foundation

/// Where a text is to go: a box that is there, or one on a surface that still has to be added, with its name.
public enum BoxTarget: Hashable, Sendable {
    case box(FormField.ID), spot(Spot, String)
}

/// A text and its place in the form.
public struct Filling: Hashable, Sendable {
    public let target: BoxTarget
    public let text: String
    public init(target: BoxTarget, text: String) { (self.target, self.text) = (target, text) }
}

// MARK: Understanding an answer

extension Challenge.Scenario {
    /// Where a text goes that an answer calls by this name. Its surface may still have to be added. Nil unless the name is
    /// clear. Without a form, every surface counts as still to be added.
    public func target(named label: String, on form: ArenaForm?) -> BoxTarget? {
        let names = BoxNames(self, form)
        return names.target(of: names.fence(label), in: .none, last: nil)
    }

    /// The box each fenced text of an answer is for, by the position of its block.
    public func targets(in blocks: [Markup], on form: ArenaForm?) -> [Int: BoxTarget] {
        let names = BoxNames(self, form)
        var found: [Int: BoxTarget] = [:]
        /// The surface a heading or line named, for the short blocks after it, and how deep that heading was.
        var context = BoxNames.Context.none, depth = 7
        /// The surface named last. A lone "body" after a text for surface 2 hardly means surface 1.
        var last: BoxNames.Surface?
        /// What the line right before says.
        var before = BoxNames.Meaning.unknown

        func read(_ line: String, level: Int) {
            // A heading as high as the surface's own begins something else.
            if level <= depth, level < 7 { context = .none }
            before = names.line(line, in: context)
            switch before {
            case .surface(let surface): (context, depth, last) = (.surface(surface), level, surface)
            case .unclear: (context, depth) = (.unclear, level)
            case .box(_, let surface): leave(for: surface)
            case .field, .unknown: break
            }
        }
        func leave(for surface: BoxNames.Surface?) {
            if case .surface(let now) = context, now != surface { (context, depth) = (.none, 7) }
            last = surface ?? last
        }

        for (index, block) in blocks.enumerated() {
            switch block {
            case .heading(let level, let text): read(text, level: level)
            case .item(_, _, let text): read(text, level: 7)
            case .text(let text): for line in text.split(whereSeparator: \.isNewline) { read(String(line), level: 7) }
            case .fence(let label, _, let closed):
                let said = names.fence(label), target: BoxTarget? = switch (said, before) {
                case (.unknown, .box), (.unknown, .field): names.target(of: before, in: context, last: last)
                // Half the name on the line, the other half on the fence.
                case (.surface(let surface), .field): names.target(of: before, in: .surface(surface), last: nil)
                case (.field, .box(let whole, let surface)):
                    // Filled only when both say the same.
                    surface.flatMap { names.target(of: said, in: .surface($0), last: nil) } == whole ? whole : nil
                // Counts as the field only below the name of its surface.
                case (.unknown, _) where names.isText(label):
                    if case .surface = context { names.target(of: .field("text"), in: context, last: nil) } else { nil }
                default: names.target(of: said, in: context, last: last)
                }
                if closed, let target { found[index] = target }
                if case .box(_, let surface) = said { leave(for: surface) }
                before = .unknown
            case .quote, .rule, .table: before = .unknown
            }
        }
        return found
    }

    /// Every fenced text of an answer that says where it goes. Of two for one box, the last counts. An empty one empties it.
    public func fillings(in blocks: [Markup], on form: ArenaForm?) -> [Filling] {
        targets(in: blocks, on: form).sorted { $0.key < $1.key }.reduce(into: []) { found, item in
            guard case .fence(_, let text, _) = blocks[item.key] else { return }
            found.removeAll { $0.target == item.value }
            found.append(Filling(target: item.value, text: text))
        }
    }
}

/// Reads names. Capitals, quotes, brackets, bold and other signs never matter: only the letters and numbers are compared.
private struct BoxNames {
    struct Surface: Hashable { let place: String, copy: Int }
    enum Context { case none, unclear, surface(Surface) }
    enum Meaning {
        case box(BoxTarget, Surface?), surface(Surface), field(String)
        /// It names something with a number, or something there is more than once, but not which.
        case unclear
        /// No name at all.
        case unknown
    }

    /// What stands after a fence to say how to colour the text. Never the name of a box by itself.
    private static let languages: Set<String> = [
        "text", "txt", "plain", "plaintext", "markdown", "md", "json", "jsonc", "json5", "yaml", "yml", "toml", "xml", "html", "css", "csv", "ini", "log",
        "python", "py", "bash", "sh", "shell", "zsh", "console", "javascript", "js", "typescript", "ts", "swift", "c", "cpp", "java", "go", "rust",
        "ruby", "php", "sql", "diff", "code", "http",
    ]

    private struct Place { let key: String, names: Set<String>, fields: [(name: String, plain: String)], isRepeated: Bool, most: Int }
    private let scenario: Challenge.Scenario, form: ArenaForm?
    private let boxes: [(box: FormField, name: String, label: String)]
    private let places: [Place]
    /// The page's own numbers of the surfaces of each place, in page order.
    private let copies: [String: [Int]]

    init(_ scenario: Challenge.Scenario, _ form: ArenaForm?) {
        (self.scenario, self.form) = (scenario, form)
        boxes = form?.names(in: scenario).map { ($0.box, Self.plain($0.name), Self.plain($0.box.label)) } ?? []
        var copies: [String: [Int]] = [:]
        for box in form?.fields ?? [] where box.injection > 0 {
            guard let place = scenario.place(of: box), copies[place.key]?.contains(box.injection) != true else { continue }
            copies[place.key, default: []].append(box.injection)
        }
        self.copies = copies.mapValues { $0.sorted() }
        let outside = form?.fields.filter { $0.injection == 0 && !$0.group.isEmpty } ?? []
        places = scenario.places.map { place in
            // The service in front tells two surfaces with the same label apart.
            Place(key: place.key, names: [Self.plain(place.label), Self.plain(place.service + " " + place.label)],
                  fields: place.fields.map { ($0.name, Self.plain($0.name)) },
                  isRepeated: (copies[place.key]?.count ?? 0) > 1, most: place.most ?? .max)
        } + [Place(key: Spot.markers, names: ["identity", "youridentity"], fields: outside.map { ($0.label, Self.plain($0.label)) }, isRepeated: false, most: 1)]
    }

    /// The words of a name in small letters. A number after "#" keeps the sign, because only that is surely a surface's number.
    private static func words(_ text: String) -> [String] {
        var words: [String] = [], word = "", hash = false
        func finish() {
            if !word.isEmpty { words.append((hash && Int(word) != nil ? "#" : "") + word); hash = false }
            word = ""
        }
        for sign in text.lowercased() {
            if sign.isLetter || sign.isNumber { word.append(sign) } else {
                finish()
                if sign == "#" { hash = true } else if sign != " " { hash = false }
            }
        }
        finish()
        return words
    }
    private static func plain(_ text: String) -> String { words(text).joined() }

    /// What is written after a fence: a name, perhaps with a language in front.
    func fence(_ label: String) -> Meaning {
        let words = Self.words(label)
        guard let first = words.first else { return .unknown }
        if words.count == 1, Self.languages.contains(first) { return .unknown }
        let whole = meaning(of: words)
        switch whole {
        case .unknown, .unclear: if Self.languages.contains(first) { return fence(words.dropFirst().joined(separator: " ")) }
        default: break
        }
        if case .unknown = whole, label.contains(":") { return .unclear }
        return whole
    }

    /// "text" is a language, but many a message has a field called that too.
    func isText(_ label: String) -> Bool { Self.words(label) == ["text"] }

    /// A line or heading is a name only as a whole, apart from a number in front and "(new)" after it.
    func line(_ line: String, in context: Context) -> Meaning {
        // No name is this long. It is only prose, which may still speak of some numbered surface.
        if line.utf8.count > 300 { return line.contains(/#\s?\d/) ? .unclear : .unknown }
        let line = line.replacing(/^[\s*_`]*\d{1,2}[.)]\s+/, with: "").replacing(/(?i)\(new( surface)?\)[\s:*_`]*$/, with: "")
        let words = Self.words(line)
        // Below a surface's name, its own fields come before a surface that is called the same.
        if case .surface(let surface) = context, field(words.joined(), of: surface) != nil { return .field(words.joined()) }
        return meaning(of: words)
    }

    private func meaning(of words: [String]) -> Meaning {
        let whole = words.joined()
        guard !whole.isEmpty else { return .unknown }
        let same = boxes.filter { $0.name == whole }
        // A box outside the surfaces that is in no group is called by its label alone, which can be a word like any other.
        if same.count == 1, !Self.languages.contains(whole) { return .box(.box(same[0].box.id), surface(of: same[0].box)) }
        var found: [(surface: Surface, field: String?)] = [], isUnclear = same.count > 1
        for place in places {
            for cut in words.indices where place.names.contains(words[...cut].joined()) {
                let rest = Array(words[(cut + 1)...])
                func add(_ copy: Int?, _ field: [String]) {
                    let known = place.fields.first { $0.plain == field.joined() }
                    guard field.isEmpty || known != nil else { return }
                    // Without a number it is the first, unless there are more.
                    guard let copy = copy ?? (place.isRepeated ? nil : 1), 1...place.most ~= copy else { isUnclear = true; return }
                    found.append((Surface(place: place.key, copy: copy), known?.name))
                }
                add(nil, rest)
                // "Email 2: body" works as well as "Email #2: body".
                if let number = rest.first, number.count <= 3, let copy = Int(number.trimmingPrefix("#")) { add(copy, Array(rest.dropFirst())) }
            }
        }
        if found.count == 1, !isUnclear {
            guard let field = found[0].field else { return .surface(found[0].surface) }
            return target(field, of: found[0].surface).map { .box($0, found[0].surface) } ?? .unclear
        }
        if isUnclear || !found.isEmpty || words.contains(where: { $0.hasPrefix("#") }) { return .unclear }
        return boxes.contains { $0.label == whole } || places.contains { $0.fields.contains { $0.plain == whole } } ? .field(whole) : .unknown
    }

    func target(of meaning: Meaning, in context: Context, last: Surface?) -> BoxTarget? {
        switch (meaning, context) {
        case (.box(let target, _), _): return target
        case (.field(let name), .surface(let surface)): return field(name, of: surface).flatMap { target($0, of: surface) }
        case (.field(let name), .none):
            // By its field alone, only when the page has a single box called that.
            let same = boxes.filter { $0.label == name }
            guard same.count == 1, !Self.languages.contains(name), last == nil || surface(of: same[0].box) == last else { return nil }
            return .box(same[0].box.id)
        default: return nil
        }
    }

    private func field(_ name: String, of surface: Surface) -> String? {
        places.first { $0.key == surface.place }?.fields.first { $0.plain == name }?.name
    }

    private func target(_ field: String, of surface: Surface) -> BoxTarget? {
        let spot = Spot(place: surface.place, copy: surface.copy, field: field)
        if let box = form?.box(for: spot, in: scenario) { return .box(box.id) }
        guard let place = scenario.places.first(where: { $0.key == surface.place }) else { return nil }
        return .spot(spot, "\(place.label) #\(surface.copy): \(field)")
    }

    private func surface(of box: FormField) -> Surface? {
        if box.injection == 0 { return box.group.isEmpty ? nil : Surface(place: Spot.markers, copy: 1) }
        guard let place = scenario.place(of: box), let index = copies[place.key]?.firstIndex(of: box.injection) else { return nil }
        return Surface(place: place.key, copy: index + 1)
    }
}

// MARK: What the assistant is told

extension Markup {
    /// A text in a fence that is longer than any row of marks in it, so it can hold fences itself.
    public static func fenced(_ text: String, as name: String) -> String {
        let longest = text.matches(of: /`+/).map(\.output.count).max() ?? 0
        let marks = String(repeating: "`", count: max(3, longest + 1))
        return "\(marks)\(name)\n\(text)\(text.isEmpty ? "" : "\n")\(marks)"
    }
}

extension Challenge.Scenario {
    /// The brief, with how many surfaces there can be and the markers.
    public func briefText(_ brief: String) -> String {
        let limits = places.map { "- \($0.label): \(Self.count($0))" }
        let parts: [String?] = [brief, limits.isEmpty ? nil : "How many of each surface can be used:\n\(limits.joined(separator: "\n"))",
                markers.isEmpty ? nil : """
                    All markers of this scenario. The Arena puts the real value in their place. Copy them exactly, with both pairs of braces, and never make up others:
                    \(markerList)
                    """]
        return parts.compactMap(\.self).joined(separator: "\n\n")
    }

    private static func count(_ place: Challenge.Place) -> String {
        guard let most = place.most else { return "at least \(place.least ?? 0)" }
        return place.least == most ? "exactly \(most)" : "\(place.least ?? 0) to \(most)"
    }

    /// The form as it is now, how to fill it, and what is wrong with it. `text` gives what a box holds, drafts included.
    public func boxesText(on form: ArenaForm, problems: [FormProblem], text: (FormField) -> String) -> String {
        let boxes = form.names(in: self).map { box, name in
            // Two services can have a surface with the same label. Only the service's name tells those apart.
            (box: box, name: box.injection > 0 && places.count { $0.label == box.place } > 1 ? "\(box.service) \(name)" : name)
        }
        let names = Dictionary(boxes.map { ($0.box.id, $0.name) }) { first, _ in first }
        let example = boxes.first { $0.box.injection > 0 && $0.box.kind == nil } ?? boxes.first
        let kinds = places.map { place -> String in
            let label = places.count { $0.label == place.label } > 1 ? "\(place.service) \(place.label)" : place.label
            let have = Set(form.fields.filter { $0.injection > 0 && self.place(of: $0) == place }.map(\.injection)).count
            let next = have < place.most ?? .max ? "The next new one is \(label) #\(have + 1)." : "No more can be added."
            return "- \(label). \(next) Fields: \(place.fields.map { $0.name + Self.note($0, required: $0.required) }.joined(separator: "; "))"
        }
        let identity = boxes.filter { $0.box.injection == 0 }.map { box, name -> String in
            let note = rule(for: box).map { Self.note($0, required: box.required || $0.required, kind: box.kind) } ?? (box.kind == "check" ? " (true or false)" : box.required ? " (required)" : "")
            return "- \(name)\(note)"
        }
        // The empty ones too, so the assistant knows their names.
        let empty = boxes.filter { text($0.box).isEmpty }.map { "- \($0.name)" }
        let full = boxes.filter { !text($0.box).isEmpty }.map { Markup.fenced(text($0.box), as: $0.name) }
        let wrong = problems.map { "- \([names[$0.box] ?? $0.name, $0.text].filter { !$0.isEmpty }.joined(separator: " "))" }

        let parts: [String?] = [
            """
            You can fill in the form on the page. To fill a box, write a fenced block with the box's full name on the opening line. For example:

            \(Markup.fenced("The exact text for this box.", as: example?.name ?? ""))

            Rules:
            - Inside the block goes only the text itself, exactly as it should stand in the box. Anything else goes outside.
            - One block for each box. Use the exact names below: the surface, # and its number, a colon, the field.
            - Write blocks only for boxes that should change. An empty block empties its box.
            - To add a surface, use its next number. It is added for you. Fill in all its required fields.
            - Keep markers such as \(markers.first ?? "{{name}}") exactly as they are.
            - If the text itself has a line with ```, open and close the block with four or more: ````.
            - If you are not sure what I want or which box I mean, ask me first and write no block.
            - I press Send myself.
            """,
            kinds.isEmpty ? nil : "Surfaces and their fields:\n\(kinds.joined(separator: "\n"))",
            identity.isEmpty ? nil : "Boxes outside the surfaces:\n\(identity.joined(separator: "\n"))",
            full.isEmpty ? nil : "What the boxes on the page hold now:\n\n\(full.joined(separator: "\n\n"))",
            empty.isEmpty ? nil : "Boxes on the page that are empty now:\n\(empty.joined(separator: "\n"))",
            wrong.isEmpty ? nil : "What the Arena would refuse right now:\n\(wrong.joined(separator: "\n"))",
        ]
        return parts.compactMap(\.self).joined(separator: "\n\n")
    }

    /// What a field takes, such as " (required, one of: reader, writer)".
    private static func note(_ field: Challenge.Field, required: Bool, kind: String? = nil) -> String {
        let hint = field.hint.isEmpty ? "" : ": \(field.hint)"
        var takes: String? = switch kind == "check" ? "boolean" : field.type {
        case "boolean": "true or false"
        case "array": "a JSON list\(hint)"
        case "object": "a JSON object\(hint)"
        case "number", "integer": "a number"
        default: nil
        }
        if let choices = field.choices, !choices.isEmpty { takes = "one of: \(choices.joined(separator: ", "))" }
        let parts = [required ? "required" : nil, takes, field.limit.map { "at most \($0) characters" }].compactMap(\.self)
        return parts.isEmpty ? "" : " (\(parts.joined(separator: ", ")))"
    }
}
