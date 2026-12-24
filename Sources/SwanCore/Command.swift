// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: Runs one of the helper programs this app uses (LM Studio's, Tailscale's, and the Codex, Claude and
//          Gemini command-line tools for Chat) and returns what it printed. No shell is involved, so nothing in an
//          argument can be run as a command.
// CHANGELOG: 24-December-2026, Claude Fable 5.2 Low - text for the program to read, a folder to run in, errors
//          kept apart from the answer, and stopping when the task that asked is cancelled.
// SRP/DRY check: Pass - the only place a program is started.
import Foundation

/// True while the app only draws a picture of one screen: no program is started and nothing goes out.
enum Quiet { static let on = CommandLine.arguments.contains("--picture") }

enum Command {
    struct Result: Sendable {
        let succeeded: Bool
        let output: Data
        /// What the program wrote as errors, when they were kept apart. Empty otherwise.
        var errors = Data()
        var text: String { String(decoding: output, as: UTF8.self) }
    }

    /// The running program, so that cancelling the task that asked can stop it.
    private final class Running: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var stopped = false
        /// False when the task was cancelled before the program started.
        func hold(_ process: Process) -> Bool { lock.withLock { self.process = process; return !stopped } }
        func stop() { lock.withLock { stopped = true; if process?.isRunning == true { process?.terminate() } } }
        var wasStopped: Bool { lock.withLock { stopped } }
    }

    /// `input` is what the program reads, `folder` where it runs, and `apart` keeps its error text out of the answer.
    static func run(_ program: URL, _ arguments: [String], seconds: Double, input: Data? = nil, folder: URL? = nil,
                    apart: Bool = false, more environment: [String: String] = [:]) async throws -> Result {
        if Quiet.on { throw EngineError(message: "Not while taking a picture.") }
        let running = Running()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global().async {   // waiting for a program blocks its thread
                    // Files, not pipes: LM Studio's helper leaves a program running that would hold a pipe open for good.
                    let base = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                    let (file, errorFile, inputFile) = (base, base.appendingPathExtension("err"), base.appendingPathExtension("in"))
                    defer { for used in [file, errorFile, inputFile] { try? FileManager.default.removeItem(at: used) } }
                    do {
                        try Data().write(to: file)
                        let output = try FileHandle(forWritingTo: file)
                        defer { try? output.close() }
                        var errors = output
                        if apart {
                            try Data().write(to: errorFile)
                            errors = try FileHandle(forWritingTo: errorFile)
                        }
                        defer { if apart { try? errors.close() } }
                        let process = Process()
                        process.executableURL = program
                        process.arguments = arguments
                        process.currentDirectoryURL = folder
                        // Tells Tailscale's app to act as its command-line tool instead of opening a window.
                        process.environment = ProcessInfo.processInfo.environment.merging(["TAILSCALE_BE_CLI": "1"]) { $1 }.merging(environment) { $1 }
                        (process.standardOutput, process.standardError) = (output, errors)
                        if let input {
                            // Owner only: this can be a whole conversation.
                            guard FileManager.default.createFile(atPath: inputFile.path, contents: input, attributes: [.posixPermissions: 0o600]) else {
                                throw EngineError(message: "Could not hand the text to \(program.lastPathComponent).")
                            }
                            process.standardInput = try FileHandle(forReadingFrom: inputFile)
                        } else { process.standardInput = FileHandle.nullDevice }
                        let done = DispatchSemaphore(value: 0)
                        process.terminationHandler = { _ in done.signal() }
                        try process.run()
                        if !running.hold(process) { process.terminate() }
                        if done.wait(timeout: .now() + seconds) == .timedOut {
                            process.terminate()
                            throw EngineError(message: "\(program.lastPathComponent) took too long to answer.")
                        }
                        if running.wasStopped { throw CancellationError() }
                        continuation.resume(returning: Result(succeeded: process.terminationStatus == 0, output: try Data(contentsOf: file),
                                                              errors: apart ? try Data(contentsOf: errorFile) : Data()))
                    } catch { continuation.resume(throwing: error) }
                }
            }
        } onCancel: { running.stop() }
    }
}
