// Author: Claude Opus 5.6 High
// Date: 23-December-2026
// PURPOSE: Shows text in columns, read top to bottom, for Mongolian, Chinese, Japanese, kana and Bopomofo. The Mac's own
//          text view runs its columns the wrong way for Mongolian, so this is a small web view that only ever shows the
//          one text: read only, no page scripts, nothing loaded, and Copy gives plain text.
// SRP/DRY check: Pass - rows, in either direction, are ExactTextView.
import SwiftUI
import WebKit

struct ColumnsView: NSViewRepresentable {
    let text: String
    /// The standard language code, such as "ja" or "mn-Mong". It picks the font, and Mongolian's direction.
    let language: String
    /// Swift counts differently composed accents as equal text, so a different length tells SwiftUI to look.
    private let length: Int

    init(text: String, language: String) { (self.text, self.language, length) = (text, language, text.utf8.count) }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        settings.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = PlainCopyWebView(frame: .zero, configuration: settings)
        view.navigationDelegate = context.coordinator
        view.loadHTMLString(page, baseURL: nil)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) { context.coordinator.show(text, in: view) }

    /// An empty page. The text goes in afterwards as text, so nothing in it is ever read as part of the page.
    private var page: String {
        let mongolian = language == "mn-Mong"
        return """
            <!DOCTYPE html><html lang="\(language)"><head><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
            <style>
            :root { color-scheme: light dark; writing-mode: \(mongolian ? "vertical-lr" : "vertical-rl"); }
            body { margin: 8px; background: Canvas; color: CanvasText;
                   font: 18px/1.6 \(mongolian ? "'Noto Sans Mongolian', " : "")system-ui; }
            p { margin: 0; white-space: pre-wrap; overflow-wrap: anywhere; }
            </style></head><body><p></p></body></html>
            """
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        private var text = ""
        private var ready = false

        func show(_ text: String, in view: WKWebView) {
            guard !text.utf8.elementsEqual(self.text.utf8) else { return }
            self.text = text
            if ready { fill(view) }
        }

        private func fill(_ view: WKWebView) {
            view.callAsyncJavaScript("document.querySelector('p').textContent = text", arguments: ["text": text], in: nil, in: .defaultClient)
        }

        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
            ready = true
            fill(view)
        }

        /// The empty page is the only thing it may ever load.
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            action.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
    }
}

/// A web view would copy its fonts and colours along with the text, and offers to search the web for it.
private final class PlainCopyWebView: WKWebView {
    @objc(copy:) func copyPlain(_ sender: Any?) {
        Task {
            let selected = try? await callAsyncJavaScript("const s = getSelection(); return s.rangeCount ? s.getRangeAt(0).toString() : ''",
                                                          contentWorld: .defaultClient) as? String
            if let selected, !selected.isEmpty { Clipboard.copy(selected) }
        }
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        let copy = NSMenuItem(title: "Copy", action: #selector(copyPlain), keyEquivalent: "")
        copy.target = self
        menu.items = [copy]
    }

    /// The page around it scrolls up and down; only a sideways push moves the columns.
    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) { nextResponder?.scrollWheel(with: event) } else { super.scrollWheel(with: event) }
    }
}
