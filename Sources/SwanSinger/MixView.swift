// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The Mix screen, top to bottom: the two rows that say what the next click changes, your message beside the
//          mixed text, the filter with its readout, and the board of names.
// SRP/DRY check: Pass - looks only; state is MixModel, the rows are MixBar, the names are TransformBoard, the text box is
//          ExactTextView.
import SwanCore
import SwiftUI

struct MixView: View {
    let model: MixModel
    @AppStorage(BoardSize.key) private var chosen = BoardSize.automatic
    @State private var isBig = false
    @State private var isShort = false
    @State private var pointer = BoardPointer()
    @Environment(\.undoManager) private var undo

    var body: some View {
        let size = chosen == .automatic ? (isBig ? .large : .small) : chosen
        TransformColumn {
            VStack(spacing: 6) {
                MixBar(model: model, isShort: isShort)
                PastStrip(screen: .mix)
            }
            HStack(spacing: 8) {
                MessagePane(model: model)
                MixedPane(model: model)
            }
            MixFilterRow(model: model, pointer: pointer)
            ScrollView { TransformBoard(model: model, pointer: pointer, size: size) }
                .scrollBounceBehavior(.basedOnSize)
        }
        .padding(8)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 1600 && $0.size.height >= 900 } action: { isBig = $0 }
        .onGeometryChange(for: Bool.self) { $0.size.width < 1000 } action: { isShort = $0 }
        .navigationTitle("Mix")
        .onChange(of: undo, initial: true) { model.undo = undo }
        .onDisappear { model.forgetUndo() }
        .task { await model.start() }
    }
}

// MARK: The two texts

/// The colours behind words, the same in both texts.
private enum MixTint {
    static let lit = Palette.lit.opacity(0.4), byHand = Palette.accent.opacity(0.35), slider = Palette.accent.opacity(0.13)
}

private struct MessagePane: View {
    @Bindable var model: MixModel

    var body: some View {
        TextPane(title: "Message", text: model.input) {
            PastButton(screen: .mix)
            Button("Clear") { model.input = "" }.disabled(model.input.isEmpty)
        } content: {
            ExactTextView(text: $model.input, tints: tints) { places in
                if places.isEmpty { model.lightRest() } else { model.light(places) }
            }
        }
    }

    private var tints: [Tint] {
        let words = model.words
        func tint(_ numbers: some Sequence<Int>, _ color: Color) -> [Tint] {
            numbers.sorted().filter(words.indices.contains).map { Tint(range: words[$0].range, color: color) }
        }
        return model.changes.filter { !$0.isByHand }.map { Tint(range: $0.before, color: MixTint.slider) }
            + tint(model.byHand.keys, MixTint.byHand) + tint(model.lit, MixTint.lit)
    }
}

private struct MixedPane: View {
    let model: MixModel
    @State private var copied = false

    var body: some View {
        TextPane(title: "Mixed", text: model.output) {
            // In a small window Copy becomes a symbol, so that nothing is cut off.
            ViewThatFits(in: .horizontal) {
                MixedButtons(text: model.output, copied: $copied, isShort: false)
                MixedButtons(text: model.output, copied: $copied, isShort: true)
            }
        } content: {
            VStack(spacing: 0) {
                ProblemBar(text: model.problem)
                ExactTextView(text: .constant(model.output), editable: false, tints: tints)
            }
            .clipped()   // a very long problem in a very small window
        }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            copied = false
        }
    }

    private var tints: [Tint] {
        let words = model.words
        var lit = IndexSet()
        for number in model.lit where words.indices.contains(number) {
            if let range = Range(words[number].range) { lit.insert(integersIn: range) }
        }
        return model.changes.map { change in
            let isLit = Range(change.before).map(lit.intersects(integersIn:)) ?? false
            return Tint(range: change.after, color: isLit ? MixTint.lit : change.isByHand ? MixTint.byHand : MixTint.slider)
        }
    }
}

private struct MixedButtons: View {
    let text: String
    @Binding var copied: Bool
    let isShort: Bool

    var body: some View {
        HStack(spacing: 6) {
            SendMenu(text: text, screen: .mix)
            PutBackButton(text: text, screen: .mix)
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                Clipboard.copy(text)
                copied = true
            }
            .labelStyle(TitleOrSymbol(isSymbol: isShort))
            .buttonStyle(.borderedProminent)
            .disabled(text.isEmpty)
            .help("Copy the mixed text")
        }
        .fixedSize()
    }
}

// MARK: The row between the texts and the board

private struct MixFilterRow: View {
    @Bindable var model: MixModel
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
            MixReadout(model: model, pointer: pointer).frame(maxWidth: .infinity, alignment: .leading)
            if let setting = model.setting {
                // A field of its own for each setting, so typing for one never ends up in another.
                MixSettingField(model: model, param: setting.param, value: setting.value).id([model.lit.isEmpty ? "rest" : "words", setting.param.label])
            }
        }
        .controlSize(.small)
        .frame(height: 26)
        .onChange(of: model.filterCalls) { isFiltering = true }
    }
}

/// The setting of the look that was picked last.
private struct MixSettingField: View {
    let model: MixModel
    let param: TransformParam
    let value: String
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(param.label).foregroundStyle(Palette.quiet).fixedSize()
            TextField(param.default, text: Binding(get: { value }, set: { model.setParam($0) }))
                .textFieldStyle(.roundedBorder)
                .frame(width: 130)
                .focused($isTyping)
                .accessibilityLabel(param.label)
        }
        .help(param.hint)
        .onChange(of: isTyping) { if !isTyping { model.closeSetting() } }
    }
}

/// Says in words what a click will do, and what the name under the pointer does.
private struct MixReadout: View {
    let model: MixModel
    let pointer: BoardPointer

    var body: some View {
        Text("\(Text(click).foregroundStyle(Palette.lit).fontWeight(.semibold))\(shift)   \(about)")
            .font(.system(size: 11)).foregroundStyle(Palette.quiet)
            .lineLimit(1).truncationMode(.tail)
    }

    private var click: String {
        if !model.lit.isEmpty { return "Click to give it to \(wordCount(model.lit.count))" }
        // A name that is only one step of a longer look stays there, so a click adds it on its own.
        let isIn = pointer.name.map { name in model.mix.looks.contains { $0.steps.map(\.transform) == [name.id] } } ?? false
        return isIn ? "Click to take it out of The Rest" : "Click to add it to The Rest"
    }

    private var shift: String {
        if !model.lit.isEmpty { return "   Shift-click to put it after what they have" }
        return model.mix.looks.isEmpty ? "" : "   Shift-click to put it after the last one, as another step"
    }

    private var about: String {
        if pointer.name == nil, model.matches?.isEmpty == true { return "No name fits \u{201C}\(model.query)\u{201D}." }
        guard let name = pointer.name else { return "" }
        let setting = name.param.map { ", with a setting (\($0.label))" } ?? ""
        return "\(name.label)\(setting): \(name.note)"
    }
}
