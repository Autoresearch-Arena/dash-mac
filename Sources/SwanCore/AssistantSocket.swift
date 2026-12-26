// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The private line between the helper an assistant starts and the open app: a socket file in the app's own
//          folder that only your account can use. One call for each connection: the call goes in, the answer comes out, and
//          both ends hang up. Nothing listens on the network.
// SRP/DRY check: Pass - carries calls and answers, and reads neither.
import Foundation

public enum AssistantSocket {
    public static let file = URL.applicationSupportDirectory.appending(path: "Swan Singer/assistant.sock")

    static let closed = "Swan Singer is not answering. Ask the user to open the app and switch on \"Let an assistant work here\" in its Settings, then try again."

    /// Asks the open app. Waits as long as the app works on it, up to five minutes.
    public static func ask(_ call: ToolCall, at file: URL = file) -> ToolAnswer {
        guard let line = connect(to: file) else { return ToolAnswer(closed, failed: true) }
        defer { close(line) }
        var patience = timeval(tv_sec: 300, tv_usec: 0)
        setsockopt(line, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
        guard let question = try? JSONEncoder().encode(call), write(question, to: line) else { return ToolAnswer(closed, failed: true) }
        shutdown(line, SHUT_WR)   // tells the app that the call is complete
        guard let data = read(from: line), let answer = try? JSONDecoder().decode(ToolAnswer.self, from: data) else {
            return ToolAnswer("Swan Singer stopped before it answered. Check what is in the form before you try again.", failed: true)
        }
        return answer
    }

    // MARK: The plain system calls

    /// Hands `body` the file's address in the form the system wants. Nil when the path is too long for it.
    fileprivate static func withAddress<T>(of file: URL, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(file.path(percentEncoded: false).utf8)
        guard path.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    fileprivate static func connect(to file: URL) -> Int32? {
        let line = socket(AF_UNIX, SOCK_STREAM, 0)
        guard line >= 0 else { return nil }
        quiet(line)
        guard withAddress(of: file, { Darwin.connect(line, $0, $1) }) == 0 else { close(line); return nil }
        return line
    }

    /// Without this, writing to an end that hung up would stop the whole program.
    fileprivate static func quiet(_ line: Int32) {
        var on: Int32 = 1
        setsockopt(line, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    }

    fileprivate static func write(_ data: Data, to line: Int32) -> Bool {
        data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.write(line, bytes.baseAddress! + sent, bytes.count - sent)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return false }
                sent += count
            }
            return true
        }
    }

    /// Everything until the other end stops writing. Nil when it broke off or took too long.
    fileprivate static func read(from line: Int32) -> Data? {
        var data = Data(), part = [UInt8](repeating: 0, count: 65_536)
        while true {
            let count = Darwin.read(line, &part, part.count)
            if count < 0, errno == EINTR { continue }
            guard count >= 0 else { return nil }
            if count == 0 { return data }
            data.append(contentsOf: part[..<count])
        }
    }
}

/// The app's end. Answers until `stop`, or until it is let go of.
public final class AssistantListener: Sendable {
    private let line: Int32
    private let file: URL
    private let source: DispatchSourceRead

    public init(at file: URL = AssistantSocket.file, answer: @escaping @Sendable (ToolCall) async -> ToolAnswer) throws {
        // A second copy of the app must not take the line away from the first.
        if let other = AssistantSocket.connect(to: file) {
            close(other)
            throw EngineError(message: "Another copy of Swan Singer is already connected to your assistants.")
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)   // left over from a crash, as nobody answered
        let line = socket(AF_UNIX, SOCK_STREAM, 0)
        guard line >= 0, AssistantSocket.withAddress(of: file, { bind(line, $0, $1) }) == 0,
              chmod(file.path(percentEncoded: false), 0o600) == 0, listen(line, 16) == 0 else {
            close(line)
            throw EngineError(message: "The connection for assistants could not be opened.")
        }
        (self.line, self.file) = (line, file)
        source = DispatchSource.makeReadSource(fileDescriptor: line, queue: .global())
        source.setEventHandler {
            let caller = accept(line, nil, nil)
            guard caller >= 0 else { return }
            AssistantSocket.quiet(caller)
            DispatchQueue.global().async {
                // An empty call is only another copy of the app looking whether somebody is here.
                guard let data = AssistantSocket.read(from: caller), let call = try? JSONDecoder().decode(ToolCall.self, from: data) else { close(caller); return }
                Task {
                    let reply = await answer(call)
                    if let data = try? JSONEncoder().encode(reply) { _ = AssistantSocket.write(data, to: caller) }
                    close(caller)
                }
            }
        }
        source.setCancelHandler { close(line) }
        source.resume()
    }

    public func stop() {
        guard !source.isCancelled else { return }
        // The file goes first: once the line is closed, another copy of the app may already have put its own file there.
        try? FileManager.default.removeItem(at: file)
        source.cancel()
    }

    deinit { stop() }
}
