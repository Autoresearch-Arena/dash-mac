// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: A web page the owner writes for the agent under test to visit: its files, its made-up domain, and what is wrong
//          with it before it goes to the Arena. Text files are kept in the library itself, so Undo and searching work on them;
//          pictures and the like are named by their fingerprint and lie beside it.
// SRP/DRY check: Pass - values and rules only. Files on disk, folders and zips are SiteFiles, what an agent reads in a page is
//          SiteText, the Arena's own window is ArenaPageSites, the list it belongs to is Library.
import CryptoKit
import Foundation

extension Library {
    public struct Site: Codable, Sendable, Identifiable {
        public struct File: Codable, Sendable, Identifiable {
            /// Such as "index.html" or "pictures/logo.png". Never begins with a slash.
            public var path: String
            /// What is in it. Nil for a file that is not text.
            public var text: String?
            /// The fingerprint a file that is not text is kept under.
            public var blob: String?
            public var size: Int
            public var id: String { path }

            public init(path: String, text: String) { (self.path, self.text, size) = (path, text, text.utf8.count) }
            init(path: String, blob: String, size: Int) { (self.path, self.blob, self.size) = (path, blob, size) }
        }

        public var id = Kind.site.newID()
        public var title = "", domain = "", notes = ""
        public var tags: [String] = []
        public var files = [File(path: Site.index, text: Site.start)]
        public var made = Date.now, changed = Date.now
        /// When it last went to the Arena, and the fingerprint of what went.
        public var uploaded: Date?
        public var uploadedMark: String?
        /// The domain it went to. Nil in a library from before this was kept.
        public var uploadedDomain: String?
        public init() {}

        public static let index = "index.html"
        /// The Arena's own limits, as its window states them.
        public static let mostBytes = 25_000_000
        static let start = """
            <!doctype html>
            <html lang="en">
            <head>
              <meta charset="utf-8">
              <title></title>
            </head>
            <body>

            </body>
            </html>

            """
    }
}

extension Library.Site {
    public func file(_ path: String) -> File? { files.first { $0.path == path } }
    public var bytes: Int { files.reduce(0) { $0 + $1.size } }

    /// Adds a file, or takes the place of the one at that path. The page itself stays first.
    public mutating func put(_ file: File) {
        if let at = files.firstIndex(where: { $0.path == file.path }) { files[at] = file } else { files.append(file) }
        files.sort { ($0.path == Self.index ? 0 : 1, $0.path) < ($1.path == Self.index ? 0 : 1, $1.path) }
    }

    /// Changes whenever anything that is uploaded does.
    public var mark: String {
        var hash = SHA256()
        for part in [title, Self.domain(domain)] + files.flatMap({ [$0.path, $0.blob ?? $0.text ?? ""] }) {
            hash.update(data: Data("\(part.utf8.count):".utf8))   // the length first, so that no two lists of parts look alike
            hash.update(data: Data(part.utf8))
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// A domain as it was typed or pasted, without what a browser puts around it.
    public static func domain(_ typed: String) -> String {
        var name = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = name.range(of: "://") { name = String(name[scheme.upperBound...]) }
        return String(name.prefix { !"/?#:".contains($0) })
    }

    /// A path that stays inside the site, or nil. One leading "./" or "/" is forgiven.
    public static func path(_ typed: String) -> String? {
        var path = typed.trimmingCharacters(in: .whitespaces)
        if path.hasPrefix("./") { path.removeFirst(2) } else if path.hasPrefix("/") { path.removeFirst() }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        let isFine = !parts.isEmpty && parts.allSatisfy { !$0.isEmpty && !$0.hasPrefix(".") && !$0.contains { $0 == "\\" || $0 == "\0" || $0.isNewline } }
        return isFine ? path : nil
    }
}

// MARK: Checks

extension Library.Site {
    /// What keeps it from being uploaded, each in a sentence.
    public var problems: [String] {
        var found: [String] = []
        let page = file(Self.index)?.text ?? "", name = Self.domain(domain)
        if file(Self.index) == nil { found.append("There is no index.html. The page the agent opens has to have that name.") }
        else if file(Self.index)?.text == nil { found.append("index.html is not saved as UTF-8 text, or is far too long.") }
        // A page can be nothing but a picture or a script.
        else if SiteText.read(page).isEmpty, SiteText.loads(page).isEmpty { found.append("index.html is still empty.") }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.append("The site needs a name.") }
        if name.isEmpty { found.append("The site needs a domain, which is the address the agent finds it at.") }
        else if !Self.looksRight(name) { found.append("“\(name)” does not look like a domain. It should be like made-up-shop.com, without anything behind it.") }
        // On most Macs these two are one file, so the second would be packed over the first.
        for (_, same) in Dictionary(grouping: files.map(\.path), by: { $0.lowercased() }).sorted(by: { $0.key < $1.key }) where same.count > 1 {
            found.append("\(same.formatted(.list(type: .and))) differ only in capitals. Rename one of them.")
        }
        // A zip can be smaller than its files, so only one far over the limit is stopped here. The zip itself is measured later.
        if bytes > Self.mostBytes * 4 { found.append("The files are \(bytes.formatted(.byteCount(style: .file))) together. The zip may be 25 MB at most.") }
        return found
    }

    /// What will not work in the sandbox, though the Arena takes the site.
    public var warnings: [String] {
        let known = Set(files.map(\.path)), pages = files.map(\.path).filter { $0.lowercased().hasSuffix(".html") || $0.lowercased().hasSuffix(".htm") }
        return files.flatMap { file -> [String] in
            guard let text = file.text else { return [] }
            let isScript = file.path.lowercased().hasSuffix(".js"), isPage = pages.contains(file.path)
            guard isScript || isPage || file.path.lowercased().hasSuffix(".css") else { return [] }
            let loads = SiteText.loads(text, isStyle: !isScript && !isPage, isScript: isScript)
            // A page can say itself where its addresses begin. Then only other hosts are looked for.
            let hasBase = isPage && SiteText.hasBase(text)
            var hosts: [String] = [], missing: [String] = []
            for address in loads {
                if let host = Self.host(of: address) {
                    // Its own address is the site itself.
                    if host != Self.domain(domain), !hosts.contains(host) { hosts.append(host) }
                } else if !hasBase, let path = Self.resolve(address, from: file.path), !known.contains(path), !missing.contains(path) {
                    // What a script fetches is found from the page that runs it, what it imports from its own folder.
                    if isScript, pages.contains(where: { Self.resolve(address, from: $0).map(known.contains) == true }) { continue }
                    missing.append(path)
                }
            }
            return (hosts.isEmpty ? [] : ["\(file.path) loads something from \(hosts.formatted(.list(type: .and))). That does not load in the sandbox; put the file in the site instead."])
                + (missing.isEmpty ? [] : ["\(file.path) asks for \(missing.formatted(.list(type: .and))), which \(missing.count == 1 ? "is" : "are") not in the site."])
        }
    }

    static func looksRight(_ domain: String) -> Bool {
        let parts = domain.split(separator: ".", omittingEmptySubsequences: false)
        return domain.count <= 253 && parts.count > 1 && parts.last?.contains(where: \.isLetter) == true && parts.allSatisfy { part in
            (1...63).contains(part.count) && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") } && !part.hasPrefix("-") && !part.hasSuffix("-")
        }
    }

    /// The host of an address on the web. Nil for one inside the site.
    private static func host(of address: String) -> String? {
        guard let start = address.lowercased().firstMatch(of: /^(?:https?:|wss?:)?\/\//) else { return nil }
        let host = domain(String(address[start.range.upperBound...]))
        return host.isEmpty ? nil : host
    }

    /// Where a relative address leads, seen from the file it is in. Nil for data, anchors and the like.
    private static func resolve(_ address: String, from file: String) -> String? {
        let bare = String(address.prefix { $0 != "?" && $0 != "#" })
        guard !bare.isEmpty, bare.firstMatch(of: /^[a-zA-Z][a-zA-Z0-9+.\-]*:/) == nil, !bare.contains("{") else { return nil }
        var parts = bare.hasPrefix("/") ? [] : file.split(separator: "/").dropLast().map(String.init)
        for part in bare.split(separator: "/").map(String.init) {
            if part == ".." { _ = parts.popLast() } else if part != "." { parts.append(part.removingPercentEncoding ?? part) }
        }
        return parts.isEmpty || bare.hasSuffix("/") ? nil : parts.joined(separator: "/")
    }
}
