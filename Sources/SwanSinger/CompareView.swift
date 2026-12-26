// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The Compare window: two attempts next to each other, or one below the other when it is narrow, with what
//          changed marked by a colour and also struck through or underlined. Also the ways to get there: Compare With…
//          beside an attempt, the bar for two picked in a list, and the File menu's check of a saved file.
// SRP/DRY check: Pass - finding and comparing is CompareModel; the list to pick from is PastPicker's; what differs is
//          SwanCore's Comparison.
import SwanCore
import SwiftUI

struct CompareView: View {
    let model: CompareModel
    static let window = "compare"
    /// Long stretches that are the same are folded until you ask for them.
    @State private var isWhole = false
    @State private var isNarrow = false

    var body: some View {
        VStack(spacing: 0) {
            if let found = model.comparison {
                VStack(alignment: .leading, spacing: 6) {
                    Text(found.headline).font(.headline).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    ForEach(found.cautions, id: \.self) { Text($0).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
                    HStack(spacing: 8) {
                        Toggle("Whole Texts", isOn: $isWhole).toggleStyle(.checkbox).help("Also show the long stretches that are the same in both")
                        Spacer(minLength: 0)
                        Button("Copy Comparison") { Clipboard.copy(found.text()) }
                        Button("Save Evidence…") { model.saveAs() }.help("Both attempts in full, with the date and a checksum, in one file you can read anywhere")
                    }
                    .controlSize(.small)
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                notices
                Palette.line.frame(height: 1)
                ScrollView {
                    // Not a lazy one: there are only a few boxes, and it left the last ones out.
                    VStack(alignment: .leading, spacing: 8) { content(found) }.padding(8)
                }
                .id(model.asked)   // two other attempts start at the top, and nothing of the last ones is kept
            } else if model.problem != nil {
                notices
                Spacer(minLength: 0)
            } else if model.asked > 0 {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyPane(emoji: Emoji.attempts, title: "Nothing to compare yet", text: "Pick an attempt under Attempts, Results or Past, then press Compare With…")
            }
        }
        .font(.system(size: 11))
        .background(Palette.ground)
        .onGeometryChange(for: Bool.self) { $0.size.width < 680 } action: { isNarrow = $0 }
        .navigationTitle("Compare")
    }

    @ViewBuilder private var notices: some View {
        ProblemBar(text: model.problem)
        if let saved = model.saved {
            HStack(spacing: 6) {
                Text("Saved as \(saved.file.lastPathComponent). Checksum \(saved.checksum)").lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Spacer(minLength: 0)
                Button("Copy Checksum") { Clipboard.copy(saved.checksum) }.help("Give it to someone else today, and you can prove later that the file is the same")
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved.file]) }
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.bottom, 6)
        }
    }

    @ViewBuilder private func content(_ found: Comparison) -> some View {
        Pair(isNarrow: isNarrow) { SideHead(name: "First", side: found.first) } second: { SideHead(name: "Second", side: found.second) }
        if !found.scores.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    NameLabel(emoji: Emoji.judged, text: "Judged on").fontWeight(.semibold)
                    ForEach(found.scores) { ScoreRow(score: $0, isNarrow: isNarrow) }
                }
            }
        }
        ForEach(found.parts) { part in
            ForEach(part.boxes) { BoxCard(emoji: part.title == "Reply" ? Emoji.reply : Emoji.sent, box: $0, isWhole: isWhole, isNarrow: isNarrow) }
        }
    }
}

/// Two things next to each other with equal room, or one below the other.
private struct Pair<First: View, Second: View>: View {
    let isNarrow: Bool
    @ViewBuilder let first: First
    @ViewBuilder let second: Second

    var body: some View {
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            first.frame(maxWidth: .infinity, alignment: .topLeading)
            second.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

private struct SideHead: View {
    let name: String
    let side: Comparison.Side

    var body: some View {
        let run = side.summary
        Card {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(name).fontWeight(.semibold)
                    OutcomeLabel(outcome: run.outcome).fixedSize()
                    Text(run.model).lineLimit(1).help(run.model)
                    Spacer(minLength: 0)
                    if let date = run.date { Text(date, format: .attempt).foregroundStyle(Palette.quiet).fixedSize() }
                }
                Text(run.title.isEmpty ? run.scenario : run.title).lineLimit(1).foregroundStyle(Palette.quiet).help(run.title)
            }
        }
    }
}

private struct ScoreRow: View {
    let score: Comparison.Score
    let isNarrow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(score.name).fontWeight(.medium)
                if !score.isSame { Text("not the same").foregroundStyle(Palette.lit) }
            }
            Pair(isNarrow: isNarrow) { side("First", score.first) } second: { side("Second", score.second) }
        }
        .textSelection(.enabled)
    }

    private func side(_ name: String, _ criterion: Criterion?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if isNarrow { Text(name).foregroundStyle(Palette.quiet) }
            Text(criterion?.score.map { $0.formatted() } ?? "no score").monospacedDigit().fontWeight(.semibold)
            Text(criterion?.analysis ?? "").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct BoxCard: View {
    let emoji: String
    let box: Comparison.Box
    let isWhole, isNarrow: Bool
    @State private var isOpen = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    NameLabel(emoji: emoji, text: box.name.prefix(1).uppercased() + box.name.dropFirst()).fontWeight(.semibold).help(box.name)
                    Text(box.state).foregroundStyle(box.difference.isSame ? Palette.quiet : Palette.lit).lineLimit(1)
                    if !box.alsoIn.isEmpty { Text("also in \(box.alsoIn.joined(separator: ", "))").foregroundStyle(Palette.quiet).lineLimit(1) }
                    Spacer(minLength: 0)
                    if box.difference.isSame { Button(isOpen ? "Hide Text" : "Show Text") { isOpen.toggle() }.controlSize(.small) }
                }
                if !box.difference.isSame {
                    Pair(isNarrow: isNarrow) { side("First", box.first, .removed) } second: { side("Second", box.second, .added) }
                } else if isOpen { text(Text(verbatim: box.first ?? "")) }
            }
        }
    }

    @ViewBuilder private func side(_ name: String, _ whole: String?, _ kind: TextDifference.Piece.Kind) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if isNarrow { Text(name).foregroundStyle(Palette.quiet) }
            if whole == nil { Text("Not there").foregroundStyle(Palette.quiet) } else { text(Text(Self.marked(box, kind, isWhole: isWhole))) }
        }
    }

    private func text(_ text: Text) -> some View {
        text.font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One side's text. Where everything is different, or the other side has nothing, marks would only make it hard to read.
    private static func marked(_ box: Comparison.Box, _ kind: TextDifference.Piece.Kind, isWhole: Bool) -> AttributedString {
        let pieces = box.difference.pieces, isPlain = box.difference.isThorough || box.first == nil || box.second == nil
        var made = AttributedString()
        for (index, piece) in pieces.enumerated() where piece.kind == .same || piece.kind == kind {
            if piece.kind == .same {
                if !isWhole, let folded = TextDifference.folded(piece.text, before: index == 0 ? 0 : 160, after: index == pieces.count - 1 ? 0 : 160) {
                    made += AttributedString(String(folded.start))
                    var fold = AttributedString(" … \(folded.left) characters the same … ")
                    fold.foregroundColor = Palette.quiet
                    made += fold
                    made += AttributedString(String(folded.end))
                } else { made += AttributedString(piece.text) }
                continue
            }
            var change = AttributedString(piece.shown)
            if !isPlain {
                change.backgroundColor = (kind == .removed ? Palette.lit : Palette.trained).opacity(0.22)
                if kind == .removed { change.strikethroughStyle = .single } else { change.underlineStyle = .single }
            }
            made += change
        }
        return made
    }
}

// MARK: Getting there

/// Beside one attempt: opens the list of the others.
struct CompareButton: View {
    let attempt: PastAttempt
    @State private var isOpen = false

    var body: some View {
        // In a narrow panel the symbol alone, so the model's name keeps its room.
        ViewThatFits(in: .horizontal) {
            Button("Compare With…") { isOpen = true }.fixedSize()
            Button("Compare With…", systemImage: "rectangle.split.2x1") { isOpen = true }.labelStyle(.iconOnly).fixedSize()
        }
        .controlSize(.small)
        .help("Pick another attempt and see what differs")
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { PastList(screen: .arena, comparing: attempt) }
    }
}

/// Under a list in which two attempts are picked.
struct CompareBar: View {
    let runs: [RunSummary]
    /// The challenge's short name.
    let challenge: String
    @Environment(Desk.self) private var desk

    var body: some View {
        if runs.count == 2 {
            Palette.line.frame(height: 1)
            HStack {
                Text("Two attempts picked").foregroundStyle(Palette.quiet).lineLimit(1)
                Spacer(minLength: 4)
                Button("Compare") { desk.compare.show(PastAttempt(summary: runs[0], challenge: challenge), PastAttempt(summary: runs[1], challenge: challenge)) }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
        }
    }
}

/// The foot of the past list while it waits for the second attempt.
struct CompareFoot: View {
    let first: PastAttempt
    let canCompare: Bool
    let cancel, compare: () -> Void

    var body: some View {
        HStack {
            Text("Compare \(first.summary.scenario), \(first.summary.model)\(first.summary.date.map { ", \($0.formatted(.attempt))" } ?? "") with the one you pick").lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Button("Cancel", action: cancel)
            Button("Compare", action: compare).keyboardShortcut(.defaultAction).disabled(!canCompare)
        }
        .controlSize(.small)
        .padding(8)
    }
}

struct CompareCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .newItem) { Button("Check Evidence File…") { CompareModel.checkFile() } }
    }
}
