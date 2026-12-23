// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Makes the mixed text: chooses the pieces off the main thread, changes each one, and remembers what every look
//          made of every piece, so moving the slider never runs a slow name twice.
// SRP/DRY check: Pass - which words change is SwanCore's Mixer, and running a look is ChainRunner; this puts the text together.
import SwanCore
import Foundation

struct MixedText: Sendable {
    var output = ""
    var changes: [MixChange] = []
    /// The pieces that could not be changed, and the first reason.
    var failed = 0
    var reason: String?
}

actor MixRunner {
    private enum Made {
        case text(String)
        case failure(String)
    }

    private let runner: ChainRunner
    private var made: [[UInt8]: Made] = [:]

    init(runner: ChainRunner) { self.runner = runner }

    /// What every word becomes, before anything is run.
    func looks(for words: [MixWord], byHand: [Int: Look], mix: Mix, shuffle: Int) -> [Int: Look] {
        Mixer.looks(for: words, byHand: byHand, mix: mix, shuffle: shuffle)
    }

    func mixed(_ text: String, words: [MixWord], looks: [Int: Look], joins: Bool, byHand: Set<Int>) async throws -> MixedText {
        let whole = text as NSString
        var mixed = MixedText()
        var (read, written) = (0, 0)   // how far in the message and in the mixed text, counted in UTF-16
        func copy(upTo end: Int) {
            mixed.output += whole.substring(with: NSRange(location: read, length: end - read))
            (written, read) = (written + end - read, end)
        }
        for run in Mixer.runs(in: text, words: words, looks: looks, joins: joins) {
            try Task.checkCancellation()
            copy(upTo: run.range.location)
            switch try await change(run) {
            case .failure(let reason):
                mixed.failed += 1
                mixed.reason = mixed.reason ?? reason
            case .text(let new) where !new.utf8.elementsEqual(run.text.utf8):
                let after = NSRange(location: written, length: new.utf16.count)
                mixed.changes.append(MixChange(before: run.range, after: after, isByHand: run.words.contains(where: byHand.contains)))
                mixed.output += new
                (written, read) = (NSMaxRange(after), NSMaxRange(run.range))
            case .text: break   // the look leaves this piece as it is, so it is copied with what follows
            }
        }
        copy(upTo: whole.length)
        return mixed
    }

    private func change(_ run: MixRun) async throws -> Made {
        let key = Self.key(run)
        if let old = made[key] { return old }
        let done = try await runner.run(run.look.steps, on: run.text)
        let new = done.failure.map { Made.failure(Self.plain($0.message)) } ?? .text(done.output)
        if made.count >= 4_000 { made = [:] }
        made[key] = new
        return new
    }

    /// Bytes, because Swift's own comparing treats differently composed accents as equal. The two dividers never occur in text.
    private static func key(_ run: MixRun) -> [UInt8] {
        var key: [UInt8] = []
        for step in run.look.steps {
            key += step.transform.utf8
            if let param = step.param { key.append(0xFE); key += param.utf8 }
            key.append(0xFF)
        }
        return key + run.text.utf8
    }

    /// The engine begins with the number of the step, which this screen does not show.
    private static func plain(_ message: String) -> String { message.replacing(/^step \d+[^:]*: */.ignoresCase(), with: "") }
}
