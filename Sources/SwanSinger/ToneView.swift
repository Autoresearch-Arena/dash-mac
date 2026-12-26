// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The Tone screen: your message on the left, the people and one slider for each habit in the middle, and the
//          text as that person would have typed it on the right.
// SRP/DRY check: Pass - looks only; state is ToneModel, the text box is ExactTextView, the shared pieces are Kit.
import SwanCore
import SwiftUI

struct ToneView: View {
    let model: ToneModel
    @Environment(\.undoManager) private var undo

    var body: some View {
        VStack(spacing: 6) {
            PastStrip(screen: .tone)
            HStack(spacing: 8) {
                ToneMessage(model: model)
                ToneControls(model: model).frame(width: 264)
                ToneResult(model: model)
            }
        }
        .padding(8)
        .navigationTitle("Tone")
        .onChange(of: undo, initial: true) { model.undo = undo }
        .onDisappear { model.forgetUndo() }
        .task { await model.start() }
    }
}

// MARK: The two texts

private struct ToneMessage: View {
    @Bindable var model: ToneModel

    var body: some View {
        TextPane(title: "Message", text: model.input) {
            PastButton(screen: .tone)
            Button("Clear") { model.input = "" }.disabled(model.input.isEmpty)
        } content: {
            ExactTextView(text: $model.input)
        }
    }
}

private struct ToneResult: View {
    let model: ToneModel
    @State private var copied = false

    var body: some View {
        TextPane(title: "Toned", text: model.output) {
            // In a small window Copy becomes a symbol, so that nothing is cut off.
            ViewThatFits(in: .horizontal) {
                buttons(isShort: false)
                buttons(isShort: true)
            }
        } content: {
            VStack(spacing: 0) {
                ProblemBar(text: model.problem)
                ExactTextView(text: .constant(model.output), editable: false)
            }
            .clipped()
        }
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(1.2))) != nil else { return }
            copied = false
        }
    }

    private func buttons(isShort: Bool) -> some View {
        HStack(spacing: 6) {
            SendMenu(text: model.output, screen: .tone)
            PutBackButton(text: model.output, screen: .tone)
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                Clipboard.copy(model.output)
                copied = true
            }
            .labelStyle(TitleOrSymbol(isSymbol: isShort))
            .buttonStyle(.borderedProminent)
            .disabled(model.output.isEmpty)
            .help("Copy the result")
        }
        .fixedSize()
    }
}

// MARK: The middle

private struct ToneControls: View {
    let model: ToneModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(emoji: Section.tone.emoji, title: model.draft.person?.name ?? "Tone", detail: model.isChanged ? "changed" : "") {
                TonesMenu(model: model)
                SaveToneButton(model: model)
            }
            Palette.line.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    People(model: model)
                    Palette.line.frame(height: 1)
                    ForEach(ToneHabit.allCases) { habit in
                        StrengthSlider(emoji: Emoji.habit(habit), name: habit.name, about: habit.about, strength: model.tone[habit]) {
                            model.set(habit, to: $0)
                        } moving: { model.drag($0, "Change \(habit.name)") }
                        if habit == .emojis {
                            StrengthSlider(emoji: Emoji.fancy, name: "How fancy", about: "How many are built ones: singers, dancers, mixed skin tones, canes",
                                           strength: model.tone.fancy) { model.setFancy($0) } moving: { model.drag($0, "Change Fancy Emojis") }
                                .padding(.leading, 22)
                                .disabled(model.tone[.emojis] == 0)
                        }
                    }
                }
                .padding(8)
            }
            Palette.line.frame(height: 1)
            VStack(spacing: 6) {
                LanguagePicker(model: model)
                RollRow(model: model)
            }
            .padding(8)
        }
        .controlSize(.small)
        .background(Palette.panel, in: .rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}

private struct People: View {
    let model: ToneModel

    var body: some View {
        VStack(spacing: 4) {
            ForEach(NamedTone.people) { person in
                let isOn = model.draft.person == person
                Button { model.pick(person) } label: {
                    NameLabel(emoji: Emoji.person(person.name), text: person.name)
                        .font(.system(size: 12))
                        .foregroundStyle(isOn ? Palette.onAccent : .primary)
                        .padding(.horizontal, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(KeyStyle(height: 24, isOn: isOn))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct StrengthSlider: View {
    let emoji, name, about: String
    let strength: Int
    let set: @MainActor (Int) -> Void
    let moving: @MainActor (Bool) -> Void

    var body: some View {
        VStack(spacing: 1) {
            HStack {
                NameLabel(emoji: emoji, text: name)
                Spacer()
                Text(strength == 0 ? "none" : "\(strength)%").monospacedDigit().foregroundStyle(Palette.quiet).accessibilityHidden(true)
            }
            .font(.system(size: 12))
            Slider(value: Binding(get: { Double(strength) }, set: { set(Int($0.rounded())) }), in: 0...100) { Text(name) } onEditingChanged: { moving($0) }
                .labelsHidden()
                .accessibilityValue("\(strength) percent")
        }
        .help(about)
    }
}

private struct LanguagePicker: View {
    let model: ToneModel

    var body: some View {
        Picker(selection: Binding(get: { model.tone.language }, set: { model.setLanguage($0) })) {
            Text("Found from the text").tag(Tone.found)
            Divider()
            ForEach(Tone.languages, id: \.code) { Text($0.name).tag($0.code) }
        } label: {
            NameLabel(emoji: Emoji.language, text: "Language")
        }
        .help("Whose filler, pauses, pet words and short forms are used. Found sentence by sentence, unless you pick one.")
    }
}

private struct RollRow: View {
    let model: ToneModel

    var body: some View {
        HStack(spacing: 6) {
            Button("Roll Again", systemImage: "dice") { model.rollAgain() }
                .help("Another version by the same person")
            TextField("Roll", value: Binding(get: { model.tone.roll }, set: { model.setRoll($0) }), format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder).monospacedDigit()
                .frame(width: 64)
                .help("The same text, sliders and number always give the same result")
            Spacer()
            Button("Clear") { model.clear() }.disabled(model.tone.strengths.isEmpty).help("Every slider at none. Your message stays.")
        }
    }
}

// MARK: Saved tones

private struct TonesMenu: View {
    let model: ToneModel

    var body: some View {
        if !model.saved.isEmpty {
            Menu("Tones") {
                ForEach(model.saved) { person in Button(person.name) { model.pick(person) } }
                Divider()
                Menu("Forget") { ForEach(model.saved) { person in Button(person.name) { model.forget(person) } } }
            }
            .fixedSize()
            .help("Use a tone you saved")
        }
    }
}

private struct SaveToneButton: View {
    let model: ToneModel
    @State private var isOpen = false

    var body: some View {
        Button("Save\u{2026}") { isOpen = true }
            .fixedSize()
            .disabled(model.tone.strengths.isEmpty)
            .help("Keep these sliders under a name")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                SaveNameForm(name: model.suggestedName, taken: Set(model.saved.map(\.name))) { name in
                    model.save(as: name)
                    isOpen = false
                }
            }
    }
}
