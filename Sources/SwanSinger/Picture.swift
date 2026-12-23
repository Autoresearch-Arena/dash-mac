// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: Draws one screen, or the Settings window under the name "Setup", into a picture file and quits, so a change
//          can be looked at without opening the app. The window is never visible, nothing goes out on the network and
//          the Arena page is not loaded.
//          scripts/picture.sh runs it with an empty home folder of its own, so real notes and settings are not touched.
//          The sidebar comes out blank, because the glass it sits on is not part of what a window can draw by itself.
// SRP/DRY check: Pass - development only; the app itself never calls it.
import AppKit
import SwanCore
import SwiftUI

@MainActor
enum Picture {
    /// Made-up content for a screen that needs some. Fill this in in your own copy, and never commit it.
    private static func pose(_ desk: Desk) {}

    /// The words after "--picture": screen, file, width, height, light or dark.
    static func take(_ words: [String]) {
        let screen = words.first.flatMap { word in Section.allCases.first { $0.rawValue.lowercased() == word.lowercased() } }
        let setup = words.first?.lowercased() == "setup"
        guard words.count == 5, setup || screen != nil, let width = Double(words[2]), let height = Double(words[3]) else {
            print("--picture <screen> <file.png> <width> <height> <light|dark>")
            exit(1)
        }
        // Run from the build folder the app has no bundle id, so its settings are not the installed app's. Start them clean.
        if Bundle.main.bundleIdentifier == nil { UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName) }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)   // no Dock icon, and it can never come to the front
        app.appearance = NSAppearance(named: words[4] == "dark" ? .darkAqua : .aqua)
        let desk = Desk()
        if let screen { desk.screen = screen }
        pose(desk)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: Group { if setup { SetupView(desk: desk) } else { RootView(desk: desk) } })
        host.sceneBridgingOptions = .all   // the title and toolbar
        window.contentView = host
        window.setContentSize(NSSize(width: width, height: height))
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        Task {
            try? await Task.sleep(for: .seconds(2.5))   // the transform engine loads after the window
            if setup { window.setContentSize(host.fittingSize) }   // it is always as big as what is in it
            let view = host.superview ?? host
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            do { try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: words[1])) } catch { print(error); exit(1) }
            exit(0)
        }
        app.run()
    }
}
