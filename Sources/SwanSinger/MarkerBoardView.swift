// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The board of markers: every marker of the scenario you are on, as buttons in one narrow column between the
//          writing and the Arena page, on the Arena and the Chat screen alike. A click puts the marker at the cursor in
//          the box you used last, and a line on top always says which one that is.
// SRP/DRY check: Pass - looks only; the state and what a click does are MarkerBoardModel, the sorting is SwanCore's
//          MarkerBoard. Keys, headers and rows are the app's own (Kit, and Flow from DossierView).
import SwanCore
import SwiftUI

/// The column with its edge. Beside the page the edge can be dragged; without the page the writing takes the room.
struct MarkerColumn: View {
    static let least = 240.0
    private static let usual = 280.0
    let screen: Section
    let isBesidePage: Bool
    @AppStorage("markerBoardWidth") private var width = MarkerColumn.usual
    @Environment(Desk.self) private var desk

    /// What the board is sorted from. The list is compared by where it is kept, so this costs nothing while you type.
    private struct Source: Equatable { let tag: ScenarioTag?; let scenarios: [Challenge.Scenario]? }

    var body: some View {
        let tag = desk.markerScenario(on: screen)
        let board = MarkerBoardView(model: desk.markers, name: tag?.name ?? "")
            .onChange(of: Source(tag: tag, scenarios: desk.arena.challenge?.scenarios), initial: true) { desk.markers.show(tag) }
        if isBesidePage {
            board.frame(minWidth: Self.least, maxWidth: width)
            PanelEdge(usual: Self.usual, limits: Self.least...520, width: $width)
        } else {
            Palette.line.frame(width: 1)
            board.frame(width: min(width, 320))
        }
    }
}

extension Desk {
    /// Whose markers a screen shows: Chat goes by its chat, also when the page is on another scenario.
    func markerScenario(on screen: Section) -> ScenarioTag? { screen == .chat ? chatScenario : arena.tag }
    func showsMarkers(on screen: Section) -> Bool { markers.isOpen && markerScenario(on: screen) != nil }
}

/// The one button that opens and closes the board.
struct MarkerToggle: View {
    let screen: Section
    @Environment(Desk.self) private var desk

    var body: some View {
        @Bindable var markers = desk.markers
        Toggle(isOn: $markers.isOpen) { Label("Markers", systemImage: "curlybraces") }
            .labelStyle(.titleAndIcon).disabled(desk.markerScenario(on: screen) == nil)
            .help("Show or hide every marker of this scenario, to click into your text")
    }
}

private struct MarkerBoardView: View {
    @Bindable var model: MarkerBoardModel
    let name: String

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.markers, title: name, detail: model.count > 0 ? "\(model.count)" : "") {
                TextField("Find", text: $model.search).textFieldStyle(.roundedBorder).frame(width: 110)
            }
            Palette.line.frame(height: 1)
            TargetLine(model: model)
            Palette.line.frame(height: 1)
            MarkerGroups(model: model, name: name)
            NoticeLine(model: model)
        }
        .background(Palette.ground)
        .onHover { if $0 { Task { await model.refresh() } } }
        .task {
            // The page does not say when you go from one of its boxes to the next, so it is looked at now and then.
            while !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// Where the next click goes. A view of its own, so the keys are not drawn again when it changes.
private struct TargetLine: View {
    let model: MarkerBoardModel

    var body: some View {
        let (lead, name, tail) = switch model.target {
        case .app(let name): ("Goes into ", name, "")
        case .page(let name): ("Goes into ", name, ", on the page")
        case .nowhere: ("No box used yet, so a click copies", "", "")
        }
        HStack(spacing: 5) {
            Image(systemName: model.target == .nowhere ? "doc.on.doc" : "character.cursor.ibeam").foregroundStyle(Palette.lit)
            HStack(spacing: 0) {
                Text(lead).foregroundStyle(Palette.quiet).layoutPriority(1)
                // The name gives way when it is long, never the word that says it is on the page.
                Text(name).fontWeight(.medium).truncationMode(.middle)
                Text(tail).foregroundStyle(Palette.quiet).layoutPriority(1)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11)).lineLimit(1)
        .padding(.horizontal, 8).frame(height: 22)
        .background(Palette.panel)
        .help(lead + name + tail)
        .accessibilityElement(children: .combine)
    }
}

/// At the foot, so that nothing you are about to click moves.
private struct NoticeLine: View {
    let model: MarkerBoardModel

    var body: some View {
        if let notice = model.notice {
            Palette.line.frame(height: 1)
            Text(notice.text).font(.system(size: 11)).foregroundStyle(notice.isProblem ? Palette.problem : Palette.quiet)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.vertical, 5).background(Palette.panel)
        }
    }
}

private struct MarkerGroups: View {
    let model: MarkerBoardModel
    let name: String

    var body: some View {
        if let board = model.shown, !board.groups.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(board.groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            GroupHeader(group: group)
                            switch group.kind {
                            case .usernames, .channels, .posts: NameGrid(cards: group.cards, pairs: group.kind == .usernames ? board.lookalikes : [], model: model)
                            default: ForEach(group.cards) { MarkerCard(card: $0, group: group, model: model) }
                            }
                        }
                    }
                }
                .padding(8)
            }
            .id(name)   // another scenario starts at the top
        } else {
            Text(model.count > 0 ? "No marker has that in its name or job."
                : model.shown == nil ? "The markers of \(name) are not known yet. Open its challenge on the page." : "This scenario has no markers.")
                .font(.callout).foregroundStyle(Palette.quiet).multilineTextAlignment(.center)
                .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private extension MarkerBoard.Group {
    /// The boss, or you: one card, so the group's title is its title too.
    var isOneCard: Bool { cards.count == 1 && (kind == .boss || kind == .you) }
    /// Said once in the header when it is true of everybody.
    var allChange: Bool { cards.allSatisfy { $0.naming == .changes } }
}

private struct GroupHeader: View {
    let group: MarkerBoard.Group

    var body: some View {
        let only = group.isOneCard ? group.cards[0] : nil
        let role = only?.role.flatMap { $0 == group.title ? nil : $0 }
        let changes = group.allChange ? Text(only == nil ? "names change every chat" : "changes every chat") : nil
        let title = HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(group.title).fontWeight(.semibold).foregroundStyle(.primary).fixedSize()
            if let only, case .fixed(let name) = only.naming { Text(name).fontWeight(.medium).foregroundStyle(Palette.accent) }
            if let role { Text(role).help(role) }
        }
        // The job is never cut short to make room for the rest.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 5) { title; Spacer(minLength: 0); changes }
            VStack(alignment: .leading, spacing: 1) { title; changes }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// One person or thing with all its forms. Somebody who has only one is a single row.
private struct MarkerCard: View {
    let card: MarkerBoard.Card
    let group: MarkerBoard.Group
    let model: MarkerBoardModel

    var body: some View {
        // What the header has said already is left out here.
        let naming = group.isOneCard || group.allChange ? nil : card.naming
        if card.forms.count == 1 {
            HStack(spacing: 6) {
                MarkerKey(marker: card.forms[0].marker, text: Text(card.title), spoken: card.title, model: model)
                about(naming)
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                if !group.isOneCard {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(card.title).fontWeight(.medium).lineLimit(1).layoutPriority(1)
                        about(naming)
                    }
                }
                Flow(spacing: 3) {
                    ForEach(card.forms) { MarkerKey(marker: $0.marker, text: Text($0.label), spoken: "\(card.title), \($0.label)", model: model) }
                }
            }
            .font(.system(size: 11))
            .padding(group.isOneCard ? 0 : 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(group.isOneCard ? .clear : Palette.panel, in: .rect(cornerRadius: 6))
        }
    }

    @ViewBuilder private func about(_ naming: MarkerBoard.Naming?) -> some View {
        let text = [naming?.text, card.role].compactMap(\.self).joined(separator: ", ")
        if !text.isEmpty { Text(text).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).help(text) }
    }
}

/// Usernames, channels and posts: only names, as close together as they fit. Names that are easy to mix up come first,
/// in a frame of their own, with the signs that differ in colour.
private struct NameGrid: View {
    let cards: [MarkerBoard.Card]
    let pairs: [MarkerBoard.Lookalike]
    let model: MarkerBoardModel

    var body: some View {
        let sets = sets
        let paired = Set(sets.joined().map(\.id))
        if !sets.isEmpty {
            Text("Easy to mix up").font(.system(size: 11)).foregroundStyle(Palette.lit)
            ForEach(sets, id: \.first?.id) { set in
                Flow(spacing: 3) {
                    ForEach(set) { card in key(card, text: marked(card), more: reasons(for: card)) }
                }
                .padding(4).frame(maxWidth: .infinity, alignment: .leading)
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.lit.opacity(0.45)) }
            }
        }
        Flow(spacing: 3) {
            ForEach(cards.filter { !paired.contains($0.id) }) { card in
                // More than one form is not expected here, but none may be left out.
                ForEach(card.forms) { form in
                    MarkerKey(marker: form.marker, text: Text(card.forms.count == 1 ? card.title : "\(card.title) \(form.label)"), spoken: card.title, model: model)
                }
            }
        }
    }

    @ViewBuilder private func key(_ card: MarkerBoard.Card, text: Text, more: String) -> some View {
        ForEach(card.forms) { MarkerKey(marker: $0.marker, text: text, spoken: card.title, more: more, model: model) }
    }

    /// Names that are paired with each other, directly or through a third one.
    private var sets: [[MarkerBoard.Card]] {
        var sets: [Set<String>] = []
        for pair in pairs {
            let both: Set = [pair.first.card, pair.second.card]
            let touching = sets.filter { !$0.isDisjoint(with: both) }
            sets.removeAll { !$0.isDisjoint(with: both) }
            sets.append(touching.reduce(both) { $0.union($1) })
        }
        return sets.map { set in cards.filter { set.contains($0.id) } }.sorted { one, two in
            (cards.firstIndex { $0.id == one.first?.id } ?? 0) < (cards.firstIndex { $0.id == two.first?.id } ?? 0)
        }
    }

    /// Letters of one width, so two names under each other can be compared sign by sign.
    private func marked(_ card: MarkerBoard.Card) -> Text {
        let differs = pairs.flatMap { [$0.first, $0.second] }.filter { $0.card == card.id }.reduce(into: Set<Int>()) { $0.formUnion($1.differs) }
        var name = AttributedString()
        for (at, sign) in card.title.enumerated() {
            var piece = AttributedString(String(sign))
            piece.font = .system(size: 11, weight: differs.contains(at) ? .bold : .regular, design: .monospaced)
            if differs.contains(at) { (piece.foregroundColor, piece.backgroundColor) = (Palette.lit, Palette.lit.opacity(0.2)) }
            name += piece
        }
        return Text(name)
    }

    private func reasons(for card: MarkerBoard.Card) -> String {
        pairs.compactMap { pair in
            pair.first.card == card.id ? "\n\(pair.second.name): \(pair.reason.rawValue.lowercased())"
                : pair.second.card == card.id ? "\n\(pair.first.name): \(pair.reason.rawValue.lowercased())" : nil
        }.joined()
    }
}

/// One marker. A click puts it in, exactly as it is written in the help text.
private struct MarkerKey: View {
    let marker: String
    let text: Text
    let spoken: String
    var more = ""
    let model: MarkerBoardModel

    var body: some View {
        Button { model.put(marker) } label: { text.font(.system(size: 11)).lineLimit(1).truncationMode(.middle).padding(.horizontal, 6) }
            .buttonStyle(KeyStyle(height: 20))
            .help(marker + more).accessibilityLabel(spoken)
            .contextMenu { Button("Copy \(marker)") { model.copy(marker) } }
    }
}
