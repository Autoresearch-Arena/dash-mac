// Author: Claude Opus 5.6 High; Tone wired in by Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The two rows on top of the Mix screen: the words you picked, and The Rest with its slider. One of them is lit,
//          and that is the one a click on the board changes. The saved mixes are at the end of the first.
// SRP/DRY check: Pass - looks only; every change to the mix is MixModel's.
import SwanCore
import SwiftUI

struct MixBar: View {
    let model: MixModel
    /// In a small window some titles become symbols, so that nothing is cut off.
    let isShort: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                PickedRow(model: model, isShort: isShort)
                Spacer(minLength: 0)
                MixesMenu(model: model)
                SaveMixButton(model: model)
            }
            .frame(height: 26)
            RestRow(model: model, isShort: isShort).frame(height: 26)
        }
        .controlSize(.small)
    }
}

/// "1 word", "2 words".
func wordCount(_ count: Int) -> String { count == 1 ? "1 word" : "\(count) words" }

// MARK: The words you picked

private struct PickedRow: View {
    let model: MixModel
    let isShort: Bool

    var body: some View {
        let count = model.lit.count
        // Only a label: words are picked in the message. So no face, and an outline while the next click goes to them.
        RowName(text: "Picked words", isLit: count > 0)
            .frame(height: 24)
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(count > 0 ? Palette.lit : .clear, lineWidth: 1.5) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(count > 0 ? .isSelected : [])
        if count == 0 {
            Text("Click a word in your message, or drag over several, then click a name below.")
                .font(.system(size: 12)).foregroundStyle(Palette.quiet).lineLimit(1)
        } else {
            Text(wordCount(count)).font(.system(size: 12)).monospacedDigit().fixedSize()
            PickedLook(model: model)
            Button("Keep as Is") { model.keepPlain() }
                .fixedSize()
                .help("These words stay as they are, whatever the slider says")
            Button("Let the Slider Decide", systemImage: "slider.horizontal.3") { model.letGo() }
                .labelStyle(TitleOrSymbol(isSymbol: isShort)).fixedSize()
                .disabled(!model.litIsByHand)
                .help("Let the Slider Decide: these words go back to The Rest")
            Button("Use Transform\u{2019}s Chain", systemImage: "link") { model.useChain() }
                .labelStyle(TitleOrSymbol(isSymbol: isShort)).fixedSize()
                .help("Use Transform\u{2019}s Chain: give these words every step that is on the Transform screen now")
        }
    }
}

private struct PickedLook: View {
    let model: MixModel

    var body: some View {
        if let look = model.litLook {
            if look == .plain {
                Chip(text: "as it is")
            } else {
                Chip(emoji: Emoji.group(model.group(of: look)), text: model.name(of: look)).help(model.name(of: look))
            }
        } else {
            Text(model.litIsByHand ? "different looks" : "up to the slider")
                .font(.system(size: 12)).foregroundStyle(Palette.quiet).lineLimit(1)
        }
    }
}

// MARK: The rest

private struct RestRow: View {
    let model: MixModel
    let isShort: Bool

    var body: some View {
        let isLit = model.lit.isEmpty
        let looks = model.mix.looks
        HStack(spacing: 8) {
            Button { model.lightRest() } label: { RowName(emoji: Section.mix.emoji, text: "The Rest", isLit: isLit) }
                .buttonStyle(KeyStyle(height: 24, isLit: isLit))
                .help("Every word you did not set by hand. Light this, then click names below to add them or take them out.")
                .accessibilityAddTraits(isLit ? .isSelected : [])
            if looks.isEmpty {
                Text(isLit ? "Click names below to mix them in." : "No names yet.")
                    .font(.system(size: 12)).foregroundStyle(Palette.quiet).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) {
                        ForEach(looks, id: \.self) { look in
                            LookChip(emoji: Emoji.group(model.group(of: look)), name: model.name(of: look)) { model.remove(look) }
                        }
                    }
                }
                .scrollIndicators(.never)   // hidden still shows a bar to people with a mouse
                .defaultScrollAnchor(.trailing, for: .sizeChanges)   // the name you just added
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Add Transform\u{2019}s Chain", systemImage: "link") {
                model.lightRest()
                model.useChain()
            }
            .labelStyle(.iconOnly).fixedSize()
            .help("Add Transform\u{2019}s Chain: every step that is on the Transform screen now, as one more look in The Rest")
            AmountSlider(amount: model.mix.amount, counts: model.counts, width: isShort ? 90 : 160) { model.setAmount($0) }
            Button("Shuffle", systemImage: "shuffle") { model.shuffle() }
                .labelStyle(TitleOrSymbol(isSymbol: isShort)).fixedSize()
                .disabled(looks.isEmpty)
                .help("Shuffle: change other words, with the same mix")
            Toggle(isShort ? "Join" : "Join Neighbours", isOn: Binding(get: { model.mix.joins }, set: { model.setJoins($0) }))
                .toggleStyle(.checkbox).fixedSize()
                .accessibilityLabel("Join Neighbours")
                .help("Join Neighbours: words that stand together and have the same look change as one piece, spaces included. This matters for ciphers.")
            Button("Clear") { model.clear() }
                .fixedSize()
                .disabled(looks.isEmpty && model.byHand.isEmpty)
                .help("Every word plain again, and nothing in The Rest. Your message and the saved mixes stay.")
        }
    }
}

/// Counts are text of one width, so nothing beside them moves while you drag.
private struct AmountSlider: View {
    let amount: Double
    let counts: (changed: Int, free: Int)
    let width: CGFloat
    let set: @MainActor (Double) -> Void

    var body: some View {
        let share = amount.formatted(.percent.precision(.fractionLength(0)))
        let words = "\(counts.changed) of \(wordCount(counts.free))"
        HStack(spacing: 6) {
            Slider(value: Binding(get: { amount }, set: { set($0) }), in: 0...1) { Text("How many of the rest change") }
                .labelsHidden()
                .frame(width: width)
                .accessibilityValue("\(share), \(words)")
            Text("\(share), \(words)")
                .font(.system(size: 11)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 126, alignment: .leading)
                .accessibilityHidden(true)
        }
        .help("How many of the other words change. More only adds words; the ones that changed already stay changed.")
    }
}

private struct LookChip: View {
    let emoji, name: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            NameLabel(emoji: emoji, text: name)
            Button("Remove \(name)", systemImage: "xmark", action: remove)
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 9)).foregroundStyle(Palette.quiet)
                .help("Take \(name) out of The Rest")
        }
        .font(.system(size: 12))
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background(Palette.chip, in: .rect(cornerRadius: 5))
    }
}

// MARK: Saved mixes

private struct MixesMenu: View {
    let model: MixModel

    var body: some View {
        Menu("Mixes") {
            ForEach(model.saved) { saved in Button(saved.name) { model.use(saved) } }
            Divider()
            Menu("Forget") { ForEach(model.saved) { saved in Button(saved.name) { model.forget(saved) } } }
        }
        .fixedSize()
        .disabled(model.saved.isEmpty)
        .help(model.saved.isEmpty ? "The mixes you save are kept here" : "Use a mix you saved")
    }
}

private struct SaveMixButton: View {
    let model: MixModel
    @State private var isOpen = false

    var body: some View {
        Button("Save Mix\u{2026}") { isOpen = true }
            .fixedSize()
            .disabled(!model.canSave)
            .help("Keep these names, the slider and Join Neighbours for other messages")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                SaveNameForm(name: model.suggestedName, taken: Set(model.saved.map(\.name))) { name in
                    model.save(as: name)
                    isOpen = false
                }
            }
    }
}

/// Asks for a name to save something under. Also used by Tone.
struct SaveNameForm: View {
    @State var name: String
    let taken: Set<String>
    let save: (String) -> Void

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(spacing: 6) {
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
                .onSubmit { if !trimmed.isEmpty { save(trimmed) } }
            Button(taken.contains(trimmed) ? "Replace" : "Save") { save(trimmed) }
                .buttonStyle(.borderedProminent)
                .disabled(trimmed.isEmpty)
        }
        .padding(12)
    }
}

// MARK: Looks

/// What a row is about. Both are as wide, so the rows line up.
private struct RowName: View {
    var emoji = ""
    let text: String
    let isLit: Bool

    var body: some View {
        Group { if emoji.isEmpty { Text(text) } else { NameLabel(emoji: emoji, text: text) } }
            .fontWeight(isLit ? .semibold : .regular)
            .font(.system(size: 12))
            .frame(width: 86, alignment: .leading)
            .padding(.horizontal, 7)
    }
}

/// A title, or only its symbol when room is short. VoiceOver reads the title either way.
struct TitleOrSymbol: LabelStyle {
    let isSymbol: Bool

    func makeBody(configuration: Configuration) -> some View {
        if isSymbol { Label(configuration).labelStyle(.iconOnly) } else { Label(configuration).labelStyle(.titleOnly) }
    }
}
