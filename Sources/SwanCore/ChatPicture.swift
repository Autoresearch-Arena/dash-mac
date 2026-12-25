// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Pictures that go along with a chat message. A new one is read from a file, the clipboard or a drop and held
//          in memory; sending the message writes it to ~/Library/Application Support/Swan Singer/pictures, and the saved
//          chat keeps only its file name, so chats.json stays small. PNG and JPEG go out byte for byte unless they are
//          very big; every other kind is turned into PNG or JPEG, the two that all model servers read.
// SRP/DRY check: Pass - the only code that reads, writes or converts chat pictures. Sending them is LocalModels and
//          OpenCodeClient; showing them is ChatPictures.swift in the app.
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A picture in the message box, not sent yet.
public struct NewPicture: Sendable, Hashable, Identifiable {
    public let id = UUID()
    public let name: String
    public let data: Data
    let type: UTType

    /// Longest side after shrinking. Models scale pictures down to about this or less anyway.
    static let longestSide = 2048
    /// Above this a picture is shrunk. It leaves room for several in one message.
    static let mostBytes = 5_000_000
    public static let mostPictures = 8

    public init(contentsOf file: URL) throws {
        guard let data = try? Data(contentsOf: file) else { throw EngineError(message: "\(file.lastPathComponent) could not be read.") }
        try self.init(data: data, name: file.lastPathComponent)
    }

    public init(data: Data, name: String = "Picture") throws {
        self.name = name
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }) else {
            throw EngineError(message: "\(name) is not a picture this Mac can read.")
        }
        if [.png, .jpeg].contains(type), data.count <= Self.mostBytes {
            (self.data, self.type) = (data, type)
            return
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,   // turned the right way up
            kCGImageSourceThumbnailMaxPixelSize: Self.longestSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw EngineError(message: "\(name) could not be opened as a picture.")
        }
        // PNG keeps small letters sharp and see-through parts see-through. JPEG is for photos, which are huge as PNG.
        if type != .jpeg, let sharp = Self.write(image, as: .png), sharp.count <= Self.mostBytes {
            (self.data, self.type) = (sharp, .png)
        } else if let small = Self.write(image, as: .jpeg) {
            (self.data, self.type) = (small, .jpeg)
        } else { throw EngineError(message: "\(name) could not be made ready to send.") }
    }

    private static func write(_ image: CGImage, as type: UTType) -> Data? {
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }

    /// Writes it where saved chats look for their pictures.
    public func keep(in folder: URL = ChatPicture.folder) throws -> ChatPicture {
        let picture = ChatPicture(file: "\(id.uuidString).\(type == .png ? "png" : "jpg")", name: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: picture.url(in: folder), options: .atomic)
        return picture
    }
}

/// A picture that was sent with a message.
public struct ChatPicture: Codable, Sendable, Hashable, Identifiable {
    let file: String
    public let name: String
    public var id: String { file }

    public static let folder = URL.applicationSupportDirectory.appending(path: "Swan Singer/pictures")

    /// Only ever a file directly in the folder, whatever a saved chat says.
    public func url(in folder: URL = folder) -> URL { folder.appending(path: URL(filePath: file).lastPathComponent) }

    /// The picture as web address text, the form both model servers and OpenCode take. Nil when the file is gone.
    func address(in folder: URL = folder) -> String? {
        guard let data = try? Data(contentsOf: url(in: folder)) else { return nil }
        return "data:image/\(file.hasSuffix("png") ? "png" : "jpeg");base64,\(data.base64EncodedString())"
    }

    public var isThere: Bool { FileManager.default.fileExists(atPath: url().path) }

    public func delete(in folder: URL = folder) { try? FileManager.default.removeItem(at: url(in: folder)) }

    /// What stands in for a picture that cannot go along.
    var standIn: String { "[A picture was here: \(name)]" }
}
