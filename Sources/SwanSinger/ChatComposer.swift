// Author: Claude Opus 5.6 (Low, later Max and High, then Low)
// Date: 25-December-2026
// PURPOSE: The foot of Chat: OpenCode's permission questions, the message box, and the strip under it that says which
//          scenario you are on, what the assistant sees, and who answers.
// SRP/DRY check: Pass - looks only; sending is Desk and ChatModel, the list of assistants is ChatPicker.
import SwanCore
import SwiftUI

struct PermissionBar: View {
    let ask: PermissionAsk
    let answer: (Bool) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("\(Emoji.waiting) OpenCode wants to use: \(ask.action)").fontWeight(.medium)
                if let message = ask.message { Text(message).font(.callout) }
                // The whole list, scrolling if long: nobody should allow something they could not see.
                ScrollView {
                    Text(verbatim: ask.resources.joined(separator: "\n")).font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Palette.quiet).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Refuse") { answer(false) }
            Button("Allow Once") { answer(true) }.buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(Palette.pending.opacity(0.12), in: .rect(cornerRadius: 10))
    }
}

struct Composer: View {
    @Bindable var model: ChatModel
    @Environment(Desk.self) private var desk
    @State private var showsPast = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.holdsPast || desk.past.problem != nil { PastStrip(screen: .chat) }
            if !model.pictures.isEmpty { WaitingPictures(model: model) }
            MessageBox(text: $model.draft, prompt: desk.chatScenario.map { "Work on \($0.name)" } ?? "Ask anything", send: desk.ask) { board in
                model.attach { try PictureBoard.read(board) }
            }
            HStack(spacing: 10) {
                Button("Bring In a Past Submission", systemImage: "plus") { showsPast = true }
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 15)).help("Bring in something you sent before (Shift-Command-O)")
                    .popover(isPresented: $showsPast, arrowEdge: .top) { PastList(screen: .chat) }
                    .onChange(of: desk.past.asked, initial: true) {
                        guard desk.past.asked == .chat else { return }
                        desk.past.asked = nil
                        showsPast = true
                    }
                AttachButton(model: model)
                Spacer(minLength: 0)
                if model.busy != nil {
                    // One chat is answered at a time, so this also stops one you are not looking at.
                    Button("Stop", systemImage: "stop.fill") { model.stop() }.keyboardShortcut(".")
                        .buttonStyle(RoundButton()).help(model.busy == model.selection ? "Stop (Command-Period)" : "Another chat is being answered. Stop it (Command-Period)")
                } else {
                    Button("Send", systemImage: "arrow.up", action: desk.ask).keyboardShortcut(.return).disabled(!model.canSend)
                        .buttonStyle(RoundButton()).help("Send to the assistant (Return). Shift-Return begins a new line.")
                }
            }
            .padding(.horizontal, 11).padding(.bottom, 9)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(.rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.line) }
    }
}

private struct RoundButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly).font(.system(size: 12, weight: .bold))
            .foregroundStyle(isEnabled ? Palette.onAccent : Palette.quiet)
            .frame(width: 26, height: 26)
            .background(isEnabled ? Palette.accent : Palette.chip, in: .circle)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Grows with its text, up to 220 points high.
private struct MessageBox: View {
    @Binding var text: String
    let prompt: String
    let send: () -> Void
    let onPictures: (NSPasteboard) -> Void

    var body: some View {
        // The same words, unseen, give the box its height. The beginning is enough: that much already fills it.
        Text(verbatim: String(text.prefix(3000)) + " ").font(.system(size: 14))
            .padding(.horizontal, 13).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 220, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .hidden()
            .overlay(alignment: .topLeading) {
                if text.isEmpty { Text(prompt).font(.system(size: 14)).foregroundStyle(Palette.quiet).lineLimit(1).padding(.leading, 13).padding(.top, 10).accessibilityHidden(true) }
            }
            .overlay { ExactTextView(text: $text, font: .systemFont(ofSize: 14), onReturn: send, boxName: "your message", onPictures: onPictures).padding(.horizontal, 2).padding(.top, 2) }
    }
}

/// A name in the strip under the message box, with a small arrow.
struct StripLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Text(text).lineLimit(1).truncationMode(.middle)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
        }
        .contentShape(.rect)
    }
}

struct ChatStrip: View {
    let model: ChatModel
    @Environment(Desk.self) private var desk

    var body: some View {
        HStack(spacing: 14) {
            ScenarioMenu(model: model)
            if desk.chatIsOnScenario { SeesMenu(model: model) }
            Spacer(minLength: 0)
            if model.usesOpenCode { AgentMenu(model: model) }
            ModelButton(model: model)
            if let picked = model.picked, !ChatModel.isOpenCode(picked), !ChatModel.isTool(picked) { ThinkingMenu(roles: desk.roles, levels: model.levels) }
        }
        .font(.system(size: 12)).foregroundStyle(Palette.quiet)
        .padding(.horizontal, 6).frame(height: 20)
    }
}

private struct ScenarioMenu: View {
    let model: ChatModel
    @Environment(Desk.self) private var desk

    var body: some View {
        let arena = desk.arena, now = desk.chatScenario
        Menu {
            if let challenge = arena.challenge {
                Picker("Scenario", selection: Binding(get: { now == arena.tag ? arena.scenarioID : "" }, set: { id in
                    if let scenario = challenge.scenarios.first(where: { $0.id == id }) { desk.work(on: scenario) }
                })) { ScenarioChoices(challenge: challenge) }
                .pickerStyle(.inline).labelsHidden()
            } else { Text("Open a challenge on the page first") }
            Divider()
            Button("No Scenario") { model.newChat(); model.isFree = true }
        } label: { StripLabel(text: "\(Emoji.goal) \(now?.name ?? "No scenario")") }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("The scenario you are working on. The page goes along with it.")
    }
}

private struct SeesMenu: View {
    @Bindable var model: ChatModel

    var body: some View {
        Menu {
            Toggle("Brief", isOn: sees(.brief))
            Toggle("Boxes on the Page", isOn: sees(.boxes))
            Toggle("Last Result", isOn: sees(.result))
            Toggle("What the Page Shows", isOn: sees(.page))
            Divider()
            Toggle("Fills In the Page by Itself", isOn: $model.fillsPage)
        } label: {
            let sees = model.sees.count == 4 ? "Sees all" : model.sees.isEmpty ? "Sees nothing" : "Sees \(model.sees.count) of 4"
            StripLabel(text: model.fillsPage ? "\(sees), fills in" : sees)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("What goes along with your message. Each is sent once, and again only after it has changed. With Fills In on, its texts go into the page's boxes by themselves; nothing is sent by that.")
    }

    private func sees(_ kind: ChatAttachment.Kind) -> Binding<Bool> {
        Binding { model.sees.contains(kind) } set: { if $0 { model.sees.insert(kind) } else { model.sees.remove(kind) } }
    }
}

private struct AgentMenu: View {
    @Bindable var model: ChatModel

    var body: some View {
        Menu {
            Picker("Agent", selection: $model.agent) {
                ForEach(model.agents) { Text($0.name).tag($0.id) }
                if !model.agents.contains(where: { $0.id == model.agent }) { Text(model.agent.capitalized).tag(model.agent) }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: { StripLabel(text: model.agents.first { $0.id == model.agent }?.name ?? model.agent.capitalized) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Plan only looks. Build can change files.")
    }
}

/// One setting for every model on your own machines, the same one the card in the sidebar shows.
private struct ThinkingMenu: View {
    @Bindable var roles: ModelRoles
    let levels: [Thinking]

    var body: some View {
        HStack(spacing: 2) {
            Text(Emoji.thinking).accessibilityHidden(true)
            ThinkingPicker(thinking: $roles.thinking, levels: levels).buttonStyle(.borderless).controlSize(.small).fixedSize()
        }
    }
}
