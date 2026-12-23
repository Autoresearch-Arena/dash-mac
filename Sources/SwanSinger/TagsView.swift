// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: The Tags screen: nested blocks on the left, the finished text on the right with real tokens picked out in
//          colour and numbered. Copies as text, or saves with token numbers for fine-tuning. An emoji here is only ever
//          a label: one inside the output would become a token of its own.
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
    /// The past submission laid out here last.
    @ObservationIgnored private var pulledFrom: PastInHand?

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
        // The example on a first launch is not something you typed, so a pull may replace it.
        if saved == nil { rememberPulled() }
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

extension TagsModel: TextScreen {
    /// Fills the only block when it is empty, and otherwise adds one of plain text at the end.
    func take(_ text: String) {
        if blocks.count == 1, blocks[0].text.isEmpty, blocks[0].children.isEmpty {
            blocks[0].text = text
        } else {
            blocks.append(TagBlock(.text, text: text))
        }
    }

    func take(_ past: PastInHand) {
        defer { pulledFrom = past }
        let laidOut = PastLayout.blocks(past.detail)
        if isUntouched {
            blocks = laidOut
            rememberPulled()
        } else if let last = pulledFrom, last.challenge == past.challenge, last.summary.id == past.summary.id, last.field != past.field {
            // Only the field to put back has changed. The whole attempt is here already, with your changes in it.
        } else {
            blocks += laidOut
        }
    }

    var isUntouched: Bool {
        if blocks.allSatisfy({ $0.text.isEmpty && $0.children.isEmpty }) { return blocks.count < 2 }
        return UserDefaults.standard.data(forKey: Self.pulledKey) == Self.exact(blocks)
    }

    private static let pulledKey = "tagPulled"
    /// Kept between launches, as the blocks are.
    private func rememberPulled() { UserDefaults.standard.set(Self.exact(blocks), forKey: Self.pulledKey) }
    /// The blocks byte for byte, because == treats differently composed accents as equal.
    private static func exact(_ blocks: [TagBlock]) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(blocks)
    }
}

struct TagsView: View {
    @Bindable var model: TagsModel
    /// Too little width for every button of a block in words.
    @State private var narrow = false

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                TagsBar(model: model)
                PastStrip(screen: .tags)
                if !model.note.isEmpty {
                    Text(model.note).font(.system(size: 11)).foregroundStyle(Palette.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.bottom, 6)
                }
                Palette.line.frame(height: 1)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        ForEach(model.rows) { row in
                            TagRow(block: row.block, distance: model.output.distance[row.id], narrow: narrow, model: model)
                                .padding(.leading, CGFloat(row.depth) * 14)
                        }
                    }
                    .padding(8)
                }
            }
            .background(Palette.ground)
            .onGeometryChange(for: Bool.self) { $0.size.width < 500 } action: { narrow = $0 }
            .frame(minWidth: 400, idealWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            TagsOutput(model: model)
                .frame(minWidth: 380, idealWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Tags")
    }
}

struct TagsBar: View {
    @Bindable var model: TagsModel

    var body: some View {
        HStack(spacing: 6) {
            Picker("Model family", selection: $model.familyID) {
                ForEach(model.families) { Text("\(Emoji.family($0.id)) \($0.name)").tag($0.id) }
                Divider()
                Text("\(Emoji.family("claude")) Claude API").tag(TagsModel.claude)
            }
            .labelsHidden().frame(maxWidth: 220).help("The model family whose markers are used")
            Spacer(minLength: 0)
            Group {
                PastButton(screen: .tags)
                Menu("Examples") {
                    ForEach(TagBlock.examples, id: \.name) { example in Button(example.name) { model.blocks = example.blocks } }
                }
                KindMenu(title: "Add") { model.add($0) }
            }
            .fixedSize()
        }
        .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
    }
}

/// Every block, sorted into the four layers.
struct KindMenu: View {
    let title: String
    /// Shows a plus in place of the title.
    var short = false
    let pick: (TagBlock.Kind) -> Void

    var body: some View {
        Menu {
            ForEach(1...4, id: \.self) { layer in
                SwiftUI.Section("\(Emoji.layer(layer)) \(layer). \(TagBlock.Kind.layerNames[layer - 1])") {
                    ForEach(TagBlock.Kind.allCases.filter { $0.layer == layer }, id: \.self) { kind in
                        Button("\(Emoji.kind(kind)) \(kind.label)") { pick(kind) }
                    }
                }
            }
        } label: {
            if short { Image(systemName: "plus").accessibilityLabel(title) } else { Text(title) }
        }
        .fixedSize().help(short ? title : "")
    }
}

struct TagRow: View {
    let block: TagBlock
    let distance: Int?
    let narrow: Bool
    let model: TagsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                NameLabel(emoji: Emoji.kind(block.kind), text: block.kind.label).fontWeight(.medium).foregroundStyle(color)
                    .layoutPriority(1)
                if let label = block.kind.nameLabel {
                    TextField(label, text: binding(\.name), prompt: Text(label)).textFieldStyle(.roundedBorder)
                        .frame(minWidth: 40, maxWidth: 170).help(label)
                        .autocorrectionDisabled()
                }
                Spacer(minLength: 0)
                TagRowButtons(block: block, distance: distance, narrow: narrow, typed: binding(\.typed), model: model)
            }
            .font(.system(size: 11)).controlSize(.small)
            GrowingText(text: binding(\.text), limit: 160)
        }
        .padding(6)
        .background(color.opacity(0.08), in: .rect(cornerRadius: 6))
    }

    private var color: Color { [Palette.token, Palette.trained, Palette.pending, Palette.held][block.kind.layer - 1] }

    private func binding<Value>(_ path: WritableKeyPath<TagBlock, Value>) -> Binding<Value> {
        Binding { block[keyPath: path] } set: { value in
            var next = block
            next[keyPath: path] = value
            model.update(next)
        }
    }
}

struct TagRowButtons: View {
    let block: TagBlock
    let distance: Int?
    let narrow: Bool
    @Binding var typed: Bool
    let model: TagsModel

    var body: some View {
        Group {
            if let distance, distance >= 50 {
                Text("\(distance.formatted()) back").monospacedDigit().foregroundStyle(Palette.quiet)
                    .help("About how many tokens lie between this opening marker and the end of the text")
            }
            if block.kind.layer <= 2 {
                Toggle("Typed", isOn: $typed).toggleStyle(.checkbox)
                    .help("Write the markers as ordinary characters instead of real tokens")
            }
            KindMenu(title: "Add Inside", short: narrow) { model.add($0, inside: block.id) }
            Menu("More", systemImage: "ellipsis.circle") {
                Menu("Wrap In") {
                    ForEach(TagBlock.Kind.allCases.filter { $0 != .text }, id: \.self) { kind in
                        Button("\(Emoji.kind(kind)) \(kind.label)") { model.wrap(block.id, in: kind) }
                    }
                }
                Button("Move Up") { model.move(block.id, by: -1) }
                Button("Move Down") { model.move(block.id, by: 1) }
                Button("Remove", role: .destructive) { model.remove(block.id) }
            }
            .labelStyle(.iconOnly).menuStyle(.borderlessButton)
        }
        .fixedSize()
    }
}

/// An exact text box one line high while it is empty. It grows with its text up to a limit, then scrolls.
struct GrowingText: View {
    @Binding var text: String
    let limit: CGFloat
    /// Tab and Return move to the next box.
    var asField = false
    private static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    /// The box has 8 points above and below its text. Half of that is cut off here, to save height.
    private static let trim: CGFloat = 4

    var body: some View {
        // Never seen, only measured. No limit in use needs more than the first few thousand characters.
        Text(verbatim: text.prefix(4000) + " ")
            .font(Font(Self.font)).lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 11)
            .padding(.trailing, NSScroller.preferredScrollerStyle == .legacy ? 28 : 11)
            .padding(.vertical, 8 - Self.trim)
            .hidden()
            .frame(maxHeight: limit, alignment: .top)
            .fixedSize(horizontal: false, vertical: true)
            .overlay { ExactTextView(text: $text, font: Self.font, singleLine: asField).padding(.vertical, -Self.trim) }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(.rect(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.line) }
    }
}

struct TagsOutput: View {
    let model: TagsModel
    @State private var showTokens = false

    var body: some View {
        VStack(spacing: 0) {
            // The word gives way to its symbol when Put Back leaves too little room for both.
            ViewThatFits(in: .horizontal) {
                TagsOutputBar(model: model, showTokens: $showTokens, short: false)
                TagsOutputBar(model: model, showTokens: $showTokens, short: true)
            }
            .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
            Palette.line.frame(height: 1)
            ProblemBar(text: model.problem)
            if showTokens { TokenList(model: model) } else {
                ScrollView {
                    Text(coloured).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                .background(Color(nsColor: .textBackgroundColor))
            }
            Palette.line.frame(height: 1)
            HStack {
                if !model.isClaude { Label("\(model.output.tokenCount) real tokens, in purple", systemImage: "circle.fill").foregroundStyle(Palette.token) }
                Spacer()
                Text("\(model.output.text.unicodeScalars.count) characters").foregroundStyle(Palette.quiet)
            }
            .font(.system(size: 11)).monospacedDigit().lineLimit(1).padding(.horizontal, 8).frame(height: 22)
        }
    }

    private var coloured: AttributedString {
        model.output.pieces.reduce(into: AttributedString()) { all, piece in
            var part = AttributedString(piece.text)
            if piece.token != nil { (part.foregroundColor, part.backgroundColor) = (Palette.token, Palette.token.opacity(0.14)) }
            all += part
        }
    }
}

struct TagsOutputBar: View {
    let model: TagsModel
    @Binding var showTokens: Bool
    let short: Bool

    var body: some View {
        HStack(spacing: 6) {
            Picker("View", selection: $showTokens) {
                Text("Text").tag(false)
                Text("Tokens").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer(minLength: 0)
            Group {
                SaveButton(title: "Save for Training…", short: short) { model.saveForTraining() }.disabled(model.isClaude)
                    .help("Save for training: a file that gives each real token as its number and everything else as text")
                SendMenu(text: model.output.text, screen: .tags)
                PutBackButton(text: model.output.text, screen: .tags)
                Button("Copy") { Clipboard.copy(model.output.text) }.buttonStyle(.borderedProminent)
                    .help("Copies characters. Whether they become real tokens is up to whatever you paste them into.")
            }
            .fixedSize()
        }
    }
}

/// A Save button in words, or as a symbol where there is no room for them.
struct SaveButton: View {
    let title: String
    let short: Bool
    let action: () -> Void

    var body: some View {
        if short {
            Button(title, systemImage: "square.and.arrow.down", action: action).labelStyle(.iconOnly)
        } else {
            Button(title, action: action)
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
                            Text(verbatim: token.text).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                            Spacer()
                            if !token.special { Text("typing it works too").font(.system(size: 11)).foregroundStyle(Palette.pending) }
                            Text(verbatim: "\(token.id)").monospacedDigit().foregroundStyle(Palette.quiet).textSelection(.enabled)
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
