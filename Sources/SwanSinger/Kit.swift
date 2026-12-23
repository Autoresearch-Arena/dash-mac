// Author: Claude Opus 5.6 (Max, later High)
// Date: 23-December-2026
// PURPOSE: The small pieces every screen is built from, so they all look alike: names with an emoji, pane headers,
//          chips, keys to click, cards, empty screens, the problem bar, and the text pane with its counts.
// SRP/DRY check: Pass - looks only, no state; colours are Palette.swift.
import SwiftUI

/// An emoji and a name. The emoji has a fixed width, so names line up, and VoiceOver skips it.
struct NameLabel: View {
    let emoji: String
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Text(emoji).frame(width: 18).accessibilityHidden(true)
            Text(text).lineLimit(1)
        }
    }
}

/// The bar on top of a pane: its name, a short detail such as a count, and its buttons on the right.
/// Give a text field among the buttons its own width, or it takes the room the name needs.
struct PaneHeader<Buttons: View>: View {
    var emoji = ""
    let title: String
    var detail = ""
    @ViewBuilder let buttons: Buttons

    var body: some View {
        HStack(spacing: 6) {
            Group { if emoji.isEmpty { Text(title).lineLimit(1) } else { NameLabel(emoji: emoji, text: title) } }
                .fontWeight(.semibold)
                // A name too long for the bar is cut short, so the whole of it is here.
                .help(title)
            if !detail.isEmpty { Text(detail).foregroundStyle(Palette.quiet).lineLimit(1).help(detail) }
            Spacer(minLength: 4)
            // When room is short the name gives way, not the buttons.
            buttons.layoutPriority(1)
        }
        .controlSize(.small)
        .padding(.horizontal, 8)
        .frame(height: 28)
    }
}

struct Chip: View {
    var emoji = ""
    let text: String
    /// The one the next click works on.
    var lit = false

    var body: some View {
        Group { if emoji.isEmpty { Text(text).lineLimit(1) } else { NameLabel(emoji: emoji, text: text) } }
            .font(.system(size: 11))
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Palette.chip, in: .rect(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(lit ? Palette.lit : .clear, lineWidth: 1.5) }
    }
}

/// The look of something small to click: a flat key with a darker lower edge, on which it moves up and down.
/// Its size never changes, so nothing around it moves.
struct KeyFace: ViewModifier {
    let height: CGFloat
    var radius: CGFloat = 5
    /// In use: solid.
    var isOn = false
    /// The one the next click or Return works on: outlined.
    var isLit = false
    var isOver = false
    var isPressed = false
    @Environment(\.pixelLength) private var hairline

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content
            .frame(height: height - 1)
            .clipShape(shape)
            .background(isOn ? Palette.accent : isOver ? Palette.keyOver : Palette.key, in: shape)
            .overlay {
                shape.strokeBorder(isLit ? Palette.lit : isOn ? .clear : Palette.quiet.opacity(isOver ? 0.8 : 0.4), lineWidth: isLit ? 1.5 : hairline)
            }
            .offset(y: isPressed ? 1 : isOver ? -1 : 0)
            .padding(.bottom, 1)
            .background { shape.fill(Palette.keyEdge).padding(.top, 2) }
            .contentShape(.rect)
    }
}

/// A button that is a key.
struct KeyStyle: ButtonStyle {
    let height: CGFloat
    var radius: CGFloat = 5
    var isOn = false
    var isLit = false

    func makeBody(configuration: Configuration) -> some View {
        Key(configuration: configuration, style: self)
    }

    /// A style cannot remember where the pointer is; a view can.
    private struct Key: View {
        let configuration: Configuration
        let style: KeyStyle
        @State private var isOver = false

        var body: some View {
            configuration.label
                .modifier(KeyFace(height: style.height, radius: style.radius, isOn: style.isOn, isLit: style.isLit,
                                  isOver: isOver, isPressed: configuration.isPressed))
                .onHover { isOver = $0 }
        }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}

/// What a screen or pane shows when there is nothing in it yet.
struct EmptyPane: View {
    let emoji: String
    let title: String
    var text = ""

    var body: some View {
        VStack(spacing: 6) {
            Text(emoji).font(.system(size: 40)).accessibilityHidden(true)
            Text(title).font(.headline)
            if !text.isEmpty { Text(text).foregroundStyle(Palette.quiet).fixedSize(horizontal: false, vertical: true) }
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// What went wrong, in one place and one colour. Takes no room when there is nothing to say.
struct ProblemBar: View {
    let text: String?

    var body: some View {
        if let text {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.problem).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        }
    }
}

/// A titled box with its buttons on top and character, byte and word counts underneath.
struct TextPane<Actions: View, Content: View>: View {
    let title: String
    let text: String
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: title) { actions }
            Palette.line.frame(height: 1)
            content
            Palette.line.frame(height: 1)
            TextCounts(text: text)
        }
        .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.line) }
    }
}

struct TextCounts: View {
    let text: String

    var body: some View {
        // Characters are code points, as on the website, so invisible ones are counted too.
        Text("\(text.unicodeScalars.count) characters   \(text.utf8.count) bytes   \(text.split(whereSeparator: \.isWhitespace).count) words")
            .font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.quiet).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).frame(height: 22)
    }
}
