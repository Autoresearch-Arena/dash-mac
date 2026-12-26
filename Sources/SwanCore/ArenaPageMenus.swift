// Author: Claude Opus 5.6 (High, later Low)
// Date: 23-December-2026
// PURPOSE: Adds an injection to the Arena form and sets its site and action. Those two menus ignore scripted clicks, so
//          the web view is handed real ones, one at a time, each only after arena-page.js has armed its guard. The guard
//          throws away any click that is not on the menu or option it was meant for, so Send cannot be reached.
// SRP/DRY check: Pass - finding the menus and guarding the clicks is arena-page.js; this only presses where it says.
import AppKit
import WebKit

/// An injection is on the page now, but its menus are left to you.
public struct HalfAdded: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
}

extension ArenaPage {
    /// Adds an injection and sets it to this place. The error says what is left to do by hand; it is HalfAdded when the
    /// injection itself is there.
    public func addInjection(_ place: Challenge.Place) async throws -> ArenaForm {
        guard isOnScreen else {
            throw EngineError(message: "The Arena page is not showing, so nothing was added; on the page, press New injection and choose "
                + "\(place.service) as its site and \(place.label) as its action.")
        }
        let data = try await reply("add", [true])
        if let problem = try JSONDecoder().decode(Answer.self, from: data).problem { throw EngineError(message: problem) }
        let number = try JSONDecoder().decode(Answer.self, from: data).added ?? 0
        do {
            try await choose(place.service, from: "site")
            try await choose(place.label, from: "action")
        } catch {
            throw HalfAdded(message: "\(number > 0 ? "Surface \(number)" : "A surface") was added, but \(error.localizedDescription); on the page, choose "
                + "\(place.service) as its site and \(place.label) as its action.")
        }
        return try await ask("grown")
    }

    struct Answer: Decodable {
        struct Point: Decodable { let x, y: Double }
        let problem: String?
        let added: Int?
        let set, opened, hit, open: Bool?
        let at: Point?
    }

    func answer(_ name: String, _ values: Any...) async throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: try await reply(name, values))
    }

    /// Sets a box that is a menu, such as a document's role.
    func pick(_ text: String, in field: FormField) async throws {
        guard isOnScreen else { throw EngineError(message: "The Arena page is not showing, so \(field.label) was not set to \(text).") }
        guard try await answer("work", field.key).set == true else { throw EngineError(message: "\(field.label) is no longer on the page.") }
        do { try await choose(text, from: "field-\(field.key.split(separator: "-", maxSplits: 1).last?.replacing(/^field-/, with: "") ?? "")") } catch {
            throw EngineError(message: "\(field.label) was not set to \(text), because \(error.localizedDescription.replacing("field-", with: "")).")
        }
    }

    var isOnScreen: Bool {
        guard let window = view.window else { return false }
        return window.isVisible && !window.isMiniaturized && !view.isHiddenOrHasHiddenAncestor && !view.visibleRect.isEmpty
    }

    /// Each problem is the middle of a sentence; addInjection writes the rest.
    private func choose(_ text: String, from menu: String) async throws {
        let closed = try await answer("menu", menu, text)
        if closed.set == true { return }
        guard let at = closed.at else { throw EngineError(message: "its \(menu) menu could not be reached") }
        guard try await press(at) else { throw EngineError(message: "the click did not reach its \(menu) menu") }
        // The page's menus let the first release after opening pass, to tell a click from a drag. Whether that was the one
        // that opened the menu depends on how fast it was drawn, so a choice that was not taken is clicked once more.
        var trouble = ""
        for round in 1...3 {
            let open = try await answer("option", menu, text)
            guard open.opened == true else { trouble = "its \(menu) menu did not open"; break }
            guard let at = open.at else { trouble = "its \(menu) menu does not offer \(text)"; break }
            let hit = try await press(at)
            if try await answer("chosen", menu, text, round < 3 ? 350 : 4000).set == true { return }
            trouble = hit ? "its \(menu) menu did not take \(text)" : "the click did not reach \(text) in its \(menu) menu"
        }
        throw EngineError(message: trouble)
    }

    /// One real click. False when it did not land on what the page helper aimed at.
    func press(_ at: Answer.Point) async throws -> Bool {
        guard isOnScreen else { return false }
        send(.leftMouseDown, at: at)
        let hit = (try? await answer("landed", "down").hit) ?? false
        // A click counts only where both halves land, so after a miss the button is let go outside the page.
        send(.leftMouseUp, at: hit ? at : .init(x: -50, y: -50))
        // Waited for, because the guard may go only once the release is through. Where it landed does not matter: a list
        // that opens right under the pointer catches it, and the caller checks what the page made of the click.
        // The release is out by now, so nothing that goes wrong from here on may read as if there was no click.
        _ = try? await answer("landed", "up")
        return hit
    }

    /// Handed straight to the web view, so nothing else in the app, or on the Mac, can receive it.
    func send(_ kind: NSEvent.EventType, at point: Answer.Point) {
        let (x, y) = (point.x * view.pageZoom, point.y * view.pageZoom)
        let place = view.convert(CGPoint(x: x, y: view.isFlipped ? y : view.bounds.height - y), to: nil)
        guard let event = NSEvent.mouseEvent(with: kind, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1,
                                             pressure: kind == .leftMouseDown ? 1 : 0) else { return }
        if kind == .leftMouseDown { view.mouseDown(with: event) } else { view.mouseUp(with: event) }
    }
}
