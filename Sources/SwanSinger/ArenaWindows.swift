// Author: Claude Opus 5.6 (Low, later Max, then Low)
// Date: 26-December-2026
// PURPOSE: What a browser does around a page: sign-in windows, links that open elsewhere, the page's own
//          questions, and choosing a file to upload. Every answer comes from you.
// SRP/DRY check: Pass - nothing here reads or changes the Arena page.
import AppKit
import SwanCore
import WebKit

@MainActor
final class ArenaWindows: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let began, loaded: () -> Void
    private let failed: (String, URL?) -> Void
    private var windows: [WKWebView: NSWindow] = [:]
    init(began: @escaping () -> Void, loaded: @escaping () -> Void, failed: @escaping (String, URL?) -> Void) {
        (self.began, self.loaded, self.failed) = (began, loaded, failed)
    }

    func webView(_ view: WKWebView, didCommit navigation: WKNavigation!) { if windows[view] == nil { began() } }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        if let window = windows[view] { window.title = view.url?.host() ?? "" } else { loaded() }
    }

    /// The page never arrived. Without this the space would just stay blank.
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let error = error as NSError
        // Going somewhere else before the first page arrives also lands here, and is no problem.
        guard windows[view] == nil, error.domain == NSURLErrorDomain, error.code != NSURLErrorCancelled else { return }
        failed(error.localizedDescription, error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
    }

    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { view.reload() }

    /// A page asking for a new window. Sign-in needs a real one; an ordinary link goes to your usual browser.
    func webView(_ view: WKWebView, createWebViewWith settings: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.navigationType == .linkActivated, let url = action.request.url, ["https", "http"].contains(url.scheme) {
            if url.host() == ArenaPage.home.host() { view.load(action.request) } else { NSWorkspace.shared.open(url) }
            return nil
        }
        let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 680), configuration: settings)
        (popup.uiDelegate, popup.navigationDelegate) = (self, self)
        let window = NSWindow(contentRect: popup.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = action.request.url?.host() ?? "Sign in"   // so you can see whose page is asking
        window.contentView = popup
        window.center()
        window.makeKeyAndOrderFront(nil)
        windows[popup] = window
        return popup
    }

    /// The tab they belong to is closing.
    func closeAll() {
        windows.values.forEach { $0.close() }
        windows = [:]
    }

    func webViewDidClose(_ view: WKWebView) { windows.removeValue(forKey: view)?.close() }

    // Without these three, the page's questions would be answered "no" without you seeing them.

    func webView(_ view: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        _ = ask(message, frame, buttons: ["OK"])
    }

    func webView(_ view: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        ask(message, frame, buttons: ["OK", "Cancel"]) == .alertFirstButtonReturn
    }

    func webView(_ view: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        return panel.runModal() == .OK ? panel.urls : nil
    }

    private func ask(_ message: String, _ frame: WKFrameInfo, buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = "\(frame.securityOrigin.host) says"
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert.runModal()
    }
}
