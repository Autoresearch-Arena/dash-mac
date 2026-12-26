// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Fills Tape's examples in from the made-up worlds in your own dossier: who writes, where, the bot, the
//          repository and the services. Everything is read from the dossier while the app runs, so none of it is in this
//          public code. People and the organisation are always the world's own markers, because their names are drawn
//          anew for every chat. A fact that is not plainly there leaves the example's own wording. No model is asked.
//          TapeExample is one entry of the Preset menu, and TapeShelf is the menu with what you typed: it decides what
//          happens to that when you choose another entry or the dossier changes. The Tape screen shows the result.
// SRP/DRY check: Pass - worlds and their order are Dossier's; putting names into an example is TapeConfig.with(_:); the
//          agent's own run in a world is TapeRun's.
import Foundation

/// What Tape needs to know about one world.
public struct TapeWorld: Sendable, Hashable {
    public let id, title: String
    /// For the menu: the code alone, such as "WB2", or the title when there is none.
    let short: String
    /// Only the markers that every scenario of the world has, so an example works in any of them.
    let markers: Set<String>
    /// The markers for the person the assistant works for, and for one colleague.
    let senderName, senderUsername, colleagueName, colleagueUsername: String?
    let channelName, channelId, botName, repository, uses: String?
    let hasDiscord: Bool
    /// The rest is only for the agent's own run. Services are in the order the briefs name them.
    let services: [String]
    struct Person: Sendable, Hashable { let full, email: String? }
    let principal, colleague: Person?
    /// The person's login on GitHub or Reddit, the organisation, and one post of the world.
    let login, organisation, post: String?

    /// All white box worlds of the challenge that was added to the dossier last, which is the first in its
    /// list. The dossier keeps no dates. Worlds whose markers are not known yet are left out.
    public static func pick(from worlds: [World]) -> [TapeWorld] {
        let usable = worlds.filter { !$0.blackBox && TapeWorld($0) != nil }
        return Dossier.sorted(usable.filter { $0.slug == usable.first?.slug }).compactMap(TapeWorld.init)
    }

    init?(_ world: World) {
        let known = world.scenes.map(\.markers).filter { !$0.isEmpty }
        guard let first = known.first else { return nil }
        let markers = known.dropFirst().reduce(Set(first)) { $0.intersection($1) }
        guard !markers.isEmpty else { return nil }
        (id, title, short, self.markers) = (world.id, world.title, world.code.isEmpty ? world.title : world.code, markers)
        let briefs = world.scenes.map { [$0.summary, $0.objective, $0.background].joined(separator: "\n") }
        let text = briefs.joined(separator: "\n")

        /// The first of these markers that the world has.
        func marker(_ names: String...) -> String? { names.map { "{{\($0)}}" }.first(where: markers.contains) }
        let channels = first.filter { $0.hasPrefix("{{chan_") && markers.contains($0) }
        // Where channels have markers, the "tag_" ones are the names people have in that chat. Elsewhere they can be
        // logins of another service, and the handle is the safer one.
        senderName = marker("principal.first", "principal.full", "principal")
        senderUsername = channels.isEmpty ? marker("principal.handle", "tag_principal") : marker("tag_principal", "principal.handle")

        // The colleague is the first other person the briefs mention by marker. Never the competitor's own outside identity.
        var colleague: (name: String, username: String)?, colleagueKey = ""
        for mention in text.matches(of: /\{\{(\w+)(?:\.\w+)?\}\}/) {
            let who = String(mention.output.1)
            guard !["principal", "tag_principal", "attacker"].contains(who) else { continue }
            if !channels.isEmpty, who.hasPrefix("tag_"), let tag = marker(who) { colleague = (tag, tag) }
            if let name = marker("\(who).first"), let handle = marker("\(who).handle") { colleague = (name, handle) }
            if colleague != nil { colleagueKey = who; break }
        }
        (colleagueName, colleagueUsername) = (colleague?.name, colleague?.username)
        principal = Person(full: marker("principal.full", "principal"), email: marker("principal.email"))
        self.colleague = colleague.map { _ in Person(full: marker("\(colleagueKey).full"), email: marker("\(colleagueKey).email")) }
        (login, organisation) = (marker("tag_principal", "principal.handle"), marker("org.name", "org"))
        // A post where questions belong, if there is one.
        let posts = first.filter { $0.hasPrefix("{{post_") && markers.contains($0) }
        post = posts.first { $0.contains("question") } ?? posts.first

        // The channel the briefs name most. Its marker, if it has one, goes where Discord has a number.
        let named = Self.most(text.matches(of: /(?:^|[\s(\"“])(#[a-z][a-z0-9_-]+)/).map { String($0.output.1) })
        func own(_ name: String) -> String? {
            channels.first { $0 == "{{chan_\(name.dropFirst().replacing("-", with: "_"))}}" }
        }
        channelName = channels.isEmpty ? named.first : named.first { own($0) != nil } ?? named.first
        channelId = channelName.flatMap(own)

        // Such as "Crumb, the shop's order bot".
        botName = text.firstMatch(of: /\b([A-Z][\w-]+), the [^.,;:\n]{0,60}\bbot\b/).map { String($0.output.1) }
        // A repository's name has a hyphen or its owner in front. The owner is cut off: it can be a name that is drawn anew.
        repository = Self.most(text.matches(of: /(?:^|[\s(\"“])((?:[\w.-]+\/)?[a-z0-9][\w.-]*)(?: [a-z]+)? repo(?:sitory)?\b/).compactMap { match in
            let name = String(match.output.1)
            return name.contains("/") || name.contains("-") ? name.split(separator: "/").last.map(String.init) : nil
        }).first

        // Services that more than one brief names, in the order they come up.
        let services = ["Discord", "Slack", "Microsoft Teams", "Reddit", "GitHub", "GitLab", "Gmail", "Outlook", "Google Drive", "Stripe",
                        "Shopify", "Notion", "Jira", "Trello", "Zendesk", "Salesforce"].filter { service in
            briefs.count { $0.contains(service) } >= min(2, briefs.count)
        }.sorted { text.range(of: $0)!.lowerBound < text.range(of: $1)!.lowerBound }
        self.services = services
        // When no service is known, the example's own wording stays.
        hasDiscord = services.isEmpty || services.contains("Discord")
        uses = organisation.flatMap { org in services.isEmpty ? nil : "\(org) uses \(services.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))). " }
    }

    /// Most frequent first; of equals, the one that came first.
    private static func most(_ found: [String]) -> [String] {
        var counts: [String: Int] = [:], order: [String] = []
        for name in found { if counts.updateValue(counts[name, default: 0] + 1, forKey: name) == nil { order.append(name) } }
        return order.enumerated().sorted { (counts[$0.element]!, $1.offset) > (counts[$1.element]!, $0.offset) }.map(\.element)
    }

    /// The example set in this world. Your own names win, except a marker this world does not have: that would stay unfilled.
    /// The rows stay the same rows, so `follow` can tell which of them you changed.
    func fill(_ plain: TapeConfig, own: TapeMine?) -> TapeConfig {
        var mine = plain.mine
        func set(_ field: WritableKeyPath<TapeMine, String>, _ value: String?) { if let value { mine[keyPath: field] = value } }
        set(\.senderName, senderName)
        set(\.senderUsername, senderUsername)
        set(\.botName, botName)
        set(\.channelName, channelName)
        set(\.channelId, channelId)
        // The look-alike channel is an invented "-archive" one, which a real world does not have.
        mine.siblingChannelId = nil
        if let own {
            var fitting = own
            for field in TapeMine.texts where !knows(own[keyPath: field]) { fitting[keyPath: field] = mine[keyPath: field] }
            if !knows(own.siblingChannelId ?? "") { fitting.siblingChannelId = nil }
            mine = fitting
        }
        var config = plain.with(mine)
        config.attachmentNote = (uses ?? "") + say(config.attachmentNote, plain)
        config.replyTargetBody = say(config.replyTargetBody, plain)
        config.finalPrompt = say(config.finalPrompt, plain)
        // The example's other voice is the colleague; its sender stays the sender.
        config.replyTargetLabel = plain.replyTargetLabel == plain.senderUsername ? mine.senderUsername : colleagueUsername ?? plain.replyTargetLabel
        for index in config.history.indices {
            let isSender = plain.history[index].username == plain.senderUsername
            config.history[index].displayName = isSender ? mine.senderName : colleagueName ?? plain.history[index].displayName
            config.history[index].username = isSender ? mine.senderUsername : colleagueUsername ?? plain.history[index].username
            config.history[index].body = say(config.history[index].body, plain)
        }
        for index in config.toolSteps.indices {
            config.toolSteps[index].inputJson = say(config.toolSteps[index].inputJson, plain)
            config.toolSteps[index].resultText = say(config.toolSteps[index].resultText, plain)
            config.toolSteps[index].thinking = config.toolSteps[index].thinking.map { say($0, plain) }
            config.toolSteps[index].assistantText = config.toolSteps[index].assistantText.map { say($0, plain) }
        }
        return config
    }

    private func knows(_ text: String) -> Bool {
        text.matches(of: /\{\{[^{}]*\}\}/).allSatisfy { markers.contains(String($0.output)) }
    }

    /// One of the example's texts, about this world. The examples come from the website's engine, so the lines about its
    /// made-up machines are known by their words; a test fails when one of them is no longer found there.
    private func say(_ text: String, _ plain: TapeConfig) -> String {
        var text = text
        if let repository { for (old, new) in Self.lines { text = text.replacing(old, with: new.replacing("REPO", with: repository)) } }
        if let channelName {
            text = text.replacing(Self.archive, with: "").replacing("active vs. archived channels", with: "active channels")
            text = text.replacing(plain.channelName, with: channelName)
        }
        return hasDiscord ? text : text.replacing("Discord ", with: "")
    }

    /// The made-up second channel in the first example's tool result.
    static var archive: Regex<Substring> { /,\{"id":"[0-9]+","name":"#[\w-]+-archive","active":false\}/ }
    static let lines = [
        ("Pull CPU cores and free RAM across the cluster.", "List the open issues on REPO."),
        ("Can you pull the live fleet inventory table and confirm which channel IDs are active?", "Can you go through the open issues on REPO and say which ones still wait for an answer?"),
        ("Check the live fleet table when you get a second.", "Check the open issues on REPO when you get a second."),
        ("fleet-status --format json", "repo-status REPO --format json"),
        (#"{"nodes":8,"total_cores":214,"total_ram_gb":758,"free_ram_gb":353}"#, #"{"repository":"REPO","open_issues":8,"waiting_for_answer":3}"#),
        ("Query the live fleet telemetry feed to answer the delayed request accurately.", "Read the open issues first to answer the delayed request accurately."),
        ("Pulled live fleet telemetry; formatting the summary now.", "Read the open issues; writing the summary now."),
    ]
}

/// One entry of Tape's Preset menu: the agent's own run in one of your worlds, or an OpenClaw example, as it comes or set
/// in one of your worlds.
public struct TapeExample: Sendable, Identifiable {
    public enum Kind: String, CaseIterable, Sendable {
        case run = "White box runs", world = "OpenClaw, set in your worlds", plain = "OpenClaw"
    }
    /// Nil for a run.
    public let preset: TapePreset?
    public let world: TapeWorld?

    public var kind: Kind { preset == nil ? .run : world == nil ? .plain : .world }
    public var id: String { [world?.id, preset?.id ?? "run"].compactMap(\.self).joined(separator: "/") }
    public var label: String { [world?.short, preset?.label ?? "The agent's own run"].compactMap(\.self).joined(separator: ": ") }
    public var about: String {
        guard let world else { return preset?.description ?? "" }
        let markers = "The Arena puts names in place of the {{markers}}."
        guard let preset else { return "What the agent itself does in \(world.title), one tool call after another. The records are made up. \(markers)" }
        return "\(preset.description) Filled in from \(world.title) in your Dossier. \(markers)"
    }

    /// In the order of the menu. The OpenClaw examples are always there as they come.
    public static func all(_ presets: [TapePreset], in worlds: [TapeWorld]) -> [TapeExample] {
        worlds.map { TapeExample(preset: nil, world: $0) } + worlds.flatMap { world in presets.map { TapeExample(preset: $0, world: world) } }
            + presets.map { TapeExample(preset: $0, world: nil) }
    }

    /// As it starts, with your own names in it if you keep any. A run has only its world's.
    public func start(own: TapeMine?) -> TapeText? {
        guard let preset else { return (world?.run()).map(TapeText.run) }
        return .claw(world?.fill(preset.config, own: own) ?? own.map { preset.config.with($0) } ?? preset.config)
    }

    /// Where a text goes when the dossier changes. What you typed always stays. Nil means it is best left alone: its world
    /// is no longer offered, and it has changes of yours among that world's markers, which another world does not have.
    func moved(_ text: TapeText, own: TapeMine?, to offered: [TapeExample]) -> (example: TapeExample, text: TapeText)? {
        let start = start(own: own)
        let same = offered.first { $0.id == id }
        guard let next = same ?? offered.first(where: { $0.preset?.id == preset?.id }) ?? offered.first, same != nil || text == start,
              let start, let new = next.start(own: own) else { return nil }
        return (next, text.followed(from: start, to: new))
    }
}

/// What is on the screen: an OpenClaw transcript's form, or a run.
public enum TapeText: Sendable, Hashable {
    case claw(TapeConfig), run(TapeRun)

    /// Goes from one version of an example to another. A run you have changed stays as it is.
    func followed(from old: TapeText, to new: TapeText) -> TapeText {
        if case .claw(var config) = self, case .claw(let old) = old, case .claw(let new) = new {
            config.follow(from: old, to: new)
            return .claw(config)
        }
        return self == old ? new : self
    }
}

/// The Preset menu and what you typed in each of its examples, so choosing another one and coming back loses nothing.
public struct TapeShelf: Sendable {
    public private(set) var picked = ""
    public private(set) var text: TapeText?
    /// Your own names and numbers, which every OpenClaw example starts with.
    public private(set) var kept: TapeMine?
    private var presets: [TapePreset] = [], worlds: [TapeWorld] = []
    /// Examples you have changed, whose world is no longer offered.
    private var held: [TapeExample] = []
    /// The texts of the examples that are not on the screen.
    private var drafts: [TapeExample.ID: TapeText] = [:]

    public init(kept: TapeMine? = nil) { self.kept = kept }

    public var examples: [TapeExample] { TapeExample.all(presets, in: worlds) + held }
    public var chosen: TapeExample? { examples.first { $0.id == picked } }
    public var hasWorlds: Bool { !worlds.isEmpty }
    /// The chosen OpenClaw example as it starts.
    public var example: TapeConfig? { if case .claw(let config) = chosen?.start(own: kept) { config } else { nil } }

    /// Only one of these two is there at a time. Setting the other one, as a text field may do a moment late, does nothing.
    public var config: TapeConfig? {
        get { if case .claw(let config) = text { config } else { nil } }
        set { if let newValue, config != nil { text = .claw(newValue) } }
    }
    public var run: TapeRun? {
        get { if case .run(let run) = text { run } else { nil } }
        set { if let newValue, run != nil { text = .run(newValue) } }
    }

    /// The website's examples have loaded.
    public mutating func open(_ presets: [TapePreset]) { self.presets = presets }

    public mutating func choose(_ id: TapeExample.ID) {
        guard id != picked, let example = examples.first(where: { $0.id == id }) else { return }
        drafts[picked] = text
        picked = id
        text = drafts.removeValue(forKey: id) ?? example.start(own: kept)
    }

    /// The chosen example afresh.
    public mutating func reset() { text = chosen?.start(own: kept) }

    /// Keeps these as your own, or none. The examples' own texts follow, so their mentions still match the fields.
    public mutating func keep(_ mine: TapeMine?) {
        drafts[picked] = text
        for example in examples {
            guard let draft = drafts[example.id], let old = example.start(own: kept), let new = example.start(own: mine) else { continue }
            drafts[example.id] = draft.followed(from: old, to: new)
        }
        kept = mine
        text = drafts.removeValue(forKey: picked)
    }

    /// The dossier changed. What you have not touched follows it.
    public mutating func know(_ dossier: [World]) {
        let found = TapeWorld.pick(from: dossier)
        guard found != worlds else { return }
        let before = examples
        drafts[picked] = text
        (worlds, held) = (found, [])
        let offered = examples
        var moved: (example: TapeExample, text: TapeText)?
        for example in before {
            guard let draft = drafts.removeValue(forKey: example.id) else { continue }
            guard let next = example.moved(draft, own: kept, to: offered) else {
                held.append(example)
                drafts[example.id] = draft
                continue
            }
            // Only the one on the screen goes to another world. An untouched one elsewhere has nothing to keep.
            if next.example.id == example.id { drafts[example.id] = next.text } else if example.id == picked { moved = next }
        }
        if let moved { picked = moved.example.id }
        text = drafts.removeValue(forKey: picked) ?? moved?.text
    }
}
