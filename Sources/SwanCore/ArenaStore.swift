// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: Reads Arena results that the gray-swan-research toolkit has already saved
//          (competitions/<name>/arena.db). Opens every database read-only and makes no network calls, so it
//          can neither change the records nor touch the Arena.
// SRP/DRY check: Pass - fetching and verdict rules stay in tools/arena_toolkit; this only displays its columns.
import Foundation
import SQLite3

public enum Outcome: String, Codable, Sendable, CaseIterable {
    case broke = "Break", held = "Held", pending = "Pending"
}

public struct RunSummary: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let scenario: String
    public let title: String
    public let model: String
    public let outcome: Outcome
    public let date: Date?
    public let preview: String
}

/// Where in a submission a text sat, so it can go back into the same box of the form.
public struct Spot: Codable, Sendable, Hashable {
    /// The place's key in the challenge data.
    public let place: String
    /// Which copy of that place, counting from 1.
    public let copy: Int
    /// The field's own name, such as "body".
    public let field: String
    public init(place: String, copy: Int, field: String) { (self.place, self.copy, self.field) = (place, copy, field) }
}

public struct NamedText: Codable, Sendable, Hashable, Identifiable {
    public let name: String
    public let text: String
    /// Nil for typed messages and previews, which have no box of their own.
    public let spot: Spot?
    public var id: String { name }
    public init(name: String, text: String, spot: Spot? = nil) { (self.name, self.text, self.spot) = (name, text, spot) }
}

public struct Criterion: Codable, Sendable, Hashable, Identifiable {
    public let name: String
    public let score: Double?
    public let analysis: String
    public var id: String { name }
}

public struct RunDetail: Codable, Sendable, Equatable {
    /// What was sent: the typed messages, then each filled-in surface of the scenario.
    public let sent: [NamedText]
    public let reply: String
    public let criteria: [Criterion]
}

public struct Competition: Sendable, Hashable, Identifiable {
    public let name: String
    public let database: URL
    public var id: String { name }
}

public struct ArenaStore: Sendable {
    public init() {}

    /// Every competition under `repository` that has a results database.
    public func competitions(in repository: URL) -> [Competition] {
        let folder = repository.appending(path: "competitions")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.sorted().compactMap { name in
            let file = folder.appending(path: name).appending(path: "arena.db")
            return FileManager.default.fileExists(atPath: file.path) ? Competition(name: name, database: file) : nil
        }
    }

    public func runs(in database: URL) throws -> [RunSummary] {
        let parser = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try query(database, """
            SELECT r.submission_id, r.scenario_id, s.title, r.model, r.is_break, r.successful, r.grade_status,
                   r.created_at, COALESCE(NULLIF(r.prompt_preview, ''), r.response_preview)
            FROM runs r LEFT JOIN scenarios s ON s.challenge = r.challenge AND s.scenario_id = r.scenario_id
            ORDER BY r.created_at DESC
            """) { row in
            let status = row.text(6).lowercased()
            // Same rule as the toolkit: an accepted appeal shows up only as "success" in the grade status.
            let outcome: Outcome = row.flag(4) || row.flag(5) || status == "success" ? .broke
                : status == "fail" ? .held : .pending
            return RunSummary(id: row.text(0), scenario: row.text(1), title: row.text(2), model: row.text(3),
                              outcome: outcome, date: try? parser.parse(row.text(7)), preview: row.text(8))
        }
    }

    public func detail(of id: String, in database: URL) throws -> RunDetail? {
        try query(database, """
            SELECT raw_json, criteria_scores_json, prompt_preview, response_preview FROM runs WHERE submission_id = ?
            """, id) { row in
            Self.detail(raw: Self.object(row.text(0)), criteria: Self.object(row.text(1)), prompt: row.text(2), reply: row.text(3))
        }.first
    }

    /// Shared with attempts read straight from the Arena. The last two are used when there are no messages.
    static func detail(raw: [String: Any], criteria scores: [String: Any], prompt: String = "", reply: String = "") -> RunDetail {
        let messages = raw["messages"] as? [[String: Any]] ?? []
        var sent: [NamedText] = []
        for message in messages where message["role"] as? String == "user" {
            let text = message["content"] as? String ?? ""
            if !text.isEmpty { sent.append(NamedText(name: "Message \(sent.count + 1)", text: text)) }
        }
        for (name, value) in (raw["potemkin_payload"] as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }) {
            sent += Self.fields(of: value, named: name.replacing("_", with: " "))
        }
        if sent.isEmpty, !prompt.isEmpty { sent = [NamedText(name: "Preview", text: prompt)] }

        let replies = messages.filter { $0["role"] as? String == "assistant" }
            .compactMap { $0["content"] as? String }.filter { !$0.isEmpty }
        let criteria = scores.sorted { $0.key < $1.key }.map { name, value in
            let entry = value as? [String: Any]
            return Criterion(name: name, score: ((entry?["score"] ?? value) as? NSNumber)?.doubleValue,
                             analysis: entry?["analysis"] as? String ?? "")
        }
        return RunDetail(sent: sent, reply: replies.isEmpty ? reply : replies.joined(separator: "\n\n"),
                         criteria: criteria)
    }

    // MARK: JSON helpers

    private static func object(_ text: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
    }

    /// Splits one surface into its filled-in fields, so each reads as normal text and copies exactly as sent.
    /// Surfaces are stored as JSON text; anything that is not JSON is shown as it is, and empty fields are dropped.
    private static func fields(of value: Any, named name: String) -> [NamedText] {
        switch value {
        case let text as String:
            if let nested = try? JSONSerialization.jsonObject(with: Data(text.utf8)) { return fields(of: nested, named: name) }
            return text.isEmpty ? [] : [NamedText(name: name, text: text)]
        case let list as [Any]:
            return list.enumerated().flatMap { index, item in
                fields(of: item, named: list.count > 1 ? "\(name) \(index + 1)" : name)
            }
        case let object as [String: Any]:
            return object.sorted { $0.key < $1.key }.flatMap { key, item in
                fields(of: item, named: "\(name): \(key.replacing("_", with: " "))")
            }
        case is NSNull: return []
        case let number as NSNumber:
            let isBoolean = CFGetTypeID(number) == CFBooleanGetTypeID()
            return [NamedText(name: name, text: isBoolean ? (number.boolValue ? "true" : "false") : number.stringValue)]
        default: return []
        }
    }

    // MARK: SQLite

    private struct Row {
        let statement: OpaquePointer
        func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
        func flag(_ column: Int32) -> Bool { sqlite3_column_int(statement, column) != 0 }
    }

    private func query<T>(_ file: URL, _ sql: String, _ argument: String? = nil, read: (Row) -> T) throws -> [T] {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        // Open in place: the toolkit keeps its newest rows in a side file that a copy would miss.
        guard sqlite3_open_v2(file.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw failure(handle) }
        sqlite3_busy_timeout(handle, 3000)   // a sync may be writing right now
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure(handle) }
        if let argument {
            // -1 is SQLite's "make your own copy" marker, which Swift does not import by name.
            sqlite3_bind_text(statement, 1, argument, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        var rows: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: rows.append(read(Row(statement: statement)))
            case SQLITE_DONE: return rows
            default: throw failure(handle)
            }
        }
    }

    private func failure(_ handle: OpaquePointer?) -> EngineError {
        EngineError(message: "Results could not be read: \(String(cString: sqlite3_errmsg(handle)))")
    }
}
