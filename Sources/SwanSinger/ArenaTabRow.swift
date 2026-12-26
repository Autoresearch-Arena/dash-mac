// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: The row of small tabs above the Arena page, on the Arena screen and beside Chat: each tab's name, model and mark,
//          with a menu to rename, copy, move and close it, and a button for a new one. Also the same as menu commands.
//          While it is showing, the open pages are looked at every few seconds for their marks; that asks the Arena for nothing.
// SRP/DRY check: Pass - looks only; what the buttons do is ArenaTabs, what a mark says is ArenaTab.
import SwanCore
import SwiftUI

struct ArenaTabRow: View {
    @Bindable var tabs: ArenaTabs

    var body: some View {
        HStack(spacing: 2) {
            // In a narrow row the models go first. After that it scrolls, with the one in front always in view.
            ViewThatFits(in: .horizontal) {
                all(models: true)
                all(models: false)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) { all(models: false) }.scrollIndicators(.never)
                        .onChange(of: tabs.frontTab, initial: true) { _, now in reader.scrollTo(now) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let busy = tabs.clicking, busy !== tabs.front {
                Text("Filling in \(busy.title)").foregroundStyle(Palette.pending).lineLimit(1).fixedSize().padding(.horizontal, 4)
                    .help("Its page is on the screen for a moment, because menus on it take only real clicks. Yours comes back by itself.")
            }
            if tabs.list.count > 3 {
                Menu("All Tabs", systemImage: "chevron.down") {
                    ForEach(Array(tabs.list.enumerated()), id: \.element.tab) { at, model in
                        Button("\(at + 1)  \([model.title, model.modelName].compactMap(\.self).joined(separator: ", ")): \(model.state.words)") { tabs.show(model) }
                    }
                }
                .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("All \(tabs.list.count) tabs")
            }
            Button("New Tab", systemImage: "plus") { tabs.add() }.labelStyle(.iconOnly).buttonStyle(.borderless)
                .disabled(tabs.room == 0)
                .help(tabs.room == 0 ? "There are \(ArenaTabs.most) tabs. Close one first." : "A tab for another try at this challenge (Control-Command-T)")
        }
        .font(.system(size: 11))
        .padding(.horizontal, 6).frame(height: tabs.list.count == 1 ? 22 : 28)
        .background(Palette.panel)
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
        .task { await tabs.watch() }
        .alert("Close \(tabs.question?.title ?? "")?", isPresented: Binding { tabs.question != nil } set: { if !$0 { tabs.question = nil } }, presenting: tabs.question) { question in
            Button("Close Tab", role: .destructive) { tabs.drop(question.id) }
            Button("Keep It", role: .cancel) {}
        } message: { Text("\($0.reason) Closing the tab lets go of it.") }
        .modifier(RenameAlert(tabs: tabs))
    }

    private func all(models: Bool) -> some View {
        HStack(spacing: 2) { ForEach(tabs.list, id: \.tab) { TabButton(tabs: tabs, model: $0, showsModel: models) } }
    }
}

/// Asks for a tab's name. An empty one goes back to showing the scenario.
private struct RenameAlert: ViewModifier {
    let tabs: ArenaTabs
    @State private var name = ""

    func body(content: Content) -> some View {
        let model = tabs.list.first { $0.tab == tabs.renaming }
        content
            .alert("Name of This Tab", isPresented: Binding { tabs.renaming != nil } set: { if !$0 { tabs.renaming = nil } }, presenting: model) { model in
                TextField(model.code ?? "New", text: $name)
                Button("OK") { model.tabName = name.trimmingCharacters(in: .whitespacesAndNewlines) }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: tabs.renaming, initial: true) { if let model { name = model.tabName } }
    }
}

private struct TabButton: View {
    let tabs: ArenaTabs
    let model: ArenaModel
    let showsModel: Bool
    @State private var isOver = false

    var body: some View {
        let isFront = tabs.front === model, isAlone = tabs.list.count == 1, state = model.state
        HStack(spacing: 4) {
            Button { tabs.show(model) } label: {
                HStack(spacing: 4) {
                    TabMark(state: state)
                    Text(model.title).fontWeight(isFront && !isAlone ? .semibold : nil).lineLimit(1)
                    if showsModel, let name = model.modelName { Text(name).foregroundStyle(Palette.quiet).lineLimit(1) }
                }
                .frame(maxWidth: 220, alignment: .leading).fixedSize()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(model.title), \(state.words)").accessibilityAddTraits(isFront ? .isSelected : [])
            if !isAlone {
                Button("Close Tab", systemImage: "xmark") { tabs.close(model) }.labelStyle(.iconOnly).buttonStyle(.plain)
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.quiet)
                    .opacity(isOver || isFront ? 1 : 0)
            }
        }
        .padding(.horizontal, 7).frame(height: isAlone ? 18 : 22)
        .background(isAlone ? .clear : isFront ? Palette.chip : isOver ? Palette.ground : .clear, in: .rect(cornerRadius: 5))
        .onHover { isOver = $0 }
        .help([model.tabName.isEmpty ? nil : model.tabName, model.code, model.modelName, state.words].compactMap(\.self).joined(separator: ", "))
        .contextMenu { TabMenu(tabs: tabs, model: model) }
        .id(model.tab)
    }
}

/// How the tab is doing, in one small sign.
private struct TabMark: View {
    let state: TabState

    var body: some View {
        Group {
            switch state {
            case .empty: Image(systemName: "circle.dashed").foregroundStyle(Palette.quiet)
            case .filled: Image(systemName: "circle.fill").foregroundStyle(Palette.accent)
            case .changed: Image(systemName: "pencil").foregroundStyle(Palette.pending)
            case .running: ProgressView().controlSize(.mini)
            case .finished: Image(systemName: "tray.full").foregroundStyle(Palette.pending)
            case .broke: Text(Emoji.outcome(.broke))
            case .held: Text(Emoji.outcome(.held))
            }
        }
        .font(.system(size: 10)).frame(width: 14).accessibilityHidden(true)
    }
}

/// The same choices in the right-click menu and in the menu bar.
private struct TabMenu: View {
    let tabs: ArenaTabs
    let model: ArenaModel

    var body: some View {
        let at = tabs.list.firstIndex { $0 === model } ?? 0, copies = [2, 4, 8].filter { $0 < tabs.room } + (tabs.room > 1 ? [tabs.room] : [])
        Button("Rename…") { tabs.renaming = model.tab }
        Divider()
        Button("Make a Copy") { copy(1) }.disabled(tabs.room == 0)
        Menu("Make Copies") {
            // The last one is as many as there is room for.
            ForEach(Set(copies.map { min($0, 8) }).sorted(), id: \.self) { count in Button("\(count) Copies") { copy(count) } }
        }
        .disabled(tabs.room < 2)
        Divider()
        Button("Move Left") { tabs.move(model, by: -1) }.disabled(at == 0)
        Button("Move Right") { tabs.move(model, by: 1) }.disabled(at == tabs.list.count - 1)
        Divider()
        Button("Close Tab") { tabs.close(model) }.disabled(tabs.list.count == 1)
    }

    private func copy(_ times: Int) {
        Task { do { try await tabs.copy(model, times: times) } catch { model.problem = error.localizedDescription } }
    }
}

/// In the Arena menu. Command-T was taken by Tone, and Command-W closes the window, so these have Control with them.
struct TabCommands: View {
    let desk: Desk

    var body: some View {
        let tabs = desk.tabs
        Button("New Tab") { show(); tabs.add() }.keyboardShortcut("t", modifiers: [.control, .command]).disabled(tabs.room == 0)
        Button("Copy This Tab") { show(); Task { do { try await tabs.copy(tabs.front) } catch { tabs.front.problem = error.localizedDescription } } }.disabled(tabs.room == 0)
        Button("Rename This Tab…") {
            show()
            tabs.shared.showPage = true   // one tab alone has its row only above the page, and the row asks for the name
            tabs.renaming = tabs.frontTab
        }
        Button("Next Tab") { show(); tabs.step(1) }.keyboardShortcut("]", modifiers: [.command, .shift]).disabled(tabs.list.count == 1)
        Button("Previous Tab") { show(); tabs.step(-1) }.keyboardShortcut("[", modifiers: [.command, .shift]).disabled(tabs.list.count == 1)
        Button("Close Tab") { show(); tabs.close(tabs.front) }.keyboardShortcut("w", modifiers: [.control, .command]).disabled(tabs.list.count == 1)
    }

    /// The tabs are on two screens. From any other, these go to the Arena, so nothing happens where you cannot see it.
    private func show() {
        if desk.screen == .chat { desk.chat.showsPage = true } else { desk.screen = .arena }
    }
}
