// Author: Claude Opus 5.6 (Low, later Max)
// Date: 22-December-2026
// PURPOSE: The shapes shared by the chat connections (local servers, OpenCode and subscription tools) and the
//          small HTTP helper they use.
// CHANGELOG: 24-December-2026, Claude Fable 5.2 Low - the route through a subscription's own command-line tool.
//            25-December-2026, Claude Opus 5.6 Low - what of the Arena, and which pictures, went along with a question.
// SRP/DRY check: Pass - no connection-specific code here.
import Foundation

/// Where a model lives and how to ask for it.
public struct ModelChoice: Codable, Sendable, Hashable, Identifiable {
    public enum Route: Codable, Sendable, Hashable {
        /// A server on your own machines, spoken to directly.
        case local(server: URL)
        /// Through OpenCode, with its tools and its own list of providers.
        case openCode(provider: String)
        /// Through the maker's own command-line tool and your subscription: "codex", "claude" or "gemini".
        case tool(String)
    }
    public let route: Route
    public let model: String
    public let name: String
    /// The server or provider name shown beside the model.
    public let source: String
    /// True when OpenCode lists a price for it.
    public let costsMoney: Bool

    /// One address written two ways, such as localhost and 127.0.0.1, is one model.
    public var id: String {
        switch route {
        case .local(let server): "local|\(LocalServer.address(server))|\(model)"
        case .openCode(let provider): "opencode|\(provider)|\(model)"
        case .tool(let name): "tool|\(name)|\(model)"
        }
    }

    /// An id saved by an older version, written the way ids are now. Before 0.4 the address stood in it as it was typed.
    public static func renewed(_ id: String) -> String {
        let parts = id.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == "local", let server = URL(string: parts[1]) else { return id }
        return "local|\(LocalServer.address(server))|\(parts[2])"
    }
}

/// Something of the Arena that went along with a question, kept apart so the chat can fold it.
public struct ChatAttachment: Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable { case brief, boxes, result, page }
    public let kind: Kind
    /// What the chat calls it, such as "3 boxes".
    public let name: String
    /// Exactly what the assistant was sent.
    public let text: String
    public init(kind: Kind, name: String, text: String) { (self.kind, self.name, self.text) = (kind, name, text) }
}

public struct ChatMessage: Codable, Sendable, Hashable, Identifiable {
    public enum Role: String, Codable, Sendable { case user, assistant }
    public var id: String
    public var role: Role
    public var text: String
    public var reasoning: String
    /// One line per tool OpenCode used, such as "read (completed)".
    public var tools: [String]
    public var problem: String?
    /// The model that wrote this. Nil in your own messages and in chats from before 0.4.
    public var speaker: String?
    /// True when that was the fallback, stepping in for the main model.
    public var byFallback: Bool?
    /// Then also why the main model did not answer.
    public var passedOver: String?
    /// How fast it came, in tokens a second.
    public var speed: Double?
    /// What of the Arena went along with your question. Nil in answers and in chats from before.
    public var seen: [ChatAttachment]?
    /// The message as an assistant gets it: what went along first, then your words.
    public var sent: String { ((seen ?? []).map(\.text) + [text].filter { !$0.isEmpty }).joined(separator: "\n\n") }
    /// Pictures you sent with it. Nil in answers and in chats from before.
    public var pictures: [ChatPicture]?
    /// Nothing of its own to send: no words and no pictures.
    var isBlank: Bool { text.isEmpty && (pictures ?? []).isEmpty }

    public init(id: String = UUID().uuidString, role: Role, text: String, reasoning: String = "",
                tools: [String] = [], problem: String? = nil) {
        (self.id, self.role, self.text) = (id, role, text)
        (self.reasoning, self.tools, self.problem) = (reasoning, tools, problem)
    }
}

/// Refuses redirects, which would otherwise resend a whole conversation to an address nobody chose.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

/// Collects a byte stream into lines, splitting only at a real line feed. Foundation's own `lines` also splits at
/// rarer Unicode line characters, which are legal inside JSON text and would silently lose part of a reply.
struct LineCollector {
    private var pending = Data()

    mutating func add(_ byte: UInt8) -> Data? {
        guard byte == 0x0A else { pending.append(byte); return nil }
        return finish()
    }

    /// Whatever is left, for a stream that ends without a final line feed.
    mutating func finish() -> Data? {
        defer { pending = Data() }
        return pending.last == 0x0D ? pending.dropLast() : pending
    }
}

enum HTTP {
    /// Keeps nothing on disk. The shared session would write chats and login headers to a cache file.
    static let session: URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        if Quiet.on { settings.protocolClasses = [Nowhere.self] }
        return URLSession(configuration: settings)
    }()

    /// Answers every request as if there were no network.
    private final class Nowhere: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
        override func stopLoading() {}
    }

    /// Turns a refusal from a server into a sentence, using the server's own words where it gives any.
    static func check(_ response: URLResponse, body: Data = Data()) throws {
        guard let code = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) else { return }
        let detail = String(decoding: body.prefix(400), as: UTF8.self)
        throw EngineError(message: "The server answered with error \(code). \(detail)")
    }
}
