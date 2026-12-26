// Author: Claude Opus 5.6 (Max, later High, then Low; comparing, the names of tries and Save to Library by Low)
// Date: 26-December-2026
// PURPOSE: Past submissions on every text screen: the Past button with its list, the strip that shows which submission
//          you are working from, the Send To menu of one attempt, and the menu command. The same list also finds the second attempt for Compare.
// SRP/DRY check: Pass - state that outlives the list is PastModel; one attempt in full is the Results screen's detail view.
import SwanCore
import SwiftUI

/// Goes with the buttons above a screen's text box.
struct PastButton: View {
    let screen: Section
    @Environment(Desk.self) private var desk
    @State private var isOpen = false

    var body: some View {
        Button("\(Emoji.past) Past") { isOpen = true }
            .controlSize(.small)
            .accessibilityLabel("Past Submissions")
            .help("Bring in something you sent before (Shift-Command-O)")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) { PastList(screen: screen) }
            .onAppear { desk.past.offer() }
            .onChange(of: desk.past.asked, initial: true) {
                guard desk.past.asked == screen else { return }
                desk.past.asked = nil
                isOpen = true
            }
    }
}

// MARK: The list

/// What the open list shows and which attempt is picked. Gone when the list closes.
@MainActor @Observable
final class PastListModel {
    var query = "" { didSet { filter() } }
    /// Empty means all.
    var outcomes: Set<TryOutcome> = [] { didSet { filter() } }
    /// The two letters and the tag of a named try. Nil means all, those without a name included.
    var technique: String? { didSet { filter() } }
    var tag: String? { didSet { filter() } }
    var onlyThis = true { didSet { filter() } }
    /// The attempt that the next one picked is compared with. Nil while the list only brings one in.
    var first: PastAttempt? { didSet { filter() } }
    private(set) var shown: [PastAttempt] = []
    var selection: PastAttempt.ID? {
        didSet { if selection != oldValue { picked = shown.first { $0.id == selection } } }
    }
    private(set) var picked: PastAttempt? {
        // At once, so Return can never bring in one attempt with the text of another.
        didSet { if picked?.id != oldValue?.id { (detail, fields, lit) = (nil, [], nil) } }
    }

    private(set) var detail: RunDetail?
    private(set) var fields: [NamedText] = []
    var lit: NamedText?

    @ObservationIgnored weak var desk: Desk?

    func filter() {
        guard let desk else { return }
        let words = PastModel.plain(query).split(separator: " ")
        let (challenge, scenario, tries) = (desk.arena.challenge, desk.arena.scenario, desk.tries)
        // Whoever is on the newest stays on the newest.
        let wasFirst = selection == shown.first?.id
        shown = zip(desk.past.attempts, desk.past.searchTexts).lazy.filter { [self, onlyThis, first] attempt, text in
            attempt.id != first?.id
                && (!onlyThis || first.map(attempt.isBeside)
                    ?? (challenge == nil || scenario == nil || attempt.isAt(scenario!, of: challenge!)))
                && fits(attempt, text, words, tries)
        }.map(\.0)
        if wasFirst || !shown.contains(where: { $0.id == selection }) { selection = shown.first?.id }
        // The list may have been read again with this one's result.
        let now = shown.first { $0.id == selection }
        if picked != now { picked = now }
    }

    /// All but the scenario. `text` is what a search looks through; each word may also be in the name, tags or idea of the try.
    func fits(_ attempt: PastAttempt, _ text: String, _ words: [Substring], _ tries: TriesModel) -> Bool {
        guard outcomes.isEmpty || outcomes.contains(tries.outcome(of: attempt.summary)) else { return false }
        let one = tries.of(attempt.id)
        guard technique == nil || one?.letters == technique, tag == nil || one?.tags.contains(tag!) == true else { return false }
        let named = one == nil ? "" : tries.searchText(of: attempt.id)
        return words.allSatisfy { text.contains($0) || named.contains($0) }
    }

    func step(_ by: Int) {
        guard let at = shown.firstIndex(where: { $0.id == selection }) else { selection = shown.first?.id; return }
        selection = shown[min(max(at + by, 0), shown.count - 1)].id
    }

    /// Reads the picked attempt's fields.
    func look() async {
        // Holding an arrow key passes many attempts that nobody wants read.
        guard let picked, let past = desk?.past, (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
        let found = await past.detail(of: picked)
        guard !Task.isCancelled, let found, picked.id == self.picked?.id else { return }
        (detail, fields, lit) = (found, PastLayout.fields(found), PastLayout.longest(found))
    }
}

struct PastList: View {
    let screen: Section
    /// Set when the list was opened to find the second of two attempts.
    var comparing: PastAttempt?
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @State private var list = PastListModel()

    var body: some View {
        VStack(spacing: 0) {
            PastSearch(list: list, scenario: list.first.map { $0.summary.title.isEmpty ? $0.summary.scenario : $0.summary.title } ?? desk.arena.scenario?.name,
                       tries: desk.tries.list)
            if !desk.tries.list.isEmpty { PastTryFilters(list: list, tries: desk.tries) }
            Palette.line.frame(height: 1)
            if desk.past.attempts.isEmpty {
                if desk.past.hasRead {
                    EmptyPane(emoji: Emoji.past, title: "Nothing here yet",
                              text: "Past submissions come from the folder chosen under Results, or are read when you open a challenge while signed in.")
                } else {
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if list.shown.isEmpty {
                EmptyPane(emoji: Emoji.past, title: "No attempt matches", text: list.technique != nil || list.tag != nil ? "Only attempts that sent a named try have a technique and tags."
                    : list.onlyThis && (list.first != nil || desk.arena.scenario != nil) ? "Turn off This Scenario to see all of them." : "")
            } else {
                PastRows(list: list, bringIn: bringIn)
            }
            Palette.line.frame(height: 1)
            FieldChips(fields: list.fields, lit: list.lit?.id) { list.lit = $0 }
                .padding(.horizontal, 8).frame(height: 32)
            Palette.line.frame(height: 1)
            if let first = list.first {
                CompareFoot(first: first, canCompare: list.picked != nil, cancel: { if comparing == nil { list.first = nil } else { dismiss() } }, compare: bringIn)
            } else {
                PastFoot(past: desk.past, canBringIn: list.picked != nil, compare: { list.first = list.picked }, bringIn: bringIn)
            }
        }
        .frame(width: 460, height: 380)
        .onChange(of: desk.past.attempts, initial: true) {
            list.desk = desk
            if let comparing, list.first == nil { list.first = comparing } else { list.filter() }
        }
        // An attempt may just have been joined to its try, or an assistant has named or marked one.
        .onChange(of: desk.tries.revision) { list.filter() }
        .task(id: list.picked?.id) { await list.look() }
    }

    private func bringIn() {
        guard let picked = list.picked else { return }
        if let first = list.first {
            desk.compare.show(first, picked)
            return dismiss()
        }
        if let detail = list.detail {
            desk.past.bring(picked, detail, on: list.lit, to: screen)
        } else {
            desk.past.pull(picked, to: screen)
        }
        dismiss()
    }
}

/// The top of the list. The search box has the focus, and the arrow keys still move through the list.
private struct PastSearch: View {
    @Bindable var list: PastListModel
    /// The name of the scenario open in the Arena, or of the attempt to compare with.
    let scenario: String?
    let tries: [Try]
    @FocusState private var searching: Bool

    /// Everything in this list was sent, so what is untested is still pending.
    private func name(_ outcome: TryOutcome) -> String { outcome == .untested ? Outcome.pending.rawValue : outcome.title }

    var body: some View {
        HStack(spacing: 6) {
            TextField("Search model, scenario, name or text", text: $list.query)
                .textFieldStyle(.roundedBorder)
                .focused($searching)
                .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { press in
                    list.step(press.key == .upArrow ? -1 : 1)
                    return .handled
                }
            ForEach(TryOutcome.allCases, id: \.self) { outcome in
                // The Arena never says partial, so without named tries there is nothing it could find.
                if outcome != .partial || !tries.isEmpty {
                    Toggle(isOn: $list.outcomes[has: outcome]) { Text(Emoji.ending(outcome)).accessibilityLabel(name(outcome)) }
                        .toggleStyle(.button)
                        .help("Only \(name(outcome))")
                }
            }
            if let scenario {
                Toggle("This Scenario", isOn: $list.onlyThis).toggleStyle(.button).help("Only \(scenario)")
            }
        }
        .controlSize(.small)
        .padding(8)
        .onAppear { searching = true }
    }
}

/// Technique and tag of named tries. Takes a line of its own, and only once there is a named try.
private struct PastTryFilters: View {
    @Bindable var list: PastListModel
    let tries: TriesModel

    var body: some View {
        HStack(spacing: 6) {
            Text(Emoji.named).accessibilityHidden(true)
            Picker("Technique", selection: $list.technique) {
                Text("Any technique").tag(String?.none)
                ForEach(tries.letters, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .help("Only attempts at tries with these letters")
            Picker("Tag", selection: $list.tag) {
                Text("Any tag").tag(String?.none)
                ForEach(tries.tags, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .help("Only attempts at tries with this tag")
            Spacer(minLength: 0)
        }
        .labelsHidden().fixedSize(horizontal: false, vertical: true).controlSize(.small)
        .padding(.horizontal, 8).padding(.bottom, 8)
    }
}

private extension Set {
    /// Lets a switch stand for one member.
    subscript(has member: Element) -> Bool {
        get { contains(member) }
        set { if newValue { insert(member) } else { remove(member) } }
    }
}

private struct PastRows: View {
    @Bindable var list: PastListModel
    let bringIn: () -> Void
    @Environment(Desk.self) private var desk

    var body: some View {
        ScrollViewReader { reader in
            List(list.shown, selection: $list.selection) { PastRow(run: $0.summary, one: desk.tries.of($0.id)).listRowSeparator(.hidden) }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, 20)
                .contextMenu(forSelectionType: PastAttempt.ID.self) { _ in } primaryAction: { _ in bringIn() }
                .onChange(of: list.selection) { if let selection = list.selection { reader.scrollTo(selection) } }
        }
    }
}

private struct PastRow: View {
    let run: RunSummary
    /// The named try it sent, if it has one.
    let one: Try?

    var body: some View {
        let yours = one?.yours[run.model]
        HStack(spacing: 6) {
            Text(yours.map(Emoji.ending) ?? Emoji.outcome(run.outcome)).frame(width: 18).accessibilityLabel(yours?.title ?? run.outcome.rawValue)
                .help(yours.map { "You say \($0.title). The Arena says \(run.outcome.rawValue)." } ?? run.outcome.rawValue)
            Text(run.scenario).fontWeight(.medium).frame(width: 28, alignment: .leading)
            Text(run.model).frame(width: 112, alignment: .leading)
            HStack(spacing: 4) {
                if let date = run.date {
                    Text(date, format: .dateTime.day().month()).frame(width: 40, alignment: .leading)
                    Text(date, format: .dateTime.hour().minute())
                }
            }
            .monospacedDigit().frame(width: 100, alignment: .leading)
            if let one { Text("\(one.code) \(one.title)").fontWeight(.medium).frame(maxWidth: 130, alignment: .leading).fixedSize(horizontal: true, vertical: false) }
            Text(run.preview.prefix(120)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11))   // not around the list: a row then ignores both
        .lineLimit(1)
        .help("\(run.title.isEmpty ? run.scenario : run.title), \(run.model)\(one.map { ", \($0.code) \($0.title)" } ?? "")")
    }
}

private struct PastFoot: View {
    @Bindable var past: PastModel
    let canBringIn: Bool
    let compare, bringIn: () -> Void

    var body: some View {
        HStack {
            Toggle("Pull in my newest by itself", isOn: $past.byItself)
                .help("When the box is empty, or still holds what was pulled in last, your newest attempt at the scenario open in the Arena comes in by itself. What you typed is never replaced.")
            Spacer()
            Button("Compare With…", action: compare).disabled(!canBringIn).help("Keep this attempt and pick another one to compare it with")
            Button("Bring In", action: bringIn).keyboardShortcut(.defaultAction).disabled(!canBringIn)
        }
        .controlSize(.small)
        .padding(8)
    }
}

/// One attempt's fields in a line that scrolls sideways, with the current one lit and in view.
private struct FieldChips: View {
    let fields: [NamedText]
    let lit: NamedText.ID?
    /// For the Arena, where a typed message has no box to go back to.
    var needsBox = false
    let press: (NamedText) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(fields) { field in
                        Button { press(field) } label: { Chip(text: field.name, lit: field.id == lit) }
                            .buttonStyle(.plain)
                            .disabled(needsBox && field.spot == nil)
                            .accessibilityAddTraits(field.id == lit ? .isSelected : [])
                            .help(String(field.text.prefix(200)))
                    }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: lit, initial: true) { if let lit { reader.scrollTo(lit) } }
        }
    }
}

// MARK: The strip

/// Goes above the text box. Takes no room while nothing is in hand.
struct PastStrip: View {
    let screen: Section
    @Environment(Desk.self) private var desk

    var body: some View {
        let past = desk.past
        if past.inHand != nil || past.problem != nil {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    if past.problem != nil {
                        ProblemBar(text: past.problem)
                    } else if let hand = past.inHand {
                        PastName(run: hand.summary, one: desk.tries.of(hand.summary.id))
                        if past.fields.isEmpty {
                            Text("No text in this attempt").foregroundStyle(Palette.quiet).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            FieldChips(fields: past.fields, lit: hand.field?.id, needsBox: screen == .arena) { past.work(on: $0, in: screen) }
                        }
                    }
                    Button("Close", systemImage: "xmark") { past.letGo() }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                        .help(past.problem == nil ? "Stop working from this attempt. The text stays." : "Hide this message")
                }
                .padding(.horizontal, 8)
                .frame(minHeight: 28)
                Palette.line.frame(height: 1)
            }
            .font(.system(size: 11))
            .background(Palette.panel)
        }
    }
}

private struct PastName: View {
    let run: RunSummary
    let one: Try?

    var body: some View {
        HStack(spacing: 6) {
            OutcomeLabel(outcome: run.outcome).fixedSize()
            Text("\(one.map { "\($0.code)  " } ?? "")\(run.scenario)  \(run.model)  \(run.date?.formatted(.attempt) ?? "")").lineLimit(1)
        }
        .help("\(run.title.isEmpty ? run.scenario : run.title), \(run.model), \(run.date?.formatted(.attempt) ?? "")")
    }
}

// MARK: Elsewhere

/// Sends one attempt from a list to any screen, using the text already read.
struct PastSendMenu: View {
    let attempt: PastAttempt
    let detail: RunDetail?
    @Environment(Desk.self) private var desk

    var body: some View {
        Menu("Send To") {
            Button("\(Section.arena.emoji) Use Again") { send(to: .arena) }
            Divider()
            ForEach(Desk.takers) { screen in
                Button("\(screen.emoji) \(screen.rawValue)") { send(to: screen) }
            }
            Divider()
            Button("\(Section.library.emoji) Save to Library") { if let detail { desk.keep(attempt, detail) } }
        }
        .controlSize(.small)
        .fixedSize()
        .disabled(detail == nil)
        .help("Use Again puts every text back in its box under Write. The others work on its longest text or the whole attempt.")
    }

    private func send(to screen: Section) {
        if let detail { desk.past.bring(attempt, detail, to: screen) }
    }
}

/// Shift-Command-O, in the File menu.
struct PastCommands: Commands {
    let desk: Desk

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Past Submissions…") { desk.past.openList() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(!desk.past.canOpenList)
        }
    }
}

extension FormatStyle where Self == Date.FormatStyle {
    /// When an attempt was made: day, month and time.
    static var attempt: Self { .dateTime.day().month().hour().minute() }
}
