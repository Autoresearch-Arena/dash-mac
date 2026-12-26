// Author: Claude Opus 5.6 (Low, later High, then Low; a name for the board of markers and dropped files by Low)
// Date: 26-December-2026
// PURPOSE: A plain-text box built on the Mac's own text view, so right-click, paste, undo, find and services
//          all work. SwiftUI's TextEditor is not used because it applies smart quotes, smart dashes and
//          autocorrect, which would silently change text that has to be exact.
// SRP/DRY check: Pass - the one text box used for input, output and notes.
import AppKit
import SwiftUI

/// A place in the text with a colour behind it. Only drawn, so the text stays plain and copying takes no colour along.
struct Tint: Equatable {
    let range: NSRange
    let color: Color
}

struct ExactTextView: NSViewRepresentable {
    @Binding var text: String
    let editable: Bool
    let font: NSFont
    /// Tab and Return move to the next box instead of being typed.
    var singleLine = false
    /// Lines start at the right edge, for Arabic, Hebrew and the like. Only how the text is shown; no character is added.
    var rightToLeft = false
    /// As tall as its text, up to this height. Nil fills the room it is given.
    var tallest: CGFloat?
    /// Where to begin showing a text that is there already when the box appears, counted as the text view counts.
    var opensAt: Int?
    /// Later ones cover earlier ones. They may be a keystroke behind the text.
    var tints: [Tint] = []
    /// Called with the places you pick with the mouse or the keyboard; a place without length is a click. Called with
    /// none when you click beside the text, and once when you begin to type.
    var onPick: (([NSRange]) -> Void)?
    /// Return calls this instead of being typed. Shift-Return and Option-Return still begin a new line.
    var onReturn: (() -> Void)?
    /// What the board of markers calls this box. Nil where markers are not put in from the board.
    var boxName: String?
    /// Called when pictures are pasted or dropped here. Nil where only text belongs.
    var onPictures: ((NSPasteboard) -> Void)?
    /// Called with files dropped here. Nil types their names, as any text box does.
    var onFiles: (([URL]) -> Void)?
    /// Swift counts differently composed accents as equal text, so SwiftUI would skip an update that changes only
    /// those. A different length tells it to look.
    private let length: Int

    init(text: Binding<String>, editable: Bool = true, font: NSFont = .monospacedSystemFont(ofSize: 13, weight: .regular), singleLine: Bool = false,
         rightToLeft: Bool = false, tallest: CGFloat? = nil, opensAt: Int? = nil, tints: [Tint] = [], onPick: (([NSRange]) -> Void)? = nil, onReturn: (() -> Void)? = nil,
         boxName: String? = nil, onPictures: ((NSPasteboard) -> Void)? = nil, onFiles: (([URL]) -> Void)? = nil) {
        self.boxName = boxName
        (self.onReturn, self.onPictures, self.onFiles) = (onReturn, onPictures, onFiles)
        (self.singleLine, self.rightToLeft, self.tallest, self.opensAt) = (singleLine, rightToLeft, tallest, opensAt)
        (self.tints, self.onPick) = (tints, onPick)
        (_text, self.editable, self.font, length) = (text, editable, font, text.wrappedValue.utf8.count)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    /// The name a text view goes by on the board of markers. Nil for any other view.
    static func boxName(of view: NSTextView) -> String? { (view.delegate as? Coordinator)?.parent.boxName }

    func makeNSView(context: Context) -> NSScrollView {
        // The older text engine, on purpose: with the newer one, Undo and Redo change the box without telling
        // its delegate, so the app would keep working on text that is no longer on screen.
        let view = onPictures != nil ? PictureTextView(usingTextLayoutManager: false)
            : onFiles != nil ? FileTextView(usingTextLayoutManager: false)
            : onPick == nil ? NSTextView(usingTextLayoutManager: false) : PickingTextView(usingTextLayoutManager: false)
        if let view = view as? FileTextView {
            view.onFiles = { [weak coordinator = context.coordinator] in coordinator?.parent.onFiles?($0) }
        }
        if let view = view as? PictureTextView {
            view.onPictures = { [weak coordinator = context.coordinator] in coordinator?.parent.onPictures?($0) }
        }
        if let view = view as? PickingTextView {
            view.onClick = { [weak coordinator = context.coordinator] in coordinator?.pick($0) }
            // What you select here is what is lit, so it has that colour, also after a click elsewhere on the screen.
            view.selectedTextAttributes = [.backgroundColor: NSColor(Palette.lit.opacity(0.4))]
        }
        // Boxes you type in keep the usual drawing, because the insertion point and typing depend on it.
        if !editable { view.textContainer?.replaceLayoutManager(SolidBlocks()) }
        view.autoresizingMask = [.width]
        view.isVerticallyResizable = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let scroll = PassingScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.documentView = view
        view.delegate = context.coordinator
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isEditable = editable
        view.isSelectable = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.inlinePredictionType = .no
        view.writingToolsBehavior = .none
        view.font = font
        view.textColor = .textColor
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.string = text
        setDirection(of: view)
        if !editable {
            let font = font
            scroll.onResize = { Self.fitCode(in: $0, font: font) }
        }
        if let opensAt, opensAt > 0 {
            // A moment later, because a box without a size has nothing to scroll.
            Task { Self.show(from: opensAt, in: view) }
        }
        // A box that sends is the one you are about to type in.
        if onReturn != nil { Task { view.window?.makeFirstResponder(view) } }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        setDirection(of: view)
        defer { context.coordinator.draw(tints, in: view) }
        // Never overwrite while an accent or Asian-language character is half typed. Compare exactly: Swift's ==
        // treats differently composed accents as equal, and here that difference matters.
        guard !view.hasMarkedText(), !(view.string as NSString).isEqual(to: text) else { return }
        context.coordinator.isRedrawDue = true
        let whole = NSRange(location: 0, length: (view.string as NSString).length)
        // Where the new part starts when the text only got longer, or else the beginning. Asked before the box changes,
        // because its string changes along with it.
        let start = (text as NSString).range(of: view.string, options: [.literal, .anchored]).location == 0 ? whole.length : 0
        if editable, view.window != nil {
            // Go through the text system so Undo can bring back what Clear or a tag button replaced.
            context.coordinator.updating = true
            if view.shouldChangeText(in: whole, replacementString: text) {
                view.textStorage?.replaceCharacters(in: whole, with: text)
                view.didChangeText()
            }
            context.coordinator.updating = false
        } else {
            view.string = text
        }
        // New text takes on the look of the first letter it replaces, which may be a stand-in font for another script.
        view.font = font
        view.textColor = .textColor
        setDirection(of: view)
        if !editable { Self.fitCode(in: scroll, font: font) }
        guard editable, !singleLine else { return }
        let end = NSRange(location: (view.string as NSString).length, length: 0)
        view.setSelectedRange(start == 0 ? NSRange(location: 0, length: 0) : end)
        Self.show(from: start, in: view)
    }

    /// A code drawn in block characters is only of use as a whole, so its letters shrink until all of it is in view. It
    /// is black on white in dark mode too, because not every scanner reads one the other way round.
    private static func fitCode(in scroll: NSScrollView, font: NSFont) {
        guard let view = scroll.documentView as? NSTextView, let layout = view.layoutManager as? SolidBlocks else { return }
        layout.isCode = view.string.contains("\u{2588}") && view.string.unicodeScalars.allSatisfy { $0 == " " || $0 == "\n" || SolidBlocks.blocks.contains($0) }
        guard layout.isCode else { return }
        if view.textColor != .black { view.textColor = .black }
        guard scroll.bounds.width > 40, scroll.bounds.height > 40 else { return }
        let lines = view.string.split(separator: "\n", omittingEmptySubsequences: false)
        let columns = CGFloat(lines.map(\.count).max() ?? 0), rows = CGFloat(lines.count)
        let edge = 2 * (view.textContainer?.lineFragmentPadding ?? 0)
        let room = NSSize(width: scroll.bounds.width - 2 * view.textContainerInset.width - edge, height: scroll.bounds.height - 2 * view.textContainerInset.height)
        // Line heights come in whole points, so sizes are tried and not worked out.
        let size = stride(from: font.pointSize, to: 1.5, by: -0.25).first { size in
            let smaller = font.withSize(size)
            return smaller.maximumAdvancement.width * columns <= room.width && layout.defaultLineHeight(for: smaller) * rows <= room.height
        }
        let fitting = font.withSize(size ?? 1.5)
        if view.font != fitting { view.font = fitting }
    }

    /// Coming up from the end puts this place at the top of the box, not at the bottom.
    private static func show(from start: Int, in view: NSTextView) {
        let length = (view.string as NSString).length
        view.scrollRangeToVisible(NSRange(location: length, length: 0))
        view.scrollRangeToVisible(NSRange(location: min(start, length), length: 0))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        guard let tallest, let width = proposal.width, width.isFinite, let view = scroll.documentView as? NSTextView,
              let padding = view.textContainer?.lineFragmentPadding else { return nil }
        let inset = view.textContainerInset
        // A text this long reaches the limit anyway, and measuring it takes time.
        guard view.attributedString().length < 5_000 else { return CGSize(width: width, height: tallest) }
        let room = CGSize(width: max(1, width - 2 * (inset.width + padding)), height: .greatestFiniteMagnitude)
        let height = view.attributedString().boundingRect(with: room, options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        return CGSize(width: width, height: min(tallest, ceil(height) + 2 * inset.height))
    }

    private func setDirection(of view: NSTextView) {
        let direction: NSWritingDirection = rightToLeft ? .rightToLeft : .natural
        if view.baseWritingDirection != direction { (view.alignment, view.baseWritingDirection) = (.natural, direction) }
    }

    /// Passes the scroll wheel on to the page around it while all of its own text is in view.
    private final class PassingScrollView: NSScrollView {
        var onResize: ((NSScrollView) -> Void)?

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            onResize?(self)
        }

        override func scrollWheel(with event: NSEvent) {
            if let document = documentView, document.frame.height <= contentView.bounds.height + 1 {
                nextResponder?.scrollWheel(with: event)
            } else {
                super.scrollWheel(with: event)
            }
        }
    }

    /// Draws block characters as shapes that fill their whole place and touch, as terminals do. In most fonts they leave
    /// thin gaps between lines, and then no scanner reads a code made of them. Everything else is drawn as usual.
    private final class SolidBlocks: NSLayoutManager {
        /// The whole text is one code, so it gets white paper behind it.
        var isCode = false

        override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
            if isCode, let container = textContainers.first {
                NSColor.white.setFill()
                usedRect(for: container).offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -4, dy: -6).fill()
            }
            super.drawBackground(forGlyphRange: glyphs, at: origin)
        }

        override func drawGlyphs(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
            guard let storage = textStorage, let page = NSGraphicsContext.current?.cgContext else { return super.drawGlyphs(forGlyphRange: glyphs, at: origin) }
            let text = storage.string as NSString
            let end = NSMaxRange(characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            var next = characterIndexForGlyph(at: glyphs.location), drawn = glyphs.location
            func drawText(upTo glyph: Int) {
                if glyph > drawn { super.drawGlyphs(forGlyphRange: NSRange(location: drawn, length: glyph - drawn), at: origin) }
            }
            while next < end {
                let at = text.rangeOfCharacter(from: Self.blocks, range: NSRange(location: next, length: end - next)).location
                guard at != NSNotFound else { break }
                next = at + 1
                let glyph = glyphIndexForCharacter(at: at)
                guard let shapes = Self.shapes[text.character(at: at)], let font = storage.attribute(.font, at: at, effectiveRange: nil) as? NSFont else { continue }
                drawText(upTo: glyph)
                drawn = glyph + 1
                let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let left = line.minX + location(forGlyphAt: glyph).x + origin.x
                let width = font.advancement(forCGGlyph: cgGlyph(at: glyph)).width
                (storage.attribute(.foregroundColor, at: at, effectiveRange: nil) as? NSColor ?? .textColor).setFill()
                for shape in shapes {
                    let place = NSRect(x: left + shape.minX * width, y: line.minY + origin.y + shape.minY * line.height,
                                       width: shape.width * width, height: shape.height * line.height)
                    // Whole pixels, or a pale seam shows where two shapes meet.
                    let (start, end) = (page.convertToDeviceSpace(place.origin), page.convertToDeviceSpace(CGPoint(x: place.maxX, y: place.maxY)))
                    let pixels = CGRect(x: start.x.rounded(), y: start.y.rounded(), width: end.x.rounded() - start.x.rounded(),
                                        height: end.y.rounded() - start.y.rounded()).standardized
                    page.convertToUserSpace(pixels).fill()
                }
            }
            drawText(upTo: NSMaxRange(glyphs))
        }

        static let blocks = CharacterSet(charactersIn: "\u{2580}\u{2584}\u{2588}\u{258C}\u{2590}").union(CharacterSet(charactersIn: "\u{2596}"..."\u{259F}"))
        /// What each one covers of its place, as shares of its width and height from the top left.
        private static let shapes: [unichar: [CGRect]] = {
            let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
            let top = CGRect(x: 0, y: 0, width: 1, height: 0.5), bottom = CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
            let left = CGRect(x: 0, y: 0, width: 0.5, height: 1), right = CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
            let topLeft = top.intersection(left), topRight = top.intersection(right)
            let bottomLeft = bottom.intersection(left), bottomRight = bottom.intersection(right)
            return [0x2580: [top], 0x2584: [bottom], 0x2588: [whole], 0x258C: [left], 0x2590: [right],
                    0x2596: [bottomLeft], 0x2597: [bottomRight], 0x2598: [topLeft], 0x2599: [left, bottomRight], 0x259A: [topLeft, bottomRight],
                    0x259B: [top, bottomLeft], 0x259C: [top, bottomRight], 0x259D: [topRight], 0x259E: [topRight, bottomLeft], 0x259F: [bottom, topRight]]
        }()
    }

    /// Hands pictures over instead of ignoring them or typing their file names. Text is pasted and dropped as in any box.
    private final class PictureTextView: NSTextView {
        var onPictures: ((NSPasteboard) -> Void)?

        override func paste(_ sender: Any?) {
            if PictureBoard.has(.general) { onPictures?(.general) } else { super.paste(sender) }
        }
        /// Otherwise Paste is grey while only a picture is on the clipboard.
        override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
            item.action == #selector(paste(_:)) && PictureBoard.has(.general) || super.validateUserInterfaceItem(item)
        }
        override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.fileURL, .png, .tiff] }
        override func draggingEntered(_ drag: any NSDraggingInfo) -> NSDragOperation {
            PictureBoard.has(drag.draggingPasteboard) ? .copy : super.draggingEntered(drag)
        }
        override func draggingUpdated(_ drag: any NSDraggingInfo) -> NSDragOperation {
            PictureBoard.has(drag.draggingPasteboard) ? .copy : super.draggingUpdated(drag)
        }
        override func performDragOperation(_ drag: any NSDraggingInfo) -> Bool {
            guard PictureBoard.has(drag.draggingPasteboard) else { return super.performDragOperation(drag) }
            onPictures?(drag.draggingPasteboard)
            return true
        }
    }

    /// Hands dropped files over instead of typing their names. The drag never reaches the screen around the box, so the box
    /// has to pass it on. Dropped text is taken as in any box.
    final class FileTextView: NSTextView {
        var onFiles: (([URL]) -> Void)?

        private func files(_ drag: any NSDraggingInfo) -> [URL] {
            drag.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        }
        override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.fileURL] }
        override func draggingEntered(_ drag: any NSDraggingInfo) -> NSDragOperation { files(drag).isEmpty ? super.draggingEntered(drag) : .copy }
        override func draggingUpdated(_ drag: any NSDraggingInfo) -> NSDragOperation { files(drag).isEmpty ? super.draggingUpdated(drag) : .copy }
        override func prepareForDragOperation(_ drag: any NSDraggingInfo) -> Bool { files(drag).isEmpty ? super.prepareForDragOperation(drag) : true }
        override func performDragOperation(_ drag: any NSDraggingInfo) -> Bool {
            let files = files(drag)
            guard !files.isEmpty else { return super.performDragOperation(drag) }
            onFiles?(files)
            return true
        }
        override func concludeDragOperation(_ drag: (any NSDraggingInfo)?) { if drag.map({ files($0).isEmpty }) ?? true { super.concludeDragOperation(drag) } }
    }

    /// Tells a click from the insertion point moving for any other reason.
    private final class PickingTextView: NSTextView {
        var onClick: (([NSRange]) -> Void)?
        /// True until the mouse button is up again. The places are final only then.
        private(set) var isTracking = false

        override func mouseDown(with event: NSEvent) {
            isTracking = true
            super.mouseDown(with: event)   // returns when the button is up
            isTracking = false
            let places = selectedRanges.map(\.rangeValue)
            let isBeside = places.allSatisfy { $0.length == 0 } && !isOnText(convert(event.locationInWindow, from: nil))
            onClick?(isBeside ? [] : places)
        }

        private func isOnText(_ point: NSPoint) -> Bool {
            guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return false }
            let place = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
            let glyph = layoutManager.glyphIndex(for: place, in: textContainer)
            return layoutManager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).insetBy(dx: -4, dy: -4).contains(place)
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ExactTextView
        var updating = false
        /// The text changed since the tints were drawn.
        var isRedrawDue = false
        private var drawn: [Tint] = []
        private var isTyping = false
        /// Each box has its own history. Shared, Undo in Notes could change the Transform input off screen.
        private let undo = UndoManager()
        func undoManager(for view: NSTextView) -> UndoManager? { undo }
        init(_ parent: ExactTextView) { self.parent = parent }
        func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool {
            if let send = parent.onReturn, command == #selector(NSResponder.insertNewline(_:)) {
                guard NSApp.currentEvent?.modifierFlags.contains(.shift) != true else { return false }
                send()
                return true
            }
            guard parent.singleLine else { return false }
            switch command {
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertNewline(_:)): view.window?.selectNextKeyView(view)
            case #selector(NSResponder.insertBacktab(_:)): view.window?.selectPreviousKeyView(view)
            default: return false
            }
            return true
        }
        func textDidChange(_ notification: Notification) {
            isRedrawDue = true
            guard !updating, let view = notification.object as? NSTextView else { return }
            var text = view.string
            text.makeContiguousUTF8()   // a copy Swift can count quickly
            parent.text = text
            if !isTyping {
                isTyping = true
                parent.onPick?([])
            }
        }
        /// Selections made with the keys or a menu. Typing, too, moves the insertion point, but it never leaves anything selected.
        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let view = notification.object as? PickingTextView, !view.isTracking, !view.hasMarkedText(),
                  !undo.isUndoing, !undo.isRedoing else { return }
            let places = view.selectedRanges.map(\.rangeValue).filter { $0.length > 0 }
            if !places.isEmpty { pick(places) }
        }
        func pick(_ places: [NSRange]) {
            isTyping = false
            parent.onPick?(places)
        }
        func draw(_ tints: [Tint], in view: NSTextView) {
            guard tints != drawn || isRedrawDue && !tints.isEmpty, let layout = view.layoutManager else { return }
            (drawn, isRedrawDue) = (tints, false)
            let whole = NSRange(location: 0, length: (view.string as NSString).length)
            layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: whole)
            for tint in tints {
                let range = NSIntersectionRange(tint.range, whole)
                if range.length > 0 { layout.addTemporaryAttribute(.backgroundColor, value: NSColor(tint.color), forCharacterRange: range) }
            }
        }
    }
}
