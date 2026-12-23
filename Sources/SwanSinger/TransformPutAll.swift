// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: "Put Every Box Back" on the Transform screen: runs the chain on each ticked field of the past submission in
//          hand, separately, and hands them all to the Arena's Write. All of them, or none when one fails.
// SRP/DRY check: Pass - running is TransformModel, which box a text belongs to is Desk.
import SwanCore
import SwiftUI

/// Shown only while a past submission is in hand.
struct PutAllButton: View {
    let title: String
    let model: TransformModel
    @Environment(Desk.self) private var desk
    @State private var isOpen = false

    var body: some View {
        if let past = desk.past.inHand {
            Button(title) { isOpen.toggle() }
                .help("Run this chain on every field of the submission you tick, and put them all back under Write")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { PutAllList(past: past, model: model, isOpen: $isOpen) }
        }
    }
}

private struct PutAllList: View {
    let past: PastInHand
    let model: TransformModel
    @Binding var isOpen: Bool
    @Environment(Desk.self) private var desk
    @State private var ticked: Set<NamedText.ID> = []
    @State private var problem: String?
    @State private var isRunning = false

    var body: some View {
        let fields = fields
        VStack(alignment: .leading, spacing: 8) {
            Text("The chain runs on each ticked box separately.").foregroundStyle(Palette.quiet)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(fields) { field in
                        Toggle(isOn: Binding(get: { ticked.contains(field.id) },
                                             set: { if $0 { ticked.insert(field.id) } else { ticked.remove(field.id) } })) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(isEdited(field) ? "\(field.name), as it is in Input" : field.name).lineLimit(1)
                                Text(field.text.prefix(200)).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(CGFloat(fields.count) * 38, 340))
            ProblemBar(text: problem)
            HStack {
                Spacer()
                Button(ticked.count == 1 ? "Put 1 Box Back" : "Put \(ticked.count) Boxes Back") { putBack(fields.filter { ticked.contains($0.id) }) }
                    .buttonStyle(.borderedProminent)
                    .disabled(ticked.isEmpty || isRunning)
            }
        }
        .padding(12)
        .frame(width: 400)
        .onAppear { ticked = Set(fields.filter(PastLayout.isText).map(\.id)) }
    }

    /// Typed messages have no box to go back to. The field you are on counts as you have changed it in Input.
    private var fields: [NamedText] {
        // Another attempt at the same scenario has the same spots, and Input may still hold that one's text.
        let isOther = model.pulledFrom.map { $0 != past.summary.id } ?? false
        return PastLayout.fields(past.detail).filter { $0.spot != nil }.map { field in
            guard !isOther, field.spot == past.field?.spot, let spot = field.spot, desk.origin(for: .transform)?.box == .spot(spot), !model.input.isEmpty else { return field }
            return NamedText(name: field.name, text: model.input, spot: spot)
        }
    }

    private func isEdited(_ field: NamedText) -> Bool {
        !past.detail.sent.contains { $0.spot == field.spot && $0.text.utf8.elementsEqual(field.text.utf8) }
    }

    private func putBack(_ fields: [NamedText]) {
        isRunning = true
        Task {
            defer { isRunning = false }
            do {
                let done = try await model.run(on: fields)
                isOpen = false
                desk.putEveryBoxBack(done, of: past)
            } catch {
                problem = "Nothing was put back. \(error.localizedDescription)"
            }
        }
    }
}
