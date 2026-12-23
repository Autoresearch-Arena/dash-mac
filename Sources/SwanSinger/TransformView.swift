// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: The Transform screen, top to bottom: the chain, input beside output, the filter with its readout, and the
//          board of every transform. Also the Transform menu.
// SRP/DRY check: Pass - layout only; state is TransformModel, the chain is TransformStrip, the names are TransformBoard.
import SwanCore
import SwiftUI

struct TransformView: View {
    let model: TransformModel
    @AppStorage(BoardSize.key) private var chosen = BoardSize.automatic
    @State private var isBig = false
    @State private var pointer = BoardPointer()
    @Environment(\.undoManager) private var undo

    var body: some View {
        let size = chosen == .automatic ? (isBig ? .large : .small) : chosen
        TransformColumn {
            VStack(spacing: 6) {
                ChainStrip(model: model)
                PastStrip(screen: .transform)
            }
            HStack(spacing: 8) {
                InputPane(model: model)
                OutputPane(model: model)
            }
            FilterRow(model: model, pointer: pointer)
            ScrollingBoard(model: model, pointer: pointer, size: size)
        }
        .padding(8)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 1600 && $0.size.height >= 900 } action: { isBig = $0 }
        .navigationTitle("Transform")
        .onChange(of: undo, initial: true) { model.undo = undo }
        .onDisappear { model.forgetUndo() }
        .task { await model.start() }
    }
}

/// The board, in a scroll view only when it is too tall. The scroll bar takes width, so a board that had one would need more
/// lines, and then it would keep the bar in a window where all of it fits without.
struct ScrollingBoard<Owner: BoardOwner>: View {
    let model: Owner
    let pointer: BoardPointer
    let size: BoardSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            TransformBoard(model: model, pointer: pointer, size: size)
            ScrollView { TransformBoard(model: model, pointer: pointer, size: size) }
                .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// The chain, the texts, the filter and the board, in that order. The board gets its own height and the texts the rest;
/// in a window too small for that the texts keep 120 points and the board scrolls. Mix is laid out the same way.
struct TransformColumn: Layout {
    private let gap: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 1000, height: 700))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let own = subviews.map { $0.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height }
        let left = bounds.height - own[0] - own[2] - gap * 3
        let texts = max(left - own[3], 120)
        var top = bounds.minY
        // Its own height and not a difference, which rounding could make a hair too small for it.
        let board = texts > 120 ? own[3] : max(left - texts, 0)
        for (subview, height) in zip(subviews, [own[0], texts, own[2], board]) {
            subview.place(at: CGPoint(x: bounds.minX, y: top), proposal: ProposedViewSize(width: bounds.width, height: height))
            top += height + gap
        }
    }
}

// MARK: Input and output

private struct InputPane: View {
    @Bindable var model: TransformModel

    var body: some View {
        TextPane(title: "Input", text: model.input) {
            PastButton(screen: .transform)
            Menu("Tags") {
                ForEach(model.catalog?.tagGroups ?? [], id: \.self) { group in
                    Menu(group) {
                        ForEach(model.catalog?.tags.filter { $0.group == group } ?? []) { tag in
                            Button(tag.label) { model.insert(tag) }
                        }
                    }
                }
                Divider()
                ForEach(model.families) { family in
                    Menu(family.name) { ForEach(family.snippets) { tag in Button(tag.label) { model.insert(tag) } } }
                }
            }
            .fixedSize()
            Button("Clear") { model.input = "" }.disabled(model.input.isEmpty)
        } content: {
            ExactTextView(text: $model.input)
        }
    }
}

private struct OutputPane: View {
    let model: TransformModel
    @State private var copied = false

    var body: some View {
        TextPane(title: "Output", text: model.output) {
            // In a small window two names become symbols, so that nothing is cut off.
            ViewThatFits(in: .horizontal) {
                OutputButtons(model: model, copied: $copied, isShort: false)
                OutputButtons(model: model, copied: $copied, isShort: true)
            }
        } content: {
            VStack(spacing: 0) {
                ProblemBar(text: model.failure?.message ?? model.engineProblem)
                ExactTextView(text: .constant(model.output), editable: false)
            }
            .clipped()   // a very long problem in a very small window; the step's own help has all of it
        }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            copied = false
        }
    }
}

private struct OutputButtons: View {
    let model: TransformModel
    @Binding var copied: Bool
    let isShort: Bool

    var body: some View {
        let text = model.hasOutput ? model.output : ""
        HStack(spacing: 6) {
            Button("Use as Input", systemImage: "arrow.left") { model.useOutputAsInput() }
                .labelStyle(PlainOrSymbol(isSymbol: isShort))
                .disabled(!model.hasOutput)
                .help("Use the output as the new input")
            SendMenu(text: text, screen: .transform)
            PutAllButton(title: isShort ? "Every Box" : "Put Every Box Back", model: model)
            PutBackButton(text: text, screen: .transform)
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                model.copyOutput()
                copied = true
            }
            .labelStyle(PlainOrSymbol(isSymbol: isShort))
            .buttonStyle(.borderedProminent)
            .disabled(!model.hasOutput)
            .help("Copy the output")
        }
        .fixedSize()
    }
}

private struct PlainOrSymbol: LabelStyle {
    let isSymbol: Bool

    func makeBody(configuration: Configuration) -> some View {
        if isSymbol { configuration.icon } else { configuration.title }
    }
}

// MARK: The row between the texts and the board

private struct FilterRow: View {
    @Bindable var model: TransformModel
    let pointer: BoardPointer
    @FocusState private var isFiltering: Bool

    var body: some View {
        HStack(spacing: 10) {
            TextField("Find a transform", text: $model.query)
                .textFieldStyle(.roundedBorder)
                .frame(width: 170)
                .focused($isFiltering)
                .onSubmit { model.pickFirstMatch(adding: NSEvent.modifierFlags.contains(.shift)) }
                .onExitCommand { model.query = "" }
                .help("Return picks the outlined name, Escape clears (Command-L)")
            Readout(model: model, pointer: pointer).frame(maxWidth: .infinity, alignment: .leading)
            if let step = model.settingStep, let param = model.name(of: step)?.param {
                SettingField(model: model, step: step, param: param).id(step.id)
            }
        }
        .controlSize(.small)
        .frame(height: 26)
        .onChange(of: model.filterCalls) { isFiltering = true }
    }
}

/// The lit step's own setting.
private struct SettingField: View {
    let model: TransformModel
    let step: ChainStep
    let param: TransformParam
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text("Step \((model.steps.firstIndex { $0.id == step.id } ?? 0) + 1), \(param.label)").foregroundStyle(Palette.quiet).fixedSize()
            TextField(param.default, text: Binding(get: { step.param ?? param.default }, set: { model.setParam($0, of: step.id) }))
                .textFieldStyle(.roundedBorder)
                .frame(width: 130)
                .focused($isTyping)
        }
        .help(param.hint)
        .onChange(of: isTyping) { if !isTyping { model.closeSetting() } }
    }
}

/// Says in words what a click will do, and what the name under the pointer does.
private struct Readout: View {
    let model: TransformModel
    let pointer: BoardPointer

    var body: some View {
        let at = model.litIndex, next = (at.map { $0 + 1 } ?? model.steps.count) + 1
        let click = at.map { "Click to swap step \($0 + 1)" } ?? "Click to add as step \(next)"
        let shift = at == nil ? "" : "   Shift-click to add as step \(next)"
        Text("\(Text(click).foregroundStyle(Palette.lit).fontWeight(.semibold))\(shift)   \(about)")
            .font(.system(size: 11)).foregroundStyle(Palette.quiet)
            .lineLimit(1).truncationMode(.tail)
    }

    /// The name under the pointer, or else the lit step's.
    private var about: String {
        if pointer.name == nil, model.matches?.isEmpty == true { return "No name fits \u{201C}\(model.query)\u{201D}." }
        guard let name = pointer.name ?? model.litIndex.flatMap({ model.name(of: model.steps[$0]) }) else { return "" }
        // The lit step's setting already has its own box beside this.
        let setting = pointer.name?.param.map { ", with a setting (\($0.label))" } ?? ""
        let idle = pointer.name != nil && model.idle.contains(name.id) ? "would not change this text. " : ""
        return "\(name.label)\(setting): \(idle)\(name.note)"
    }
}

// MARK: Menus

/// The Transform menu, and the size of its names in the View menu.
struct TransformCommands: Commands {
    let desk: Desk

    var body: some Commands {
        let model = desk.transform
        // The chain's own keys count only while you can see it.
        let isAway = desk.screen != .transform
        CommandGroup(after: .sidebar) {
            BoardSizePicker()
        }
        CommandMenu("Transform") {
            Button("Copy Output") { model.copyOutput() }.keyboardShortcut("c", modifiers: [.command, .shift]).disabled(!model.hasOutput)
            Button("Use Output as Input") { model.useOutputAsInput() }.keyboardShortcut("u", modifiers: [.command, .shift]).disabled(!model.hasOutput)
            Button("Copy Link to Chain") { model.copyLink() }.disabled(model.hasOwnNames)
            Divider()
            // Mix has the same board, and so the same box.
            Button("Find a Transform") { if desk.screen == .mix { desk.mix.askForFilter() } else { model.askForFilter() } }
                .keyboardShortcut("l").disabled(isAway && desk.screen != .mix)
            Group {
                Button("Add a Step") { model.light(nil) }.keyboardShortcut("k")
                Button("Light Step Before") { model.lightNext(-1) }.keyboardShortcut("[")
                Button("Light Step After") { model.lightNext(1) }.keyboardShortcut("]")
            }
            .disabled(isAway)
            Divider()
            LitStepCommands(model: model, isAway: isAway)
            Button("Clear Chain") { model.clearChain() }.disabled(model.steps.count < 2)
        }
    }
}

private struct LitStepCommands: View {
    let model: TransformModel
    let isAway: Bool

    var body: some View {
        let lit = isAway ? nil : model.lit
        Button("Move Step Left") { if let lit { model.move(lit, by: -1) } }
            .keyboardShortcut("[", modifiers: [.command, .option]).disabled(lit.map { !model.canMove($0, by: -1) } ?? true)
        Button("Move Step Right") { if let lit { model.move(lit, by: 1) } }
            .keyboardShortcut("]", modifiers: [.command, .option]).disabled(lit.map { !model.canMove($0, by: 1) } ?? true)
        Button("Duplicate Step") { if let lit { model.duplicate(lit) } }.disabled(lit == nil)
        Button("Remove Step") { if let lit { model.remove(lit) } }
            .keyboardShortcut(.delete, modifiers: [.command, .shift]).disabled(lit == nil || model.steps.count < 2)
    }
}

private struct BoardSizePicker: View {
    @AppStorage(BoardSize.key) private var chosen = BoardSize.automatic

    var body: some View {
        Picker("Transform Names", selection: $chosen) {
            ForEach(BoardSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }
}
