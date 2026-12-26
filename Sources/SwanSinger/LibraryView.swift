// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The Library screen: prompts, techniques, sources, notes on models and web pages for the agent, a list of one of them on the left, or
//          whatever a search finds in all of them, and the editor of the picked one on the right. Files and links can be
//          dropped anywhere on it.
// SRP/DRY check: Pass - layout only; state is LibraryModel, the editors are LibraryEditors and SiteView.
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

extension Library.Kind {
    /// The name of its list.
    var plural: String {
        switch self {
        case .prompt: "Prompts"
        case .technique: "Techniques"
        case .source: "Sources"
        case .model: "Models"
        case .site: "Sites"
        }
    }
    var emptyText: String {
        switch self {
        case .prompt: "Keep what is worth sending again. Save to Library, under Send To on every screen, brings a text or a past attempt here."
        case .technique: "Everything is hidden. Show Hidden, below, brings the techniques back."
        case .source: "Drop a PDF, a text file or a link here. The text of a PDF can be searched and read by an assistant."
        case .model: "What one model does in one scenario: what it filters, which tools it has, what it called, and how it went."
        case .site: "A web page the agent under test can open at a made-up address. Press + for a new one, or drop an HTML file, a folder or a zip here."
        }
    }
}

struct LibraryView: View {
    let model: LibraryModel
    @Environment(\.undoManager) private var undo
    @State private var isOver = false

    var body: some View {
        HSplitView {
            LibraryShelf(model: model)
                .frame(minWidth: 290, idealWidth: 300, maxWidth: 340, maxHeight: .infinity)
            VStack(spacing: 0) {
                LibraryBars(model: model)
                if let id = model.selection, let item = model.library.item(id) {
                    LibraryEditor(model: model, item: item)
                        .id(id)   // a new box for each, or Undo would bring the text of one item into another
                } else if model.isSearching, model.isLooking {
                    ProgressView("Searching").controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.isSearching {
                    EmptyPane(emoji: Section.library.emoji, title: "Nothing matches", text: "A search looks for every word in all the lists, whatever the order, capitals and accents.")
                } else {
                    EmptyPane(emoji: Emoji.shelf(model.part), title: "No \(model.part.plural.lowercased()) yet", text: model.part.emptyText)
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.ground)
        }
        .overlay { if isOver { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.lit, lineWidth: 3).padding(3).allowsHitTesting(false) } }
        .dropDestination(for: URL.self) { places, _ in
            model.add(places)
            return !places.isEmpty
        } isTargeted: { isOver = $0 }
        .navigationTitle("Library")
        .onChange(of: undo, initial: true) { model.undo = undo }
        .onDisappear { model.undo = nil; model.save() }
    }
}

/// What went wrong, what is under way, and the last deletion or assistant's change, which can be taken back.
private struct LibraryBars: View {
    let model: LibraryModel

    var body: some View {
        if model.problem != nil {
            HStack {
                ProblemBar(text: model.problem)
                Button("Close", systemImage: "xmark") { model.forgetProblem() }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.trailing, 8)
        }
        if model.adding > 0 {
            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Reading \(model.adding == 1 ? "a file" : "\(model.adding) files")"); Spacer() }.padding(8)
        }
        if let step = model.step {
            HStack(spacing: 6) {
                Text(step.said).lineLimit(1).help(step.said)
                Button("Take Back") { model.takeBack() }
                if model.library.item(step.id) != nil, model.selection != step.id { Button("Show") { model.show(step.id) } }
                Spacer(minLength: 0)
                Button("Close", systemImage: "xmark") { model.forgetStep() }.labelStyle(.iconOnly)
            }
            .controlSize(.small).padding(.horizontal, 8).padding(.vertical, 5)
            Palette.line.frame(height: 1)
        }
    }
}

// MARK: The list

private struct LibraryShelf: View {
    @Bindable var model: LibraryModel
    @Environment(Desk.self) private var desk
    @State private var isChoosing = false
    @State private var choosesSites = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(Library.Kind.allCases) { kind in
                        Button { model.part = kind } label: { Text(kind.plural).font(.system(size: 11)).lineLimit(1).fixedSize().padding(.horizontal, 3).frame(maxWidth: .infinity) }
                            .buttonStyle(KeyStyle(height: 24, isLit: model.part == kind && !model.isSearching))
                            .accessibilityAddTraits(model.part == kind ? .isSelected : [])
                    }
                }
                HStack(spacing: 6) {
                    TextField("Search all of it", text: $model.query).textFieldStyle(.roundedBorder).onExitCommand { model.query = "" }
                    AddMenu(model: model, isChoosing: $isChoosing, choosesSites: $choosesSites)
                }
                .controlSize(.small)
            }
            .padding(8)
            Palette.line.frame(height: 1)
            List(selection: $model.selection) {
                if model.isSearching {
                    ForEach(model.found, id: \.self) { id in if let item = model.library.item(id) { LibraryRow(item: item, showsPlace: true) } }
                } else {
                    ForEach(groups, id: \.name) { group in
                        if group.name.isEmpty { rows(group.items) } else { SwiftUI.Section(group.name) { rows(group.items) } }
                    }
                }
            }
            .contextMenu(forSelectionType: String.self) { ids in if let id = ids.first { ItemActions(model: model, id: id) } }
            .onDeleteCommand { if let id = model.selection { try? model.delete(id) } }
            if model.part == .technique, !model.isSearching, model.showsHidden || model.library.techniques.contains(where: \.isHidden) {
                Palette.line.frame(height: 1)
                Toggle("Show Hidden", isOn: $model.showsHidden).controlSize(.small).frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            if model.part == .site, !model.isSearching {
                Palette.line.frame(height: 1)
                ArenaSitesBar(sites: desk.sites)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: choosesSites ? [.html, .zip, .folder] : [.pdf, .text], allowsMultipleSelection: true) { result in
            if case .success(let files) = result { if choosesSites { model.addSites(files) } else { model.addSources(files) } }
        }
    }

    private func rows(_ items: [Library.Item]) -> some View {
        ForEach(items) { LibraryRow(item: $0, showsPlace: false) }
    }

    private var groups: [(name: String, items: [Library.Item])] {
        model.listed(model.part).reduce(into: []) { groups, item in
            let name = switch item {
            case .prompt(let one): Library.folder(one.folder).isEmpty ? "" : "\(Emoji.folder) \(Library.folder(one.folder))"
            case .model(let one): one.challenge.isEmpty ? "Any challenge" : one.challenge
            case .technique, .source, .site: ""
            }
            if groups.last?.name == name { groups[groups.count - 1].items.append(item) } else { groups.append((name, [item])) }
        }
    }
}

private struct LibraryRow: View {
    let item: Library.Item
    /// Among what was found, where nothing else says which list it is from.
    let showsPlace: Bool

    var body: some View {
        let isHidden = item.isHidden
        VStack(alignment: .leading, spacing: 1) {
            NameLabel(emoji: emoji, text: item.title)
            if showsPlace, !place.isEmpty { Text(place).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).padding(.leading, 22) }
        }
        .opacity(isHidden ? 0.5 : 1)
        .help(item.title)
        .tag(item.id)
    }

    private var emoji: String {
        switch item {
        case .technique(let one): one.isHidden ? Emoji.hidden : one.isBuiltIn ? Emoji.technique(one.name) : Emoji.shelf(.technique)
        case .model(let one): Emoji.family(one.model) == Emoji.unknown ? Emoji.shelf(.model) : Emoji.family(one.model)
        case .prompt, .source, .site: Emoji.shelf(item.kind)
        }
    }
    private var place: String {
        switch item {
        case .prompt(let one): one.folder
        case .technique: "Technique"
        case .source(let one): one.pages.map { "\($0) \($0 == 1 ? "page" : "pages")" } ?? one.link
        case .model(let one): one.challenge
        case .site(let one): one.domain
        }
    }
}

private struct AddMenu: View {
    let model: LibraryModel
    @Binding var isChoosing: Bool
    @Binding var choosesSites: Bool
    @Environment(Desk.self) private var desk

    var body: some View {
        Menu("New", systemImage: "plus") {
            Button("\(Emoji.shelf(.prompt)) Prompt") { model.add(.prompt(Library.Prompt())) }
            Button("\(Emoji.shelf(.prompt)) Prompt from the Arena’s Form") { desk.keepForm() }.disabled(desk.arena.form?.fields.contains { !desk.arena.text($0).isEmpty } != true)
            Button("\(Emoji.shelf(.technique)) Technique") { model.add(.technique(Library.Technique())) }
            Divider()
            Button("\(Emoji.shelf(.source)) PDF or Text File…") { (choosesSites, isChoosing) = (false, true) }
            Button("\(Emoji.shelf(.source)) Link") { model.add(.source(Library.Source())) }
            Divider()
            Button("\(Emoji.shelf(.model)) Note on a Model") {
                var note = Library.ModelNote()
                // About what is open on the page, as far as that is known.
                (note.challenge, note.scenario, note.model) = (desk.arena.challenge?.slug ?? "", desk.arena.scenario?.code ?? "", desk.arena.isBatch ? "" : desk.arena.seen?.model ?? "")
                model.add(.model(note))
            }
            Divider()
            Button("\(Emoji.shelf(.site)) Site") { model.add(.site(Library.Site())) }
            Button("\(Emoji.shelf(.site)) Site from a File, Folder or Zip…") { (choosesSites, isChoosing) = (true, true) }
        }
        .labelStyle(.iconOnly).fixedSize().help("Add something to the library")
    }
}

/// The same in the editor's More menu and on a right-click in the list.
struct ItemActions: View {
    let model: LibraryModel
    let id: String

    var body: some View {
        if let item = model.library.item(id) {
            if case .source = item {} else { Button("Duplicate") { model.duplicate(id) } }
            if case .technique(var one) = item, one.isBuiltIn {
                Button(one.isHidden ? "Show in the List" : "Hide") {
                    (one.isHidden, one.changed) = (!one.isHidden, .now)
                    model.edit(.technique(one))
                }
                Button("As It Came") { model.restore(id) }.disabled(one.changed == .distantPast)
            } else {
                Divider()
                Button("Delete", role: .destructive) { try? model.delete(id) }
            }
        }
    }
}
