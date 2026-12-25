// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks pictures in Chat: what is kept as it is, what is converted, and what a model server is sent.
// SRP/DRY check: Pass - chat pictures only. Drawn here, so no picture file is needed; all files go to a temporary folder.
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import SwanCore

private func drawn(_ width: Int, _ height: Int, as type: UTType) throws -> Data {
    let page = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    page.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    page.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
    let data = NSMutableData()
    let file = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(file, try #require(page.makeImage()), nil)
    #expect(CGImageDestinationFinalize(file))
    return data as Data
}

private func size(_ data: Data) throws -> [Int] {
    let image = try #require(CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
    return [image.width, image.height]
}

@Test func usualPicturesStayExactlyAsTheyAre() throws {
    for type in [UTType.png, .jpeg] {
        let data = try drawn(3000, 20, as: type)
        #expect(try NewPicture(data: data).data == data)
    }
}

@Test func otherPicturesAreConvertedAndShrunk() throws {
    let picture = try NewPicture(data: drawn(4000, 1000, as: .tiff))
    #expect(picture.type == .png)
    #expect(try size(picture.data) == [2048, 512])
    #expect(throws: EngineError.self) { try NewPicture(data: Data("no picture".utf8)) }
}

@Test func serversGetPicturesAsPartsAndWordsAsBefore() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let new = try NewPicture(data: drawn(4, 4, as: .png), name: "red.png")
    let kept = try new.keep(in: folder)
    var asked = ChatMessage(role: .user, text: "What is this?"), silent = ChatMessage(role: .user, text: "")
    (asked.pictures, silent.pictures) = ([kept], [kept])
    let address = "data:image/png;base64,\(new.data.base64EncodedString())"
    // Two in a row from the same side are joined, pictures too, and a picture without words is not left out.
    #expect(LocalModels.turns([asked, silent], pictures: folder) == [.init(role: "user", content: "What is this?", pictures: [address, address])])

    let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(LocalModels.turns([silent, asked], pictures: folder))) as? [[String: Any]]
    let parts = try #require(sent?.first?["content"] as? [[String: Any]])
    #expect(parts.map { $0["type"] as? String } == ["text", "image_url", "image_url"])
    #expect((parts[1]["image_url"] as? [String: String])?["url"] == address)
    let plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(LocalModels.turns([ChatMessage(role: .user, text: "hi")]))) as? [[String: String]]
    #expect(plain == [["role": "user", "content": "hi"]])

    // A saved chat remembers its pictures, and a file that is gone is named rather than dropped in silence.
    let read = try JSONDecoder().decode(ChatMessage.self, from: JSONEncoder().encode(asked))
    #expect(read.pictures == [kept])
    kept.delete(in: folder)
    #expect(LocalModels.turns([read], pictures: folder) == [.init(role: "user", content: "What is this?\n\n[A picture was here: red.png]")])
    #expect(SubscriptionTool.prompt(from: [silent]) == "[A picture was here: red.png]")
    #expect(SubscriptionTool.prompt(from: [asked], besidePictures: true) == "What is this?")
}

@Test func aSavedChatCannotPointOutsideThePictureFolder() throws {
    let message = #"{"file":"../chats.json","name":"x"}"#
    let picture = try JSONDecoder().decode(ChatPicture.self, from: Data(message.utf8))
    #expect(picture.url(in: URL(filePath: "/tmp/pictures")).path == "/tmp/pictures/chats.json")
}
