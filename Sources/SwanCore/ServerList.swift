// Author: Claude Opus 5.6 Low
// Date: 23-December-2026
// PURPOSE: The model servers added inside the app, by hand or from Tailscale. Names and addresses are in the
//          app's preferences; keys are in the Mac's Keychain and nowhere else.
// SRP/DRY check: Pass - servers from OpenCode's settings are read in LocalModels.swift and never copied here.
import Foundation
import Security
import Synchronization

public struct SavedServer: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public let url: URL
    public var id: URL { url }

    public init(name: String, url: URL) { (self.name, self.url) = (name, url) }

    /// Accepts what people type: "192.168.1.5:1234", "http://box.local:11434", "https://box.net.ts.net/v1".
    public init(name: String, typed address: String) throws {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "http://" + text }
        guard var parts = URLComponents(string: text), ["http", "https"].contains(parts.scheme?.lowercased()), parts.host?.isEmpty == false,
              parts.user == nil, parts.password == nil else {
            throw EngineError(message: "That does not look like an address. Try something like 192.168.1.5:1234.")
        }
        (parts.query, parts.fragment) = (nil, nil)
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        if parts.path.isEmpty { parts.path = "/v1" }
        if parts.host?.lowercased() == "localhost" { parts.host = "127.0.0.1" }   // the form LM Studio on this Mac is listed under
        guard let url = parts.url, LocalModels.isPrivate(url) else {
            throw EngineError(message: "Only machines on your own network or Tailscale can be added. Use OpenCode for online services.")
        }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(name: name.isEmpty ? parts.host ?? text : name, url: url)
    }
}

public enum ServerList {
    private static var defaults: UserDefaults { .standard }

    public static var saved: [SavedServer] {
        get { defaults.data(forKey: "servers").flatMap { try? JSONDecoder().decode([SavedServer].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "servers") }
    }

    // MARK: Keys

    /// Which servers have a key, so the Keychain is only opened when there is something to read.
    private static var withKeys: Set<String> {
        get { Set(defaults.stringArray(forKey: "serversWithKeys") ?? []) }
        set { defaults.set(newValue.sorted(), forKey: "serversWithKeys") }
    }

    public static func hasKey(_ url: URL) -> Bool { withKeys.contains(url.absoluteString) }

    /// Each key is read once per launch. macOS asks before giving a key to a new version of the app, and asking on
    /// every refresh would be a stream of prompts. A refusal is remembered too.
    private static let read = Mutex<[URL: String?]>([:])

    static func key(for url: URL) -> String? {
        guard hasKey(url) else { return nil }
        if let known = read.withLock({ $0[url] }) { return known }
        let found = keychain(url)
        read.withLock { $0[url] = .some(found) }
        return found
    }

    /// True when a key is saved but macOS would not hand it over.
    public static func keyIsLocked(_ url: URL) -> Bool { hasKey(url) && key(for: url) == nil }

    private static func keychain(_ url: URL) -> String? {
        var found: CFTypeRef?
        let query = item(url).merging([kSecReturnData as String: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// An empty key removes the saved one.
    public static func setKey(_ key: String, for url: URL) throws {
        SecItemDelete(item(url) as CFDictionary)
        withKeys.remove(url.absoluteString)
        read.withLock { _ = $0.removeValue(forKey: url) }
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        let status = SecItemAdd(item(url).merging([kSecValueData as String: Data(key.utf8)]) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess else { throw EngineError(message: "The key could not be saved in the Keychain.") }
        withKeys.insert(url.absoluteString)
        read.withLock { $0[url] = .some(key) }
    }

    private static func item(_ url: URL) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Swan Singer model server",
         kSecAttrAccount as String: url.absoluteString]
    }
}
