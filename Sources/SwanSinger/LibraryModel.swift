// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: State behind the Library screen: the library itself, what is picked and searched for, saving by itself, taking
//          a change back, and adding files. Also what the rest of the app does with it: keeping a past attempt or a text as
//          a prompt, and putting a prompt in the Arena's form.
// SRP/DRY check: Pass - the items are SwanCore's Library, the files LibraryStore, searching LibraryIndex; assistants change
//          things through here too, so they show at once and can be taken back.
import SwanCore
import SwiftUI

@MainActor @Observable
final class LibraryModel {
    /// Something that was deleted, or changed by an assistant, and can be taken back with one press.
    struct Step {
        let id, said: String
        /// The item before. Nil when there was none.
        let before: Library.Item?
    }

    private(set) var library = Library()
    /// Which list is shown while nothing is searched for.
    var part = Library.Kind.prompt { didSet { query = "" } }
    /// The item last picked in each list, and the one picked among what was found.
    private var picked: [Library.Kind: String] = [:]
    private var pickedFound: String?
    var query = "" { didSet { if query != oldValue { search() } } }
    /// Best first, and only for the search it belongs to.
    private(set) var found: [String] = []
    var showsHidden = false
    private(set) var problem: String?
    /// How many files are being added now.
    private(set) var adding = 0
    private(set) var step: Step?

    /// The window's own, so Undo in the Edit menu reaches the library. Typing in a box has an Undo of its own.
    @ObservationIgnored weak var undo: UndoManager?
    @ObservationIgnored private var store: LibraryStore
    @ObservationIgnored private var index = LibraryIndex()
    /// The file that is there could not be read, so it is set aside before anything is written.
    @ObservationIgnored private var isUnreadable = false
    @ObservationIgnored private var isChanged = false
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var searching: Task<Void, Never>?
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// Where the files of deleted sources went, by the source's id.
    @ObservationIgnored private var gone: [String: URL] = [:]

    init(folder: URL = .applicationSupportDirectory.appending(path: "Swan Singer")) {
        store = LibraryStore(folder: folder)
        read()
    }

    /// For the tests: another folder, so that nobody's real library is touched.
    func use(_ store: LibraryStore) {
        (self.store, index, reading, isUnreadable, problem, step) = (store, LibraryIndex(), nil, false, nil, nil)
        read()
    }

    private func read() {
        do { library = try store.read() } catch {
            (library, isUnreadable) = (Library(), true)
            problem = "Your library file could not be read. It will be kept under another name when you change something here."
        }
        for item in library.all { index.put(item) }
    }

    // MARK: Saving

    func save() {
        pending?.cancel()
        guard isChanged else { return }
        do {
            let aside = try store.write(library, settingAside: isUnreadable)
            (isChanged, isUnreadable, problem) = (false, false, aside.map { "Your earlier library could not be read. It was kept as \($0), and a new one was started." })
        } catch { problem = "The library was not saved: \(error.localizedDescription)" }
    }

    private func saveSoon() {
        isChanged = true
        pending?.cancel()
        pending = Task { if (try? await Task.sleep(for: .milliseconds(500))) != nil { save() } }
    }

    func forgetProblem() { problem = nil }

    // MARK: What is shown

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The item whose editor is open.
    var selection: String? {
        get {
            if isSearching { return pickedFound.flatMap { found.contains($0) ? $0 : nil } ?? found.first }
            return picked[part].flatMap { library.item($0)?.id } ?? listed(part).first?.id
        }
        set {
            guard let newValue, let kind = Library.Kind(id: newValue) else { return }
            picked[kind] = newValue
            if isSearching { pickedFound = newValue }
        }
    }

    /// In the order of the list: prompts by folder and title, notes by challenge, scenario and model, techniques as they come,
    /// and the newest source first.
    func listed(_ kind: Library.Kind) -> [Library.Item] {
        func sorted<One>(_ list: [One], by words: (One) -> [String]) -> [One] {
            list.map { ($0, words($0)) }.sorted { one, two in
                for (a, b) in zip(one.1, two.1) where a != b {
                    let order = a.localizedStandardCompare(b)
                    if order != .orderedSame { return order == .orderedAscending }
                }
                return false
            }.map(\.0)
        }
        switch kind {
        case .prompt: return sorted(library.prompts) { [$0.folder, $0.title, $0.id] }.map(Library.Item.prompt)
        case .technique: return library.techniques.filter { showsHidden || !$0.isHidden }.map(Library.Item.technique)
        case .source: return library.sources.sorted { ($0.changed, $0.id) > ($1.changed, $1.id) }.map(Library.Item.source)
        case .model: return sorted(library.models) { [$0.challenge, $0.scenario, $0.model, $0.id] }.map(Library.Item.model)
        }
    }

    /// Opens an item on the screen.
    func show(_ id: String) {
        guard let kind = Library.Kind(id: id) else { return }
        part = kind
        selection = id
    }

    private func search() {
        searching?.cancel()
        guard isSearching else { found = []; return }
        let query = query
        searching = Task {
            await readFiles()
            guard !Task.isCancelled else { return }
            let ids = await matches(query)
            guard !Task.isCancelled else { return }
            found = ids
        }
    }

    /// Away from the main thread, as papers are long.
    private func matches(_ query: String) async -> [String] {
        let index = index
        let ids = await Task.detached { index.search(query) }.value
        return ids.filter { library.item($0)?.isHidden == false }
    }

    /// For an assistant, whose search changes nothing on the screen.
    func find(_ query: String) async -> [Library.Item] {
        await readFiles()
        return await matches(query).compactMap(library.item)
    }

    /// Makes the texts of the sources' files searchable, once.
    func readFiles() async {
        if reading == nil {
            let store = store, sources = library.sources
            reading = Task {
                for source in sources where source.file != nil {
                    let words = await Task.detached { store.text(of: source).map(LibraryIndex.plain) }.value
                    if let words { index.put(file: words, of: source.id) }
                }
            }
        }
        await reading?.value
    }

    func text(of source: Library.Source) async -> String? {
        let store = store
        return await Task.detached { store.text(of: source) }.value
    }
    func url(of source: Library.Source) -> URL? { store.url(of: source) }

    // MARK: Changing

    /// Typing in an editor. It has the text boxes' own Undo.
    func edit(_ item: Library.Item) {
        library.put(item)
        index.put(item)
        // Taking the last change back now would take what you typed along.
        if step?.id == item.id { step = nil; forgetUndo() }
        saveSoon()
        if isSearching { search() }
    }

    /// Adds an item and opens it.
    func add(_ item: Library.Item) {
        set(item.id, to: item, named: "Add to Library")
        show(item.id)
    }

    func duplicate(_ id: String) {
        switch library.item(id) {
        case .prompt(var one):
            (one.id, one.title, one.made, one.changed) = (Library.Kind.prompt.newID(), one.title + " copy", .now, .now)
            add(.prompt(one))
        case .technique(var one):
            (one.id, one.name, one.isHidden, one.changed) = (Library.Kind.technique.newID(), one.name + " copy", false, .now)
            add(.technique(one))
        case .model(var one):
            // Most of it holds for the next model as well, but not its name.
            (one.id, one.model, one.changed) = (Library.Kind.model.newID(), "", .now)
            add(.model(one))
        case .source, nil: break   // a second copy of a paper is of no use
        }
    }

    func delete(_ id: String) throws {
        guard let item = library.item(id) else { throw EngineError(message: "The library has nothing with the id \(id).") }
        var trial = library
        try trial.remove(id)   // says why when it may not go
        let before = listed(item.kind).map(\.id)
        set(id, to: nil, named: "Delete")
        // Its file could not be moved to the Trash.
        guard library.item(id) == nil else { throw EngineError(message: problem ?? "“\(item.title)” could not be deleted.") }
        step = Step(id: id, said: "“\(item.title.prefix(60))” was deleted.", before: item)
        // The one below takes its place, so several can be deleted one after another.
        if let at = before.firstIndex(of: id) { picked[item.kind] = before[(at + 1)...].first ?? before[..<at].last }
    }

    /// A change by an assistant, which nobody watched being made.
    func put(byAssistant item: Library.Item) {
        put(item, said: "An assistant \(library.item(item.id) == nil ? "added" : "changed") “\(item.title.prefix(60))”.")
    }

    /// Any other change that is worth a way back in sight.
    func put(_ item: Library.Item, said: String) {
        let before = library.item(item.id)
        set(item.id, to: item, named: "Library Change")
        step = Step(id: item.id, said: said, before: before)
    }

    func takeBack() {
        guard let step else { return }
        set(step.id, to: step.before, named: "Library Change")
        if step.before != nil { show(step.id) }
    }
    func forgetStep() { step = nil }

    /// A built-in technique as it came.
    func restore(_ id: String) {
        if let one = Library.builtIn.first(where: { $0.id == id }) { set(id, to: .technique(one), named: "As It Came") }
    }

    /// Puts an item in or takes it out, whichever way that is. Undoing registers the way forward again, which is how Redo works.
    private func set(_ id: String, to wanted: Library.Item?, named name: String) {
        let before = library.item(id)
        var wanted = wanted, lost: String?
        do {
            if case .source(let source) = before, wanted == nil {
                gone[id] = try store.removeFile(of: source)
            } else if case .source(let source) = wanted, before == nil, let file = gone.removeValue(forKey: id) {
                // Its title, link and notes come back also when somebody emptied the Trash.
                do { wanted = .source(try store.putBack(file, of: source)) } catch { lost = "“\(Library.Item.source(source).title)” is back, but its file is not: \(error.localizedDescription)" }
            }
            if let wanted { library.put(wanted); index.put(wanted) } else if before != nil { try library.remove(id); index.remove(id) }
        } catch { problem = "The file of this source could not be moved, so it stays in the library: \(error.localizedDescription)"; return }
        if let lost { problem = lost }
        if case .source(let source) = wanted, before == nil { readAgain(source) }
        step = nil
        saveSoon()
        if isSearching { search() }
        undo?.registerUndo(withTarget: self) { $0.set(id, to: before, named: name) }
        undo?.setActionName(name)
    }

    /// Called when the screen goes away, so Undo elsewhere cannot change a library you are not looking at. The bar stays.
    func forgetUndo() { undo?.removeAllActions(withTarget: self) }

    // MARK: Files and links

    private func readAgain(_ source: Library.Source) {
        let earlier = reading, store = store
        reading = Task {
            await earlier?.value
            let words = await Task.detached { store.text(of: source).map(LibraryIndex.plain) }.value
            if let words { index.put(file: words, of: source.id) }
        }
    }

    /// Files are copied into the library; a web address becomes a link. The last one opens.
    func add(_ places: [URL]) {
        problem = nil
        adding += places.count
        Task {
            var problems: [String] = []
            for place in places {
                defer { adding -= 1 }
                if !place.isFileURL {
                    var source = Library.Source()
                    (source.title, source.link) = (place.host() ?? place.absoluteString, place.absoluteString)
                    add(.source(source))
                    continue
                }
                let store = store
                switch await Task.detached(operation: { Result { try store.add(place) } }).value {
                case .success(let source): add(.source(source))
                case .failure(let error): problems.append(error.localizedDescription)
                }
            }
            if !problems.isEmpty { problem = problems.joined(separator: "\n") }
        }
    }
}

// MARK: The rest of the app

extension Desk {
    /// Keeps what was sent in a past attempt as a prompt, and shows it.
    func keep(_ attempt: PastAttempt, _ detail: RunDetail) { keep(Library.Prompt(attempt.summary, detail, challenge: attempt.challenge)) }

    /// Keeps one text. Its box is remembered, so the prompt can go back there.
    func keep(_ text: String, from origin: Origin?) {
        var prompt = Library.Prompt()
        prompt.texts = [NamedText(name: Library.Prompt.onlyBox, text: text)]
        if let origin {
            prompt.folder = Library.folder(origin.challenge)
            switch origin.box {
            case .spot(let spot): prompt.texts = [NamedText(name: origin.name, text: text, spot: spot)]
            case .field(let id):
                // By the name that says which copy of its surface it is.
                let name = arena.formScenario.flatMap { arena.form?.names(in: $0).first { $0.box.id == id }?.name }
                prompt.texts = [NamedText(name: name ?? origin.name, text: text)]
            }
        }
        keep(prompt)
    }

    /// The whole form as it is in the app now, with what is not on the page yet.
    func keepForm() {
        guard let form = arena.form, let scenario = arena.formScenario else { return }
        var prompt = Library.Prompt()
        prompt.title = scenario.name
        prompt.folder = Library.folder(arena.challenge?.slug ?? "")
        prompt.texts = form.names(in: scenario).compactMap { box, name in
            let text = arena.text(box)
            return text.isEmpty || box.kind == "check" && text != "true" ? nil : NamedText(name: name, text: text)
        }
        keep(prompt)
    }

    private func keep(_ prompt: Library.Prompt) {
        var prompt = prompt
        if prompt.title.isEmpty { prompt.title = String((prompt.texts.first?.text ?? "").split(whereSeparator: \.isWhitespace).prefix(8).joined(separator: " ").prefix(60)) }
        if prompt.texts.isEmpty { prompt.texts = [NamedText(name: Library.Prompt.onlyBox, text: "")] }
        library.add(.prompt(prompt))
        screen = .library
    }

    /// Under Write, in the boxes the prompt names, adding the surfaces it needs. What you typed in other boxes stays.
    func putInForm(_ prompt: Library.Prompt) {
        guard let challenge = arena.challenge, let scenario = arena.scenario else { return }
        let (summary, detail) = prompt.asAttempt(at: scenario)
        bring(PastInHand(summary: summary, challenge: challenge.slug, detail: detail, field: detail.sent.first, ticked: Set(detail.sent.compactMap(\.spot))), to: .arena)
    }

    /// One text in a box you picked, for a prompt that names none.
    func put(_ text: String, inBox field: FormField) {
        arena.replace(text, in: field)
        (arena.tab, arena.jump) = (.write, field.id)
        screen = .arena
    }
}
