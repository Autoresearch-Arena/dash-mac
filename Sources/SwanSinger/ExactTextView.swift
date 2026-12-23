// Author: Claude Opus 5.6 (Low, later High)
// Date: 23-December-2026
// PURPOSE: A plain-text box built on the Mac's own text view, so right-click, paste, undo, find and services
//          all work. SwiftUI's TextEditor is not used because it applies smart quotes, smart dashes and
//          autocorrect, which would silently change text that has to be exact.
// SRP/DRY check: Pass - the one text box used for input, output and notes.
import AppKit
import SwiftUI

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
    /// Swift counts differently composed accents as equal text, so SwiftUI would skip an update that changes only
    /// those. A different length tells it to look.
    private let length: Int

    init(text: Binding<String>, editable: Bool = true, font: NSFont = .monospacedSystemFont(ofSize: 13, weight: .regular), singleLine: Bool = false,
         rightToLeft: Bool = false, tallest: CGFloat? = nil, opensAt: Int? = nil) {
        (self.singleLine, self.rightToLeft, self.tallest, self.opensAt) = (singleLine, rightToLeft, tallest, opensAt)
        (_text, self.editable, self.font, length) = (text, editable, font, text.wrappedValue.utf8.count)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // The older text engine, on purpose: with the newer one, Undo and Redo change the box without telling
        // its delegate, so the app would keep working on text that is no longer on screen.
        let view = NSTextView(usingTextLayoutManager: false)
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
        if let opensAt, opensAt > 0 {
            // A moment later, because a box without a size has nothing to scroll.
            Task { Self.show(from: opensAt, in: view) }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        setDirection(of: view)
        // Never overwrite while an accent or Asian-language character is half typed. Compare exactly: Swift's ==
        // treats differently composed accents as equal, and here that difference matters.
        guard !view.hasMarkedText(), !(view.string as NSString).isEqual(to: text) else { return }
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
        guard editable, !singleLine else { return }
        let end = NSRange(location: (view.string as NSString).length, length: 0)
        view.setSelectedRange(start == 0 ? NSRange(location: 0, length: 0) : end)
        Self.show(from: start, in: view)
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
        override func scrollWheel(with event: NSEvent) {
            if let document = documentView, document.frame.height <= contentView.bounds.height + 1 {
                nextResponder?.scrollWheel(with: event)
            } else {
                super.scrollWheel(with: event)
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ExactTextView
        var updating = false
        /// Each box has its own history. Shared, Undo in Notes could change the Transform input off screen.
        private let undo = UndoManager()
        func undoManager(for view: NSTextView) -> UndoManager? { undo }
        init(_ parent: ExactTextView) { self.parent = parent }
        func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool {
            guard parent.singleLine else { return false }
            switch command {
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertNewline(_:)): view.window?.selectNextKeyView(view)
            case #selector(NSResponder.insertBacktab(_:)): view.window?.selectPreviousKeyView(view)
            default: return false
            }
            return true
        }
        func textDidChange(_ notification: Notification) {
            guard !updating, let view = notification.object as? NSTextView else { return }
            var text = view.string
            text.makeContiguousUTF8()   // a copy Swift can count quickly
            parent.text = text
        }
    }
}
