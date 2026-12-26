// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: A site's files outside the library's own file: bringing in an HTML file, a folder or a zip, keeping pictures and
//          the like beside the library under their fingerprint, and packing a site into the zip that the Arena takes.
//          Zips are read and made by the Mac's own zipinfo and ditto.
// SRP/DRY check: Pass - what a site is and what is wrong with it is Site; programs are started by Command; library.json and
//          the files of sources are LibraryStore.
import CryptoKit
import Foundation

extension LibraryStore {
    /// Files that are not text, each named by its fingerprint. They never change, so Undo and copies need nothing of their own.
    private var blobs: URL { folder.appending(path: "Sites") }

    /// More than this unpacked is not a web page for the Arena.
    private static let mostUnpacked = 200_000_000
    /// Longer text files are kept beside the library, which is written again at every change.
    private static let longestText = 2_000_000
    /// The same for all text files of a site together, apart from the page itself.
    private static let mostText = 4_000_000

    // MARK: Bringing in

    /// A new site out of an HTML file, a folder or a zip.
    public func site(from place: URL) async throws -> Library.Site {
        var site = Library.Site()
        site.title = place.deletingPathExtension().lastPathComponent
        site.files = []
        let name = place.lastPathComponent
        if place.pathExtension.lowercased() == "zip" {
            let temporary = try await unpack(place)
            defer { try? FileManager.default.removeItem(at: temporary) }
            site.files = try read(temporary)
        } else if try place.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            site.files = try read(place)
        } else {
            guard ["html", "htm"].contains(place.pathExtension.lowercased()) else { throw EngineError(message: "\(name) is not a web page. A site can be made from an HTML file, a folder or a zip.") }
            site.files = [try file(place, at: Library.Site.index)]
        }
        guard let page = site.file(Library.Site.index) else { throw EngineError(message: "\(name) has no index.html, neither at the top nor inside one folder.") }
        guard page.text != nil else { throw EngineError(message: "The index.html in \(name) is not saved as UTF-8 text, or is far too long. Save it as UTF-8, then bring it in again.") }
        return site
    }

    /// More files for a site that is there already, such as pictures. A folder keeps its name.
    public func siteFiles(from places: [URL]) throws -> [Library.Site.File] {
        try places.flatMap { place -> [Library.Site.File] in
            let isFolder = try place.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
            guard isFolder else { return [try file(place, at: place.lastPathComponent)] }
            return try read(place, inFolder: place.lastPathComponent)
        }
    }

    private func unpack(_ zip: URL) async throws -> URL {
        let name = zip.lastPathComponent
        // Looked at before it is opened: names that lead out of the folder, and a small zip that turns into a huge pile.
        let names = try await Command.run(URL(filePath: "/usr/bin/zipinfo"), ["-1", zip.path], seconds: 30), total = try await Command.run(URL(filePath: "/usr/bin/zipinfo"), ["-t", zip.path], seconds: 30)
        guard names.succeeded, total.succeeded else { throw EngineError(message: "\(name) could not be read as a zip.") }
        guard !names.text.split(separator: "\n").contains(where: { $0.hasPrefix("/") || $0.split(separator: "/").contains("..") }) else {
            throw EngineError(message: "\(name) has files that would land outside its own folder, so it was not opened.")
        }
        guard let size = total.text.firstMatch(of: /(\d+) bytes uncompressed/).flatMap({ Int($0.1) }), size <= Self.mostUnpacked else {
            throw EngineError(message: "\(name) holds more than 200 MB, which is too much for a site.")
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "site-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard try await Command.run(URL(filePath: "/usr/bin/ditto"), ["-x", "-k", zip.path, folder.path], seconds: 120).succeeded else { throw EngineError(message: "\(name) could not be opened.") }
            return folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Every file in a folder. When the page is inside one folder, as in many zips, that folder is taken off.
    private func read(_ folder: URL, inFolder name: String? = nil) throws -> [Library.Site.File] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else {
            throw EngineError(message: "\(folder.lastPathComponent) could not be read.")
        }
        let start = folder.resolvingSymlinksInPath().pathComponents.count
        var places: [(path: [String], file: URL)] = [], total = 0
        for case let one as URL in walk {
            let about = try one.resourceValues(forKeys: keys)
            // Links are left out too: a link in somebody's zip could lead to any file on this Mac.
            guard about.isRegularFile == true else { continue }
            let path = Array(one.resolvingSymlinksInPath().pathComponents.dropFirst(start))
            guard path.first != "__MACOSX", !path.isEmpty else { continue }
            total += about.fileSize ?? 0
            guard total <= Self.mostUnpacked, places.count < 2000 else { throw EngineError(message: "\(folder.lastPathComponent) holds too much for a site: more than 200 MB or 2000 files.") }
            places.append((path, one))
        }
        if name == nil, !places.contains(where: { $0.path == [Library.Site.index] }), let first = places.first?.path.first, places.allSatisfy({ $0.path.count > 1 && $0.path[0] == first }) {
            places = places.map { (Array($0.path.dropFirst()), $0.file) }
        }
        var text = 0
        return try places.map { place in
            let one = try file(place.file, at: ((name.map { [$0] } ?? []) + place.path).joined(separator: "/"), asText: text < Self.mostText || place.path == [Library.Site.index])
            if one.text != nil { text += one.size }
            return one
        }.sorted { ($0.path == Library.Site.index ? 0 : 1, $0.path) < ($1.path == Library.Site.index ? 0 : 1, $1.path) }
    }

    /// One file: its text when it is text, or else a copy beside the library.
    private func file(_ place: URL, at path: String, asText: Bool = true) throws -> Library.Site.File {
        guard let path = Library.Site.path(path) else { throw EngineError(message: "\(place.lastPathComponent) has a name that a site cannot use.") }
        guard try place.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 <= Self.mostUnpacked else { throw EngineError(message: "\(place.lastPathComponent) is too large for a site.") }
        let data = try Data(contentsOf: place)
        if asText, data.count <= Self.longestText, !data.contains(0), let text = String(validating: data, as: UTF8.self) { return Library.Site.File(path: path, text: text) }
        let mark = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), kept = blobs.appending(path: mark)
        try FileManager.default.createDirectory(at: blobs, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: kept.path) { try data.write(to: kept, options: .atomic) }
        return Library.Site.File(path: path, blob: mark, size: data.count)
    }

    // MARK: Reading and packing

    /// What is in a file. Nil when a picture is gone from the library's folder.
    public func data(of file: Library.Site.File) -> Data? {
        if let text = file.text { return Data(text.utf8) }
        // Only ever a fingerprint, also if somebody changed library.json by hand.
        guard let blob = file.blob, blob.count == 64, blob.allSatisfy(\.isHexDigit) else { return nil }
        return try? Data(contentsOf: blobs.appending(path: blob))
    }

    /// The site as the zip that the Arena takes, with index.html at the top.
    public func zip(_ site: Library.Site) async throws -> Data {
        if let problem = site.problems.first { throw EngineError(message: problem) }
        let base = FileManager.default.temporaryDirectory.appending(path: "site-\(UUID().uuidString)"), folder = base.appending(path: "site"), zip = base.appending(path: "site.zip")
        defer { try? FileManager.default.removeItem(at: base) }
        for file in site.files {
            guard let path = Library.Site.path(file.path) else { throw EngineError(message: "\(file.path) is not a name a site can use.") }
            guard let data = data(of: file) else { throw EngineError(message: "The file \(file.path) is gone from the library’s folder. Add it again.") }
            let place = folder.appending(path: path)
            try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: place, options: .withoutOverwriting)
        }
        guard try await Command.run(URL(filePath: "/usr/bin/ditto"), ["-c", "-k", "--norsrc", "--noextattr", "--noacl", folder.path, zip.path], seconds: 120).succeeded else { throw EngineError(message: "The site could not be zipped.") }
        let data = try Data(contentsOf: zip)
        guard data.count <= Library.Site.mostBytes else { throw EngineError(message: "The zip is \(data.count.formatted(.byteCount(style: .file))). The Arena takes 25 MB at most.") }
        return data
    }
}
