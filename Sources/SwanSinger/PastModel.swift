// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: State behind past submissions: the joined list, the one you have in hand, and pulling one into a screen.
// SRP/DRY check: Pass - reading and layout are SwanCore's PastAttempts and PastLayout; the list and strip are PastPicker.
import SwanCore
import Foundation

/// A past submission you are working from, and the field you are on.
struct PastInHand: Equatable, Sendable {
    let summary: RunSummary
    /// The challenge's short name.
    let challenge: String
    let detail: RunDetail
    /// Nil only when the attempt holds no text at all.
    var field: NamedText?
}

/// Stand-in: piece 7 fills this in.
@MainActor @Observable
final class PastModel {
    /// Stays with you from screen to screen until you let go of it.
    private(set) var inHand: PastInHand?
    /// Newest first.
    private(set) var attempts: [PastAttempt] = []
    @ObservationIgnored weak var desk: Desk?

    func start() {}

    /// The Arena screen has just read these from the page.
    func learned(_ attempts: [Attempt], of challenge: String) {}

    /// Reads an attempt's text and brings it to a screen, on its longest text.
    func pull(_ attempt: PastAttempt, to screen: Section) {}

    /// Another field of the attempt in hand.
    func work(on field: NamedText, in screen: Section) {}

    func letGo() { inHand = nil }
}
