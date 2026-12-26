// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The library on disk, in the folder it is given: library.json, and a Sources folder with a copy of every file you
//          added. The text of a PDF is taken out once, through the Mac's own PDFKit, and kept in Sources/Text. A deleted
//          source's file goes to the Trash.
// SRP/DRY check: Pass - setting an unreadable file aside is done as in PastAttempts.remember; what is in the library is Library.
import Foundation
import PDFKit

public struct LibraryStore: Sendable {
    public let folder: URL
    /// Takes a file away and says where it is now. The Trash, except in tests.
    private let discard: @Sendable (URL) throws -> URL?

    public var file: URL { folder.appending(path: "library.json") }
    public var sources: URL { folder.appending(path: "Sources") }

    public init(folder: URL) {
        self.init(folder: folder) { file in
            var now: NSURL?
            try FileManager.default.trashItem(at: file, resultingItemURL: &now)
            return now as URL?
        }
    }
    init(folder: URL, discard: @escaping @Sendable (URL) throws -> URL?) { (self.folder, self.discard) = (folder, discard) }

    // MARK: library.json

    /// The library as it comes when there is no file yet. Throws when there is one that cannot be read.
    public func read() throws -> Library {
        guard FileManager.default.fileExists(atPath: file.path) else { return Library() }
        return try JSONDecoder().decode(Library.self, from: Data(contentsOf: file))
    }

    /// `settingAside` is for when the file there could not be read. It is then kept under another name first, which is
    /// returned, and never written over.
    @discardableResult public func write(_ library: Library, settingAside: Bool = false) throws -> String? {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(library)
        var aside: String?
        if settingAside, FileManager.default.fileExists(atPath: file.path) {
            let name = free("library-unreadable-\(Int(Date.now.timeIntervalSince1970)).json", in: folder)
            try FileManager.default.moveItem(at: file, to: folder.appending(path: name))
            aside = name
        }
        try data.write(to: file, options: .atomic)
        return aside
    }

    // MARK: Sources

    private static let mostBytes = 200_000_000

    /// Copies a PDF or a text file into the library's folder and reads its text. Slow for a long paper, so never call it on
    /// the main thread.
    public func add(_ file: URL) throws -> Library.Source {
        let name = file.lastPathComponent
        let about = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard about.isRegularFile == true else { throw EngineError(message: "\(name) is a folder. Add the files in it.") }
        guard about.fileSize ?? 0 <= Self.mostBytes else { throw EngineError(message: "\(name) is larger than 200 MB, which is too large for the library.") }
        guard let read = Self.text(of: file) else { throw EngineError(message: "\(name) is not a PDF without a password or a text file, so its text cannot be read.") }
        // With the folder for texts in it, so that a file called Text cannot take its place.
        try FileManager.default.createDirectory(at: textFile(of: name).deletingLastPathComponent(), withIntermediateDirectories: true)
        let own = free(name, in: sources)
        try FileManager.default.copyItem(at: file, to: sources.appending(path: own))
        var source = Library.Source()
        (source.title, source.file, source.pages, source.length) = (file.deletingPathExtension().lastPathComponent, own, read.pages, read.text.count)
        if read.pages != nil { keep(read.text, of: own) }
        return source
    }

    /// The text of a source's file, or nil when there is no file, or none that can be read any more. Slow as well.
    public func text(of source: Library.Source) -> String? {
        guard let name = source.file else { return nil }
        if let kept = try? Data(contentsOf: textFile(of: name)) { return String(decoding: kept, as: UTF8.self) }
        guard let read = Self.text(of: sources.appending(path: name)) else { return nil }
        if read.pages != nil { keep(read.text, of: name) }
        return read.text
    }

    public func url(of source: Library.Source) -> URL? { source.file.map { sources.appending(path: $0) } }

    /// Where the file is from now on, for putting it back. Nil when it was gone already.
    public func removeFile(of source: Library.Source) throws -> URL? {
        guard let name = source.file else { return nil }
        try? FileManager.default.removeItem(at: textFile(of: name))   // made again from the file whenever it is missing
        let file = sources.appending(path: name)
        return FileManager.default.fileExists(atPath: file.path) ? try discard(file) : nil
    }

    /// The source with its file back in place. Its old name may have been taken since.
    public func putBack(_ file: URL, of source: Library.Source) throws -> Library.Source {
        var source = source
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        let name = free(source.file ?? file.lastPathComponent, in: sources)
        try FileManager.default.moveItem(at: file, to: sources.appending(path: name))
        source.file = name
        return source
    }

    private func textFile(of name: String) -> URL { sources.appending(path: "Text").appending(path: name + ".txt") }

    /// Only a copy that saves time, so a full disk is no reason to stop.
    private func keep(_ text: String, of name: String) {
        let file = textFile(of: name)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: file, options: .atomic)
    }

    /// The name, or the same with a number when it is taken.
    private func free(_ name: String, in folder: URL) -> String {
        let (start, end) = ((name as NSString).deletingPathExtension, (name as NSString).pathExtension)
        var (found, number) = (name, 2)
        while FileManager.default.fileExists(atPath: folder.appending(path: found).path) {
            found = "\(start) \(number)\(end.isEmpty ? "" : ".\(end)")"
            number += 1
        }
        return found
    }

    // MARK: Reading a file

    /// `pages` is nil for a text file. In a PDF every page begins with its number, so that a place can be named.
    static func text(of file: URL) -> (text: String, pages: Int?)? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        if data.starts(with: Data("%PDF".utf8)) || file.pathExtension.lowercased() == "pdf" {
            guard let paper = PDFDocument(data: data), !paper.isLocked else { return nil }
            let pages = (0..<paper.pageCount).compactMap { at in
                paper.page(at: at)?.string.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : "[Page \(at + 1)]\n\($0)" }
            }
            return (pages.joined(separator: "\n\n"), paper.pageCount)
        }
        if let text = String(validating: data, as: UTF8.self) { return text.unicodeScalars.contains("\0") ? nil : (text, nil) }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16).map { ($0, nil) } }
        // An old text file. A picture or a program has zero bytes in it, and no text file does.
        return data.contains(0) ? nil : String(data: data, encoding: .windowsCP1252).map { ($0, nil) }
    }
}

// MARK: Long texts in parts

extension LibraryStore {
    /// How many characters of a source an assistant gets at once.
    public static let part = 20_000

    /// One part of a long text, beginning after `offset` characters, and the offset of the next one. The parts joined are
    /// exactly the text.
    public static func part(of text: String, from offset: Int, most: Int = part) -> (text: String, next: Int?) {
        guard let from = text.index(text.startIndex, offsetBy: max(0, offset), limitedBy: text.endIndex) else { return ("", nil) }
        let to = text.index(from, offsetBy: most, limitedBy: text.endIndex) ?? text.endIndex
        return (String(text[from..<to]), to == text.endIndex ? nil : max(0, offset) + most)
    }
}
