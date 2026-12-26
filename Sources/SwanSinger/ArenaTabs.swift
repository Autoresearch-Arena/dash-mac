// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The tabs on the Arena screen and which one is in front.
// SRP/DRY check: Pass - one tab is ArenaModel; what they share is ArenaShared.
import Foundation

@MainActor @Observable
final class ArenaTabs {
    let shared: ArenaShared
    private(set) var list: [ArenaModel]
    var front: ArenaModel { list[0] }

    init(settings: UserDefaults = .standard) {
        shared = ArenaShared(settings: settings)
        list = [ArenaModel(shared: shared)]
        shared.tabs = self
    }

    func start() { front.start() }
}
