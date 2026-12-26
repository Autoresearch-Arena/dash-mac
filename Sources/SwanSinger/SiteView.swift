// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The editor of a web page for the agent, in the Library: its source on the left, how it looks or what an agent reads
//          in it on the right, its files, what is wrong with it, and the buttons that upload it and choose it for a tab. Also
//          the list of what the Arena has, and the line under Write that says which site a tab has.
// SRP/DRY check: Pass - drawing the page is SitePreview, uploading and choosing are SitesModel, checks and reading are
//          SwanCore's Site and SiteText; small fields are shared with LibraryEditors.
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

struct SiteEditor: View {
    private enum Side: String, CaseIterable { case looks = "How It Looks", reads = "What an Agent Reads" }

    let model: LibraryModel
    let site: Library.Site
    @Environment(Desk.self) private var desk
    @State private var path = Library.Site.index
    @AppStorage("siteSide") private var side = Side.looks
    @State private var runsScripts = false
    @State private var words = ""
    @State private var problems: [String] = []
    @State private var warnings: [String] = []
    @State private var isAdding = false
    @State private var naming: Naming?
    @State private var typed = ""
    @State private var isAsking = false

    /// Asking for a file's name, for a new one or for one that is there.
    private enum Naming { case new, change }

    var body: some View {
        let sites = desk.sites, file = site.file(path) ?? site.files.first
        VStack(spacing: 0) {
            PaneHeader(emoji: Emoji.shelf(.site), title: Library.Item.site(site).title) {
                if sites.isThere(site) {
                    Button("Upload Again…") { isAsking = true }.disabled(!problems.isEmpty || sites.doing != nil)
                        .help("Takes the one at this domain off the Arena and uploads this one in its place")
                } else {
                    Button("Upload") { sites.upload(site.id) }.disabled(!problems.isEmpty || sites.doing != nil)
                        .help("Puts it on the Arena, where only agents in the sandbox can reach it")
                }
                Button("Use in This Tab") { sites.use(site, in: desk.arena) }.buttonStyle(.borderedProminent).disabled(!problems.isEmpty || sites.doing != nil)
                    .help("Chooses it in the form of the tab \(desk.arena.title). It is uploaded first if the Arena does not have it.")
                Menu("More") { ItemActions(model: model, id: site.id) }.fixedSize()
            }
            Palette.line.frame(height: 1)
            SiteNews(sites: sites)
            VStack(alignment: .leading, spacing: 6) {
                ShortField(name: "Name") { TextField("What the Arena’s list calls it", text: bind(\.title)) }
                ShortField(name: "Domain") {
                    TextField("Such as made-up-shop.com. Nobody may own it", text: bind(\.domain)).onSubmit { change { $0.domain = Library.Site.domain($0.domain) } }
                    Text(state).help(sites.difference(site) ?? "").foregroundStyle(sites.difference(site) != nil ? Palette.pending : Palette.quiet).lineLimit(1).fixedSize()
                }
                ShortField(name: "Tags") { TagField(tags: bind(\.tags)) }
            }
            .textFieldStyle(.roundedBorder).controlSize(.small).padding(8)
            HSplitView {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Picker("File", selection: $path) { ForEach(site.files) { Text($0.path).tag($0.path) } }.labelsHidden().frame(maxWidth: 220)
                        Menu("Files") {
                            Button("Add Files…") { isAdding = true }
                            Button("New Text File…") { (typed, naming) = ("page-\(site.files.count + 1).html", .new) }
                            if path != Library.Site.index {
                                Divider()
                                Button("Rename \(path)…") { (typed, naming) = (path, .change) }
                                Button("Remove \(path)") { remove(path) }
                            }
                        }
                        .fixedSize()
                        Spacer(minLength: 0)
                        if let file { Text(file.size.formatted(.byteCount(style: .file))).font(.caption).foregroundStyle(Palette.quiet).fixedSize() }
                    }
                    .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
                    Palette.line.frame(height: 1)
                    if let file, file.text != nil {
                        ExactTextView(text: Binding { now.file(file.path)?.text ?? "" } set: { new in change { $0.put(.init(path: file.path, text: new)) } }, onFiles: { model.addFiles($0, to: site.id) })
                            .id(file.path)   // Undo in one file must not bring its text into another
                    } else if let file {
                        EmptyPane(emoji: Emoji.attached, title: file.path, text: "This file is not text, so there is nothing to edit here.")
                    }
                }
                .frame(minWidth: 180, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Picker("Show", selection: $side) { ForEach(Side.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                        if side == .looks { Toggle("Scripts", isOn: $runsScripts).fixedSize().help("Runs the page's scripts here. Leave it off for a page you did not write.") }
                    }
                    .controlSize(.small).padding(.horizontal, 8).frame(height: 30)
                    Palette.line.frame(height: 1)
                    switch side {
                    case .looks: SitePreview(site: site, path: isPage ? path : Library.Site.index, runsScripts: runsScripts, data: model.data)
                    case .reads: ExactTextView(text: .constant(words), editable: false, font: .systemFont(ofSize: 13))
                    }
                }
                .frame(minWidth: 180, maxWidth: .infinity, maxHeight: .infinity)
            }
            Palette.line.frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(problems, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.problem) }
                    ForEach(warnings, id: \.self) { Label($0, systemImage: "wifi.slash").foregroundStyle(Palette.pending) }
                    Text("Drawn without the network, as in the sandbox. Whether the Arena fills in markers such as {{org.name}} inside a site is not known yet.").foregroundStyle(Palette.quiet)
                    LongField(name: "Notes", hint: "Only for you; never uploaded", text: bind(\.notes))
                }
                .font(.callout).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            .frame(height: problems.isEmpty && warnings.isEmpty ? 100 : 140)
        }
        // Reading a long page takes a moment, so it waits until you pause.
        .task(id: path + site.mark) {
            if !words.isEmpty, (try? await Task.sleep(for: .milliseconds(300))) == nil { return }
            let site = site, path = isPage ? path : Library.Site.index
            let found = await Task.detached { (SiteText.plain(site.file(path)?.text ?? ""), site.problems, site.warnings) }.value
            if !Task.isCancelled { (words, problems, warnings) = found }
        }
        // Here, not in the list, whatever is dropped goes in this site, another page included.
        .dropDestination(for: URL.self) { places, _ in
            let files = places.filter(\.isFileURL)
            if !files.isEmpty { model.addFiles(files, to: site.id) }
            return !files.isEmpty
        }
        .onChange(of: site.files.map(\.path)) { if site.file(path) == nil { path = Library.Site.index } }
        .fileImporter(isPresented: $isAdding, allowedContentTypes: [.item, .folder], allowsMultipleSelection: true) { if case .success(let files) = $0 { model.addFiles(files, to: site.id) } }
        .alert(naming == .new ? "New Text File" : "Name of This File", isPresented: Binding { naming != nil } set: { if !$0 { naming = nil } }, presenting: naming) { naming in
            TextField("Such as about.html", text: $typed)
            Button("OK") { name(naming) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("A slash puts it in a folder, such as pictures/logo.svg.") }
        .alert("Replace \(Library.Site.domain(site.domain)) on the Arena?", isPresented: $isAsking) {
            Button("Replace") { sites.upload(site.id, replacing: true) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The one that is there now is removed first. A tab that has it may need it chosen again.") }
    }

    private var isPage: Bool { ["html", "htm"].contains((path as NSString).pathExtension.lowercased()) }

    private var state: String {
        guard desk.sites.isThere(site) else { return "Not on the Arena" }
        guard let date = site.uploaded else { return "Another site has this domain" }
        if let difference = desk.sites.difference(site) { return site.uploadedDomain == Library.Site.domain(site.domain) ? "Changed since it was uploaded" : difference }
        return "On the Arena since \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    // MARK: Changing

    /// As it is at this moment. The one the view was drawn with may be a keystroke old.
    private var now: Library.Site { if case .site(let one) = model.library.item(site.id) { one } else { site } }
    private func change(_ body: (inout Library.Site) -> Void) {
        // The editor of something just deleted may still hand in its last words, and must not bring it back.
        guard case .site(var one) = model.library.item(site.id) else { return }
        body(&one)
        one.changed = .now
        model.edit(.site(one))
    }
    private func bind<Value>(_ part: WritableKeyPath<Library.Site, Value>) -> Binding<Value> {
        Binding { now[keyPath: part] } set: { new in change { $0[keyPath: part] = new } }
    }

    private func remove(_ path: String) {
        var one = now
        one.files.removeAll { $0.path == path }
        one.changed = .now
        self.path = Library.Site.index
        model.put(.site(one), said: "\(path) was taken out of “\(Library.Item.site(one).title.prefix(60))”.")
    }

    private func name(_ naming: Naming) {
        guard let new = Library.Site.path(typed), !now.files.contains(where: { $0.path.lowercased() == new.lowercased() && !(naming == .change && $0.path == path) }) else {
            desk.sites.problem = "“\(typed)” cannot be the name of a file here, or there is one by that name already."
            return
        }
        switch naming {
        case .new: change { $0.put(.init(path: new, text: "")) }
        case .change: change { site in
            guard var file = site.file(path) else { return }
            site.files.removeAll { $0.path == path }
            file.path = new
            site.put(file)
        }
        }
        path = new
    }
}

/// What is happening to a site, and what went wrong.
struct SiteNews: View {
    let sites: SitesModel

    var body: some View {
        if let doing = sites.doing {
            HStack(spacing: 6) { ProgressView().controlSize(.small); Text(doing.step); Spacer(minLength: 0) }.padding(8)
        } else if let text = sites.problem ?? sites.said {
            HStack(alignment: .top, spacing: 0) {
                if sites.problem != nil { ProblemBar(text: text) } else { Text(text).foregroundStyle(Palette.quiet).frame(maxWidth: .infinity, alignment: .leading).padding(8) }
                Button("Close", systemImage: "xmark") { sites.forget() }.labelStyle(.iconOnly).controlSize(.small).padding(8)
            }
        }
    }
}

// MARK: What the Arena has

/// Under the list of sites: how many places are taken, and which, with a way to free one.
struct ArenaSitesBar: View {
    let sites: SitesModel
    @State private var isOpen = false
    @State private var leaving: ArenaSite?

    var body: some View {
        HStack(spacing: 6) {
            Button(sites.onArena.map { "\($0.count) of \(ArenaSite.most) on the Arena" } ?? "On the Arena") { isOpen = true; if sites.onArena == nil { sites.read() } }
                .popover(isPresented: $isOpen, arrowEdge: .top) { list }
            Spacer(minLength: 0)
        }
        .controlSize(.small).disabled(sites.doing != nil && !isOpen).padding(8)
        .alert("Remove \(leaving?.id ?? "") from the Arena?", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, presenting: leaving) { site in
            Button("Remove", role: .destructive) { sites.remove(site.domain) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Attempts that use it can no longer open it. What you have in the Library stays.") }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            SiteNews(sites: sites)
            if let all = sites.onArena {
                if all.isEmpty { Text("The Arena has none of your sites.").foregroundStyle(Palette.quiet) }
                ForEach(all) { site in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(site.name).lineLimit(1)
                            Text([site.domain, site.state].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(Palette.quiet).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        // Closed first: a question of its own would not come up over it.
                        Button("Remove…") { isOpen = false; leaving = site }.disabled(site.domain.isEmpty)
                    }
                }
                Text(all.count >= ArenaSite.most ? "All places are taken." : "Room for \(ArenaSite.most - all.count) more.").foregroundStyle(Palette.quiet)
            }
            Button("Read Again") { sites.read() }
        }
        .controlSize(.small).disabled(sites.doing != nil).padding(12).frame(width: 320)
    }
}

/// Under Write: the site the tab's form has, and a menu to choose another. There only where the page offers sites.
struct SiteBar: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if let site = model.site {
            let sites = desk.sites, own = desk.library.listed(.site).compactMap { if case .site(let one) = $0 { one } else { nil } }
            // Those the Arena has that are not from here.
            let others = (sites.onArena ?? []).filter { there in !own.contains { Library.Site.domain($0.domain) == there.domain } }
            HStack(spacing: 6) {
                Menu {
                    Button("No Site") { sites.use(String?.none, in: model) }.disabled(site.isEmpty && model.wantsSite.isEmpty)
                    Divider()
                    ForEach(own) { one in
                        Button("\(Library.Item.site(one).title)  \(!sites.isThere(one) ? "uploads it first" : sites.difference(one) == nil ? one.domain : "\(one.domain), not the newest")") { sites.use(one, in: model) }
                    }
                    ForEach(others) { one in Button([one.name, one.domain].filter { !$0.isEmpty }.joined(separator: "  ")) { sites.use(one.id, in: model) } }
                    Divider()
                    Button("Read the Arena’s List") { sites.read() }
                    Button("New Site…") { desk.library.add(.site(Library.Site())); desk.screen = .library }
                } label: { Text("\(Emoji.shelf(.site)) \(!site.isEmpty ? site : model.wantsSite.isEmpty ? "No site" : "\(model.wantsSite), not chosen yet")").lineLimit(1) }
                    .frame(maxWidth: 260, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .help(site.isEmpty ? "A web page of your own that the agent can open at a made-up address" : "The agent in this tab can open \(site)")
                Spacer(minLength: 0)
            }
            .controlSize(.small).disabled(model.busy || sites.doing != nil)
            .padding(.horizontal, 8).padding(.bottom, 5)
            SiteNews(sites: sites).font(.callout)
        }
    }
}
