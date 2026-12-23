// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: The Models screen: every model server you have, loading and unloading in LM Studio, finding servers on
//          your Tailscale network, and adding one by address. Tailscale machines are only looked at when you ask.
// SRP/DRY check: Pass - the work is in SwanCore (LMStudio, Tailscale, ServerList, LocalModels).
import SwanCore
import SwiftUI

@MainActor @Observable
final class ModelsModel {
    enum State { case checking, off, refused(String), studio([LMStudioModel]), other([ModelChoice]) }

    private(set) var servers: [LocalServer] = []
    private(set) var states: [URL: State] = [:]
    private(set) var devices: [TailscaleDevice] = []
    private(set) var tailscaleProblem: String?
    /// Machines being looked at, and what was found on the ones already done.
    private(set) var looking: Set<String> = []
    private(set) var found: [String: Int] = [:]
    /// Models being loaded or unloaded, as server and model together.
    private(set) var working: Set<String> = []
    private(set) var starting = false
    private(set) var problem: String?

    private let studio = LMStudio()
    private let local = LocalModels()

    /// Once per launch. Stand-in: piece 8 looks for your own machines here.
    func start() async {}

    func refresh() async {
        // Off the main thread, because reading a key can wait on a question from macOS.
        servers = await Task.detached { LocalModels().servers() }.value
        await withTaskGroup(of: Void.self) { group in
            for server in servers { group.addTask { await self.check(server) } }
            group.addTask { await self.loadDevices() }
        }
    }

    private func check(_ server: LocalServer) async {
        if states[server.url] == nil { states[server.url] = .checking }
        if let models = try? await studio.models(on: server) {
            states[server.url] = .studio(models)
        } else {
            do { states[server.url] = .other(try await local.list(server)) } catch let refusal as EngineError {
                states[server.url] = .refused(ServerList.keyIsLocked(server.url) ? "macOS did not hand over the saved key. Enter it again under Options."
                    : "\(refusal.message) If it wants a key, add one under Options.")
            } catch { states[server.url] = .off }
        }
    }

    private func loadDevices() async {
        guard Tailscale.isInstalled else { tailscaleProblem = "Tailscale is not installed on this Mac."; return }
        do { (devices, tailscaleProblem) = (try await Tailscale().devices(), nil) } catch { (devices, tailscaleProblem) = ([], error.localizedDescription) }
    }

    func startStudio() async {
        (starting, problem) = (true, nil)
        do { try await LMStudio.start() } catch { problem = error.localizedDescription }
        starting = false
        await refresh()
    }

    static func job(_ model: LMStudioModel, _ server: LocalServer) -> String { "\(server.url)|\(model.key)" }

    func toggle(_ model: LMStudioModel, on server: LocalServer) async {
        let job = Self.job(model, server)
        guard working.insert(job).inserted else { return }
        problem = nil
        do {
            if model.loaded.isEmpty { try await studio.load(model, on: server) } else { try await studio.unload(model, on: server) }
        } catch { problem = "\(model.name): \(error.localizedDescription)" }
        working.remove(job)
        await check(server)
    }

    /// One machine at a time, four small requests each.
    func look(on machines: [TailscaleDevice]) async {
        for machine in machines where looking.insert(machine.id).inserted {
            let servers = await Tailscale().servers(on: machine)
            // One that was added by its Tailscale name is the same server under another address.
            let known = local.servers().map(\.url).filter { url in
                guard let host = url.host()?.lowercased() else { return false }
                let name = machine.name.lowercased()
                return host == machine.address || host == name || (host.hasPrefix(name + ".") && host.hasSuffix(".ts.net"))
            }.map(\.port)
            ServerList.saved += servers.filter { !known.contains($0.url.port) }
            found[machine.id] = servers.count
            looking.remove(machine.id)
        }
        await refresh()
    }

    /// Returns true when the server was added.
    func add(name: String, address: String, key: String) -> Bool {
        problem = nil
        do {
            let server = try SavedServer(name: name, typed: address)
            guard !local.servers().contains(where: { $0.url == server.url }) else { throw EngineError(message: "That server is already in the list.") }
            try ServerList.setKey(key, for: server.url)
            ServerList.saved.append(server)
        } catch { problem = error.localizedDescription; return false }
        return true
    }

    func remove(_ server: LocalServer) async {
        try? ServerList.setKey("", for: server.url)
        ServerList.saved.removeAll { $0.url == server.url }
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

struct ModelsView: View {
    let model: ModelsModel
    @Environment(Desk.self) private var desk
    /// Tells the other screens that the list may have changed.
    private func changed() async { await desk.chat.loadModels() }

    var body: some View {
        Form {
            ForEach(model.servers, id: \.url) { ServerSection(server: $0, model: model, changed: changed) }
            TailscaleSection(model: model, changed: changed)
            AddServerSection(model: model, changed: changed)
        }
        .formStyle(.grouped)
        // Above the list, so it is seen however far down the button was.
        .safeAreaInset(edge: .top) {
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10).background(.bar)
            }
        }
        .navigationTitle("Models")
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { model.clearProblem(); Task { await model.refresh(); await changed() } }.keyboardShortcut("r")
        }
        .task { await model.refresh() }
    }
}

struct ServerSection: View {
    let server: LocalServer
    let model: ModelsModel
    let changed: () async -> Void
    @State private var askingKey = false
    @State private var key = ""

    var body: some View {
        SwiftUI.Section {
            switch model.states[server.url] ?? .checking {
            case .checking: ProgressView().controlSize(.small)
            case .off:
                HStack {
                    Text(server.origin == .thisMac ? "The server is off." : "Not answering. It may be off, or want a key.").foregroundStyle(.secondary)
                    Spacer()
                    if server.origin == .thisMac, LMStudio.canStart {
                        Button(model.starting ? "Starting…" : "Start Server") { Task { await model.startStudio(); await changed() } }
                            .disabled(model.starting)
                    }
                }
            case .refused(let reason): Text(reason).foregroundStyle(.secondary).textSelection(.enabled)
            case .studio(let models):
                if models.isEmpty { Text("No models are downloaded.").foregroundStyle(.secondary) }
                ForEach(models) { item in
                    StudioRow(item: item, working: model.working.contains(ModelsModel.job(item, server))) {
                        Task { await model.toggle(item, on: server); await changed() }
                    }
                }
            case .other(let models):
                Text(models.isEmpty ? "No models are ready." : models.map(\.name).joined(separator: ", ")).textSelection(.enabled)
            }
        } header: {
            HStack {
                Text(server.name)
                Text(verbatim: server.url.host() ?? "").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Menu("Options", systemImage: "ellipsis.circle") {
                    if server.origin != .openCode { Button(ServerList.hasKey(server.url) ? "Change Key…" : "Add Key…") { askingKey = true } }
                    if server.origin == .saved { Button("Remove", role: .destructive) { Task { await model.remove(server); await changed() } } }
                    if server.origin == .openCode { Text("Set in OpenCode's settings file") }
                }
                .labelStyle(.iconOnly).menuStyle(.borderlessButton).fixedSize()
            }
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

struct StudioRow: View {
    let item: LMStudioModel
    let working: Bool
    let toggle: () -> Void

    var body: some View {
        HStack {
            Image(systemName: item.loaded.isEmpty ? "circle" : "circle.fill").foregroundStyle(item.loaded.isEmpty ? Color.secondary : .green)
                .accessibilityLabel(item.loaded.isEmpty ? "Not loaded" : "Loaded")
            VStack(alignment: .leading) {
                Text(item.name)
                Text(item.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if working { ProgressView().controlSize(.small) }
            Button(item.loaded.isEmpty ? "Load" : "Unload", action: toggle).disabled(working)
        }
    }
}

struct TailscaleSection: View {
    let model: ModelsModel
    let changed: () async -> Void

    var body: some View {
        SwiftUI.Section {
            if let problem = model.tailscaleProblem { Text(problem).foregroundStyle(.secondary) }
            ForEach(model.devices) { device in
                HStack {
                    VStack(alignment: .leading) {
                        Text(device.name)
                        Text(device.online ? device.system : "\(device.system), offline").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.looking.contains(device.id) { ProgressView().controlSize(.small) } else {
                        if let found = model.found[device.id] {
                            Text(found == 0 ? "Nothing found" : "\(found) found").font(.callout).foregroundStyle(.secondary)
                        }
                        if device.canServe { Button("Look for Models") { look([device]) } }
                    }
                }
            }
        } header: {
            HStack {
                Text("Tailscale")
                Spacer()
                Button("Look on All of Mine") { look(model.devices.filter { $0.canServe && $0.own }) }
                    .controlSize(.small).disabled(!model.looking.isEmpty || !model.devices.contains { $0.canServe && $0.own })
            }
        } footer: {
            Text("A server has to accept other machines: in LM Studio on that machine, turn on Serve on Local Network.")
        }
    }

    private func look(_ devices: [TailscaleDevice]) { Task { await model.look(on: devices); await changed() } }
}

struct AddServerSection: View {
    let model: ModelsModel
    let changed: () async -> Void
    @State private var name = ""
    @State private var address = ""
    @State private var key = ""

    var body: some View {
        SwiftUI.Section("Add a server") {
            TextField("Name", text: $name, prompt: Text("Optional"))
            TextField("Address", text: $address, prompt: Text(verbatim: "192.168.1.5:1234"))
            SecureField("Key", text: $key, prompt: Text("Only if the server wants one"))
            Button("Add") {
                guard model.add(name: name, address: address, key: key) else { return }
                (name, address, key) = ("", "", "")
                Task { await model.refresh(); await changed() }
            }
            .disabled(address.isEmpty)
        }
    }
}
