// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The parts of Chat that show and take in pictures: the button that picks files, the row of pictures waiting
//          in the message box, the pictures under a sent message, and what counts as a picture on the clipboard or in a drop.
// SRP/DRY check: Pass - views and the pasteboard only; reading and converting is ChatPicture.swift in SwanCore.
import AppKit
import CoreTransferable
import SwanCore
import SwiftUI
import UniformTypeIdentifiers

/// A picture file or a picture dragged out of another app.
struct DroppedPicture: Transferable {
    let picture: NewPicture
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { DroppedPicture(picture: try NewPicture(contentsOf: $0.file)) }
        DataRepresentation(importedContentType: .image) { DroppedPicture(picture: try NewPicture(data: $0)) }
    }
}

/// Finds pictures on the clipboard or in a drag.
enum PictureBoard {
    static func files(_ board: NSPasteboard) -> [URL] {
        let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        // One file that is no picture means the whole lot is meant as text, as before.
        let pictures = files.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true }
        return pictures.count == files.count ? files : []
    }

    /// Text wins over a picture of the same thing, which spreadsheets and word processors put beside it.
    static func has(_ board: NSPasteboard) -> Bool {
        !files(board).isEmpty || board.string(forType: .string) == nil && board.availableType(from: [.png, .tiff]) != nil
    }

    static func read(_ board: NSPasteboard) throws -> [NewPicture] {
        let files = files(board)
        if !files.isEmpty { return try files.map(NewPicture.init(contentsOf:)) }
        guard has(board), let data = board.data(forType: .png) ?? board.data(forType: .tiff) else { return [] }
        return [try NewPicture(data: data)]
    }
}

struct AttachButton: View {
    let model: ChatModel
    @State private var open = false

    var body: some View {
        Button("Attach Pictures", systemImage: "paperclip") { open = true }
            .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 14)).help("Attach pictures. You can also paste them or drop them here.")
            .fileImporter(isPresented: $open, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                model.attach { try result.get().map(NewPicture.init(contentsOf:)) }
            }
    }
}

/// The pictures that will go with the next message.
struct WaitingPictures: View {
    let model: ChatModel

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(model.pictures) { picture in
                    Thumbnail(name: picture.name, height: 56) { NSImage(data: picture.data) }
                        .overlay(alignment: .topTrailing) {
                            Button("Remove \(picture.name)", systemImage: "xmark.circle.fill") { model.pictures.removeAll { $0.id == picture.id } }
                                .labelStyle(.iconOnly).buttonStyle(.plain).symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.7)).padding(3)
                        }
                }
            }
            .padding(.horizontal, 8).padding(.top, 8)
        }
        .scrollIndicators(.never)
    }
}

/// The pictures that went with a message. A click opens one in Preview, or whatever opens pictures on this Mac.
struct SentPictures: View {
    let pictures: [ChatPicture]

    var body: some View {
        // As wide as the pictures, so they sit at the right like the words. More than fit can be scrolled.
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row }.scrollIndicators(.never)
        }
    }

    private var row: some View {
        HStack(spacing: 8) {
            ForEach(pictures) { picture in
                Button { NSWorkspace.shared.open(picture.url()) } label: {
                    Thumbnail(name: picture.name, height: 110) { NSImage(contentsOf: picture.url()) }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct Thumbnail: View {
    let name: String
    let height: CGFloat
    let load: () -> NSImage?
    /// Read once, because a message is drawn again with every word of the answer under it.
    @State private var image: NSImage?
    @State private var missing = false

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
            } else {
                Text(missing ? "Picture gone" : "").font(.caption).foregroundStyle(Palette.quiet).frame(width: height * 1.3)
            }
        }
        .frame(height: height).frame(maxWidth: height * 2.5).fixedSize(horizontal: true, vertical: false)
        .background(Palette.chip).clipShape(.rect(cornerRadius: 5))
        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.line) }
        .help(name).accessibilityLabel("Picture: \(name)")
        .onAppear { if image == nil { image = load(); missing = image == nil } }
    }
}
