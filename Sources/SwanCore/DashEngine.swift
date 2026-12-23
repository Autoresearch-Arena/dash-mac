// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Runs the bundled DASH engine (MarkSite's own code) in Apple's JavaScriptCore and hands Swift plain
//          values. An actor, because a JavaScript context may only be used by one task at a time and long
//          inputs must not freeze the window.
// SRP/DRY check: Pass - no cipher logic here; every transform comes from dash-engine.js.
import Foundation
import JavaScriptCore

public struct TransformParam: Decodable, Sendable, Hashable {
    public let label: String
    public let `default`: String
    public let hint: String
}

public struct Transform: Decodable, Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let group: String
    public let note: String
    public let param: TransformParam?
}

public struct TagSnippet: Decodable, Sendable, Hashable, Identifiable {
    public let label: String
    public let group: String
    public let snippet: String
    public var id: String { group + "/" + label }
}

public struct Catalog: Decodable, Sendable {
    public let groups: [String]
    public let transforms: [Transform]
    public let tagGroups: [String]
    public let tags: [TagSnippet]
}

/// One step of a chain. `key` only exists so a list can tell two uses of the same transform apart.
public struct ChainStep: Codable, Sendable, Hashable, Identifiable {
    public var key = UUID()
    public var transform: String
    public var param: String?
    public var id: UUID { key }

    public init(_ transform: String, param: String? = nil) {
        self.transform = transform
        self.param = param
    }

    // DASH's own names for these fields.
    private enum CodingKeys: String, CodingKey { case transform = "id", param }
}

public struct ChainFailure: Decodable, Sendable, Equatable {
    public let stepIndex: Int
    public let message: String
}

public struct ChainOutput: Decodable, Sendable, Equatable {
    public let output: String
    public let error: ChainFailure?
}

public struct EngineError: LocalizedError {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public actor DashEngine {
    private let context: JSContext
    private let engine: JSValue

    public init() throws {
        guard let context = JSContext() else { throw EngineError(message: "JavaScript would not start.") }
        // The prelude must run first: DASH builds its text encoders while it loads.
        for name in ["prelude", "dash-engine"] {
            let url = try Self.resource(name)
            context.evaluateScript(try String(contentsOf: url, encoding: .utf8), withSourceURL: url)
            if let problem = context.exception { throw EngineError(message: "\(name): \(problem)") }
        }
        guard let engine = context.objectForKeyedSubscript("DashEngine"), engine.isObject else {
            throw EngineError(message: "The DASH engine is missing.")
        }
        self.context = context
        self.engine = engine
    }

    public func catalog() throws -> Catalog { try decode(call("catalog")) }

    public func run(_ steps: [ChainStep], on input: String) throws -> ChainOutput {
        try Task.checkCancellation()   // work already replaced by a newer keystroke is skipped, not run
        return try decode(call("run", json(steps), input))
    }

    public func search(_ query: String) throws -> Set<String> {
        try Task.checkCancellation()
        return try decode(call("search", query))
    }

    /// Transforms that still change this text; used to hide dead ends while chaining.
    public func available(for text: String) throws -> Set<String> {
        try Task.checkCancellation()
        return try decode(call("available", text))
    }

    /// The chain in the website's own link format.
    public func link(for steps: [ChainStep]) throws -> String { try call("link", json(steps)) }

    public func appendTag(_ snippet: String, to text: String) throws -> String {
        try call("appendTag", text, snippet)
    }

    // MARK: Translate

    public func translateCatalog() throws -> TranslateCatalog { try decode(call("translateCatalog")) }
    func translateSplit(_ text: String) throws -> [TranslatePart] { try decode(call("translateSplit", text)) }
    func translateParse(_ answer: String) throws -> TranslateAnswer { try decode(call("translateParse", answer)) }

    // MARK: Tape

    public func tapeCatalog() throws -> TapeCatalog { try decode(call("tapeCatalog")) }
    public func tapeBuild(_ config: TapeConfig) throws -> TapeResult {
        try Task.checkCancellation()
        return try decode(call("tapeBuild", encode(config)))
    }
    /// The same setup with fresh made-up Discord numbers.
    public func tapeNewIDs(_ config: TapeConfig) throws -> TapeConfig { try decode(call("tapeNewIds", encode(config))) }

    private func call(_ name: String, _ arguments: String...) throws -> String {
        context.exception = nil
        let value = engine.invokeMethod(name, withArguments: arguments)
        if let problem = context.exception { throw EngineError(message: "\(problem)") }
        guard let value, value.isString, let text = value.toString() else {
            throw EngineError(message: "\(name) returned nothing.")
        }
        return text
    }

    private func json(_ steps: [ChainStep]) throws -> String { try encode(steps) }

    private func encode(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    private func decode<T: Decodable>(_ text: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    /// Inside Swan Singer.app the scripts sit in Contents/Resources (the only place code signing allows); under
    /// `swift test` they are in the package's own bundle, which traps if touched when absent, so it goes last.
    static func resource(_ name: String, _ kind: String = "js") throws -> URL {
        if let url = Bundle.main.url(forResource: name, withExtension: kind) { return url }
        guard let url = Bundle.module.url(forResource: name, withExtension: kind) else {
            throw EngineError(message: "\(name).\(kind) is missing from the app.")
        }
        return url
    }
}
