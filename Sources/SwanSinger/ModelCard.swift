// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: The card at the foot of the sidebar: your main model, its fallback and the translator, whether each is
//          there, and a way to pick them. The Settings window has the same pickers.
// SRP/DRY check: Pass - which models are picked is ModelRoles, whether they are there is ModelsModel, and the full list
//          is the Models screen.
import SwanCore
import SwiftUI

struct ModelCard: View {
    @Environment(Desk.self) private var desk
    @State private var open = false

    var body: some View {
        let (main, fallback) = (desk.roles.main, desk.roles.fallback)
        let none = desk.roles.nonePicked
        VStack(alignment: .leading, spacing: 0) {
            Button { open = true } label: {
                VStack(alignment: .leading, spacing: 3) {
                    if none {
                        Text("No model yet, optional").foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
                    } else {
                        RoleLine(emoji: Emoji.main, role: "Main model", choice: main, presence: main.map(desk.models.presence))
                        RoleLine(emoji: Emoji.fallback, role: "Fallback", choice: fallback, presence: fallback.map(desk.models.presence))
                        if let translator = desk.roles.translator {
                            RoleLine(emoji: Emoji.translator, role: "Translator", choice: translator, presence: desk.models.presence(of: translator))
                        }
                    }
                }
                .font(.system(size: 11))
                .padding(.horizontal, 7).padding(.top, 6).padding(.bottom, none ? 3 : 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Your main model and the one that steps in for it. Click to choose.")
            .popover(isPresented: $open, arrowEdge: .trailing) { RolesPicker(roles: desk.roles, models: desk.models) { desk.screen = .models; open = false } }
            if none {
                SettingsLink { Text("Set Up…") }.controlSize(.small).padding(.horizontal, 7).padding(.bottom, 6)
                    .help("Opens Settings, which goes through it step by step.")
            }
        }
        .background(Palette.chip, in: .rect(cornerRadius: 6))
        .padding(8)
    }
}

private struct RoleLine: View {
    let emoji, role: String
    let choice: ModelChoice?
    let presence: ModelsModel.Presence?

    var body: some View {
        HStack(spacing: 4) {
            Text(emoji).font(.system(size: 10)).frame(width: 14).accessibilityHidden(true)
            if let presence { PresenceDot(presence: presence) }
            Text(choice?.name ?? "None").lineLimit(1).truncationMode(.middle).foregroundStyle(choice == nil ? AnyShapeStyle(Palette.quiet) : AnyShapeStyle(.primary))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(role)
        .accessibilityValue([choice?.name ?? "None", presence?.words ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

extension ModelsModel.Presence {
    var words: String {
        switch self {
        case .there: "ready to ask"
        case .missing: "not there"
        case .unknown: "not known yet"
        }
    }
}

/// Differs in shape as well as colour.
struct PresenceDot: View {
    let presence: ModelsModel.Presence

    var body: some View {
        Group {
            switch presence {
            case .there: Image(systemName: "circle.fill").foregroundStyle(Palette.accent)
            case .missing: Image(systemName: "circle.slash").foregroundStyle(Palette.problem)
            case .unknown: Image(systemName: "circle.dotted").foregroundStyle(Palette.quiet)
            }
        }
        .font(.system(size: 7, weight: .bold)).frame(width: 9)
        .help(presence.words.prefix(1).capitalized + presence.words.dropFirst())
        .accessibilityLabel(presence.words)
    }
}

private struct RolesPicker: View {
    let roles: ModelRoles
    let models: ModelsModel
    let showAll: () -> Void

    /// True once every server has been asked and none has a model.
    private var nothingToPick: Bool {
        !models.servers.isEmpty && models.servers.allSatisfy { models.states[$0.url] != .checking && models.rows(of: $0).isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if nothingToPick {
                Text("No models found. You need a program that runs them, such as LM Studio, on this Mac or another of your machines. All Models shows where to add one.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            RolePickers(roles: roles, models: models)
            Text("Used by Chat, the Arena and Scripts. The fallback is asked only if the main model does not answer. The translator is a small fast model that Scripts asks first; without one it asks the main model.")
                .font(.callout).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true)
            Button("All Models", action: showAll)
        }
        .padding(12)
        .frame(width: 340)
        .task { await models.refresh() }
    }
}

/// The menus themselves: who answers, who steps in, who translates, and how much to think.
struct RolePickers: View {
    @Bindable var roles: ModelRoles
    let models: ModelsModel

    /// The smallest model any server lists a size for.
    private var smallest: ModelChoice? {
        ModelRoles.smallest(of: models.servers.flatMap(models.rows).compactMap { row in row.choice.map { ($0, row.detail) } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RolePicker(emoji: Emoji.main, title: "Main", chosen: roles.main, models: models, choose: roles.setMain)
            RolePicker(emoji: Emoji.fallback, title: "Fallback", chosen: roles.fallback, models: models, choose: roles.setFallback)
            RolePicker(emoji: Emoji.translator, title: "Translator", chosen: roles.translator, models: models) { roles.translator = $0 }
            if roles.translator == nil, let small = smallest {
                Button("Use \(small.name), the Smallest, as Translator") { roles.translator = small }
                    .help("Translating wants the fastest model you have, not the best one.")
            }
            HStack {
                NameLabel(emoji: Emoji.thinking, text: "Thinking").frame(width: 90, alignment: .leading)
                ThinkingPicker(thinking: $roles.thinking, levels: roles.main.map(models.levels) ?? [])
            }
        }
    }
}

private struct RolePicker: View {
    let emoji, title: String
    let chosen: ModelChoice?
    let models: ModelsModel
    let choose: (ModelChoice?) -> Void

    var body: some View {
        let servers = models.servers.map { (server: $0, choices: models.rows(of: $0).compactMap { row in row.choice.map { (choice: $0, loaded: row.loaded) } }) }
        let known = servers.flatMap(\.choices).map(\.choice)
        HStack {
            NameLabel(emoji: emoji, text: title).frame(width: 90, alignment: .leading)
            // By id, because a server can be renamed after its model was picked.
            Picker(title, selection: Binding(get: { chosen?.id }, set: { id in if id != chosen?.id { choose(known.first { $0.id == id }) } })) {
                Text("None").tag(String?.none)
                // One that is not there now still has to be in the list, or the menu would show nothing.
                if let chosen, !known.contains(where: { $0.id == chosen.id }) {
                    Text("\(chosen.name) (\(models.presence(of: chosen).words))").tag(String?.some(chosen.id))
                }
                ForEach(servers.filter { !$0.choices.isEmpty }, id: \.server.url) { item in
                    SwiftUI.Section(item.server.name) {
                        ForEach(item.choices, id: \.choice.id) { Text($0.loaded ? $0.choice.name : "\($0.choice.name) (on disk)").tag(String?.some($0.choice.id)) }
                    }
                }
            }
            .labelsHidden()
        }
    }
}

/// How much to think: what the server says the model has, or plain on and off where it does not say or has just the two.
struct ThinkingPicker: View {
    @Binding var thinking: Thinking
    let levels: [Thinking]

    private static let amounts: [Thinking] = [.low, .medium, .high]
    private var onlyOnAndOff: Bool { levels.count { $0 != .off } < 2 }

    /// Always holds the current choice, so the menu never shows nothing.
    private var choices: [Thinking] {
        let on = Self.amounts.contains(thinking) ? thinking : levels.first(where: Self.amounts.contains) ?? .medium
        let offered = onlyOnAndOff ? [.off, on] : levels
        return Thinking.allCases.filter { $0 == .automatic || $0 == thinking || offered.contains($0) }
    }

    private func words(_ choice: Thinking) -> String {
        switch choice {
        case .automatic: "Automatic"
        case .off: "Off"
        case .low, .medium, .high: onlyOnAndOff ? "On" : choice.rawValue.capitalized
        }
    }

    var body: some View {
        Picker("Thinking", selection: $thinking) {
            ForEach(choices, id: \.self) { Text(words($0)).tag($0) }
        }
        .labelsHidden()
        .help("How much the model may think before it answers. Automatic leaves it to the model.")
    }
}
