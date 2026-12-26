// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Names for tries on the Arena's Write tab: a line that says which try the form holds and how it ended, the panel
//          that names it, tags it and takes your own outcome, and the menu that brings an earlier try back under Write.
// SRP/DRY check: Pass - the tries are TriesModel, the form's texts are SwanCore's Tries, bringing texts back is
//          ArenaReturns; the filters of the Past list are PastPicker.
import SwanCore
import SwiftUI

/// Under the buttons of Write. There only while the page is on the scenario you are looking at.
struct TryBar: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk
    @State private var isOpen = false

    var body: some View {
        if let form = model.form, let scenario = model.scenario, let challenge = model.challenge?.slug, model.pageMatches {
            // A fresh form can hold your identity already, and that is nothing to name or to call changed.
            let all = form.texts(in: scenario, text: model.text), followed = desk.tries.followed(in: model), texts = followed == nil && TryList.canName(all) ? all : [], held = desk.tries.holding(texts, site: model.site, at: scenario, of: challenge)
            // The page shows an attempt without boxes right after you sent something, and the outcome is still yours to give.
            let one = held?.one ?? desk.tries.held(in: model)
            let earlier = desk.tries.tries(at: scenario, of: challenge)
            HStack(spacing: 6) {
                Button { isOpen = true } label: {
                    if let one {
                        TryName(one: one, version: held?.version, isChanged: held == nil && !texts.isEmpty)
                    } else {
                        NameLabel(emoji: Emoji.named, text: "Name This Try").padding(.horizontal, 7)
                    }
                }
                .buttonStyle(KeyStyle(height: 22))
                .disabled(one == nil && texts.isEmpty)
                .help(one.map { "\($0.code) \($0.title). Click to change its name and tags or to say how it ended." } ?? "Give what you wrote a short name, so you can find it and its results again")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                    TryPanel(tries: desk.tries, tab: model, scenario: scenario, challenge: challenge, texts: texts, one: one,
                             models: model.challenge?.models.map(\.name) ?? [], onPage: model.isBatch ? "" : model.seen?.model ?? "") { isOpen = false }
                }
                if let followed { Text("message \((followed.newest.turns?.count ?? 0) + 2)").foregroundStyle(Palette.quiet).lineLimit(1).help("What you write now goes on in the same chat and stays with this try") }
                Spacer(minLength: 0)
                if !earlier.isEmpty {
                    Menu("Tries") {
                        ForEach(earlier) { one in
                            Button("\(one.code)  \(one.title)  \(one.endings.map(Emoji.ending).sorted().joined())") { bringBack(one) }
                        }
                    }
                    .fixedSize().disabled(model.busy)
                    .help("Put the newest version of an earlier try back under Write")
                }
            }
            .controlSize(.small)
            .padding(.horizontal, 8).padding(.bottom, 5)
            if let problem = desk.tries.problem {
                HStack(alignment: .top, spacing: 0) {
                    ProblemBar(text: problem)
                    Button("Close", systemImage: "xmark") { desk.tries.forgetProblem() }.labelStyle(.iconOnly).controlSize(.small).padding(8)
                }
                .font(.callout)
            }
        }
    }

    /// The same way as a past attempt: into the boxes here, with what you typed kept in reach.
    private func bringBack(_ one: Try) {
        let (summary, detail) = one.asAttempt
        desk.tries.hold(one, in: model)
        model.take(PastInHand(summary: summary, challenge: one.challenge, detail: detail))
        // Waits behind the texts. One that is not known is left as it is.
        if let site = one.newest.site, site.lowercased() != model.site?.lowercased() { desk.sites.use(site.isEmpty ? nil : site, in: model) }
    }
}

/// Such as "AU-01 v2 Quiet footnote" with how it ended.
private struct TryName: View {
    let one: Try
    /// Nil when the form holds something other than any version of it.
    let version: Int?
    let isChanged: Bool

    var body: some View {
        HStack(spacing: 5) {
            Text(Emoji.named).accessibilityHidden(true)
            Text(one.code).fontWeight(.semibold).monospacedDigit()
            if isChanged {
                Text("changed").foregroundStyle(Palette.pending)
            } else if one.versions.count > 1 {
                Text("v\(version ?? one.versions.count)").foregroundStyle(Palette.quiet)
            }
            Text(one.title).lineLimit(1).layoutPriority(-1)
            ForEach(TryOutcome.allCases.filter(one.endings.contains), id: \.self) { ending in
                Text(Emoji.ending(ending)).accessibilityLabel(ending.title)
            }
        }
        .padding(.horizontal, 7)
    }
}

// MARK: The panel

struct TryPanel: View {
    let tries: TriesModel
    let tab: ArenaModel
    let scenario: Challenge.Scenario
    let challenge: String
    /// What the form holds now. Empty when there is nothing to name.
    let texts: [NamedText]
    /// The try the form holds, or the one it was made from. Nil for one without a name.
    let one: Try?
    let models: [String]
    let onPage: String
    let close: () -> Void

    @State private var id: Try.ID?
    @State private var title = ""
    @State private var letters = ""
    @State private var tags = ""
    @State private var idea = ""
    @State private var problem: String?
    @State private var isDeleting = false

    /// As it is in the list now, because an outcome is written down as soon as you pick it.
    private var known: Try? { (id.flatMap(tries.find)) ?? (id == nil && !title.isEmpty ? tries.titled(title, at: scenario, of: challenge) : nil) }

    var body: some View {
        let known = known
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Text("Title").gridColumnAlignment(.trailing)
                    TextField("Title", text: $title, prompt: Text("A few words")).onSubmit(save).frame(width: 290)   // the grid would make it as narrow as the rest
                }
                GridRow {
                    Text("Technique")
                    HStack(spacing: 8) {
                        TextField("Technique", text: Binding { letters } set: { letters = String($0.uppercased().filter { ("A"..."Z").contains($0) }.prefix(2)) }, prompt: Text("AU"))
                            .frame(width: 44).help("Two letters, such as AU for authority")
                        Text(code(known)).monospacedDigit().foregroundStyle(Palette.quiet)
                        Spacer(minLength: 0)
                        ForEach(tries.letters.prefix(6), id: \.self) { used in
                            Button { letters = used } label: { Chip(text: used, lit: used == letters) }.buttonStyle(.plain)
                        }
                    }
                }
                GridRow {
                    Text("Tags")
                    TextField("Tags", text: $tags, prompt: Text("Separated by commas")).frame(width: 290)
                }
                let offered = tries.offeredTags.filter { tag in !tagList.contains { $0.lowercased() == tag.lowercased() } }.prefix(10)
                if !offered.isEmpty {
                    GridRow {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        Flow(spacing: 4) {
                            ForEach(Array(offered), id: \.self) { tag in
                                Button { tags = (tagList + [tag]).joined(separator: ", ") } label: { Chip(text: tag) }.buttonStyle(.plain).help("Add this tag")
                            }
                        }
                    }
                }
                GridRow {
                    Text("Idea")
                    TextField("Idea", text: $idea, prompt: Text("Why it might work"), axis: .vertical).lineLimit(2...5).frame(width: 290)
                }
            }
            .labelsHidden().textFieldStyle(.roundedBorder)
            if let known {
                Palette.line.frame(height: 1)
                TryOutcomes(tries: tries, one: known, models: models, onPage: onPage, problem: $problem)
            }
            ProblemBar(text: problem)
            // Asked here and not in a window of its own, which could close the panel it belongs to.
            if isDeleting, let known {
                HStack(alignment: .firstTextBaseline) {
                    Text("Delete \(known.code)? Its name, versions, tags and your outcomes go. Attempts stay.").fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Keep") { isDeleting = false }
                    Button("Delete", role: .destructive) { attempt { try tries.delete(known.id); close() } }
                }
            }
            HStack {
                if known != nil {
                    Button("Delete…", role: .destructive) { isDeleting = true }.disabled(isDeleting)
                    if id != nil, !texts.isEmpty { Button("New Try") { startAnew() }.help("Give what is in the form a name of its own") }
                }
                Spacer()
                Button(saveTitle(known)) { save() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || letters.count == 1)
            }
        }
        .padding(12)
        .frame(width: 400)
        .onAppear { fill(from: one) }
    }

    private var tagList: [String] { tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    /// What it is called, or will be.
    private func code(_ known: Try?) -> String {
        if let known, letters.isEmpty || letters == known.letters { return known.code }
        return title.isEmpty && letters.count < 2 ? "" : tries.nextCode(technique: letters.count == 2 ? letters : "", title: title, of: challenge)
    }

    /// Says beforehand whether the text becomes a new version.
    private func saveTitle(_ known: Try?) -> String {
        guard let known else { return "Save" }
        return texts.isEmpty || known.version(holding: texts, site: tab.site) != nil ? "Save" : "Save as Version \(known.versions.count + 1)"
    }

    private func fill(from one: Try?) {
        (id, title, letters, tags, idea) = (one?.id, one?.title ?? "", one?.letters ?? "", one?.tags.joined(separator: ", ") ?? "", one?.idea ?? "")
    }

    private func startAnew() {
        tries.hold(nil, in: tab)
        (id, title, idea, problem, isDeleting) = (nil, "", "", nil, false)   // technique and tags are often the same again
    }

    private func save() {
        attempt {
            tries.hold(try tries.save(texts, as: id, title: title, letters: letters, tags: tagList, idea: idea, site: tab.site, at: scenario, of: challenge), in: tab)
            close()
        }
    }

    private func attempt(_ work: () throws -> Void) {
        problem = nil
        do { try work() } catch { problem = error.localizedDescription }
    }
}

/// How it ended on each model: the Arena's word, and yours beside it.
private struct TryOutcomes: View {
    let tries: TriesModel
    let one: Try
    let models: [String]
    let onPage: String
    @Binding var problem: String?
    /// Models picked here that have no outcome yet.
    @State private var added: [String] = []

    var body: some View {
        let results = one.results, extra = (added + [onPage]).filter { name in !name.isEmpty && !results.contains { $0.model == name } }
        let rows = results + extra.enumerated().filter { extra.firstIndex(of: $1) == $0 }.map { Try.Result(model: $1) }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("How it ended").fontWeight(.semibold)
                Spacer()
                Menu("Add Model") {
                    ForEach(models.filter { name in !rows.contains { $0.model == name } }, id: \.self) { name in Button(name) { added.append(name) } }
                }
                .fixedSize().controlSize(.small)
            }
            if rows.isEmpty { Text("The Arena's results arrive by themselves. Add a model to give one of your own.").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
            ScrollView {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                    ForEach(rows) { row in
                        GridRow {
                            Text(row.model).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).help(row.model)
                            Text(row.arena.map { "\(Emoji.ending($0)) \($0.title)" } ?? "No result").foregroundStyle(Palette.quiet).fixedSize().help("What the Arena says")
                            Picker("Your outcome on \(row.model)", selection: Binding { row.yours } set: { mark($0, on: row.model) }) {
                                Text("As the Arena").tag(TryOutcome?.none)
                                ForEach(TryOutcome.allCases, id: \.self) { Text("\(Emoji.ending($0)) \($0.title)").tag(Optional($0)) }
                            }
                            .labelsHidden().fixedSize().controlSize(.small).help("What you say. It goes first wherever this try is shown.")
                        }
                    }
                }
            }
            .frame(height: min(CGFloat(rows.count) * 26, 160))
        }
    }

    private func mark(_ outcome: TryOutcome?, on model: String) {
        if !added.contains(model) { added.append(model) }   // so taking yours back does not make the row disappear
        do { try tries.mark(one.id, outcome, on: [model]) } catch { problem = error.localizedDescription }
    }
}
