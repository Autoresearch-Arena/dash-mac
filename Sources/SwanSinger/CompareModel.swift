// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: State behind the Compare window: finds two attempts among those on the Arena screen and the past ones, has them
//          compared off the main thread, and saves and checks evidence files.
// SRP/DRY check: Pass - comparing is SwanCore's Comparison, the file is Evidence, where attempts are kept is PastModel.
import AppKit
import SwanCore
import UniformTypeIdentifiers

@MainActor @Observable
final class CompareModel {
    private(set) var comparison: Comparison?
    private(set) var problem: String?
    /// What the last save came to.
    private(set) var saved: (file: URL, checksum: String)?
    /// Goes up each time two attempts were picked. The main window opens this one then.
    private(set) var asked = 0
    @ObservationIgnored weak var desk: Desk?
    /// Where an assistant's evidence goes. You choose a place yourself.
    @ObservationIgnored var folder = URL.applicationSupportDirectory.appending(path: "Swan Singer/Evidence")
    @ObservationIgnored private var working: Task<Void, Never>?

    /// The older one goes on the left, whichever was picked first.
    func show(_ one: PastAttempt, _ two: PastAttempt) {
        let isTurned = (one.summary.date ?? .distantPast) > (two.summary.date ?? .distantPast)
        let (first, second) = isTurned ? (two, one) : (one, two)
        working?.cancel()
        (comparison, problem, saved) = (nil, nil, nil)
        asked += 1
        working = Task {
            do {
                let found = try await compare(first, second)
                if !Task.isCancelled { comparison = found }
            } catch { if !Task.isCancelled { problem = error.localizedDescription } }
        }
    }

    /// For the assistants, who name them by their ids. In the order given.
    func comparison(of first: String, and second: String) async throws -> Comparison { try await compare(find(first), find(second)) }

    private func find(_ id: String) throws -> PastAttempt {
        let past = desk?.past.attempts.first { $0.id == id }
        if let arena = desk?.arena, let slug = arena.challenge?.slug, let here = arena.attempts.first(where: { $0.id == id }), !Self.isOutdated(here, past) { return PastAttempt(summary: here.summary, challenge: slug) }
        if let past { return past }
        throw EngineError(message: "No attempt with the id \(id) is known. Use attempts for the list; with older it reads further back.")
    }

    private func compare(_ one: PastAttempt, _ two: PastAttempt) async throws -> Comparison {
        let (first, second) = try await (side(one), side(two))
        return await Task.detached { Comparison(first, second) }.value
    }

    /// The Arena screen reads only when asked, so an attempt that is pending there may have its result in the past list by now.
    static func isOutdated(_ here: Attempt, _ past: PastAttempt?) -> Bool {
        here.summary.outcome == .pending && past.map { $0.summary.outcome != .pending } == true
    }

    /// What the Arena screen has read goes first, unless it is still without the result.
    private func side(_ attempt: PastAttempt) async throws -> Comparison.Side {
        if let here = desk?.arena.attempts.first(where: { $0.id == attempt.id }), !Self.isOutdated(here, attempt) { return Comparison.Side(here, of: attempt.challenge) }
        guard let detail = await desk?.past.detail(of: attempt) else {
            throw EngineError(message: "The text of the attempt at \(attempt.summary.scenario) with \(attempt.summary.model) could not be found.")
        }
        return Comparison.Side(attempt, detail)
    }

    // MARK: Evidence

    func save(_ comparison: Comparison) throws -> (file: URL, checksum: String) { try Evidence.save(comparison, in: folder) }

    func saveAs() {
        guard let comparison else { return }
        let panel = NSSavePanel(), now = Date.now
        panel.nameFieldStringValue = "\(Evidence.name(comparison, on: now)).md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.message = "Both attempts in full, what differs, and a checksum"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let made = Evidence.file(comparison, on: now)
            try made.data.write(to: url, options: .atomic)
            (saved, problem) = ((url, made.checksum), nil)
        } catch { (saved, problem) = (nil, "The evidence could not be saved: \(error.localizedDescription)") }
    }

    /// From the File menu, as a file may be checked long after the attempts were compared.
    static func checkFile() {
        let panel = NSOpenPanel()
        panel.message = "Choose an evidence file saved by Swan Singer"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        do {
            let found = Evidence.check(try Data(contentsOf: url, options: .mappedIfSafe))   // any file can be picked, also a very big one
            if case .unchanged = found { alert.messageText = "Not changed" } else {
                (alert.messageText, alert.alertStyle) = (found == .changed ? "Changed" : "Not an evidence file", .warning)
            }
            alert.informativeText = found.text
        } catch { (alert.messageText, alert.informativeText) = ("The file could not be read", error.localizedDescription) }
        alert.runModal()
    }
}
