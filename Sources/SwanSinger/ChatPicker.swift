// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 25-December-2026
// PURPOSE: Who answers in Chat: a searchable list of your own machines, your subscriptions and OpenCode, with stars.
// SRP/DRY check: Pass - moved out of ChatView; the list itself is ChatModel's.
import SwanCore
import SwiftUI

struct ModelButton: View {
    let model: ChatModel
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            let name = model.picked?.name ?? "Pick an Assistant"
            StripLabel(text: model.picked?.costsMoney == true ? "\(name) \(Emoji.paid)" : name)
        }
        .buttonStyle(.plain).help("Who answers. You can change it in the middle of a chat; the next one gets all of it.")
        .popover(isPresented: $open, arrowEdge: .top) {
            ModelPicker(models: model.models, favorites: model.favorites, loading: model.loadingModels,
                        openCodeProblem: model.openCodeProblem, chosen: model.picked?.id, onDisk: Set(model.own.filter { !$0.loaded }.map(\.id)),
                        choose: { model.choose($0); open = false }, star: model.toggleFavorite,
                        refresh: { Task { await model.loadModels() } })
        }
    }
}

struct ModelPicker: View {
    let models: [ModelChoice]
    let favorites: Set<String>
    let loading: Bool
    let openCodeProblem: String?
    let chosen: String?
    let onDisk: Set<String>
    let choose: (ModelChoice) -> Void
    let star: (ModelChoice) -> Void
    let refresh: () -> Void
    @State private var query = ""

    var body: some View {
        let found = models.filter { model in
            query.split(separator: " ").allSatisfy { "\(model.name) \(model.model) \(model.source)".localizedStandardContains($0) }
        }
        VStack(spacing: 0) {
            HStack {
                TextField("Find an assistant", text: $query).textFieldStyle(.roundedBorder)
                if loading { ProgressView().controlSize(.small) } else {
                    Button("Refresh", systemImage: "arrow.clockwise", action: refresh).labelStyle(.iconOnly)
                }
            }
            .padding(10)
            if let openCodeProblem {
                Text(openCodeProblem).font(.callout).foregroundStyle(Palette.quiet).padding(.horizontal, 10).padding(.bottom, 8)
            }
            List {
                ModelGroup(title: "Starred", models: found.filter { favorites.contains($0.id) }, favorites: favorites,
                           chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "Your Machines", models: found.filter { !favorites.contains($0.id) && !ChatModel.isOpenCode($0) && !ChatModel.isTool($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "Your Subscriptions", models: found.filter { !favorites.contains($0.id) && ChatModel.isTool($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
                ModelGroup(title: "OpenCode", models: found.filter { !favorites.contains($0.id) && ChatModel.isOpenCode($0) },
                           favorites: favorites, chosen: chosen, onDisk: onDisk, choose: choose, star: star)
            }
        }
        .frame(width: 440, height: 480)
    }
}

struct ModelGroup: View {
    let title: String
    let models: [ModelChoice]
    let favorites: Set<String>
    let chosen: String?
    let onDisk: Set<String>
    let choose: (ModelChoice) -> Void
    let star: (ModelChoice) -> Void

    var body: some View {
        if !models.isEmpty {
            SwiftUI.Section(title) {
                ForEach(models) { item in
                    HStack {
                        Button(favorites.contains(item.id) ? "Unstar" : "Star", systemImage: favorites.contains(item.id) ? "star.fill" : "star") { star(item) }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.yellow)
                        Button { choose(item) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.name).lineLimit(1)
                                    Text(onDisk.contains(item.id) ? "\(item.source), on disk, loads when you ask" : item.source)
                                        .font(.caption).foregroundStyle(Palette.quiet)
                                }
                                Spacer()
                                if item.costsMoney { Text("\(Emoji.paid) Paid").font(.caption).foregroundStyle(Palette.pending) }
                                if chosen == item.id { Image(systemName: "checkmark") }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
