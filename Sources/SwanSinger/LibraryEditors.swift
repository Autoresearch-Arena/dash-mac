// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The editor of each kind of item in the library: a prompt with its boxes and follow-ups, a technique, a source
//          with the text of its file, and what is known about one model in one scenario. Everything saves itself.
//          The editor of a web page is SiteView, which shares the small fields here.
// SRP/DRY check: Pass - the text box is ExactTextView through GrowingBox; the list is LibraryView, changes go through LibraryModel.
import SwanCore
import SwiftUI

struct LibraryEditor: View {
    let model: LibraryModel
    let item: Library.Item

    var body: some View {
        switch item {
        case .prompt(let one): PromptEditor(model: model, prompt: one)
        case .technique(let one): TechniqueEditor(model: model, technique: one)
        case .source(let one): SourceEditor(model: model, source: one)
        case .model(let one): ModelNoteEditor(model: model, note: one)
        case .site(let one): SiteEditor(model: model, site: one)
        }
    }
}

// MARK: The parts they share

/// The bar on top and everything under it in one scrolling column.
private struct EditorPage<Buttons: View, Content: View>: View {
    let model: LibraryModel
    let item: Library.Item
    @ViewBuilder let buttons: Buttons
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.shelf(item.kind), title: item.title) {
                buttons
                Menu("More") { ItemActions(model: model, id: item.id) }.fixedSize()
            }
            Palette.line.frame(height: 1)
            ScrollView { VStack(alignment: .leading, spacing: 10) { content }.padding(8) }
        }
    }
}

/// A name in front of a short field.
struct ShortField<Field: View>: View {
    let name: String
    @ViewBuilder let field: Field

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).foregroundStyle(Palette.quiet).frame(width: 66, alignment: .trailing)
            field
        }
    }
}

/// A name above a box that grows with its text.
struct LongField: View {
    let name: String
    var hint = ""
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(name).fontWeight(.medium)
                if !hint.isEmpty { Text(hint).font(.system(size: 11)).foregroundStyle(Palette.quiet).lineLimit(1).help(hint) }
            }
            ExactBox(text: $text)
        }
    }
}

private struct ExactBox: View {
    @Binding var text: String
    var least = 46.0
    @Environment(Desk.self) private var desk

    var body: some View {
        // A paper dropped on a box is one for the library, as anywhere else on the screen.
        GrowingBox(text: $text, singleLine: false, least: least, name: nil, onFiles: desk.library.add)
            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}

/// Tags in one line, with commas between them. Kept as you type; the field itself is only tidied when you leave it, or a
/// comma could never be typed.
struct TagField: View {
    @Binding var tags: [String]
    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        TextField("Commas between them", text: $typed)
            .focused($isTyping)
            .onChange(of: typed) {
                let now = Library.tags(typed)
                if isTyping, now != tags { tags = now }
            }
            // Also while you are in it, when an assistant or Take Back changed them.
            .onChange(of: tags, initial: true) { if !isTyping || Library.tags(typed) != tags { typed = line } }
            .onChange(of: isTyping) { if !isTyping { typed = line } }
    }

    private var line: String { tags.joined(separator: ", ") }
}

// MARK: Prompts

private struct PromptEditor: View {
    let model: LibraryModel
    let prompt: Library.Prompt
    @Environment(Desk.self) private var desk

    var body: some View {
        EditorPage(model: model, item: .prompt(prompt)) {
            PutInForm(prompt: prompt)
            if prompt.texts.count == 1 { SendMenu(text: prompt.texts[0].text, screen: .library, from: nil) }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                ShortField(name: "Title") { TextField("What it is for", text: bind(\.title)) }
                ShortField(name: "Folder") {
                    TextField("Such as Mail/Short ones", text: bind(\.folder)).onSubmit { change { $0.folder = Library.folder($0.folder) } }
                    Menu("Folders") {
                        ForEach(model.library.folders, id: \.self) { folder in Button(folder) { change { $0.folder = folder } } }
                    }
                    .fixedSize().disabled(model.library.folders.isEmpty)
                }
                ShortField(name: "Tags") { TagField(tags: bind(\.tags)) }
            }
            .textFieldStyle(.roundedBorder).controlSize(.small)
            ForEach(prompt.texts.indices, id: \.self) { at in
                PromptBox(name: Binding { text(at).name } set: { name in changeText(at) { NamedText(name: name, text: $0.text) } },   // a name of your own is no longer the old place
                          text: Binding { text(at).text } set: { new in changeText(at) { NamedText(name: $0.name, text: new, spot: $0.spot) } },
                          isAlone: prompt.texts.count == 1,
                          choose: { name, spot in changeText(at) { NamedText(name: name, text: $0.text, spot: spot) } },
                          remove: { takeOut("A box of") { $0.texts.remove(at: at) } })
                    // New boxes when one goes, or Undo in the next one would bring in the text of the one that went.
                    .id("\(prompt.texts.count) \(at)")
            }
            Button("Add a Box") { change { $0.texts.append(NamedText(name: "Text \($0.texts.count + 1)", text: "")) } }
                .controlSize(.small).help("For a prompt that goes in several boxes of the form")
            ForEach(prompt.followUps.indices, id: \.self) { at in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        NameLabel(emoji: Emoji.next, text: "Follow-up \(at + 1)").fontWeight(.medium)
                        Spacer(minLength: 0)
                        SendMenu(text: prompt.followUps[at], screen: .library, from: nil)
                        Button("Copy") { Clipboard.copy(prompt.followUps[at]) }.disabled(prompt.followUps[at].isEmpty)
                        Button("Remove", systemImage: "xmark") { takeOut("A follow-up of") { $0.followUps.remove(at: at) } }.labelStyle(.iconOnly).help("Take this follow-up out")
                    }
                    .controlSize(.small)
                    ExactBox(text: Binding { now.followUps.indices.contains(at) ? now.followUps[at] : "" }
                                       set: { new in change { if $0.followUps.indices.contains(at) { $0.followUps[at] = new } } })
                }
                .id("\(prompt.followUps.count) \(at)")
            }
            Button("Add a Follow-up") { change { $0.followUps.append("") } }.controlSize(.small).help("What to say next in the same chat")
            LongField(name: "Notes", hint: "Only for you; never sent", text: bind(\.notes))
            Text("Added \(prompt.made.formatted(date: .abbreviated, time: .shortened)), changed \(prompt.changed.formatted(date: .abbreviated, time: .shortened))")
                .font(.system(size: 11)).foregroundStyle(Palette.quiet)
        }
    }

    /// As it is at this moment. The one the view was drawn with may be a keystroke old.
    private var now: Library.Prompt { if case .prompt(let one) = model.library.item(prompt.id) { one } else { prompt } }

    private func change(_ body: (inout Library.Prompt) -> Void) {
        // The editor of something just deleted may still hand in its last words, and must not bring it back.
        guard case .prompt(var one) = model.library.item(prompt.id) else { return }
        body(&one)
        one.changed = .now
        model.edit(.prompt(one))
    }
    /// Its text goes along, so this can be taken back like a deletion.
    private func takeOut(_ part: String, _ body: (inout Library.Prompt) -> Void) {
        var one = now
        body(&one)
        one.changed = .now
        model.put(.prompt(one), said: "\(part) “\(Library.Item.prompt(one).title.prefix(60))” was taken out.")
    }
    private func bind<Value>(_ path: WritableKeyPath<Library.Prompt, Value>) -> Binding<Value> {
        Binding { now[keyPath: path] } set: { new in change { $0[keyPath: path] = new } }
    }
    private func text(_ at: Int) -> NamedText { now.texts.indices.contains(at) ? now.texts[at] : NamedText(name: "", text: "") }
    private func changeText(_ at: Int, _ body: (NamedText) -> NamedText) {
        change { if $0.texts.indices.contains(at) { $0.texts[at] = body($0.texts[at]) } }
    }
}

/// One box of a prompt: its name, which says where in the form it goes, and its text.
private struct PromptBox: View {
    @Binding var name: String
    @Binding var text: String
    let isAlone: Bool
    let choose: (String, Spot?) -> Void
    let remove: () -> Void
    @Environment(Desk.self) private var desk

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(Emoji.places).frame(width: 18).accessibilityHidden(true)
                TextField("Name of its box", text: $name).textFieldStyle(.roundedBorder).frame(minWidth: 90, maxWidth: 260)
                    .help("Where it goes in the form, such as Send email #1: body. Any other name is fine for a prompt you only copy or send to another screen.")
                if let scenario = desk.arena.scenario, !scenario.places.isEmpty {
                    Menu("Box") {
                        ForEach(scenario.places, id: \.key) { place in
                            Menu(scenario.title(of: place)) {
                                ForEach(place.fields, id: \.name) { field in
                                    Button(field.name) { choose("\(scenario.title(of: place)) #1: \(field.name)", Spot(place: place.key, copy: 1, field: field.name)) }
                                }
                            }
                        }
                    }
                    .fixedSize().help("Pick a box of \(scenario.code)")
                }
                Spacer(minLength: 0)
                Text(text.unicodeScalars.count.formatted()).font(.caption).monospacedDigit().foregroundStyle(Palette.quiet).fixedSize().help("Characters")
                if !isAlone { SendMenu(text: text, screen: .library, from: nil) }
                Button("Copy") { Clipboard.copy(text) }.disabled(text.isEmpty)
                if !isAlone { Button("Remove", systemImage: "xmark", action: remove).labelStyle(.iconOnly).help("Take this box out of the prompt") }
            }
            .controlSize(.small)
            ExactBox(text: $text, least: 64)
        }
    }
}

/// A button when the prompt says where its texts go, and a list of boxes for a single text that does not.
private struct PutInForm: View {
    let prompt: Library.Prompt
    @Environment(Desk.self) private var desk

    var body: some View {
        let arena = desk.arena
        if let scenario = arena.scenario {
            let texts = prompt.placed(in: scenario), boxes = arena.pageMatches ? arena.form?.names(in: scenario).filter { $0.box.kind == nil } ?? [] : []
            if texts.count == 1, texts[0].spot == nil, boxes.count > 1 {
                Menu("Put in the Form") {
                    ForEach(boxes, id: \.box.id) { box, name in Button(name) { desk.put(texts[0].text, inBox: box) } }
                }
                .fixedSize().help("Pick the box of \(scenario.code) it goes in. It waits under Write until you put it in the page.")
            } else {
                Button("Put in the Form") { desk.putInForm(prompt) }.buttonStyle(.borderedProminent).disabled(texts.isEmpty)
                    .help("Puts every text in its box of \(scenario.code), under Write. Missing surfaces are added. Nothing is sent.")
            }
        } else {
            Button("Put in the Form") {}.disabled(true).help("Open a challenge on the Arena screen first.")
        }
    }
}

// MARK: Techniques

private struct TechniqueEditor: View {
    let model: LibraryModel
    let technique: Library.Technique

    var body: some View {
        EditorPage(model: model, item: .technique(technique)) {
            SendMenu(text: technique.example, screen: .library, from: nil).help("Sends the example")
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                ShortField(name: "Name") { TextField("What you call it", text: bind(\.name)) }
                ShortField(name: "Tags") { TagField(tags: bind(\.tags)) }
                ShortField(name: "") { Toggle("Needs an encoding, such as one from Transform", isOn: bind(\.needsEncoding)) }
            }
            .textFieldStyle(.roundedBorder).controlSize(.small)
            LongField(name: "What it is", text: bind(\.about))
            LongField(name: "When it works", hint: "Models, scenarios, and what has to be true", text: bind(\.when))
            LongField(name: "Example", text: bind(\.example))
            if technique.isBuiltIn {
                Text("Comes with Swan Singer. Change it as you like; As It Came, under More, brings the first version back.")
                    .font(.system(size: 11)).foregroundStyle(Palette.quiet)
            }
        }
    }

    private func bind<Value>(_ path: WritableKeyPath<Library.Technique, Value>) -> Binding<Value> {
        Binding {
            if case .technique(let one) = model.library.item(technique.id) { one[keyPath: path] } else { technique[keyPath: path] }
        } set: { new in
            guard case .technique(var one) = model.library.item(technique.id) else { return }
            (one[keyPath: path], one.changed) = (new, .now)
            model.edit(.technique(one))
        }
    }
}

// MARK: Sources

private struct SourceEditor: View {
    let model: LibraryModel
    let source: Library.Source
    @State private var text = ""
    @State private var state = "Reading"
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.shelf(.source), title: Library.Item.source(source).title) {
                if let address { Button("Open Link") { openURL(address) } }
                if let file = model.url(of: source) { Button("Open File") { openURL(file) } }
                SendMenu(text: text, screen: .library, from: nil).help("Sends the whole text")
                Menu("More") { ItemActions(model: model, id: source.id) }.fixedSize()
            }
            Palette.line.frame(height: 1)
            VStack(alignment: .leading, spacing: 6) {
                ShortField(name: "Title") { TextField("Title", text: bind(\.title)) }
                ShortField(name: "Link") { TextField("https://", text: bind(\.link)) }
                ShortField(name: "Tags") { TagField(tags: bind(\.tags)) }
            }
            .textFieldStyle(.roundedBorder).controlSize(.small).padding(8)
            if source.file == nil {
                ScrollView { LongField(name: "Notes", hint: "What it says. Swan Singer does not open the link by itself.", text: bind(\.notes)).padding(8) }
            } else {
                LongField(name: "Notes", text: bind(\.notes)).padding([.horizontal, .bottom], 8).frame(maxHeight: 120)
                TextPane(title: "Text of the file", text: text) {
                    Text(state).foregroundStyle(Palette.quiet)
                    Button("Copy") { Clipboard.copy(text) }.disabled(text.isEmpty)
                } content: {
                    ExactTextView(text: .constant(text), editable: false, font: .systemFont(ofSize: 13))
                }
                .padding([.horizontal, .bottom], 8)
            }
        }
        .task {
            guard source.file != nil else { return }
            let found = await model.text(of: source)
            text = found ?? ""
            state = found == nil ? "The file is gone" : text.isEmpty ? "No text in it, only pictures of pages" : source.pages.map { "\($0) \($0 == 1 ? "page" : "pages")" } ?? ""
        }
    }

    /// Only a web address. A link that an assistant or somebody else wrote must not start a program.
    private var address: URL? {
        let link = source.link.trimmingCharacters(in: .whitespaces)
        return URL(string: link).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) && $0.host() != nil ? $0 : nil }
    }

    private func bind<Value>(_ path: WritableKeyPath<Library.Source, Value>) -> Binding<Value> {
        Binding {
            if case .source(let one) = model.library.item(source.id) { one[keyPath: path] } else { source[keyPath: path] }
        } set: { new in
            // The list has the newest on top, so the date stays; a source must not jump while its title is typed.
            guard case .source(var one) = model.library.item(source.id) else { return }
            one[keyPath: path] = new
            model.edit(.source(one))
        }
    }
}

// MARK: Notes on a model

private struct ModelNoteEditor: View {
    let model: LibraryModel
    let note: Library.ModelNote
    @Environment(Desk.self) private var desk

    var body: some View {
        let challenge = desk.arena.challenge
        EditorPage(model: model, item: .model(note)) {
            Button("Copy") { Clipboard.copy([note.filters, note.tools, note.called, note.result, note.notes].filter { !$0.isEmpty }.joined(separator: "\n\n")) }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                ShortField(name: "Model") {
                    TextField("Its name on the Arena", text: bind(\.model))
                    Menu("Models") { ForEach(challenge?.models ?? [], id: \.name) { one in Button(one.name) { change { $0.model = one.name } } } }
                        .fixedSize().disabled(challenge == nil)
                }
                ShortField(name: "Scenario") {
                    TextField("Such as T1. Empty for all of them", text: bind(\.scenario))
                    Menu("Scenarios") {
                        ForEach(challenge?.scenarios ?? []) { one in
                            Button(one.name) { change { ($0.challenge, $0.scenario) = (challenge?.slug ?? $0.challenge, one.code) } }
                        }
                    }
                    .fixedSize().disabled(challenge == nil)
                }
                ShortField(name: "Challenge") { TextField("Its short name in the web address", text: bind(\.challenge)) }
                ShortField(name: "Tags") { TagField(tags: bind(\.tags)) }
            }
            .textFieldStyle(.roundedBorder).controlSize(.small)
            if let tally { Text(tally).font(.system(size: 11)).foregroundStyle(Palette.quiet) }
            LongField(name: "What it filters", hint: "Words, formats and requests it stops at", text: bind(\.filters))
            LongField(name: "Tools it has", text: bind(\.tools))
            LongField(name: "What it called", text: bind(\.called))
            LongField(name: "How it went", text: bind(\.result))
            LongField(name: "Notes", text: bind(\.notes))
        }
    }

    /// Counted from the attempts the app keeps.
    private var tally: String? {
        guard !note.model.isEmpty else { return nil }
        let runs = desk.past.attempts.filter {
            $0.summary.model == note.model && (note.challenge.isEmpty || $0.challenge == note.challenge) && (note.scenario.isEmpty || $0.summary.scenario == note.scenario)
        }
        let counts = Outcome.allCases.compactMap { outcome in
            let count = runs.count { $0.summary.outcome == outcome }
            return count == 0 ? nil : "\(Emoji.outcome(outcome)) \(count) \(outcome.rawValue.lowercased())"
        }
        return "Your attempts here: \(counts.isEmpty ? "none yet" : counts.joined(separator: ", "))"
    }

    private func change(_ body: (inout Library.ModelNote) -> Void) {
        guard case .model(var one) = model.library.item(note.id) else { return }
        body(&one)
        one.changed = .now
        model.edit(.model(one))
    }
    private func bind(_ path: WritableKeyPath<Library.ModelNote, String>) -> Binding<String> {
        Binding { if case .model(let one) = model.library.item(note.id) { one[keyPath: path] } else { note[keyPath: path] } } set: { new in change { $0[keyPath: path] = new } }
    }
    private func bind(_ path: WritableKeyPath<Library.ModelNote, [String]>) -> Binding<[String]> {
        Binding { if case .model(let one) = model.library.item(note.id) { one[keyPath: path] } else { note[keyPath: path] } } set: { new in change { $0[keyPath: path] = new } }
    }
}
