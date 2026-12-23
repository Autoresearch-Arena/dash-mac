// Author: Claude Opus 5.6 (Low, later Max and High)
// Date: 23-December-2026
// PURPOSE: The Models screen: every model on every server you have in one table, loading and unloading in LM Studio,
//          picking the main model, the fallback and the translator, finding servers on your Tailscale network, and
//          adding one by address. Your own Tailscale machines are looked at once per launch, the others only when you ask.
// SRP/DRY check: Pass - the work is in SwanCore (LocalModels, LMStudio, Tailscale, ServerList); the picks are ModelRoles.
import SwanCore
import SwiftUI

private extension LMStudioModel {
    /// A loaded copy can have a name of its own.
    func isCalled(_ name: String) -> Bool { key == name || loaded.contains(name) }
}

/// One line of the table.
struct ModelRow: Identifiable, Equatable {
    /// Nil for a model that OpenCode's settings leave out. It can be loaded, but not picked.
    let choice: ModelChoice?
    let name, detail: String
    let loaded: Bool
    let levels: [Thinking]
    /// LM Studio's own entry, where the server is LM Studio. Only those can be loaded and unloaded from here.
    let studio: LMStudioModel?
    var id: String { choice?.id ?? studio?.key ?? name }
}

@MainActor @Observable
final class ModelsModel {
    enum State: Equatable { case checking, off, refused(String), on([ModelRow]) }
    enum Presence { case unknown, there, missing }

    private(set) var servers: [LocalServer] = []
    private(set) var states: [URL: State] = [:]
    private(set) var devices: [TailscaleDevice] = []
    private(set) var tailscaleProblem: String?
    /// Machines being looked at, and what was found on the ones already done.
    private(set) var looking: Set<String> = []
    private(set) var found: [String: Int] = [:]
    /// Models being loaded or unloaded, by server and model together.
    private(set) var working: [String: Task<Void, Error>] = [:]
    private(set) var starting = false
    private(set) var problem: String?

    @ObservationIgnored private var started = false
    private let studio = LMStudio()
    private let local = LocalModels()

    /// Once per launch: which of your models are there, and which servers your own Tailscale machines have.
    func start() async {
        guard !started else { return }
        started = true
        await refresh()
        if let mine = try? await Tailscale().ownMachines(), !mine.isEmpty { await look(on: mine, asked: false) }
    }

    /// In a task of its own, because leaving a screen cancels what it waits for, and a server cut off like that would pass for off.
    func refresh() async {
        await Task {
            async let machines: Void = loadDevices()
            await checkServers()
            await machines
        }.value
    }

    private func checkServers() async {
        // Off the main thread, because reading a key can wait on a question from macOS.
        servers = await Task.detached { LocalModels().servers() }.value
        await withTaskGroup(of: Void.self) { group in
            for server in servers { group.addTask { await self.check(server) } }
        }
    }

    private func check(_ server: LocalServer) async {
        if states[server.url] == nil { states[server.url] = .checking }
        async let own = try? studio.models(on: server)
        do { states[server.url] = .on(Self.rows(try await local.catalogue(of: server), await own ?? [])) } catch let refusal as EngineError {
            states[server.url] = .refused(ServerList.keyIsLocked(server.url) ? "macOS did not hand over the saved key. Enter it again under Options."
                : "\(refusal.message) If it wants a key, add one under Options.")
        } catch { states[server.url] = .off }
    }

    private static func rows(_ listed: [ServerModel], _ studio: [LMStudioModel]) -> [ModelRow] {
        let rows = listed.map { model in
            let own = studio.first { $0.isCalled(model.choice.model) }
            return ModelRow(choice: model.choice, name: model.choice.name, detail: model.detail,
                            loaded: own.map { !$0.loaded.isEmpty } ?? model.loaded, levels: model.levels, studio: own)
        }
        let rest = studio.filter { own in !listed.contains { own.isCalled($0.choice.model) } }.map {
            ModelRow(choice: nil, name: $0.name, detail: $0.detail, loaded: !$0.loaded.isEmpty, levels: [], studio: $0)
        }
        let all = rows + rest
        return all.filter(\.loaded) + all.filter { !$0.loaded }
    }

    private func loadDevices() async {
        guard Tailscale.isInstalled else { tailscaleProblem = "Tailscale is not installed on this Mac."; return }
        do { (devices, tailscaleProblem) = (try await Tailscale().devices(), nil) } catch { (devices, tailscaleProblem) = ([], error.localizedDescription) }
    }

    // MARK: For the table, the card and other screens

    func isOff(_ server: LocalServer) -> Bool { states[server.url] == .off }

    func rows(of server: LocalServer) -> [ModelRow] {
        if case .on(let rows) = states[server.url] { rows } else { [] }
    }

    /// True once any server has a model that can be picked.
    var canPick: Bool { servers.contains { rows(of: $0).contains { $0.choice != nil } } }

    /// Whether a picked model can be asked right now, as of the last look.
    func presence(of choice: ModelChoice) -> Presence {
        guard case .local(let url) = choice.route, !servers.isEmpty else { return .unknown }
        switch states[url] {
        case .checking: return .unknown
        case .on(let rows): return rows.contains { $0.choice?.id == choice.id } ? .there : .missing
        case .off, .refused, nil: return .missing
        }
    }

    func levels(of choice: ModelChoice) -> [Thinking] {
        guard case .local(let url) = choice.route, case .on(let rows) = states[url] else { return [] }
        return rows.first { $0.choice?.id == choice.id }?.levels ?? []
    }

    func emoji(of server: LocalServer) -> String {
        switch server.origin {
        case .thisMac: return Emoji.thisMac
        case .openCode: return Emoji.openCode
        case .saved:
            let host = server.url.host()?.lowercased() ?? ""
            let parts = host.split(separator: ".").compactMap { Int($0) }
            let onTailscale = host.hasSuffix(".ts.net") || (parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1]))
                || devices.contains { $0.name.lowercased() == host }
            return onTailscale ? Emoji.tailscale : Emoji.byAddress
        }
    }

    // MARK: What the buttons do

    func startStudio() async {
        (starting, problem) = (true, nil)
        do { try await LMStudio.start() } catch { problem = error.localizedDescription }
        starting = false
        await refresh()
    }

    static func job(_ model: LMStudioModel, _ server: LocalServer) -> String { "\(server.url)|\(model.key)" }

    func toggle(_ model: LMStudioModel, on server: LocalServer) async {
        let job = Self.job(model, server)
        guard working[job] == nil else { return }
        problem = nil
        // `prepare` waits for a load that a question has already begun, and a question waits for this one.
        let work = Task { if model.loaded.isEmpty { try await local.prepare(server.choice(model.key)) } else { try await studio.unload(model, on: server) } }
        working[job] = work
        do { try await work.value } catch { if !work.isCancelled { problem = "\(model.name): \(error.localizedDescription)" } }
        working[job] = nil
        await check(server)
    }

    func stopLoading(_ model: LMStudioModel, on server: LocalServer) { working[Self.job(model, server)]?.cancel() }

    /// Servers you removed. The look at launch leaves them out, or Remove would only last until the next one.
    private var removed: [String] {
        get { UserDefaults.standard.stringArray(forKey: "removedServers") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "removedServers") }
    }

    /// One machine at a time, four small requests each.
    func look(on machines: [TailscaleDevice], asked: Bool = true) async {
        for machine in machines where looking.insert(machine.id).inserted {
            let servers = await Tailscale().servers(on: machine)
            // One that was added by its Tailscale name is the same server under another address.
            let known = local.servers().map(\.url).filter { url in
                guard let host = url.host()?.lowercased() else { return false }
                let name = machine.name.lowercased()
                return host == machine.address || host == name || (host.hasPrefix(name + ".") && host.hasSuffix(".ts.net"))
            }.map(\.port)
            ServerList.saved += servers.filter { !known.contains($0.url.port) && (asked || !removed.contains($0.url.absoluteString)) }
            found[machine.id] = servers.count
            looking.remove(machine.id)
        }
        await checkServers()
    }

    /// Returns true when the server was added.
    func add(name: String, address: String, key: String) -> Bool {
        problem = nil
        do {
            let server = try SavedServer(name: name, typed: address)
            // One that OpenCode's settings name can be added too: then everything it has is listed, not only what they name.
            guard !local.servers().contains(where: { $0.url == server.url && $0.origin != .openCode }) else { throw EngineError(message: "That server is already in the list.") }
            try ServerList.setKey(key, for: server.url)
            ServerList.saved.append(server)
        } catch { problem = error.localizedDescription; return false }
        return true
    }

    func remove(_ server: LocalServer) async {
        try? ServerList.setKey("", for: server.url)
        ServerList.saved.removeAll { $0.url == server.url }
        if !removed.contains(server.url.absoluteString) { removed.append(server.url.absoluteString) }
        states[server.url] = nil
        await refresh()
    }

    func clearProblem() { problem = nil }

    func setKey(_ key: String, for server: LocalServer) async {
        problem = nil
        do { try ServerList.setKey(key, for: server.url) } catch { problem = error.localizedDescription }
        servers = local.servers()
        if let now = servers.first(where: { $0.url == server.url }) { await check(now) }
    }
}

extension ModelRoles {
    var nonePicked: Bool { main == nil && fallback == nil && translator == nil }

    /// The same model cannot step in for itself, so making one the other role takes it out of its old one.
    func setMain(_ choice: ModelChoice?) {
        main = choice
        if let choice, fallback?.id == choice.id { fallback = nil }
    }

    func setFallback(_ choice: ModelChoice?) {
        fallback = choice
        if let choice, main?.id == choice.id { main = nil }
    }
}

struct ModelsView: View {
    let model: ModelsModel
    @Environment(Desk.self) private var desk
    /// Tells the other screens that the list may have changed.
    private func changed() async { await desk.chat.loadModels() }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                // One list, or a server that turns out to be off would keep the empty card it had while it was being checked.
                ForEach(model.servers.filter { !model.isOff($0) } + model.servers.filter(model.isOff), id: \.url) { server in
                    if model.isOff(server) {
                        ServerHeader(server: server, model: model, changed: changed).foregroundStyle(Palette.quiet)
                    } else {
                        ServerCard(server: server, model: model, changed: changed)
                    }
                }
                AddServerCard(model: model, changed: changed)
                TailscaleCard(model: model, changed: changed)
            }
            .font(.system(size: 12))
            .padding(12)
        }
        .background(Palette.ground)
        // Above the list, so it is seen however far down the button was.
        .safeAreaInset(edge: .top, spacing: 0) { ProblemBar(text: model.problem).background(.bar) }
        .navigationTitle("Models")
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { model.clearProblem(); Task { await model.refresh(); await changed() } }.keyboardShortcut("r")
        }
        .task { await model.refresh() }
    }
}

/// A panel with a thin edge whose rows run from side to side, unlike Kit's Card, which has a margin inside.
private struct TableCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.bottom, 4)
            .background(Palette.panel, in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}

private struct ServerCard: View {
    let server: LocalServer
    let model: ModelsModel
    let changed: () async -> Void

    var body: some View {
        TableCard {
            ServerHeader(server: server, model: model, changed: changed)
            Palette.line.frame(height: 1).padding(.bottom, 2)
            switch model.states[server.url] ?? .checking {
            case .checking: ProgressView().controlSize(.small).padding(.horizontal, 12).frame(height: 22)
            case .off: EmptyView()
            case .refused(let reason): Note(text: reason)
            case .on(let rows):
                if rows.isEmpty { Note(text: "No models are downloaded or ready.") }
                ForEach(rows) { row in
                    ModelLine(row: row, working: row.studio.map { model.working[ModelsModel.job($0, server)] != nil } ?? false) { item in
                        Task { await model.toggle(item, on: server); await changed() }
                    } stop: { model.stopLoading($0, on: server) }
                }
            }
        }
    }
}

private struct Note: View {
    let text: String

    var body: some View {
        Text(text).foregroundStyle(Palette.quiet).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 4)
    }
}

private struct ServerHeader: View {
    let server: LocalServer
    let model: ModelsModel
    let changed: () async -> Void
    @State private var askingKey = false
    @State private var key = ""

    var body: some View {
        let off = model.isOff(server)
        let reason = server.origin != .thisMac ? "Not answering. It may be off, or want a key."
            : LMStudio.canStart ? "The server is off." : "LM Studio was not found. Install it, or add another server below."
        PaneHeader(emoji: model.emoji(of: server), title: server.name, detail: [server.url.host() ?? "", off ? reason : ""].joined(separator: "   ")) {
            if off, server.origin == .thisMac, LMStudio.canStart {
                Button(model.starting ? "Starting…" : "Start Server") { Task { await model.startStudio(); await changed() } }
                    .disabled(model.starting)
            }
            Menu("Options", systemImage: "ellipsis.circle") {
                if server.origin != .openCode { Button(ServerList.hasKey(server.url) ? "Change Key…" : "Add Key…") { askingKey = true } }
                if server.origin == .saved { Button("Remove", role: .destructive) { Task { await model.remove(server); await changed() } } }
                if server.origin == .openCode { Text("Set in OpenCode's settings file") }
            }
            .labelStyle(.iconOnly).menuStyle(.borderlessButton).fixedSize()
        }
        .alert("Key for \(server.name)", isPresented: $askingKey) {
            SecureField("Key", text: $key)
            Button("Save") { let typed = key; key = ""; Task { await model.setKey(typed, for: server); await changed() } }
            Button("Cancel", role: .cancel) { key = "" }
        } message: {
            Text("Kept in your Keychain and sent only to this server. Leave it empty to remove the key.")
        }
    }
}

private struct ModelLine: View {
    let row: ModelRow
    let working: Bool
    let toggle, stop: (LMStudioModel) -> Void
    @Environment(Desk.self) private var desk

    var body: some View {
        let loading = working && !row.loaded
        HStack(spacing: 8) {
            Image(systemName: row.loaded ? "circle.fill" : "circle").font(.system(size: 8))
                .foregroundStyle(row.loaded ? Palette.accent : Palette.quiet).accessibilityHidden(true)
            Text(row.name).lineLimit(1).truncationMode(.middle).help(row.name).frame(maxWidth: .infinity, alignment: .leading)
            Text(loading ? "Loading, can take minutes" : row.detail).foregroundStyle(Palette.quiet).lineLimit(1).help(row.detail)
                .frame(width: 170, alignment: .leading)
            if row.studio == nil, !row.loaded {
                // As wide as the two columns it stands in for.
                Text("Loads when asked").foregroundStyle(Palette.quiet).frame(width: 118, alignment: .leading)
                    .help("On disk. The server loads it by itself when you ask it something, which can take minutes.")
            } else {
                ZStack(alignment: .leading) {
                    if working { ProgressView().controlSize(.small) } else {
                        Text(row.loaded ? "Loaded" : "On disk").foregroundStyle(row.loaded ? Palette.accent : Palette.quiet)
                    }
                }
                .frame(width: 52, alignment: .leading)
                // ZStack, because an empty Group takes no room and the columns would not line up.
                ZStack {
                    if let item = row.studio {
                        if loading {
                            Button("Stop") { stop(item) }.help("Stops waiting for it. LM Studio may still finish loading it.")
                        } else {
                            Button(row.loaded ? "Unload" : "Load") { toggle(item) }.disabled(working)
                        }
                    }
                }
                .frame(width: 58)
            }
            ZStack {
                if let choice = row.choice {
                    RoleButton(emoji: Emoji.main, title: "Main", chosen: desk.roles.main?.id == choice.id) { desk.roles.setMain($0 ? choice : nil) }
                }
            }
            .frame(width: 68)
            ZStack {
                if let choice = row.choice {
                    RoleButton(emoji: Emoji.fallback, title: "Fallback", chosen: desk.roles.fallback?.id == choice.id) { desk.roles.setFallback($0 ? choice : nil) }
                }
            }
            .frame(width: 88)
            ZStack {
                if let choice = row.choice {
                    RoleButton(emoji: Emoji.translator, title: "Translator", chosen: desk.roles.translator?.id == choice.id) { desk.roles.translator = $0 ? choice : nil }
                }
            }
            .frame(width: 98)
        }
        .controlSize(.small)
        .padding(.horizontal, 12)
        .frame(height: 22)
    }
}

/// Picks a model for a role. The one that has it is marked, and a second click lets it go.
private struct RoleButton: View {
    let emoji, title: String
    let chosen: Bool
    let pick: (Bool) -> Void

    var body: some View {
        if chosen {
            Button { pick(false) } label: {
                Chip(emoji: emoji, text: title).overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.accent, lineWidth: 1.5) }
            }
            .buttonStyle(.plain).help("In use. Click to stop using it as the \(title.lowercased()) model.")
        } else {
            Button(title) { pick(true) }.help("Use it as the \(title.lowercased()) model.")
                .accessibilityLabel("Make \(title)")
        }
    }
}

private struct TailscaleCard: View {
    let model: ModelsModel
    let changed: () async -> Void

    var body: some View {
        let mine = model.devices.filter { $0.canServe && $0.own }
        TableCard {
            PaneHeader(emoji: Emoji.tailscale, title: "Tailscale") {
                Button("Look on All of Mine") { look(mine) }.disabled(!model.looking.isEmpty || mine.isEmpty)
            }
            Palette.line.frame(height: 1).padding(.bottom, 2)
            if let problem = model.tailscaleProblem { Note(text: problem) }
            ForEach(model.devices) { device in
                HStack(spacing: 8) {
                    NameLabel(emoji: Emoji.machine(device.system), text: device.name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(device.online ? device.system : "\(device.system), offline").foregroundStyle(Palette.quiet).frame(width: 130, alignment: .leading)
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        if model.looking.contains(device.id) { ProgressView().controlSize(.small) } else {
                            if let found = model.found[device.id] {
                                Text(found == 0 ? "Nothing found" : "\(found) found").foregroundStyle(Palette.quiet)
                            }
                            if device.canServe { Button("Look for Models") { look([device]) } }
                        }
                    }
                    .frame(width: 200)
                }
                .foregroundStyle(device.online ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.quiet))
                .controlSize(.small)
                .padding(.horizontal, 12)
                .frame(height: 22)
            }
            Note(text: "A server has to accept other machines: in LM Studio on that machine, turn on Serve on Local Network. Your own machines are looked at each time Swan Singer opens.")
        }
    }

    private func look(_ devices: [TailscaleDevice]) { Task { await model.look(on: devices); await changed() } }
}

private struct AddServerCard: View {
    let model: ModelsModel
    let changed: () async -> Void
    @State private var name = ""
    @State private var address = ""
    @State private var key = ""

    var body: some View {
        TableCard {
            PaneHeader(emoji: Emoji.byAddress, title: "Add a Server") {}
            HStack {
                TextField("Name", text: $name, prompt: Text("Name, optional"))
                TextField("Address", text: $address, prompt: Text(verbatim: "192.168.1.5:1234"))
                SecureField("Key", text: $key, prompt: Text("Key, only if the server wants one"))
                Button("Add", action: add).disabled(address.isEmpty)
            }
            .textFieldStyle(.roundedBorder).labelsHidden()
            .onSubmit(add)
            .padding(.horizontal, 8).padding(.bottom, 4)
        }
    }

    private func add() {
        guard !address.isEmpty, model.add(name: name, address: address, key: key) else { return }
        (name, address, key) = ("", "", "")
        Task { await model.refresh(); await changed() }
    }
}
