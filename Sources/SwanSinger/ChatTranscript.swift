// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The conversation in Chat: your messages in bubbles with what went along folded, answers as plain formatted
//          text, thinking and tools folded into one line, and fenced texts with buttons that put them in the page's boxes.
// SRP/DRY check: Pass - looks only. Splitting an answer is SwanCore's Markup; filling the page is ArenaModel.
import SwanCore
import SwiftUI

struct Transcript: View {
    static let widest = 760.0
    let messages: [ChatMessage]
    /// What the assistant is doing. Nil when nothing is on its way.
    let working: String?
    let began: Date
    /// The texts brought into this chat, so each answer can go back to the box its own question came from.
    let brought: [ChatModel.Brought]
    let asWritten: Bool
    let hint: String

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    if message.role == .user {
                        QuestionRow(text: message.text, seen: message.seen ?? [], pictures: message.pictures ?? [])
                    } else {
                        let isLast = index == messages.count - 1
                        AnswerRow(message: message, origin: brought.last { $0.from <= index }?.origin, asWritten: asWritten,
                                  isLast: isLast, isWriting: isLast && working != nil)
                    }
                }
                if let working {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(working).lineLimit(2)
                        Text(began, style: .timer).monospacedDigit()
                    }
                    .font(.callout).foregroundStyle(Palette.quiet)
                }
            }
            .frame(maxWidth: Self.widest, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.bottom)
        .frame(maxHeight: .infinity)
        .overlay {
            if messages.isEmpty { EmptyPane(emoji: Section.chat.emoji, title: "What are we working on?", text: hint) }
        }
    }
}

extension ChatMessage {
    /// Nil when the fallback did not write this.
    var whyFallback: String? {
        guard byFallback == true else { return nil }
        return ["The model you asked did not answer, so the fallback did.", passedOver].compactMap(\.self).joined(separator: "\n")
    }
}

/// A grey line that opens to show more.
private struct Fold<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 5) {
                    Text(title).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityValue(isOpen ? "open" : "folded")
            if isOpen {
                content.padding(.leading, 10)
                    .overlay(alignment: .leading) { Palette.line.frame(width: 2) }
            }
        }
        .font(.callout).foregroundStyle(Palette.quiet)
    }
}

private struct QuestionRow: View {
    let text: String
    let seen: [ChatAttachment]
    let pictures: [ChatPicture]
    @State private var isWhole = false
    @State private var isOver = false
    @Environment(Desk.self) private var desk

    var body: some View {
        // Long pasted texts are cut short, so the answers stay in view.
        let isLong = text.utf8.count > 900 || text.count { $0.isNewline } > 11
        VStack(alignment: .trailing, spacing: 5) {
            if !pictures.isEmpty { SentPictures(pictures: pictures) }
            if !text.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: text).font(.system(size: 14)).lineSpacing(2).textSelection(.enabled).lineLimit(isLong && !isWhole ? 10 : nil)
                    if isLong { Button(isWhole ? "Show Less" : "Show More") { isWhole.toggle() }.buttonStyle(.plain).font(.callout).foregroundStyle(Palette.quiet) }
                }
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(Palette.chip, in: .rect(cornerRadius: 11))
            }
            if !seen.isEmpty {
                Fold(title: "Saw \(seen.map(\.name).formatted(.list(type: .and)))") {
                    ForEach(seen, id: \.kind) { part in
                        Text(verbatim: part.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if !text.isEmpty {
                HStack(spacing: 10) {
                    Button("Copy", systemImage: "square.on.square") { Clipboard.copy(text) }.help("Copy")
                    Button("Use Again", systemImage: "arrow.uturn.down") { desk.chat.addToDraft(text) }.help("Put this in the message box again")
                }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.quiet).opacity(isOver ? 1 : 0)
            }
        }
        .padding(.leading, 50)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .contentShape(.rect).onHover { isOver = $0 }
    }
}

private struct AnswerRow: View {
    let message: ChatMessage
    /// The box this answer goes back to. Nil when its question came from none.
    let origin: Origin?
    let asWritten: Bool
    let isLast: Bool
    let isWriting: Bool
    @State private var isOver = false
    @Environment(Desk.self) private var desk

    var body: some View {
        let blocks = Markup.blocks(message.text)
        // Looked up for the whole answer, because a short name such as "subject" counts for the surface named above it.
        let targets = desk.chatIsOnScenario ? desk.arena.scenario?.targets(in: blocks, on: desk.arena.form) ?? [:] : [:]
        VStack(alignment: .leading, spacing: 10) {
            if !message.reasoning.isEmpty || !message.tools.isEmpty {
                Fold(title: steps) {
                    VStack(alignment: .leading, spacing: 6) {
                        if !message.reasoning.isEmpty { Text(verbatim: message.reasoning).textSelection(.enabled) }
                        // By place, because the lines only ever grow and two can read the same.
                        ForEach(Array(message.tools.enumerated()), id: \.offset) { _, tool in NameLabel(emoji: Emoji.tool, text: tool).help(tool) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if asWritten {
                if !message.text.isEmpty { Text(verbatim: message.text).font(.system(size: 14)).lineSpacing(3).textSelection(.enabled) }
            } else {
                // By place: an answer only grows at its end.
                ForEach(Array(blocks.enumerated()), id: \.offset) { at, block in MarkupBlock(block: block, target: targets[at]) }
            }
            if let problem = message.problem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.problem).textSelection(.enabled)
            }
            if !isWriting {
                AnswerFoot(message: message, blocks: blocks, origin: origin).opacity(isLast || isOver ? 1 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect).onHover { isOver = $0 }
    }

    private var steps: String {
        let thought = message.reasoning.isEmpty ? nil : isWriting && message.text.isEmpty ? "Thinking" : "Thought about it"
        let used = message.tools.isEmpty ? nil : message.tools.count == 1 ? "used 1 tool" : "used \(message.tools.count) tools"
        let line = [thought, used].compactMap(\.self).joined(separator: ", ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }
}

/// Under an answer: who wrote it, and what you can do with all of it.
private struct AnswerFoot: View {
    let message: ChatMessage
    let blocks: [Markup]
    let origin: Origin?
    @Environment(Desk.self) private var desk

    var body: some View {
        let arena = desk.arena
        HStack(spacing: 10) {
            if !message.text.isEmpty {
                Button("Copy", systemImage: "square.on.square") { Clipboard.copy(message.text) }.labelStyle(.iconOnly).buttonStyle(.plain).help("Copy the answer as written")
                let named = desk.chatIsOnScenario ? arena.fillings(in: blocks).filter { arena.box($0.target)?.value != $0.text } : []
                if named.count > 1 {
                    Button("Put All \(named.count) in Page") { desk.chat.showsPage = true; arena.putInPage(named) }.disabled(arena.busy)
                        .help("Fills those boxes on the page. Pressing Send there stays yours.")
                } else if !blocks.contains(where: \.isFence), desk.chatIsOnScenario {
                    PutMenu(text: message.text)
                }
                PutBackButton(text: Markup.onlyFence(in: message.text), screen: .chat, from: origin)
                SendMenu(text: Markup.onlyFence(in: message.text), screen: .chat, from: origin).menuStyle(.borderlessButton)
            }
            Text([message.speaker, message.speed.map { "\($0.formatted(.number.precision(.fractionLength($0 < 10 ? 1 : 0)))) tokens/s" }].compactMap(\.self).joined(separator: "  "))
                .lineLimit(1).truncationMode(.middle)
            if let why = message.whyFallback { Text(Emoji.fallback).accessibilityLabel("The fallback answered").help(why) }
            Spacer(minLength: 0)
        }
        .controlSize(.small).font(.system(size: 11)).foregroundStyle(Palette.quiet)
    }
}

/// Which box a text goes in, when the answer does not say.
private struct PutMenu: View {
    let text: String
    @Environment(Desk.self) private var desk

    var body: some View {
        let boxes = desk.arena.namedBoxes
        if !boxes.isEmpty {
            Menu("Put in Page") {
                ForEach(boxes, id: \.box.id) { box, name in
                    Button(name) { desk.chat.showsPage = true; desk.arena.putInPage([Filling(target: .box(box.id), text: text)]) }
                }
            }
            .menuStyle(.borderlessButton).fixedSize().disabled(desk.arena.busy)
        }
    }
}

private extension Markup {
    var isFence: Bool { if case .fence = self { true } else { false } }
}

private struct MarkupBlock: View {
    let block: Markup
    /// The box a fenced text is for.
    let target: BoxTarget?

    var body: some View {
        switch block {
        case .text(let text): InlineText(text: text)
        case .heading(let level, let text): InlineText(text: text, size: level == 1 ? 19 : level == 2 ? 17 : 15).fontWeight(.semibold).padding(.top, 4)
        case .item(let indent, let mark, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(mark).font(.system(size: 14)).foregroundStyle(Palette.quiet).monospacedDigit().frame(minWidth: 14, alignment: .trailing)
                InlineText(text: text)
            }
            .padding(.leading, min(Double(indent), 12) * 7).padding(.vertical, -3)
        case .quote(let text):
            InlineText(text: text).foregroundStyle(Palette.quiet).padding(.leading, 12)
                .overlay(alignment: .leading) { Palette.line.frame(width: 3) }
        case .rule: Palette.line.frame(height: 1)
        case .table(let rows): TableBlock(rows: rows)
        case .fence(let label, let text, let closed): FenceBlock(label: label, text: text, isClosed: closed, target: target)
        }
    }
}

/// Bold, slanted, code and links inside a paragraph. Line breaks stay as they were written.
private struct InlineText: View {
    let text: String
    var size = 14.0

    var body: some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        Text((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
            .font(.system(size: size)).lineSpacing(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }
}

private struct TableBlock: View {
    let rows: [[String]]

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow { ForEach(Array(row.enumerated()), id: \.offset) { _, cell in InlineText(text: cell, size: 13).fontWeight(index == 0 ? .semibold : nil) } }
                if index == 0 { Divider() }
            }
        }
        .padding(10).overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line) }
    }
}

/// A fenced text, exactly as written, with its way into the page.
private struct FenceBlock: View {
    let label, text: String
    let isClosed: Bool
    let target: BoxTarget?
    @Environment(Desk.self) private var desk

    var body: some View {
        let arena = desk.arena
        let box = arena.box(target)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(label.isEmpty ? "Text" : label).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.quiet).lineLimit(1).help(label)
                Spacer(minLength: 0)
                if isClosed {
                    if let box, box.value == text {
                        Label("In the page", systemImage: "checkmark").font(.system(size: 11)).foregroundStyle(Palette.broke)
                    } else if let target {
                        Button("Put in Page") { desk.chat.showsPage = true; arena.putInPage([Filling(target: target, text: text)]) }.disabled(arena.busy)
                            .help("Fills \(label) on the page, and adds its surface first if it is not there. Pressing Send there stays yours.")
                    } else if desk.chatIsOnScenario { PutMenu(text: text) }
                    SendMenu(text: text, screen: .chat, from: box.flatMap(arena.origin)).menuStyle(.borderlessButton)
                    Button("Copy", systemImage: "square.on.square") { Clipboard.copy(text) }.labelStyle(.iconOnly).buttonStyle(.plain).help("Copy exactly this text")
                }
            }
            .controlSize(.small).padding(.horizontal, 10).frame(minHeight: 28)
            Palette.line.frame(height: 1)
            Text(verbatim: text).font(.system(size: 12.5, design: .monospaced)).lineSpacing(2).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(10)
        }
        .background(Palette.ground, in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line) }
    }
}
