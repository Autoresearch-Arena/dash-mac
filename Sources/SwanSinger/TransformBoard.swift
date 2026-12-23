// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: The board on the Transform screen: every transform and script at once, in rows under its group. Names never
//          move. Those that miss the filter or would do nothing are faint in place, and can still be clicked.
// SRP/DRY check: Pass - looks and layout only; what is faint and what a click does is TransformModel.
import SwanCore
import SwiftUI

/// How big the names on the board are.
enum BoardSize: String, CaseIterable {
    case automatic = "Automatic", small = "Small", large = "Large"
    static let key = "transformNames"

    var text: CGFloat { self == .large ? 12 : 11 }
    /// A key and the gap under it.
    var row: CGFloat { self == .large ? 21 : 19 }
    var column: CGFloat { self == .large ? 104 : 95 }
    /// Between two keys, both ways.
    static let gap: CGFloat = 2
    var gutter: CGFloat { self == .large ? 124 : 114 }
}

/// The name under the pointer. On its own, so moving the pointer redraws the readout and nothing else.
@MainActor @Observable
final class BoardPointer {
    var name: BoardName?
}

/// A screen that has the board on it.
@MainActor protocol BoardOwner: AnyObject, Observable {
    var board: [BoardGroup] { get }
    /// The names in use where the next click goes.
    var current: Set<String> { get }
    /// What Return in the filter box picks.
    var firstMatch: String? { get }
    func isFaint(_ id: String) -> Bool
    /// A click on a name, or a Shift-click when `adding`.
    func pick(_ id: String, adding: Bool)
}

struct TransformBoard<Owner: BoardOwner>: View {
    let model: Owner
    let pointer: BoardPointer
    let size: BoardSize

    var body: some View {
        let current = model.current
        let first = model.firstMatch
        BoardLayout(size: size) {
            ForEach(model.board) { group in
                Palette.line.opacity(0.6).layoutValue(key: BoardPart.self, value: .line)
                NameLabel(emoji: Emoji.group(group.id), text: group.id.capitalized)
                    .font(.system(size: size.text)).foregroundStyle(Palette.quiet)
                    .frame(height: size.row - BoardSize.gap)
                    .accessibilityAddTraits(.isHeader)
                    .layoutValue(key: BoardPart.self, value: .group)
                ForEach(group.names) { name in
                    BoardButton(name: name, model: model, pointer: pointer, size: size, isCurrent: current.contains(name.id),
                                isFirst: name.id == first, isFaint: model.isFaint(name.id))
                }
            }
        }
    }
}

private struct BoardButton<Owner: BoardOwner>: View {
    let name: BoardName
    let model: Owner
    let pointer: BoardPointer
    let size: BoardSize
    /// What is lit uses this one.
    let isCurrent: Bool
    /// Return in the filter box picks this one.
    let isFirst: Bool
    let isFaint: Bool

    var body: some View {
        Button { model.pick(name.id, adding: NSEvent.modifierFlags.contains(.shift)) } label: {
            BoardKeyLabel(name: name, size: size, isCurrent: isCurrent)
        }
        .buttonStyle(KeyStyle(height: size.row - BoardSize.gap, radius: 3, isOn: isCurrent, isLit: isFirst))
        .compositingGroup()   // faint as one piece, or the lower edge shows through the face
        .opacity(isFaint && !isCurrent ? 0.4 : 1)
        .onHover { over in
            if over { pointer.name = name } else if pointer.name?.id == name.id { pointer.name = nil }
        }
        .help(name.note.isEmpty ? name.label : "\(name.label): \(name.note)")
        .accessibilityLabel(name.label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// What is written on a name's key: the name, in its own lettering if it has one, a sample, and a dot if it has a setting.
private struct BoardKeyLabel: View {
    let name: BoardName
    let size: BoardSize
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(name.look ?? name.label).font(.system(size: size.text + name.lookGrowth)).lineLimit(1)
            // A text of its own, so letters written from right to left stay behind the name.
            if let sample = name.sample { Text(sample).lineLimit(1).foregroundStyle(isCurrent ? Palette.onAccent : Palette.quiet) }
            if name.param != nil {
                Circle().fill(isCurrent ? Palette.onAccent : Palette.lit).frame(width: 4, height: 4)
                    .alignmentGuide(.firstTextBaseline) { $0.height / 2 + size.text * 0.32 }
            }
        }
        .font(.system(size: size.text))
        .foregroundStyle(isCurrent ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
        // Other scripts have taller lines than the system's letters. Centred by the baseline, all names stand on one line.
        .alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] - size.text * 0.36 }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// What a view on the board is, so the layout knows where it goes.
private enum BoardPart: LayoutValueKey {
    case line, group, name
    static let defaultValue = BoardPart.name
}

/// Rows of equal cells beside a gutter with the group's name. A grid cannot give one long name two cells; this can.
private struct BoardLayout: Layout {
    let size: BoardSize
    private let lineGap: CGFloat = 3

    /// How wide each name wants to be. Measured once for each size, so resizing the window is only sums.
    struct Cache {
        var size: BoardSize
        var widths: [CGFloat]
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(size: size, widths: subviews.map { $0[BoardPart.self] == .name ? $0.sizeThatFits(.unspecified).width : 0 })
    }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        if cache.size != size || cache.widths.count != subviews.count { cache = makeCache(subviews: subviews) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 1000, height: 0)).width
        return CGSize(width: width, height: arrange(width: width, subviews: subviews, cache: cache) { _, _ in })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        _ = arrange(width: bounds.width, subviews: subviews, cache: cache) { index, frame in
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    /// Walks the board once, handing every view its frame. Returns the height.
    private func arrange(width: CGFloat, subviews: Subviews, cache: Cache, place: (Int, CGRect) -> Void) -> CGFloat {
        let room = max(width - size.gutter, size.column)
        let columns = max(Int(room / size.column), 1)
        let cell = room / CGFloat(columns), gap = BoardSize.gap
        var top: CGFloat = 0, column = 0
        for index in subviews.indices {
            switch subviews[index][BoardPart.self] {
            case .line:
                if index > 0 { top += size.row }
                place(index, CGRect(x: 0, y: top + 1, width: width, height: 1))
                (top, column) = (top + lineGap, 0)
            case .group:
                place(index, CGRect(x: 0, y: top, width: size.gutter, height: size.row - gap))
            case .name:
                let cells = min(max(Int(((cache.widths[index] + gap) / cell).rounded(.up)), 1), columns)
                if column + cells > columns { (top, column) = (top + size.row, 0) }
                place(index, CGRect(x: size.gutter + CGFloat(column) * cell, y: top, width: CGFloat(cells) * cell - gap, height: size.row - gap))
                column += cells
            }
        }
        return subviews.isEmpty ? 0 : top + size.row
    }
}
