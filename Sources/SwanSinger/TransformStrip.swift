// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The chain at the top of the Transform screen: numbered steps, then a + slot. Exactly one is lit, and that is
//          the one a click on the board changes.
// SRP/DRY check: Pass - looks only; every change to the chain is TransformModel's.
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

struct ChainStrip: View {
    let model: TransformModel

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(Array(model.steps.enumerated()), id: \.element.id) { index, step in
                            StepChip(number: index + 1, step: step, name: model.label(for: step), emoji: Emoji.group(model.group(of: step)),
                                     problem: model.failure?.step == step.id ? model.failure?.message : nil, isLit: model.lit == step.id, model: model)
                            Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(Palette.quiet).accessibilityHidden(true)
                        }
                        AddSlot(number: model.steps.count + 1, model: model).id(AddSlot.place)
                    }
                    .frame(height: 30)
                }
                .scrollIndicators(.never)   // hidden still shows a bar to people with a mouse
                .onChange(of: model.lit) { _, lit in
                    if let lit { reader.scrollTo(lit) } else { reader.scrollTo(AddSlot.place) }
                }
                .onChange(of: model.steps.count) { if model.lit == nil { reader.scrollTo(AddSlot.place) } }
            }
            Button("Clear Chain") { model.clearChain() }
                .disabled(model.steps.count < 2)
                .help("Keep only the last step")
            Button("Copy Link") { model.copyLink() }
                .disabled(model.hasOwnNames)
                .help(model.hasOwnNames ? "The website has no scripts or small codes, so a link cannot carry this chain. Remove those steps to copy one."
                                       : "A link that opens this chain on markbarney.net")
        }
        .controlSize(.small)
        .frame(height: 30)
    }
}

private struct StepChip: View {
    let number: Int
    let step: ChainStep
    let name, emoji: String
    let problem: String?
    let isLit: Bool
    let model: TransformModel

    var body: some View {
        HStack(spacing: 4) {
            // Tapped rather than a button, because a button would swallow the drag.
            HStack(spacing: 4) {
                if problem != nil { Image(systemName: "exclamationmark.triangle.fill") }
                Text("\(number)").monospacedDigit().foregroundStyle(problem == nil ? Palette.quiet : Palette.problem)
                NameLabel(emoji: emoji, text: name).fontWeight(isLit ? .semibold : .regular)
                if let param = step.param, !param.isEmpty {
                    Text(param).foregroundStyle(Palette.quiet).lineLimit(1).frame(maxWidth: 90).fixedSize()
                }
            }
            .contentShape(.rect)
            .onTapGesture { model.light(step.id) }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Step \(number), \(name)")
            .accessibilityAddTraits(isLit ? [.isButton, .isSelected] : .isButton)
            if model.steps.count > 1 {
                Button("Remove \(name)", systemImage: "xmark") { model.remove(step.id) }
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 9)).foregroundStyle(Palette.quiet)
            }
        }
        .foregroundStyle(problem == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.problem))
        .slot(isLit: isLit)
        .help(problem ?? "Click to light this step. Drag to move it.")
        .draggable(StepDrag(step: step.id))
        .dropDestination(for: StepDrag.self) { dropped, _ in
            dropped.first.map { model.move($0.step, to: number - 1) } != nil
        }
        .contextMenu {
            Button("Move Left") { model.move(step.id, by: -1) }.disabled(!model.canMove(step.id, by: -1))
            Button("Move Right") { model.move(step.id, by: 1) }.disabled(!model.canMove(step.id, by: 1))
            Button("Duplicate") { model.duplicate(step.id) }
            Button("Remove") { model.remove(step.id) }.disabled(model.steps.count < 2)
            Divider()
            Button("Copy Output up to Here") { model.copyOutput(upTo: step.id) }.disabled(!model.hasRun(step))
        }
    }
}

/// The + at the end. While it is lit, every click on the board adds a step.
private struct AddSlot: View {
    static let place = "add"
    let number: Int
    let model: TransformModel

    var body: some View {
        let isLit = model.lit == nil
        Button { model.light(nil) } label: {
            Text(isLit ? "+ Step \(number): pick a name" : "+ Add a Step")
                .fontWeight(isLit ? .semibold : .regular)
                .foregroundStyle(isLit ? AnyShapeStyle(Palette.lit) : AnyShapeStyle(.primary))
                .slot(isLit: isLit, dashed: true)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Light this, then click names below to build a chain (Command-K)")
        .accessibilityAddTraits(isLit ? .isSelected : [])
        .dropDestination(for: StepDrag.self) { dropped, _ in
            dropped.first.map { model.move($0.step, to: model.steps.count - 1) } != nil
        }
    }
}

private extension View {
    func slot(isLit: Bool, dashed: Bool = false) -> some View {
        font(.system(size: 12))
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(isLit ? Palette.panel : Palette.chip, in: .rect(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(isLit ? Palette.lit : dashed ? Palette.quiet : .clear, style: StrokeStyle(lineWidth: isLit ? 2 : 1, dash: dashed && !isLit ? [3, 2] : []))
            }
    }
}

/// A step on its way to another place. Plain data, not text, so dropping it on a text box types nothing.
private struct StepDrag: Codable, Transferable {
    let step: UUID
    static var transferRepresentation: some TransferRepresentation { CodableRepresentation(contentType: .data) }
}
