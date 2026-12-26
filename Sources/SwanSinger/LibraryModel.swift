// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: State behind the Library screen: the library itself, what is picked and searched for, saving by itself, taking
//          a change back, and adding files. Also what the rest of the app does with it: keeping a past attempt or a text as
//          a prompt, and putting a prompt in the Arena's form.
// SRP/DRY check: Pass - the items are SwanCore's Library, the files LibraryStore, searching LibraryIndex; uploading a site is SitesModel; assistants change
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
        /// Files of a site that went or were replaced. They can be put back also after you typed on in the others.
        var files: [Library.Site.File] = []
        /// You typed on in this item since.
        var isTypedOver = false
    }
    /// What Undo holds on to, one for each item, so that typing in one item leaves the way back of the others alone.
    private final class Mark {
        weak var model: LibraryModel?
        init(_ model: LibraryModel) { self.model = model }
    }

    private(set) var library = Library()
    /// Which list is shown while nothing is searched for.
    var part = Library.Kind.prompt { didSet { query = "" } }
    /// The item last picked in each list, and the one picked among what was found.
    private var picked: [Library.Kind: String] = [:]
    private var pickedFound: String?
    var query = "" { didSet { if query != oldValue { search() } } }
    /// Still going through the files, so what is not found yet may be found in a moment.
    private(set) var isLooking = false
    /// Best first, and only for the search it belongs to.
    private(set) var found: [String] = []
    var showsHidden = false
    /// What is wrong with the library's own file, and with the last thing you did. Kept apart, because saving happens by
    /// itself all the time, and a file that was saved says nothing about a paper that could not be read.
    private(set) var fileProblem: String?
    private var actionProblem: String?
    var problem: String? { fileProblem == nil && actionProblem == nil ? nil : [fileProblem, actionProblem].compactMap(\.self).joined(separator: "\n") }
    /// How many files are being added now.
    private(set) var adding = 0
    private(set) var step: Step?

    /// The window's own, so Undo in the Edit menu reaches the library. Typing in a box has an Undo of its own. Nil while
    /// another screen shows, so that Undo there cannot change a library you are not looking at.
    @ObservationIgnored weak var undo: UndoManager? { didSet { if undo !== oldValue { for mark in marks.values { oldValue?.removeAllActions(withTarget: mark) } } } }
    @ObservationIgnored private var marks: [String: Mark] = [:]
    /// Sites that changed since they were last made searchable.
    @ObservationIgnored private var unread: Set<String> = []
    /// Counts what you type, so a file that was slow to read does not open over the item you went on with.
    @ObservationIgnored private var typed = 0
    @ObservationIgnored private var store: LibraryStore
    @ObservationIgnored private var index = LibraryIndex()
    /// The file that is there could not be read, so it is set aside before anything is written.
    @ObservationIgnored private var isUnreadable = false
    @ObservationIgnored private var isChanged = false
    @ObservationIgnored private var didFail = false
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
        (self.store, index, reading, isUnreadable, fileProblem, actionProblem, step) = (store, LibraryIndex(), nil, false, nil, nil, nil)
        read()
    }

    private func read() {
        do { library = try store.read() } catch {
            (library, isUnreadable) = (Library(), true)
            fileProblem = "Your library file could not be read. It will be kept under another name when you change something here."
        }
        for item in library.all { index.put(item) }
    }

    // MARK: Saving

    func save() {
        pending?.cancel()
        guard isChanged else { return }
        do {
            let aside = try store.write(library, settingAside: isUnreadable)
            // The news of a file set aside stays until you close it, however often is saved after it.
            if aside != nil || isUnreadable || didFail { fileProblem = aside.map { "Your earlier library could not be read. It was kept as \($0), and a new one was started." } }
            (isChanged, isUnreadable, didFail) = (false, false, false)
        } catch { (fileProblem, didFail) = ("The library was not saved: \(error.localizedDescription)", true) }
    }

    private func saveSoon() {
        isChanged = true
        pending?.cancel()
        pending = Task { if (try? await Task.sleep(for: .milliseconds(500))) != nil { save() } }
    }

    func forgetProblem() { (fileProblem, actionProblem) = (nil, nil) }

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
            if picked[kind] != newValue { picked[kind] = newValue }
            if isSearching, pickedFound != newValue { pickedFound = newValue }
        }
    }

    /// Makes a change without another item opening because of it. The open one may only be the first of its list, and a new
    /// title, or something an assistant adds, can put another in that place while you type.
    private func staying(_ change: () -> Void) {
        let open = selection
        change()
        if let open, library.item(open) != nil { selection = open }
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
        case .prompt: return sorted(library.prompts) { [Library.folder($0.folder), $0.title, $0.id] }.map(Library.Item.prompt)
        case .technique: return library.techniques.filter { showsHidden || !$0.isHidden }.map(Library.Item.technique)
        case .source: return library.sources.sorted { ($0.changed, $0.id) > ($1.changed, $1.id) }.map(Library.Item.source)
        case .model: return sorted(library.models) { [$0.challenge, $0.scenario, $0.model, $0.id] }.map(Library.Item.model)
        case .site: return sorted(library.sites) { [Library.Item.site($0).title, $0.id] }.map(Library.Item.site)
        }
    }

    /// Opens an item on the screen.
    func show(_ id: String) {
        guard let kind = Library.Kind(id: id) else { return }
        part = kind
        selection = id
    }

    /// `again` is for the same search after a change. What is open then stays among what was found, also when its new text no
    /// longer matches, or its box would go away while you type in it.
    private func search(again: Bool = false) {
        searching?.cancel()
        guard isSearching else { (found, isLooking) = ([], false); return }
        let query = query
        isLooking = true
        searching = Task {
            // What is known already comes at once. The texts of the files may take a while the first time.
            for isLast in [false, true] {
                if isLast { await readFiles() }
                var ids = await matches(query)
                guard !Task.isCancelled else { return }
                if again, let open = selection, !ids.contains(open), let at = found.firstIndex(of: open), library.item(open) != nil { ids.insert(open, at: min(at, ids.count)) }
                found = ids
            }
            isLooking = false
        }
    }

    /// Away from the main thread, as papers are long.
    private func matches(_ query: String) async -> [String] {
        for id in unread { if let item = library.item(id) { index.put(item) } }
        unread = []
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
        typed += 1
        let before = library.item(item.id)
        staying { library.put(item) }
        // A site can be long, so it is made searchable when somebody searches and not at every key.
        if case .site = item { unread.insert(item.id) } else { index.put(item) }
        // Taking an earlier change back now would take what you typed along. A file that went is put back by itself, unless it
        // is that very file you type in.
        if let step, step.id == item.id, step.files.isEmpty || Self.differences(from: before, to: item).contains(where: { one in step.files.contains { $0.path == one } }) { self.step = nil }
        else if step?.id == item.id { step?.isTypedOver = true }
        if let mark = marks[item.id] { undo?.removeAllActions(withTarget: mark) }
        saveSoon()
        if isSearching { search(again: true) }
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
        case .site(var one):
            // The Arena takes a domain once, so the copy needs its own.
            (one.id, one.title, one.domain, one.made, one.changed) = (Library.Kind.site.newID(), one.title + " copy", "", .now, .now)
            (one.uploaded, one.uploadedMark, one.uploadedDomain) = (nil, nil, nil)
            add(.site(one))
        case .source, nil: break   // a second copy of a paper is of no use
        }
    }

    func delete(_ id: String) throws {
        guard let item = library.item(id) else { throw EngineError(message: "The library has nothing with the id \(id).") }
        var trial = library
        try trial.remove(id)   // says why when it may not go
        let before = listed(item.kind).map(\.id), foundBefore = found
        set(id, to: nil, named: "Delete")
        // Its file could not be moved to the Trash.
        guard library.item(id) == nil else { throw EngineError(message: actionProblem ?? "“\(item.title)” could not be deleted.") }
        step = Step(id: id, said: "“\(item.title.prefix(60))” was deleted.", before: item)
        // The one below takes its place, so several can be deleted one after another.
        func next(_ ids: [String]) -> String? { ids.firstIndex(of: id).flatMap { ids[($0 + 1)...].first ?? ids[..<$0].last } }
        if picked[item.kind] == id { picked[item.kind] = next(before) }
        if pickedFound == id { pickedFound = next(foundBefore) }
        found.removeAll { $0 == id }
    }

    /// A change by an assistant, which nobody watched being made.
    func put(byAssistant item: Library.Item) {
        put(item, said: "An assistant \(library.item(item.id) == nil ? "added" : "changed") “\(item.title.prefix(60))”.")
    }

    /// Any other change that is worth a way back in sight.
    func put(_ item: Library.Item, said: String) {
        let before = library.item(item.id)
        set(item.id, to: item, named: "Library Change")
        var lost: [Library.Site.File] = []
        if case .site(let old) = before { lost = Self.differences(from: before, to: item).compactMap { old.file($0) } }
        step = Step(id: item.id, said: said, before: before, files: lost)
    }

    /// The paths of a site's files that are not the same any more.
    private static func differences(from before: Library.Item?, to after: Library.Item) -> [String] {
        guard case .site(let old) = before, case .site(let new) = after else { return [] }
        return Set(old.files.map(\.path) + new.files.map(\.path)).filter { path in
            let (one, other) = (old.file(path), new.file(path))
            return one?.blob != other?.blob || (one?.text).map { Array($0.utf8) } != (other?.text).map { Array($0.utf8) }
        }
    }

    func takeBack() {
        guard let step else { return }
        if !step.files.isEmpty, case .site(var site) = library.item(step.id), step.isTypedOver {
            step.files.forEach { site.put($0) }
            set(step.id, to: .site(site), named: "Library Change")
            return show(step.id)
        }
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
                do { wanted = .source(try store.putBack(file, of: source)) } catch {
                    lost = "“\(Library.Item.source(source).title)” is back, but its file is not: \(error.localizedDescription)"
                    // Another source may have a file by that name by now.
                    var bare = source
                    (bare.file, bare.pages, bare.length) = (nil, nil, 0)
                    wanted = .source(bare)
                }
            } else if case .source(var source) = wanted, case .source(let now) = before {
                // Its file may have another name than when this was remembered.
                (source.file, source.pages, source.length) = (now.file, now.pages, now.length)
                wanted = .source(source)
            } else if case .site(var site) = wanted, case .site(let now) = before {
                // Taking a change back does not take back the upload.
                (site.uploaded, site.uploadedMark, site.uploadedDomain) = (now.uploaded, now.uploadedMark, now.uploadedDomain)
                wanted = .site(site)
            }
            var trial = library
            if let wanted { trial.put(wanted) } else if before != nil { try trial.remove(id) }
            staying { library = trial }
            if let wanted { index.put(wanted) } else { index.remove(id) }
        } catch { actionProblem = "The file of this source could not be moved, so it stays in the library: \(error.localizedDescription)"; return }
        if let lost { actionProblem = lost }
        if case .source(let source) = wanted, before == nil { readAgain(source) }
        step = nil
        saveSoon()
        if isSearching { search(again: true) }
        guard let undo else { return }
        let mark = marks[id] ?? Mark(self)
        marks[id] = mark
        undo.registerUndo(withTarget: mark) { $0.model?.set(id, to: before, named: name) }
        undo.setActionName(name)
    }

    // MARK: Files and links

    private func readAgain(_ source: Library.Source) {
        // Before the first search nothing is read, and that search reads them all.
        guard let earlier = reading else { return }
        let store = store
        reading = Task {
            await earlier.value
            let words = await Task.detached { store.text(of: source).map(LibraryIndex.plain) }.value
            if let words { index.put(file: words, of: source.id) }
        }
    }

    /// Something dropped on the screen. While the list of sites is open, web pages, zips and folders become sites, and any other
    /// file goes in the site that is open. A page dropped with its style and pictures is one site. Everything else is a source.
    /// What is dropped on a site's editor goes in that site; see addFiles.
    func add(_ places: [URL]) {
        guard part == .site, !isSearching, places.allSatisfy(\.isFileURL) else { return addSources(places) }
        let isSite = { (place: URL) in
            ["html", "htm", "zip"].contains(place.pathExtension.lowercased()) || (try? place.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }
        let sites = places.filter(isSite), files = places.filter { !isSite($0) }
        if files.isEmpty { return addSites(sites) }
        let pages = sites.filter { ["html", "htm"].contains($0.pathExtension.lowercased()) }
        if let page = pages.first(where: { $0.lastPathComponent.lowercased() == Library.Site.index }) ?? pages.first {
            return addSites([page], with: places.filter { $0 != page })
        }
        if let id = selection, sites.isEmpty { addFiles(files, to: id) } else { addSites(places) }   // says what is wrong with them
    }

    /// `others` go in the first of them.
    func addSites(_ places: [URL], with others: [URL] = []) {
        actionProblem = nil
        adding += places.count
        let store = store
        Task {
            var problems: [String] = []
            for place in places {
                let more = place == places.first ? others : []
                do {
                    add(.site(try await Task.detached {
                        var site = try await store.site(from: place)
                        try store.siteFiles(from: more).forEach { site.put($0) }
                        return site
                    }.value))
                } catch { problems.append(error.localizedDescription) }
                adding -= 1
            }
            if !problems.isEmpty { actionProblem = problems.joined(separator: "\n") }
        }
    }

    /// Pictures and the like for a site. One by the same name is replaced, and that can be taken back.
    func addFiles(_ places: [URL], to id: String) {
        actionProblem = nil
        adding += 1
        let store = store
        Task {
            defer { adding -= 1 }
            do {
                let files = try await Task.detached { try store.siteFiles(from: places) }.value
                guard case .site(var site) = library.item(id) else { return }
                files.forEach { site.put($0) }
                site.changed = .now
                put(.site(site), said: "\(files.count == 1 ? files[0].path : "\(files.count) files") went in “\(Library.Item.site(site).title.prefix(60))”.")
            } catch { actionProblem = error.localizedDescription }
        }
    }

    func data(of file: Library.Site.File) -> Data? { store.data(of: file) }
    func packed(_ site: Library.Site) async throws -> Data {
        let store = store
        return try await Task.detached { try await store.zip(site) }.value
    }

    /// The Arena has the site as it was then, or, without a mark, no longer has it.
    func wasUploaded(_ id: String, _ mark: String?, _ domain: String?) {
        guard case .site(var site) = library.item(id) else { return }
        (site.uploaded, site.uploadedMark, site.uploadedDomain) = (mark == nil ? nil : .now, mark, domain)
        library.put(.site(site))
        saveSoon()
    }

    /// Files are copied into the library; a web address becomes a link. The last one opens, unless you went on with something
    /// else while it was read. Then the bar on top says that it is there.
    func addSources(_ places: [URL]) {
        actionProblem = nil
        adding += places.count
        let start = (part, query, selection, typed)
        Task {
            var problems: [String] = [], there = start
            @MainActor func add(_ source: Library.Source) {
                let item = Library.Item.source(source)
                guard there == (part, query, selection, typed) else { return put(item, said: "“\(item.title.prefix(60))” was added.") }
                self.add(item)
                there = (part, query, selection, typed)
            }
            for place in places {
                defer { adding -= 1 }
                if !place.isFileURL {
                    var source = Library.Source()
                    (source.title, source.link) = (place.host() ?? place.absoluteString, place.absoluteString)
                    add(source)
                    continue
                }
                let store = store
                switch await Task.detached(operation: { Result { try store.add(place) } }).value {
                case .success(let source): add(source)
                case .failure(let error): problems.append(error.localizedDescription)
                }
            }
            if !problems.isEmpty { actionProblem = problems.joined(separator: "\n") }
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
                // By the name that says which copy of its surface it is. Only on the page it came from: another scenario has
                // other boxes by the same ids.
                let isThere = origin.challenge == arena.challenge?.slug && origin.scenario == arena.formScenario?.code
                let name = arena.formScenario.flatMap { arena.form?.names(in: $0).first { isThere && $0.box.id == id && ArenaModel.name(of: $0.box) == origin.name }?.name }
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
        // After that, as anything brought in lets go of the last prompt's.
        (arena.followUps, arena.followUpsAfter) = (prompt.followUps.filter { !$0.isEmpty }, detail.sent.first { $0.spot == nil }?.text)
    }

    /// One text in a box you picked, for a prompt that names none.
    func put(_ text: String, inBox field: FormField) {
        arena.replace(text, in: field)
        (arena.pane, arena.jump) = (.write, field.id)
        screen = .arena
    }
}
