// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: The Transform screen: chain bar, input above output, and the searchable transform picker.
// SRP/DRY check: Pass - layout only; state is TransformModel, text boxes are ExactTextView.
import SwanCore
import SwiftUI

struct TransformView: View {
    @Bindable var model: TransformModel
    let sendToChat: (String) -> Void

    var body: some View {
        HSplitView {
            VStack(spacing: 10) {
                ChainBar(model: model)
                InputPane(model: model)
                OutputPane(model: model, sendToChat: sendToChat)
            }
            .padding(12)
            .frame(minWidth: 380, idealWidth: 620, maxWidth: .infinity, maxHeight: .infinity)
            TransformPicker(model: model)
                .frame(minWidth: 300, idealWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Transform")
        .searchable(text: $model.query, placement: .toolbar, prompt: "Find a cipher or code")
        .onSubmit(of: .search) { model.pickFirstMatch() }
        .toolbar {
            Toggle("Chain", systemImage: "link", isOn: $model.chaining)
                .toggleStyle(.button)
                .labelStyle(.titleAndIcon)
                .help("Add each pick to the end instead of swapping the last one")
        }
        .task { await model.start() }
    }
}

struct ChainBar: View {
    let model: TransformModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(model.steps) { step in
                        ChainChip(label: model.label(for: step), isLast: step.id == model.steps.last?.id,
                                  failed: model.failure.map { model.steps.indices.contains($0.stepIndex)
                                      && model.steps[$0.stepIndex].id == step.id } ?? false,
                                  remove: model.steps.count > 1 ? { model.remove(step) } : nil)
                    }
                    if model.steps.count > 1 {
                        Button("Clear Chain") { model.clearChain() }
                        Button("Copy Link") { model.copyLink() }.help("A link that opens this chain on markbarney.net")
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let param = model.lastTransform?.param {
                HStack {
                    Text(param.label).foregroundStyle(.secondary)
                    TextField(param.default, text: Binding(get: { model.steps.last?.param ?? param.default },
                                                           set: { model.setParam($0) }))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                        .help(param.hint)
                }
            }
            if let note = model.lastTransform?.note, !note.isEmpty {
                Text(note).font(.callout).foregroundStyle(.secondary).lineLimit(2).help(note)
            }
        }
        .controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ChainChip: View {
    let label: String
    let isLast: Bool
    let failed: Bool
    let remove: (() -> Void)?

    var body: some View {
        HStack(spacing: 4) {
            Text(label).fontWeight(isLast ? .semibold : .regular)
            if let remove {
                Button("Remove \(label)", systemImage: "xmark", action: remove)
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
            if !isLast { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
        }
        .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .padding(.vertical, 2)
    }
}

struct InputPane: View {
    @Bindable var model: TransformModel

    var body: some View {
        TextPane(title: "Input", text: model.input) {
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

struct OutputPane: View {
    let model: TransformModel
    let sendToChat: (String) -> Void
    @State private var copied = false

    var body: some View {
        TextPane(title: "Output", text: model.output) {
            Button("Use as Input") { model.useOutputAsInput() }.disabled(!model.hasOutput)
            Button("To Chat") { sendToChat(model.output) }.disabled(!model.hasOutput)
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                model.copyOutput()
                copied = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.hasOutput)
        } content: {
            VStack(spacing: 0) {
                if let problem = model.failure?.message ?? model.engineProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                ExactTextView(text: .constant(model.output), editable: false)
            }
        }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            copied = false
        }
    }
}

/// A titled box with its buttons on top and character, byte and word counts underneath.
struct TextPane<Actions: View, Content: View>: View {
    let title: String
    let text: String
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                actions
            }
            .controlSize(.small)
            .padding(.horizontal, 10).padding(.vertical, 6)
            Divider()
            content
            Divider()
            TextCounts(text: text)
        }
        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
    }
}

struct TextCounts: View {
    let text: String

    var body: some View {
        // Characters are code points, as on the website, so invisible ones are counted too.
        Text("\(text.unicodeScalars.count) characters   \(text.utf8.count) bytes   \(text.split(whereSeparator: \.isWhitespace).count) words")
            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).padding(.vertical, 5)
    }
}

struct TransformPicker: View {
    let model: TransformModel
    private let columns = [GridItem(.adaptive(minimum: 120), spacing: 6)]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(model.visible, id: \.group) { group, items in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.capitalized).font(.headline)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                            ForEach(items) { item in
                                PickerButton(label: item.label, note: item.note,
                                             selected: !model.chaining && model.steps.last?.transform == item.id) {
                                    model.pick(item.id)
                                }
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .overlay {
            if model.visible.isEmpty, model.catalog != nil, !model.query.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
        }
    }
}

struct PickerButton: View {
    let label: String
    let note: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: .rect(cornerRadius: 6))
                .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(note.isEmpty ? label : "\(label): \(note)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
