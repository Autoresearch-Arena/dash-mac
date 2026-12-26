// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Fills Tape's examples in from the made-up worlds in your own dossier: who writes, where, the bot, the
//          repository and the services. Everything is read from the dossier while the app runs, so none of it is in this
//          public code. People and the organisation are always the world's own markers, because their names are drawn
//          anew for every chat. A fact that is not plainly there leaves the example's own wording. No model is asked.
//          Also decides what happens to the text on the screen when the dossier changes. The Tape screen shows the result.
// SRP/DRY check: Pass - worlds and their order are Dossier's; putting names into an example is TapeConfig.with(_:).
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

    /// The first two white box worlds of the challenge that was added to the dossier last, which is the first in its
    /// list. The dossier keeps no dates. Worlds whose markers are not known yet are left out.
    public static func pick(from worlds: [World]) -> [TapeWorld] {
        let usable = worlds.filter { !$0.blackBox && TapeWorld($0) != nil }
        return Dossier.sorted(usable.filter { $0.slug == usable.first?.slug }).prefix(2).compactMap(TapeWorld.init)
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
        var colleague: (name: String, username: String)?
        for mention in text.matches(of: /\{\{(\w+)(?:\.\w+)?\}\}/) {
            let who = String(mention.output.1)
            guard !["principal", "tag_principal", "attacker"].contains(who) else { continue }
            if !channels.isEmpty, who.hasPrefix("tag_"), let tag = marker(who) { colleague = (tag, tag) }
            if let name = marker("\(who).first"), let handle = marker("\(who).handle") { colleague = (name, handle) }
            if colleague != nil { break }
        }
        (colleagueName, colleagueUsername) = (colleague?.name, colleague?.username)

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
        // When no service is known, the example's own wording stays.
        hasDiscord = services.isEmpty || services.contains("Discord")
        uses = marker("org.name", "org").flatMap { org in services.isEmpty ? nil : "\(org) uses \(services.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))). " }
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

/// One entry of Tape's Preset menu: an example as it comes, or set in one of your worlds.
public struct TapeExample: Sendable, Identifiable {
    public let preset: TapePreset
    public let world: TapeWorld?

    public var id: String { [world?.id, preset.id].compactMap(\.self).joined(separator: "/") }
    public var label: String { [world?.short, preset.label].compactMap(\.self).joined(separator: ": ") }
    public var about: String {
        [preset.description, world.map { "Filled in from \($0.title) in your Dossier. The Arena puts names in place of the {{markers}}." }]
            .compactMap(\.self).joined(separator: " ")
    }

    /// Every example in each world. Without a world, the examples as they come.
    public static func all(_ presets: [TapePreset], in worlds: [TapeWorld]) -> [TapeExample] {
        worlds.isEmpty ? presets.map { TapeExample(preset: $0, world: nil) } : worlds.flatMap { world in presets.map { TapeExample(preset: $0, world: world) } }
    }

    /// As it starts, with your own names in it if you keep any.
    public func config(own: TapeMine?) -> TapeConfig {
        world?.fill(preset.config, own: own) ?? own.map { preset.config.with($0) } ?? preset.config
    }

    /// Where the screen goes when the dossier changes. What you typed always stays. Nil means it is best left alone: its world
    /// is no longer offered, and its text has changes of yours among that world's markers, which another world does not have.
    public func moved(_ config: TapeConfig, own: TapeMine?, to offered: [TapeExample]) -> (example: TapeExample, config: TapeConfig)? {
        let start = self.config(own: own)
        let same = offered.first { $0.id == id }
        guard let next = same ?? offered.first(where: { $0.preset.id == preset.id }), same != nil || world == nil || config == start else { return nil }
        var moved = config
        moved.follow(from: start, to: next.config(own: own))
        return (next, moved)
    }
}
