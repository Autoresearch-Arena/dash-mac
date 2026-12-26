// Author: Claude Fable 5.2 Low, Claude Opus 5.6 High (names kept between redraws), Claude Opus 5.6 Low (markers, worlds by code)
// Date: 25-December-2026
// PURPOSE: The Dossier screen: one page for each made-up world of a competition, filled from the briefs of every
//          challenge you open and kept on your Mac. Names and each scenario's markers to click, your own notes, and a
//          summary by your own model when you ask for one. The file is ~/Library/Application Support/Swan Singer/dossier.json.
// SRP/DRY check: Pass - what a world is and which names are found is SwanCore's Dossier; who answers is ModelRoles.
import SwanCore
import SwiftUI

@MainActor @Observable
final class DossierModel {
    private(set) var worlds: [World] = []
    private(set) var problem: String?
    /// The world a model is writing about now.
    private(set) var writing: World.ID?
    /// Who is being asked, while the answer is on its way.
    private(set) var asking = ""
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var pending: Task<Void, Never>?
    /// Names already found, and in which scenarios. Finding them takes long enough to feel while a summary streams in.
    @ObservationIgnored private var found: [World.ID: (scenes: [World.Scene], names: [World.Name])] = [:]
    /// False when an existing file could not be read; saving then would destroy it.
    @ObservationIgnored private var mayWrite = true
    private let file = URL.applicationSupportDirectory.appending(path: "Swan Singer/dossier.json")
    private let roles: ModelRoles

    /// Told when scenarios were read or a world was forgotten, for the Tape screen's examples.
    @ObservationIgnored var changed: (([World]) -> Void)?

    init(roles: ModelRoles) {
        self.roles = roles
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { worlds = try Dossier.read(Data(contentsOf: file)) } catch {
            mayWrite = false
            problem = "Your dossier file could not be read, so nothing will be saved over it."
        }
    }

    /// A challenge was read on the Arena page. Nothing is asked of the Arena for this.
    func learn(_ challenge: Challenge) {
        let merged = Dossier.merge(Dossier.worlds(in: challenge), into: worlds)
        guard merged != worlds else { return }
        worlds = merged
        save()
        changed?(worlds)
    }

    func names(of world: World) -> [World.Name] {
        if let known = found[world.id], known.scenes == world.scenes { return known.names }
        let names = world.names
        found[world.id] = (world.scenes, names)
        return names
    }

    func notes(of id: World.ID) -> String { worlds.first { $0.id == id }?.notes ?? "" }

    func setNotes(_ text: String, of id: World.ID) {
        change(id) { $0.notes = text }
        pending?.cancel()
        pending = Task { if (try? await Task.sleep(for: .milliseconds(500))) != nil { save() } }
    }

    /// Takes a world off the list. It comes back, without your notes, the next time its challenge is opened.
    func forget(_ id: World.ID) {
        if writing == id { stop() }
        worlds.removeAll { $0.id == id }
        save()
        changed?(worlds)
    }

    /// One answer from your main model, or the fallback. Only when you press the button.
    func summarize(_ world: World) {
        stop()
        (writing, asking, problem) = (world.id, "Asking", nil)
        job = Task {
            var (written, by) = ("", "")
            do {
                for try await part in roles.ask([ChatMessage(role: .user, text: Dossier.request(world))]) {
                    switch part {
                    case .loading(let model): asking = "Loading \(model.name), which can take minutes"
                    case .speaker(let model, _): (asking, by) = ("Asking \(model.name)", "\(model.name) on \(model.source)")
                    case .piece(let text, _):
                        written += text
                        let soFar = written.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !soFar.isEmpty { change(world.id) { ($0.summary, $0.summaryBy) = (soFar, by) } }
                    case .speed, .plain: break
                    }
                }
                if written.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { problem = "The model sent no summary." }
            } catch is CancellationError {} catch { problem = error.localizedDescription }
            guard !Task.isCancelled else { return }
            writing = nil
            save()
        }
    }

    func stop() {
        job?.cancel()
        job = nil
        if writing != nil { writing = nil; save() }
    }

    func save() {
        pending?.cancel()
        guard mayWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(worlds).write(to: file, options: .atomic)
        } catch { problem = "The dossier was not saved: \(error.localizedDescription)" }
    }

    private func change(_ id: World.ID, _ body: (inout World) -> Void) {
        guard let at = worlds.firstIndex(where: { $0.id == id }) else { return }
        body(&worlds[at])
    }
}

struct DossierView: View {
    let model: DossierModel
    @AppStorage("dossierWorld") private var picked = ""
    @Environment(Desk.self) private var desk

    private var world: World? { Dossier.picked(picked, in: model.worlds) }

    /// The world without your notes, so the page is not laid out again for every letter typed beside it.
    private func page(_ world: World) -> World {
        var page = world
        page.notes = ""
        return page
    }

    var body: some View {
        Group {
            if let world {
                HSplitView {
                    WorldList(worlds: model.worlds, picked: Binding { world.id } set: { picked = $0 ?? picked })
                        .frame(minWidth: 150, idealWidth: 180, maxWidth: 260, maxHeight: .infinity)
                    WorldPage(model: model, world: page(world))
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                    WorldNotes(model: model, world: world.id)
                        .frame(minWidth: 200, idealWidth: 260, maxWidth: 420, maxHeight: .infinity)
                }
            } else {
                EmptyPane(emoji: Section.dossier.emoji, title: "No worlds yet",
                          text: "Open a challenge on the Arena screen. Each made-up world in it is gathered here from its briefs and kept on your Mac.")
            }
        }
        .navigationTitle("Dossier")
        .onDisappear { model.save() }
    }
}

/// Every world, under the name of its challenge.
private struct WorldList: View {
    let worlds: [World]
    @Binding var picked: World.ID?

    private var challenges: [(name: String, worlds: [World])] {
        var found: [(name: String, worlds: [World])] = []
        for world in worlds {
            if let at = found.firstIndex(where: { $0.name == world.challenge }) { found[at].worlds.append(world) } else { found.append((world.challenge, [world])) }
        }
        return found.map { ($0.name, Dossier.sorted($0.worlds)) }
    }

    var body: some View {
        List(selection: $picked) {
            ForEach(challenges, id: \.name) { challenge in
                SwiftUI.Section(challenge.name) {
                    ForEach(challenge.worlds) { world in
                        NameLabel(emoji: world.blackBox ? Emoji.blackBox : Emoji.wave, text: world.title)
                            .badge(world.scenes.count).tag(world.id as World.ID?)
                    }
                }
            }
        }
    }
}

private struct WorldPage: View {
    let model: DossierModel
    let world: World
    @Environment(Desk.self) private var desk

    var body: some View {
        let names = model.names(of: world)
        VStack(spacing: 0) {
            PaneHeader(emoji: world.blackBox ? Emoji.blackBox : Emoji.wave, title: "\(world.challenge), \(world.title)") {
                if model.writing == world.id {
                    Button("Stop") { model.stop() }
                } else {
                    Button(world.summary.isEmpty ? "Ask My Model" : "Ask Again") { model.summarize(world) }
                        .disabled(desk.roles.nonePicked)
                        .help(desk.roles.nonePicked ? "Pick a main model on the Models screen first." : "Your own model writes a short summary of this world. Nothing else is sent anywhere.")
                }
                SendMenu(text: world.text, screen: .dossier, from: nil)
                Button("Copy") { Clipboard.copy(world.text) }
                Menu("More") { Button("Forget This World", role: .destructive) { model.forget(world.id) } }.fixedSize()
            }
            Palette.line.frame(height: 1)
            ProblemBar(text: model.problem)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !world.summary.isEmpty || model.writing == world.id {
                        BriefCard(emoji: Emoji.answer, title: "In short") {
                            if !world.summary.isEmpty { Text(world.summary) }
                            Text(model.writing == world.id ? model.asking : "Written by \(world.summaryBy). A model can get things wrong; the briefs below are the source.")
                                .font(.system(size: 11)).foregroundStyle(Palette.quiet)
                        }
                    }
                    if !names.isEmpty {
                        BriefCard(emoji: Emoji.names, title: "Names that come back (\(names.count))") {
                            Flow(spacing: 4) {
                                ForEach(names) { name in CopyKey(text: name.text, count: name.count) }
                            }
                            Text("Click a name to copy it.").font(.system(size: 11)).foregroundStyle(Palette.quiet)
                        }
                    }
                    if !world.shared.isEmpty {
                        BriefCard(emoji: Emoji.background, title: "The world") { Text(world.shared.joined(separator: "\n\n")) }
                    }
                    ForEach(world.scenes) { scene in SceneCard(scene: scene, own: world.scenes.count > 1 ? world.own(scene) : []) }
                }
                .textSelection(.enabled)
                .padding(8)
            }
            .id(world.id)   // a new world starts at the top
        }
        .background(Palette.ground)
    }
}

/// One name or marker: a click copies it exactly, and the menu sends it to another screen.
private struct CopyKey: View {
    let text: String
    var count = 1
    @Environment(Desk.self) private var desk

    var body: some View {
        Button { Clipboard.copy(text) } label: {
            HStack(spacing: 4) {
                Text(text).lineLimit(1)
                if count > 1 { Text("\(count)").foregroundStyle(Palette.quiet).monospacedDigit() }
            }
            .font(.system(size: 11)).padding(.horizontal, 7)
        }
        .buttonStyle(KeyStyle(height: 22))
        .help("Copy \(text)")
        .contextMenu {
            ForEach(Desk.takers) { target in
                Button("Send to \(target.emoji) \(target.rawValue)") { desk.send(text, to: target) }
            }
        }
    }
}

private struct SceneCard: View {
    let scene: World.Scene
    let own: [String]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Emoji.goal).frame(width: 18).accessibilityHidden(true)
                    Text(scene.name).font(.headline)
                }
                if !scene.goal.isEmpty { Text(scene.goal) }
                if !scene.summary.isEmpty { Text(scene.summary).foregroundStyle(Palette.quiet) }
                if !own.isEmpty {
                    DisclosureGroup("Only in this scenario") {
                        Text(own.joined(separator: "\n\n")).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if scene.markers.isEmpty {
                    Text("No markers known yet. Opening this challenge on the Arena screen fetches them.")
                        .font(.system(size: 11)).foregroundStyle(Palette.quiet)
                } else {
                    DisclosureGroup("Markers of this scenario (\(scene.markers.count))") {
                        Flow(spacing: 4) {
                            ForEach(scene.markers, id: \.self) { CopyKey(text: $0) }
                        }
                    }
                }
            }
        }
    }
}

/// Your own page about the world. It saves itself.
private struct WorldNotes: View {
    let model: DossierModel
    let world: World.ID

    var body: some View {
        let text = Binding { model.notes(of: world) } set: { model.setNotes($0, of: world) }
        VStack(spacing: 0) {
            PaneHeader(emoji: Section.notes.emoji, title: "My notes") {}
            Palette.line.frame(height: 1)
            TextEditor(text: text).font(.body).scrollContentBackground(.hidden).padding(4)
                .background(Color(nsColor: .textBackgroundColor))
            Palette.line.frame(height: 1)
            TextCounts(text: text.wrappedValue)
        }
    }
}

/// Lays small things out in rows, starting a new row when one is full.
struct Flow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, place(subviews, in: bounds.width).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(Self.size(of: subview, in: bounds.width)))
        }
    }

    /// Its own size, or a whole row when it is wider than that, so a long name is cut short and not drawn past the edge.
    private static func size(of subview: LayoutSubview, in width: CGFloat) -> CGSize {
        let own = subview.sizeThatFits(.unspecified)
        return own.width > width ? subview.sizeThatFits(ProposedViewSize(width: width, height: nil)) : own
    }

    private func place(_ subviews: Subviews, in width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var (x, y, row, widest) = (CGFloat.zero, CGFloat.zero, CGFloat.zero, CGFloat.zero)
        for subview in subviews {
            let size = Self.size(of: subview, in: width)
            if x > 0, x + size.width > width { (x, y, row) = (0, y + row + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            (x, row, widest) = (x + size.width + spacing, max(row, size.height), max(widest, x + size.width))
        }
        return (points, widest, y + row)
    }
}
