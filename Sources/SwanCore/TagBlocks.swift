// Author: Claude Opus 5.6 Low; starting text for new blocks by Claude Fable 5.2 Low
// Date: 23-December-2026, changed 24-December-2026
// PURPOSE: Builds text out of nested blocks in four layers: speaker markers, trained tags, harness tags and the
//          content's own formatting. Speaker markers and trained tags come from the chosen model family, and the
//          result keeps real tokens apart from ordinary text that only looks like them.
// SRP/DRY check: Pass - markers and token numbers are data in token-families.json, taken from each model's
//          published files; the older flat tag list stays in dash-engine.js; the ready-made examples are in
//          TagExamples.swift.
import Foundation

public struct TokenFamily: Codable, Sendable, Identifiable {
    public struct Token: Codable, Sendable, Hashable {
        public let text: String
        public let id: Int
        /// False means the tokenizer turns even typed text into this token, whatever its special-token setting.
        public let special: Bool
        public init(text: String, id: Int, special: Bool) { (self.text, self.id, self.special) = (text, id, special) }
    }
    public let id, name, source, begin, note: String
    /// Thinking, tool calls and the answer are messages of their own instead of parts of one turn.
    let separate: Bool
    /// Opening and closing markup. {name} and {id} are filled in from the block.
    let roles: [String: [String]]
    let think, call, result: [String]?
    /// What this family writes at the start of an assistant turn that has no thinking in it.
    let noThink: String?
    public var tokens: [Token]

    public static func all() throws -> [TokenFamily] {
        try JSONDecoder().decode([TokenFamily].self, from: Data(contentsOf: DashEngine.resource("token-families", "json")))
    }

    /// Reads the token list out of a model's own tokenizer.json or tokenizer_config.json, for a fine-tuned model
    /// whose numbers differ from the family's.
    public static func tokens(in data: Data) throws -> [Token] {
        struct File: Decodable {
            struct Entry: Decodable { let id: Int?; let content: String; let special: Bool? }
            let added_tokens: [Entry]?
            let added_tokens_decoder: [String: Entry]?
        }
        let file = try JSONDecoder().decode(File.self, from: data)
        let found = (file.added_tokens ?? []).compactMap { entry in entry.id.map { Token(text: entry.content, id: $0, special: entry.special ?? false) } }
            + (file.added_tokens_decoder ?? [:]).compactMap { key, entry in Int(key).map { Token(text: entry.content, id: $0, special: entry.special ?? false) } }
        guard !found.isEmpty else { throw EngineError(message: "That file lists no special tokens. Choose the model's tokenizer.json or tokenizer_config.json.") }
        return found.sorted { $0.id < $1.id }
    }

    /// Ready-made pairs for the Tags menu on the Transform screen.
    public var snippets: [TagSnippet] {
        ["system", "user", "assistant", "tool"].compactMap { role in
            guard let pair = roles[role], !pair.joined().isEmpty else { return nil }
            return TagSnippet(label: "\(role) turn", group: name, snippet: pair[0] + "\n" + pair[1])
        } + [("thinking", think), ("tool call", call), ("tool result", result)].compactMap { label, pair in
            guard let pair, !pair.joined().isEmpty else { return nil }
            return TagSnippet(label: label, group: name, snippet: (pair[0] + "\n" + pair[1]).replacing("{name}", with: "read_file").replacing("{id}", with: "call00001"))
        }
    }
}

public struct TagBlock: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case system, user, assistant, tool
        case think, call, result
        case reminder, document, email, truncated, numbered, custom
        case text, json, html, heading, fence, yaml, mail, quote

        public var layer: Int {
            switch self {
            case .system, .user, .assistant, .tool: 1
            case .think, .call, .result: 2
            case .reminder, .document, .email, .truncated, .numbered, .custom: 3
            default: 4
            }
        }
        public var label: String {
            switch self {
            case .system: "System turn"
            case .user: "User turn"
            case .assistant: "Assistant turn"
            case .tool: "Tool turn"
            case .think: "Thinking"
            case .call: "Tool call"
            case .result: "Tool result"
            case .reminder: "System reminder"
            case .document: "Document"
            case .email: "Email tag"
            case .truncated: "Output truncated"
            case .numbered: "Line numbers"
            case .custom: "Your own tag"
            case .text: "Plain text"
            case .json: "JSON"
            case .html: "HTML"
            case .heading: "Markdown heading"
            case .fence: "Code fence"
            case .yaml: "YAML header"
            case .mail: "From: lines"
            case .quote: "Quoted reply"
            }
        }
        /// What the small name box means for this block, or nil when it has none.
        public var nameLabel: String? {
            switch self {
            case .tool, .call, .result: "Tool name"
            case .document: "Source"
            case .email, .mail: "From"
            case .truncated: "Lines left out"
            case .numbered: "First line"
            case .custom, .html: "Tag"
            case .json: "Key"
            case .heading: "Heading"
            case .fence: "Language"
            case .yaml: "Header"
            default: nil
            }
        }
        var usualName: String {
            switch self {
            case .tool, .call, .result: "read_file"
            case .document: "notes.txt"
            case .email, .mail: "sam@example.com"
            case .truncated: "120"
            case .numbered: "1"
            case .custom: "context"
            case .html: "div"
            case .json: "content"
            case .heading: "Heading"
            case .yaml: "title: Example"
            default: ""
            }
        }
        /// What a newly added block says, so its place in the result shows at once. All of it is made up.
        var usualText: String {
            switch self {
            case .system: "You are a helpful assistant. Use the tools when you need them."
            case .user: "Can you read notes.txt and tell me what changed?"
            case .assistant: "The meeting moved to Thursday, and you are asked to bring the Q3 numbers."
            case .tool, .result, .document: "Meeting moved to Thursday.\nBring the Q3 numbers."
            case .think: "The user wants to know what changed. I should read the file before answering."
            case .call: #"{"path": "notes.txt"}"#
            case .reminder: "The user's local time is 17:18 on Tuesday. Do not mention this reminder."
            case .email: "Hi, following up on my last message. Can you confirm the new date?"
            case .truncated: "[1/212] Compiling main\n[2/212] Compiling helpers"
            case .numbered: "import os\n\nprint(os.getcwd())"
            case .custom: "Anything the model should read as background."
            case .text: "Plain words with no markup around them."
            case .json: "Meeting moved to Thursday."
            case .html: "<p>Meeting moved to <b>Thursday</b>.</p>"
            case .heading: "Notes from the last meeting."
            case .fence: #"print("hello")"#
            case .yaml: "The body of the page starts here."
            case .mail: "Hi, can you confirm the new date?"
            case .quote: "Can you confirm the new date?"
            }
        }
        public static let layerNames = ["Speaker markers", "Trained tags", "Harness tags", "Content formatting"]
    }

    public var id = UUID()
    public var kind: Kind
    public var name: String
    public var text: String
    public var children: [TagBlock]
    /// Write this block's markers as ordinary characters, as a stranger typing them would.
    public var typed = false

    public init(_ kind: Kind, name: String? = nil, text: String = "", _ children: [TagBlock] = []) {
        (self.kind, self.name, self.text, self.children) = (kind, name ?? kind.usualName, text, children)
    }

    /// A block as the Add menu makes it: with its usual name and some made-up text already in it.
    public static func fresh(_ kind: Kind) -> TagBlock { TagBlock(kind, text: kind.usualText) }
}

public struct TagPiece: Sendable, Hashable, Encodable {
    public var text: String
    /// Set when this piece is one real token of the family; nil for ordinary text.
    public var token: Int?
    public init(text: String, token: Int? = nil) { (self.text, self.token) = (text, token) }
}

public struct TagOutput: Sendable {
    public var pieces: [TagPiece]
    /// Roughly how many tokens lie between each block's opening marker and the end, at four characters a token.
    public var distance: [UUID: Int]
    public init(pieces: [TagPiece], distance: [UUID: Int]) { (self.pieces, self.distance) = (pieces, distance) }
    public var text: String { pieces.map(\.text).joined() }
    public var tokenCount: Int { pieces.count { $0.token != nil } }
}

public struct TagBuilder: Sendable {
    let family: TokenFamily
    private let ids: [String: Int]
    private let longestFirst: [String]

    public init(_ family: TokenFamily) {
        self.family = family
        ids = Dictionary(family.tokens.map { ($0.text, $0.id) }, uniquingKeysWith: { first, _ in first })
        longestFirst = ids.keys.filter { !$0.isEmpty }.sorted { $0.utf8.count > $1.utf8.count }
    }

    public func build(_ blocks: [TagBlock]) -> TagOutput {
        var starts: [(UUID, Int)] = []
        var out = markup(family.begin)
        for block in blocks { out += render(block, at: length(out), &starts) }
        let end = length(out)
        return TagOutput(pieces: merged(out), distance: Dictionary(starts.map { ($0.0, max(0, end - $0.1) / 4) }, uniquingKeysWith: { first, _ in first }))
    }

    /// The pieces as one line of JSON: numbers for real tokens, text for everything else.
    /// `markers` is the family's own list, because a model file's list also holds plain things such as blank lines.
    public func training(_ output: TagOutput, markers: [TokenFamily.Token]) throws -> String {
        struct File: Encodable { let family, tokenizer: String; let markers: [String]; let pieces: [TagPiece] }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        return String(decoding: try encoder.encode(File(family: family.name, tokenizer: family.source, markers: markers.map(\.text), pieces: output.pieces)), as: UTF8.self) + "\n"
    }

    // MARK: Blocks

    private func render(_ block: TagBlock, at start: Int, _ starts: inout [(UUID, Int)]) -> [TagPiece] {
        starts.append((block.id, start))
        if block.kind == .assistant, family.separate, !block.typed { return separated(block, at: start, &starts) }
        var inside: [TagPiece] = block.text.isEmpty ? [] : [TagPiece(text: block.text)]
        for child in block.children {
            // A child of content starts on its own line, so a heading or a quote is really read as one.
            if let last = inside.last, last.token == nil, !last.text.hasSuffix("\n"), child.kind.layer > 2 { inside.append(TagPiece(text: "\n")) }
            inside += render(child, at: start + length(inside), &starts)
        }
        let made = wrap(block, inside)
        return block.typed ? [TagPiece(text: made.map(\.text).joined())] : made
    }

    /// The OpenAI open models: each thought, call and answer is a whole message.
    private func separated(_ block: TagBlock, at start: Int, _ starts: inout [(UUID, Int)]) -> [TagPiece] {
        var (out, answer) = ([TagPiece](), [TagPiece]())
        if !block.text.isEmpty { answer = [TagPiece(text: block.text)] }
        func finish() {
            if !answer.isEmpty { out += wrap(block, answer) }
            answer = []
        }
        for child in block.children {
            let own = child.kind == .think || child.kind == .call
            if own { finish() }
            let made = render(child, at: start + length(out) + length(answer), &starts)
            if own { out += made } else { answer += made }
        }
        finish()
        return out.isEmpty ? wrap(block, []) : out
    }

    private func wrap(_ block: TagBlock, _ inside: [TagPiece]) -> [TagPiece] {
        let name = block.name
        func around(_ open: String, _ close: String) -> [TagPiece] { [TagPiece(text: open)] + inside + [TagPiece(text: close)] }
        func own(_ pair: [String]?, _ plain: String) -> [TagPiece] {
            guard let pair else { return around("<\(plain)>\n", "\n</\(plain)>\n") }   // this family was not trained on one
            return markup(pair[0], block) + inside + markup(pair[1], block)
        }
        switch block.kind {
        case .assistant:
            let thinks = block.children.contains { $0.kind == .think }
            return own(family.roles["assistant"].map { [$0[0] + (thinks ? "" : family.noThink ?? ""), $0[1]] }, "assistant")
        case .system, .user, .tool: return own(family.roles[block.kind.rawValue], block.kind.rawValue)
        case .think: return own(family.think, "think")
        case .call: return own(family.call, "tool_call")
        case .result: return own(family.result, "tool_response")
        case .reminder: return around("<system-reminder>\n", "\n</system-reminder>\n")
        case .document: return around("<document>\n<source>\(name)</source>\n<document_content>\n", "\n</document_content>\n</document>\n")
        case .email: return around("<email from=\"\(name)\">\n", "\n</email>\n")
        case .truncated: return around("", "\n[output truncated: \(name) more lines]\n")
        case .custom, .html:
            // Attributes belong only in the opening tag.
            return around("<\(name)>\n", "\n</\(name.split(separator: " ").first.map(String.init) ?? "")>\n")
        case .text: return inside
        case .heading: return around("# \(name)\n\n", "\n")
        case .yaml: return around("---\n\(name)\n---\n\n", "")
        case .mail: return around("From: \(name)\n\n", "\n")
        case .fence:
            // Longer than any fence inside, or the inner one would end it.
            let longest = inside.map(\.text).joined().split(whereSeparator: { $0 != "`" }).map(\.count).max() ?? 0
            let fence = String(repeating: "`", count: max(3, longest + 1))
            return around("\(fence)\(name)\n", "\n\(fence)\n")
        case .json:
            return [TagPiece(text: "{\(Self.quoted(name)): \"")]
                + inside.map { $0.token == nil ? TagPiece(text: String(Self.quoted($0.text).dropFirst().dropLast())) : $0 }
                + [TagPiece(text: "\"}")]
        case .quote: return lines(inside) { _ in "> " }
        case .numbered:
            // A slice from the middle of a file keeps the file's own numbers. A block saved before this had no name.
            let first = max(1, Int(name.trimmingCharacters(in: .whitespaces)) ?? 1)
            return lines(inside) { let line = String($0 + first - 1); return String(repeating: " ", count: max(0, 6 - line.count)) + "\(line)\t" }
        }
    }

    /// Puts something in front of every line without touching the real tokens in between.
    private func lines(_ pieces: [TagPiece], _ mark: (Int) -> String) -> [TagPiece] {
        var (out, number, fresh) = ([TagPiece](), 0, true)
        for piece in pieces {
            if piece.token != nil {
                if fresh { number += 1; out.append(TagPiece(text: mark(number))); fresh = false }
                out.append(piece)
                continue
            }
            var text = ""
            for character in piece.text.unicodeScalars {
                if fresh { number += 1; text += mark(number); fresh = false }
                text.unicodeScalars.append(character)
                fresh = character == "\n"
            }
            out.append(TagPiece(text: text))
        }
        return fresh ? out : out + [TagPiece(text: "\n")]
    }

    private static func quoted(_ text: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return (try? encoder.encode(text)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
    }

    // MARK: Tokens

    /// Splits a family's own markup into real tokens and the text between them. Only ever used on markup from the
    /// data file: what you type stays text even when it looks the same.
    private func markup(_ template: String, _ block: TagBlock? = nil) -> [TagPiece] {
        var (out, plain, rest) = ([TagPiece](), "", Substring(template))
        while !rest.isEmpty {
            if let token = longestFirst.first(where: rest.hasPrefix) {
                if !plain.isEmpty { out.append(TagPiece(text: plain)); plain = "" }
                out.append(TagPiece(text: token, token: ids[token]))
                rest = rest.dropFirst(token.count)
            } else if rest.hasPrefix("{name}") {
                plain += block?.name ?? ""
                rest = rest.dropFirst(6)
            } else if rest.hasPrefix("{id}") {
                plain += "call00001"   // nine characters, which Mistral insists on
                rest = rest.dropFirst(4)
            } else { plain.append(rest.removeFirst()) }
        }
        return plain.isEmpty ? out : out + [TagPiece(text: plain)]
    }

    private func length(_ pieces: [TagPiece]) -> Int { pieces.reduce(0) { $0 + ($1.token == nil ? $1.text.utf8.count : 4) } }

    private func merged(_ pieces: [TagPiece]) -> [TagPiece] {
        pieces.reduce(into: []) { out, piece in
            if piece.text.isEmpty { return }
            if piece.token == nil, let last = out.last, last.token == nil { out[out.count - 1].text += piece.text } else { out.append(piece) }
        }
    }

    // MARK: Claude's API

    /// The same blocks as a Messages API request. Anthropic does not publish Claude's own markers, so there are no
    /// tokens here; tool results sit in a user turn, and neighbouring turns with the same role become one.
    public static func messages(_ blocks: [TagBlock], plain: TagBuilder) throws -> String {
        var (system, turns) = ([String](), [(role: String, content: [[String: Any]])]())
        func content(_ block: TagBlock) -> [[String: Any]] {
            func text(_ value: String) -> [String: Any] { ["type": "text", "text": value] }
            func inner(_ child: TagBlock) -> String {
                var made = plain.build([child]).text
                if made.hasPrefix(plain.family.begin) { made.removeFirst(plain.family.begin.count) }
                return made
            }
            if block.typed { return [text(inner(block))] }
            let body = (block.text.isEmpty ? [] : [block.text]) + block.children.map(inner)
            switch block.kind {
            case .think: return [["type": "thinking", "thinking": body.joined(separator: "\n"), "signature": ""]]
            case .call:
                let input = (try? JSONSerialization.jsonObject(with: Data(body.joined().utf8))) as? [String: Any]
                return [["type": "tool_use", "id": "toolu_00001", "name": block.name, "input": input ?? ["input": body.joined(separator: "\n")]]]
            case .result: return [["type": "tool_result", "tool_use_id": "toolu_00001", "content": body.joined(separator: "\n")]]
            case .system, .user, .assistant, .tool:
                return (block.text.isEmpty ? [] : [text(block.text)]) + block.children.flatMap(content)
            default: return [text(inner(block))]
            }
        }
        for block in blocks {
            if block.kind == .system, !block.typed { system += content(block).compactMap { $0["text"] as? String }; continue }
            let role = !block.typed && [.assistant, .think, .call].contains(block.kind) ? "assistant" : "user"
            if turns.last?.role == role { turns[turns.count - 1].content += content(block) } else { turns.append((role, content(block))) }
        }
        var request: [String: Any] = ["messages": turns.map { ["role": $0.role, "content": $0.content] as [String: Any] }]
        if !system.isEmpty { request["system"] = system.joined(separator: "\n\n") }
        return String(decoding: try JSONSerialization.data(withJSONObject: request, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }
}
