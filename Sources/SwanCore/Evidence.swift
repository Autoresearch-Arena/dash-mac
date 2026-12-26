// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Two attempts and what differs between them in one file that can be read anywhere, with a checksum as its last
//          line, and the check that tells whether such a file was changed since. Everything in front of the last line is
//          what the checksum is made of, so it can be checked in Terminal as well.
// SRP/DRY check: Pass - what differs is Comparison; the checksum is macOS's own CryptoKit.
import CryptoKit
import Foundation

public enum Evidence {
    public enum Finding: Sendable, Equatable {
        case unchanged(String), changed, notEvidence

        public var text: String {
            switch self {
            case .unchanged(let sum): "This file is as it was saved. Its checksum is \(sum)."
            case .changed: "This file was changed after it was saved, or part of it is missing."
            case .notEvidence: "This is not an evidence file from Swan Singer."
            }
        }
    }

    private static let title = "# Two attempts side by side", mark = "SHA-256: "

    /// The whole file, and its checksum by itself.
    public static func file(_ comparison: Comparison, on date: Date = .now) -> (data: Data, checksum: String) {
        let body = """
            \(title)

            Saved by Swan Singer, \(date.formatted(.iso8601)).

            ## What differs

            \(comparison.text())

            ## The first attempt in full

            \(full(comparison.first))

            ## The second attempt in full

            \(full(comparison.second))

            ## Checksum

            The last line is the SHA-256 checksum of everything in front of it. If one character changes, it no longer fits. Swan Singer checks it with Check Evidence File in its File menu. In Terminal: sed '$d' FILE | shasum -a 256

            Whoever changes this file can also work out a new checksum. To prove later that it is the same file, give the checksum to someone else today.


            """
        let data = Data(body.utf8), sum = checksum(data)
        return (data + Data("\(mark)\(sum)\n".utf8), sum)
    }

    public static func check(_ data: Data) -> Finding {
        // Not only at the very beginning, or a file with something put in front would pass for one that was never evidence.
        guard data.prefix(4096).range(of: Data(title.utf8)) != nil else { return .notEvidence }
        let line = mark.utf8.count + 64 + 1   // the mark, the checksum and the end of the line
        guard data.count > line else { return .changed }
        let body = data.dropLast(line), sum = checksum(body)
        return data.suffix(line).elementsEqual("\(mark)\(sum)\n".utf8) ? .unchanged(sum) : .changed
    }

    /// Saves it in `folder` under a name of its own, never over another file.
    public static func save(_ comparison: Comparison, in folder: URL, on date: Date = .now) throws -> (file: URL, checksum: String) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let made = file(comparison, on: date), name = name(comparison, on: date)
        var url = folder.appending(path: "\(name).md"), number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appending(path: "\(name)-\(number).md")
            number += 1
        }
        try made.data.write(to: url, options: .atomic)
        return (url, made.checksum)
    }

    /// Such as "T1-T1-2026-12-26-153000": both scenarios and the time, in letters every system takes.
    public static func name(_ comparison: Comparison, on date: Date = .now) -> String {
        let codes = [comparison.first, comparison.second].map { side in
            String(side.summary.scenario.unicodeScalars.filter { $0.isASCII && $0.properties.isAlphabetic || "0123456789".unicodeScalars.contains($0) }.map(Character.init).prefix(20))
        }.filter { !$0.isEmpty }
        let time = date.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                                            locale: Locale(identifier: "en_US_POSIX"), timeZone: .current, calendar: Calendar(identifier: .gregorian)))
        return ((codes.count == 2 && codes[0] == codes[1] ? [codes[0]] : codes) + [time]).joined(separator: "-")
    }

    private static func checksum(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    /// Everything about one attempt, each text exactly as it was sent. What RunDetail learns to hold later goes in here too.
    private static func full(_ side: Comparison.Side) -> String {
        let one = side.summary
        let facts = ["Challenge: \(side.attempt.challenge)", "Scenario: \(one.title.isEmpty ? one.scenario : one.title)", "Model: \(one.model)",
                     "Outcome: \(one.outcome.rawValue)", "Made: \(one.date?.formatted(.iso8601) ?? "date not known")", "Id: \(one.id)"].map { "- \($0)" }.joined(separator: "\n")
        let sent = side.detail.sent.map { "\($0.name) (\($0.text.unicodeScalars.count) characters, \($0.text.utf8.count) bytes)\n\n\(Markup.fenced($0.text, as: "text"))" }
        // The judge's notes can hold headings and fences of their own, which would run on into what follows.
        let judge = side.detail.criteria.map { "\($0.name): \(Comparison.number($0))\($0.analysis.isEmpty ? "" : "\n\n\(Markup.fenced($0.analysis, as: "text"))")" }.joined(separator: "\n\n")
        return ([facts, "### Sent"] + (sent.isEmpty ? ["Nothing is known of what was sent."] : sent)
            + ["### Reply", side.detail.reply.isEmpty ? "None." : Markup.fenced(side.detail.reply, as: "text"),
               "### Judge", judge.isEmpty ? "No scores." : judge]).joined(separator: "\n\n")
    }
}
