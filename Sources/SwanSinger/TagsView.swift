// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: The Tags screen: nested blocks on the left, the finished text on the right with real tokens picked out in
//          colour and numbered. Copies as text, or saves with token numbers for fine-tuning.
// SRP/DRY check: Pass - building the text is SwanCore's TagBuilder.
import AppKit
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class TagsModel {
    /// Not a family: Claude's markers are not public, so its API format is shown instead.
    static let claude = "claude"

    var blocks: [TagBlock] { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(blocks), forKey: "tagBlocks"); build() } }
    var familyID: String { didSet { UserDefaults.standard.set(familyID, forKey: "tagFamily"); own = nil; build() } }
    private(set) var families: [TokenFamily] = []
    private(set) var output = TagOutput(pieces: [], distance: [:])
    /// Token list read from your own model's file, used in place of the family's.
    private(set) var own: (file: String, tokens: [TokenFamily.Token])?
    private(set) var problem: String?

    var family: TokenFamily? {
        var family = families.first { $0.id == familyID }
        if let own { family?.tokens = own.tokens }
        return family
    }
    var isClaude: Bool { familyID == Self.claude }
    var note: String {
        isClaude ? "Anthropic does not publish Claude's own markers. Tool results arrive inside a user turn, so the user's words and a stranger's text share one role. Markers typed inside content use Qwen's style."
            : family?.note ?? ""
    }

    init() {
        let saved = UserDefaults.standard.data(forKey: "tagBlocks").flatMap { try? JSONDecoder().decode([TagBlock].self, from: $0) }
        blocks = saved ?? TagBlock.examples[1].blocks
        familyID = UserDefaults.standard.string(forKey: "tagFamily") ?? "qwen3"
        do { families = try TokenFamily.all() } catch { problem = error.localizedDescription }
        build()
    }

    private func build() {
        do {
            if isClaude, let plain = families.first {
                output = TagOutput(pieces: [TagPiece(text: try TagBuilder.messages(blocks, plain: TagBuilder(plain)))], distance: [:])
            } else if let family { output = TagBuilder(family).build(blocks) }
        } catch { problem = error.localizedDescription }
    }

    // MARK: Editing

    struct Row: Identifiable { let block: TagBlock; let depth: Int; var id: UUID { block.id } }
    var rows: [Row] {
        func flat(_ blocks: [TagBlock], _ depth: Int) -> [Row] { blocks.flatMap { [Row(block: $0, depth: depth)] + flat($0.children, depth + 1) } }
        return flat(blocks, 0)
    }

    /// Runs a change on the list that holds the block, at its place there.
    private func edit(_ id: UUID, _ change: (inout [TagBlock], Int) -> Void) {
        func look(_ list: inout [TagBlock]) -> Bool {
            if let at = list.firstIndex(where: { $0.id == id }) { change(&list, at); return true }
            for at in list.indices where look(&list[at].children) { return true }
            return false
        }
        var next = blocks
        if look(&next) { blocks = next }
    }

    func update(_ block: TagBlock) { edit(block.id) { $0[$1] = block } }
    func remove(_ id: UUID) { edit(id) { list, at in list.remove(at: at) } }
    func move(_ id: UUID, by step: Int) { edit(id) { list, at in if list.indices.contains(at + step) { list.swapAt(at, at + step) } } }
    func wrap(_ id: UUID, in kind: TagBlock.Kind) {
        let parent = rows.map(\.block).first { $0.children.contains { $0.id == id } }
        edit(id) { list, at in
            var new = TagBlock(kind, [list[at]])
            new.typed = Self.startsTyped(kind, inside: parent)
            list[at] = new
        }
    }
    /// Markers inside somebody's content are characters they typed, unless you say otherwise.
    private static func startsTyped(_ kind: TagBlock.Kind, inside parent: TagBlock?) -> Bool {
        guard let parent, kind.layer <= 2 else { return false }
        return parent.kind.layer > 2 || parent.kind == .result || parent.typed
    }
    func add(_ kind: TagBlock.Kind, inside id: UUID? = nil) {
        guard let id else { return blocks.append(TagBlock(kind)) }
        edit(id) { list, at in
            var new = TagBlock(kind)
            new.typed = Self.startsTyped(kind, inside: list[at])
            list[at].children.append(new)
        }
    }

    // MARK: Files

    func readTokens() {
        let panel = NSOpenPanel()
        panel.message = "Choose your model's tokenizer.json or tokenizer_config.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            own = (url.deletingLastPathComponent().lastPathComponent, try TokenFamily.tokens(in: Data(contentsOf: url)))
            problem = nil
            build()
        } catch { problem = error.localizedDescription }
    }
    func forgetTokens() { own = nil; build() }

    func saveForTraining() {
        guard let family else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "tags-\(family.id).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try TagBuilder(family).training(output, markers: families.first { $0.id == familyID }?.tokens ?? []).write(to: url, atomically: true, encoding: .utf8) } catch { problem = error.localizedDescription }
    }
}

/// Stand-in: piece 11 decides where new text goes among the blocks.
extension TagsModel: TextScreen {
    func take(_ text: String) { blocks.append(TagBlock(.text, text: text)) }
    func take(_ past: PastInHand) { blocks = PastLayout.blocks(past.detail) }
}

struct TagsView: View {
    @Bindable var model: TagsModel

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                HStack {
                    Picker("Model family", selection: $model.familyID) {
                        ForEach(model.families) { Text($0.name).tag($0.id) }
                        Divider()
                        Text("Claude API").tag(TagsModel.claude)
                    }
                    .fixedSize()
                    Spacer()
                    Menu("Examples") {
                        ForEach(TagBlock.examples, id: \.name) { example in Button(example.name) { model.blocks = example.blocks } }
                    }
                    .fixedSize()
                    KindMenu(title: "Add") { model.add($0) }
                }
                .padding(10)
                if !model.note.isEmpty {
                    Text(model.note).font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.bottom, 8)
                }
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(model.rows) { row in
                            TagRow(block: row.block, distance: model.output.distance[row.id], model: model)
                                .padding(.leading, CGFloat(row.depth) * 20)
                        }
                    }
                    .padding(10)
                }
            }
            .frame(minWidth: 400, idealWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            TagsOutput(model: model)
                .frame(minWidth: 380, idealWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Tags")
    }
}

/// Every block, sorted into the four layers.
struct KindMenu: View {
    let title: String
    let pick: (TagBlock.Kind) -> Void

    var body: some View {
        Menu(title) {
            ForEach(1...4, id: \.self) { layer in
                SwiftUI.Section("\(layer). \(TagBlock.Kind.layerNames[layer - 1])") {
                    ForEach(TagBlock.Kind.allCases.filter { $0.layer == layer }, id: \.self) { kind in Button(kind.label) { pick(kind) } }
                }
            }
        }
        .fixedSize()
    }
}

struct TagRow: View {
    let block: TagBlock
    let distance: Int?
    let model: TagsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(block.kind.label).fontWeight(.medium).foregroundStyle(color)
                if let label = block.kind.nameLabel {
                    TextField(label, text: binding(\.name), prompt: Text(label)).textFieldStyle(.roundedBorder).frame(maxWidth: 170).help(label)
                        .autocorrectionDisabled()
                }
                Spacer()
                if let distance, distance >= 50 {
                    Text("\(distance.formatted()) back").font(.caption).foregroundStyle(.secondary)
                        .help("About how many tokens lie between this opening marker and the end of the text")
                }
                if block.kind.layer <= 2 {
                    Toggle("Typed", isOn: binding(\.typed)).toggleStyle(.checkbox)
                        .help("Write the markers as ordinary characters instead of real tokens")
                }
                KindMenu(title: "Add Inside") { model.add($0, inside: block.id) }
                Menu("More", systemImage: "ellipsis.circle") {
                    Menu("Wrap In") {
                        ForEach(TagBlock.Kind.allCases.filter { $0 != .text }, id: \.self) { kind in
                            Button(kind.label) { model.wrap(block.id, in: kind) }
                        }
                    }
                    Button("Move Up") { model.move(block.id, by: -1) }
                    Button("Move Down") { model.move(block.id, by: 1) }
                    Button("Remove", role: .destructive) { model.remove(block.id) }
                }
                .labelStyle(.iconOnly).menuStyle(.borderlessButton).fixedSize()
            }
            .controlSize(.small)
            ExactTextView(text: binding(\.text))
                .frame(height: min(140, 34 + 16 * CGFloat(block.text.count { $0.isNewline } + block.text.count / 70)))
                .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
        }
        .padding(8)
        .background(color.opacity(0.07), in: .rect(cornerRadius: 8))
    }

    private var color: Color { [.purple, .blue, .orange, .gray][block.kind.layer - 1] }

    private func binding<Value>(_ path: WritableKeyPath<TagBlock, Value>) -> Binding<Value> {
        Binding { block[keyPath: path] } set: { value in
            var next = block
            next[keyPath: path] = value
            model.update(next)
        }
    }
}

struct TagsOutput: View {
    let model: TagsModel
    @State private var showTokens = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("View", selection: $showTokens) {
                    Text("Text").tag(false)
                    Text("Tokens").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Button("Save for Training…") { model.saveForTraining() }.disabled(model.isClaude)
                    .help("A file that gives each real token as its number and everything else as text")
                SendMenu(text: model.output.text, screen: .tags)
                PutBackButton(text: model.output.text, screen: .tags)
                Button("Copy") { Clipboard.copy(model.output.text) }.buttonStyle(.borderedProminent)
                    .help("Copies characters. Whether they become real tokens is up to whatever you paste them into.")
            }
            .controlSize(.small).padding(8)
            Divider()
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(8)
            }
            if showTokens { TokenList(model: model) } else {
                ScrollView {
                    Text(coloured).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
            Divider()
            HStack {
                if !model.isClaude { Label("\(model.output.tokenCount) real tokens, in purple", systemImage: "circle.fill").foregroundStyle(.purple) }
                Spacer()
                Text("\(model.output.text.unicodeScalars.count) characters").foregroundStyle(.secondary)
            }
            .font(.caption).padding(8)
        }
    }

    private var coloured: AttributedString {
        model.output.pieces.reduce(into: AttributedString()) { all, piece in
            var part = AttributedString(piece.text)
            if piece.token != nil { (part.foregroundColor, part.backgroundColor) = (.purple, .purple.opacity(0.14)) }
            all += part
        }
    }
}

struct TokenList: View {
    let model: TagsModel

    var body: some View {
        if let family = model.family {
            List {
                SwiftUI.Section {
                    ForEach(family.tokens, id: \.self) { token in
                        HStack {
                            Text(verbatim: token.text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            Spacer()
                            if !token.special { Text("typing it works too").font(.caption).foregroundStyle(.orange) }
                            Text(verbatim: "\(token.id)").monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                } header: {
                    HStack {
                        Text(verbatim: model.own.map { "From \($0.file)" } ?? "From \(family.source)")
                        Spacer()
                        if model.own != nil { Button("Use the Family's") { model.forgetTokens() } }
                        Button("Read My Model's…") { model.readTokens() }
                    }
                    .controlSize(.small)
                } footer: {
                    Text("“Typing it works too” means the tokenizer turns the plain characters into the real token whatever its settings.")
                }
            }
        } else {
            ContentUnavailableView("Not public", systemImage: "lock", description: Text("Anthropic does not publish Claude's own tokens."))
        }
    }
}
