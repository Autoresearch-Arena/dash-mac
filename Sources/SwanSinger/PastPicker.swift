// Author: Claude Opus 5.6 Max
// Date: 23-December-2026
// PURPOSE: Past submissions on every text screen: the Past button with its list, and the strip that shows which
//          submission you are working from.
// SRP/DRY check: Pass - state is PastModel; one attempt in full is the Results screen's detail view.
import SwanCore
import SwiftUI

/// Goes with the buttons above a screen's text box. Stand-in: piece 7 fills this in.
struct PastButton: View {
    let screen: Section
    var body: some View { EmptyView() }
}

/// Goes above the text box. Takes no room while nothing is in hand. Stand-in: piece 7 fills this in.
struct PastStrip: View {
    let screen: Section
    var body: some View { EmptyView() }
}

/// Sends one attempt from a list to any screen. Stand-in: piece 7 adds the other screens.
struct PastSendMenu: View {
    let attempt: PastAttempt
    let detail: RunDetail?
    @Environment(Desk.self) private var desk

    var body: some View {
        if let detail { Button("To Chat") { desk.send(PastLayout.story(attempt.summary, detail), to: .chat) }.controlSize(.small) }
    }
}

/// Shift-Command-O. Stand-in: piece 7 fills this in.
struct PastCommands: Commands {
    let desk: Desk
    var body: some Commands { EmptyCommands() }
}
