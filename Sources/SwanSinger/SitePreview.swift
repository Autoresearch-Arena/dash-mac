// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Draws a site from the Library the way the sandbox will: with its own files and nothing from anywhere else. The files
//          are handed over by the app under an address of its own; every other address is refused, by the browser's own block
//          list and once more when the page wants to go somewhere. Scripts run only when asked for, as one could reach out in ways
//          that list does not know.
// SRP/DRY check: Pass - looks only. The Arena's page is ArenaPage; what is wrong with a site is SwanCore's Site.
import SwanCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct SitePreview: NSViewRepresentable {
    let site: Library.Site
    /// The file to show, which has to be a page.
    let path: String
    let runsScripts: Bool
    let data: (Library.Site.File) -> Data?

    static let scheme = "swan-site"
    /// Nothing may load but the site's own files and what is written into them.
    private static let rules = #"""
        [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
         {"trigger":{"url-filter":"^(swan-site|data|blob|about):"},"action":{"type":"ignore-previous-rules"}}]
        """#

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()   // apart from the Arena's sign-in, and gone when the editor closes
        settings.setURLSchemeHandler(context.coordinator, forURLScheme: Self.scheme)
        let view = WKWebView(frame: .zero, configuration: settings)
        view.navigationDelegate = context.coordinator
        context.coordinator.view = view
        Task {
            // Nothing is drawn before the block list is in place.
            guard let list = try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "site-preview", encodedContentRuleList: Self.rules) else { return }
            view.configuration.userContentController.add(list)
            context.coordinator.isReady = true
            context.coordinator.load()
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) { context.coordinator.show(site, path, runsScripts, data) }

    @MainActor final class Coordinator: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
        weak var view: WKWebView?
        var isReady = false
        private var site: Library.Site?, path = "", shown = ""
        private var runsScripts = false
        private var data: (Library.Site.File) -> Data? = { _ in nil }
        private var later: Task<Void, Never>?

        func show(_ site: Library.Site, _ path: String, _ runsScripts: Bool, _ data: @escaping (Library.Site.File) -> Data?) {
            let mark = "\(runsScripts) \(path) \(site.mark)", isFirst = shown.isEmpty
            guard mark != shown else { return }
            (self.site, self.path, self.runsScripts, self.data, shown) = (site, path, runsScripts, data, mark)
            later?.cancel()
            // Not at every key you press.
            later = Task {
                if !isFirst { try? await Task.sleep(for: .milliseconds(400)) }
                if !Task.isCancelled { load() }
            }
        }

        func load() {
            guard isReady, site != nil else { return }
            var address = URLComponents()
            (address.scheme, address.host, address.path) = (SitePreview.scheme, "site", "/" + path)
            if let url = address.url { view?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)) }
        }

        func webView(_ view: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
            var path = String(url.path(percentEncoded: false).drop { $0 == "/" })
            if path.isEmpty || path.hasSuffix("/") { path += Library.Site.index }
            guard let file = site?.file(path), let found = data(file) else {
                task.didReceive(HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: ["Content-Type": "text/plain"])!)
                return task.didFinish()
            }
            let kind = UTType(filenameExtension: (path as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": file.text == nil ? kind : "\(kind); charset=utf-8", "Content-Length": "\(found.count)"])!)
            task.didReceive(found)
            task.didFinish()
        }
        func webView(_ view: WKWebView, stop task: any WKURLSchemeTask) {}   // it was answered at once

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
            preferences.allowsContentJavaScript = runsScripts
            return (["about", "data", "blob", SitePreview.scheme].contains(action.request.url?.scheme ?? "") ? .allow : .cancel, preferences)
        }
    }
}
