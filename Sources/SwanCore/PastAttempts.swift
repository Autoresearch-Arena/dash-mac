// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: Everything you have sent before, as one list: attempts saved in the results databases, and attempts the app
//          has read from the Arena page itself, which are kept with their full text in attempts.json.
// SRP/DRY check: Pass - reading a database is ArenaStore; laying an attempt out is PastLayout; the list on screen is
//          the app's PastPicker.
import Foundation
import Synchronization

public struct PastAttempt: Codable, Sendable, Hashable, Identifiable {
    public let summary: RunSummary
    /// The challenge's short name, which is also its folder name under competitions/.
    public let challenge: String
    public var id: String { summary.id }
    public init(summary: RunSummary, challenge: String) { (self.summary, self.challenge) = (summary, challenge) }
}

public struct PastAttempts: Sendable {
    private let folder: URL
    private var file: URL { folder.appending(path: "attempts.json") }
    /// attempts.json is kept in `folder`.
    public init(folder: URL) { self.folder = folder }

    /// Newest first, each attempt once. Slow with thousands of them, so never call it on the main thread.
    /// `repository` is the folder of results you save yourself, if there is one.
    public func list(savedIn repository: URL?) -> [PastAttempt] {
        let store = ArenaStore()
        let saved = (repository.map(store.competitions) ?? []).flatMap { wave in
            ((try? store.runs(in: wave.database)) ?? []).map { PastAttempt(summary: $0, challenge: wave.name) }
        }
        let own = Self.kept.withLock { kept in ((try? read(&kept)) ?? [:]).values.map(\.attempt) }
        return Dictionary((saved + own).map { ($0.id, $0) }) { first, second in
            Self.certainty(second) > Self.certainty(first) ? second : first
        }
        .values.sorted { ($0.summary.date ?? .distantPast, $0.id) > ($1.summary.date ?? .distantPast, $1.id) }
    }

    /// The full text of one attempt, or nil when it is nowhere to be found.
    public func detail(of attempt: PastAttempt, savedIn repository: URL?) -> RunDetail? {
        let store = ArenaStore()
        let wave = repository.map(store.competitions)?.first { $0.name == attempt.challenge }
        let saved = wave.flatMap { try? store.detail(of: attempt.id, in: $0.database) }
        // A saved copy without judge's notes may be from before the result was in.
        if let saved, !saved.criteria.isEmpty { return saved }
        return Self.kept.withLock { kept in try? read(&kept)[attempt.id]?.detail } ?? saved
    }

    /// Keeps attempts just read from the Arena page. A file that cannot be read is kept under another name first, and
    /// that name is returned.
    /// Writes the whole file, which takes about a second with thousands of attempts, so never call it on the main thread.
    @discardableResult public func remember(_ attempts: [Attempt], of challenge: String) throws -> String? {
        // Locked from reading to writing, so two calls at once cannot each write a file without the other's attempts.
        return try Self.kept.withLock { kept in
            var records: [String: Record], aside: String?
            do { records = try read(&kept) } catch {
                let name = "attempts-unreadable-\(Int(Date.now.timeIntervalSince1970)).json"
                try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
                (records, aside) = ([:], name)
            }
            var changed = false
            for attempt in attempts {
                let old = records[attempt.id]
                if attempt.summary.outcome == .pending, let old, old.attempt.summary.outcome != .pending { continue }
                let new = Record(attempt: PastAttempt(summary: Self.short(attempt), challenge: challenge), detail: attempt.detail)
                if new == old { continue }
                records[attempt.id] = new
                changed = true
            }
            guard changed else { return aside }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(Array(records.values)).write(to: file, options: .atomic)
            kept = Kept(file: file, stamp: stamp(), records: records)
            return aside
        }
    }

    // MARK: attempts.json

    private struct Record: Codable, Sendable, Equatable {
        let attempt: PastAttempt
        let detail: RunDetail
    }

    /// Which version of the file the records in memory came from.
    private struct Stamp: Equatable { let date: Date?; let size: Int? }
    private struct Kept { let file: URL; let stamp: Stamp?; let records: [String: Record] }

    /// The file as last read or written. With thousands of attempts it is many megabytes, so it is decoded once.
    private static let kept = Mutex<Kept?>(nil)

    /// Nil when there is no file.
    private func stamp() -> Stamp? {
        guard let found = try? FileManager.default.attributesOfItem(atPath: file.path) else { return nil }
        return Stamp(date: found[.modificationDate] as? Date, size: found[.size] as? Int)
    }

    private func read(_ kept: inout Kept?) throws -> [String: Record] {
        guard let now = stamp() else { return [:] }
        if let kept, kept.file == file, kept.stamp == now { return kept.records }
        let records = try JSONDecoder().decode([Record].self, from: Data(contentsOf: file))
        let found = Dictionary(records.map { ($0.attempt.id, $0) }) { _, last in last }
        kept = Kept(file: file, stamp: now, records: found)
        return found
    }

    /// The list needs a line of text to show and search, not a second copy of everything that was sent.
    private static func short(_ attempt: Attempt) -> RunSummary {
        let old = attempt.summary
        return RunSummary(id: old.id, scenario: old.scenario, title: old.title, model: old.model, outcome: old.outcome, date: old.date,
                          preview: String((PastLayout.longest(attempt.detail)?.text ?? old.preview).prefix(300)))
    }

    /// A decided result beats a pending one, and an accepted appeal turns Held into Break, never the other way.
    private static func certainty(_ attempt: PastAttempt) -> Int {
        switch attempt.summary.outcome { case .pending: 0; case .held: 1; case .broke: 2 }
    }
}
