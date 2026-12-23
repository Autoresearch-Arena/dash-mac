// Author: Claude Opus 5.6 (Low, later Max)
// Date: 23-December-2026
// PURPOSE: Runs one of the two small helper programs this app uses (LM Studio's and Tailscale's) and returns
//          what it printed. No shell is involved, so nothing in an argument can be run as a command.
// SRP/DRY check: Pass - the only place a program is started.
import Foundation

/// True while the app only draws a picture of one screen: no program is started and nothing goes out.
enum Quiet { static let on = CommandLine.arguments.contains("--picture") }

enum Command {
    struct Result: Sendable { let succeeded: Bool; let output: Data; var text: String { String(decoding: output, as: UTF8.self) } }

    static func run(_ program: URL, _ arguments: [String], seconds: Double) async throws -> Result {
        if Quiet.on { throw EngineError(message: "Not while taking a picture.") }
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {   // waiting for a program blocks its thread
                // A file, not a pipe: LM Studio's helper leaves a program running that would hold a pipe open for good.
                let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: file) }
                do {
                    try Data().write(to: file)
                    let output = try FileHandle(forWritingTo: file)
                    defer { try? output.close() }
                    let process = Process()
                    process.executableURL = program
                    process.arguments = arguments
                    // Tells Tailscale's app to act as its command-line tool instead of opening a window.
                    process.environment = ProcessInfo.processInfo.environment.merging(["TAILSCALE_BE_CLI": "1"]) { $1 }
                    (process.standardOutput, process.standardError) = (output, output)
                    process.standardInput = FileHandle.nullDevice
                    let done = DispatchSemaphore(value: 0)
                    process.terminationHandler = { _ in done.signal() }
                    try process.run()
                    if done.wait(timeout: .now() + seconds) == .timedOut {
                        process.terminate()
                        throw EngineError(message: "\(program.lastPathComponent) took too long to answer.")
                    }
                    continuation.resume(returning: Result(succeeded: process.terminationStatus == 0, output: try Data(contentsOf: file)))
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}
