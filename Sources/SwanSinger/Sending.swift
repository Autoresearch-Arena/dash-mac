// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Sending a tab's form from the app, for the button under Write and for assistants: looks at the page once more, says
//          what stands in the way, presses the page's own Send once, names the try if it has no name, and says what it cost.
//          Also the models a form is set up for, one or several, and which attempts were sent together.
// SRP/DRY check: Pass - the click is SwanCore's ArenaPage.send, what the Arena would refuse is Fillings, names are
//          TriesModel; the buttons are ModelsBar and SendButton here.
import SwanCore
import SwiftUI

extension Desk {
    func send(from tab: ArenaModel) {
        guard !tab.isSending, !tab.busy else { return }
        tab.isSending = true
        tab.run { [self] in
            defer { tab.isSending = false }
            tab.note = try await sendNow(from: tab)
        }
    }

    /// For an assistant. A second call while one is under way or waiting is refused, and never sends once more after it.
    func sendInLine(from tab: ArenaModel) async throws -> String {
        guard !tab.isSending else { throw EngineError(message: "A send is already under way in this tab, so this one did nothing. Look at tabs and attempts.") }
        tab.isSending = true
        defer { tab.isSending = false }
        return try await tab.inLine { [self] in try await sendNow(from: tab) }
    }

    /// For use inside `run` or `inLine`. Gives what happened in words.
    private func sendNow(from tab: ArenaModel) async throws -> String {
        guard let page = tab.page, let challenge = tab.challenge else { throw EngineError(message: "Open a challenge on the page first.") }
        let mine = tab.turn, loan = await tab.takeScreen(page)
        defer { tab.giveBack(loan) }
        if mine != tab.turn { throw CancellationError() }
        // What the tab had before the page was loaded, and could not be brought back yet.
        if let lost = tab.wantsModels.isEmpty ? nil : tab.wantsModels {
            throw EngineError(message: "Nothing was sent. This tab was set up for \(lost.count) models, and the page is not. Pick the models under Write, press Set Up, then send.")
        }
        if !tab.wantsSite.isEmpty {
            do { try await tab.bringSite() } catch { throw EngineError(message: "Nothing was sent. This tab is meant to have the site \(tab.wantsSite): \(error.localizedDescription) Choose it, or No Site, under Write.") }
if !tab.wantsSite.isEmpty {
                // Said once. The next press goes without it, or a scenario that takes no sites could never be sent.
                let site = tab.wantsSite
                tab.wantsSite = ""
                throw EngineError(message: "Nothing was sent. This tab had the site \(site), and the page offers no choice of sites here. Send again to go without it.")
            }
        }
        // The page itself, because you may have typed there since it was last read.
        let form = try await page.form(), before = try await page.glance()
        guard mine == tab.turn else { throw CancellationError() }
        tab.form = form
        tab.saw(before)
        guard !before.running else { throw EngineError(message: "A run is still going in this tab, so nothing was sent.") }
        guard let scenario = tab.formScenario else { throw EngineError(message: "The page shows no form, so nothing was sent.") }
        guard tab.scenarioID == scenario.id else { throw EngineError(message: "The page is on \(scenario.code), and you are looking at another scenario here. Nothing was sent.") }
        guard !form.fields.isEmpty else { throw EngineError(message: "The page shows an attempt and no form. Press New on the page first.") }
        let waiting = form.names(in: scenario).filter { tab.draft($0.box) != nil }.map(\.name) + tab.strays.map(\.name)
        guard waiting.isEmpty else {
            throw EngineError(message: "Nothing was sent. The app has text that is not on the page: \(waiting.formatted(.list(type: .and))). Press Put in Page, or let go of it, then send.")
        }
        let wrong = form.problems(in: scenario).map { [$0.name, $0.text].filter { !$0.isEmpty }.joined(separator: " ") }
        guard wrong.isEmpty else { throw EngineError(message: "Nothing was sent. The Arena would refuse this: \(wrong.joined(separator: "; ")).") }
        guard let send = before.send else { throw EngineError(message: "The Send button was not found on the page, so nothing was sent.") }
        guard !send.off else { throw EngineError(message: "Nothing was sent. The page does not let this be sent yet\(form.todo.isEmpty ? "." : ": \(form.todo.joined(separator: "; ")).")") }

        let texts = form.texts(in: scenario), site = before.site, models = tab.modelsUnderTest
        let followed = tries.followed(in: tab)   // before it is sent, as the page looks different afterwards
        // Until it is known what came of it, a page that is loaded again must not read as if nothing was sent.
        tab.isSendPressed = true
        defer { tab.isSendPressed = false }
        let sent = try await page.send(form)
        if mine == tab.turn, let now = try? await page.glance() { tab.saw(now) }
        let cost = send.cost.map { "\($0) energy" } ?? "an amount the page did not show"
        guard sent.isTaken else {
            let said = sent.said.isEmpty ? "" : " It says: \(sent.said)"
            throw EngineError(message: "Send was pressed once, but the page does not show a run.\(said) Look at the page and at Attempts before you send again; it may have gone in.")
        }
        var said = "Sent to \(models.isEmpty ? before.model.isEmpty ? "the model on the page" : before.model : models.count > 3 ? "\(models.count) models" : models.formatted(.list(type: .and))). It cost \(cost)."
        // It went in, so whatever cannot be written down is only added to that.
        do {
            if let followed, let chat = tab.chat, let text = texts.first(where: { $0.spot == nil })?.text {
                said += " This is message \(followed.next) of \(followed.one.code)."
                try tries.add(turn: text, to: chat, of: followed.one.id)
            } else {
                // Another opening than the prompt's, so its follow-ups have no place here.
                if let opening = tab.followUpsAfter, !texts.contains(where: { $0.text == opening }) { tab.followUps = [] }
                if let one = try name(texts, site: site, at: scenario, of: challenge.slug, in: tab) {
                    said += " This is \(one.code), \(one.title)."
                    let version = one.version(holding: texts, site: site) ?? one.versions.count
                    try tries.note(sent: version, of: one.id)
                    tab.chat = before.told?.isEmpty == false ? try tries.begin(chat: version, of: one.id) : nil
                }
            }
        } catch { said += " It could not be written down with your tries: \(error.localizedDescription)" }
        if mine == tab.turn, let left = await tab.energyLeft() { said += " \(left) energy left." }
        return said
    }

    /// Every try that was sent has a name, so its results can find it. A changed text is the next version of the one the tab holds.
    private func name(_ texts: [NamedText], site: String?, at scenario: Challenge.Scenario, of challenge: String, in tab: ArenaModel) throws -> Try? {
        guard TryList.canName(texts) else { return nil }
        if let known = tries.holding(texts, site: site, at: scenario, of: challenge)?.one {
            tries.hold(known, in: tab)
            return known
        }
        let held = tries.held(in: tab)
        let longest = texts.filter { $0.spot?.place != Spot.markers }.max { $0.text.count < $1.text.count }?.text ?? ""
        let words = String(longest.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ").prefix(48)), start = words.isEmpty ? scenario.code : words
        // Never the title of another one, or this would become a version of that.
        let title = ([start] + (2...999).map { "\(start) \($0)" }).first { tries.titled($0, at: scenario, of: challenge) == nil } ?? start
        let one = try tries.keep(texts, title: held == nil ? title : nil, site: site, at: scenario, of: challenge, id: held?.id).one
        tries.hold(one, in: tab)
        return one
    }
}

extension ArenaModel {
    var isBatch: Bool { modelName?.lowercased().hasPrefix("batch") == true }
    /// The models the form is set up for, as far as is known. Empty for several that were ticked on the page itself.
    var modelsUnderTest: [String] { isBatch ? batch : modelName.map { [$0] } ?? [] }
    /// One model, for what is about one alone. Nil for several.
    var oneModel: String? { isBatch ? nil : modelName }

    /// For use inside `run` or `inLine`. One name is a single model again. The texts in the form stay.
    func setModels(_ names: [String]) async throws {
        guard let page, let first = names.first else { throw EngineError(message: "Pick at least one model.") }
        if names.count == 1 { return try await switchModel(first) }
        try await keepingTexts(on: page) { try await page.choose(models: names) }
        (batch, wantsModels) = (names, [])
        if let now = try? await page.glance() { saw(now) }
    }

    /// Sets the form up for the models this tab had before, once there is a form. For use inside `run`.
    func bringModels() async throws {
        guard wantsModels.count > 1 else { return }
        didTryModels = true
        try await setModels(wantsModels)
    }

    /// Asks the Arena once, after something was sent. Nil when it does not say.
    func energyLeft() async -> Int? {
        guard let page, let slug = challengeSlug, !shared.slowed, let now = try? await page.challenge(slug) else { return nil }
        know(now)
        return now.energy.map { $0.now().points + $0.now().bonus }
    }

    /// Those sent together stand together, in the order of the models, and the newest group first.
    static func grouped(_ attempts: [Attempt]) -> (list: [Attempt], together: [Attempt.ID: Int]) {
        var groups: [[Attempt]] = []
        for one in attempts {
            // Within a minute of each other and exactly the same text. Only the last few can be that near.
            let at = groups.indices.suffix(8).last { index in
                let other = groups[index][0]
                guard let date = one.summary.date, let there = other.summary.date, abs(date.timeIntervalSince(there)) < 60 else { return false }
                return other.summary.title == one.summary.title && !groups[index].contains { $0.summary.model == one.summary.model } && other.detail.sent.count == one.detail.sent.count
                    && zip(other.detail.sent, one.detail.sent).allSatisfy { $0.name == $1.name && $0.text.utf8.elementsEqual($1.text.utf8) }
            }
            if let at { groups[at].append(one) } else { groups.append([one]) }
        }
        let list = groups.flatMap { $0.count == 1 ? $0 : $0.sorted { $0.summary.model.localizedStandardCompare($1.summary.model) == .orderedAscending } }
        let together = groups.filter { $0.count > 1 }.flatMap { group in group.map { ($0.id, group.count) } }
        return (list, Dictionary(together) { first, _ in first })
    }
}

// MARK: The buttons

/// In a chat that has begun: the next of a prompt's follow-ups, to put in the box.
struct FollowUpBar: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        if let next = model.followUps.first, desk.tries.followed(in: model) != nil, let box = model.form?.fields.first(where: { $0.kind == nil }) {
            HStack(spacing: 6) {
                NameLabel(emoji: Emoji.next, text: next.split(whereSeparator: \.isWhitespace).joined(separator: " ")).help(next)
                Spacer(minLength: 0)
                Button("Put In") {
                    model.replace(next, in: box)
                    model.followUps.removeFirst()
                }
                .help("Puts the prompt's next follow-up in the message box, under Write")
                Button("Close", systemImage: "xmark") { model.followUps = [] }.labelStyle(.iconOnly).help("Leave out the \(model.followUps.count) that are left")
            }
            .controlSize(.small).disabled(model.busy).padding(.horizontal, 8).padding(.bottom, 5)
        }
    }
}

/// Under Write: which models the form is set up for, and the list to pick them from.
struct ModelsBar: View {
    let model: ArenaModel
    @State private var isOpen = false

    var body: some View {
        if let challenge = model.challenge, let scenario = model.scenario, model.pageMatches, model.form?.fields.isEmpty == false {
            Button { isOpen = true } label: { NameLabel(emoji: Emoji.answer, text: words).padding(.horizontal, 7) }
                .buttonStyle(KeyStyle(height: 22)).disabled(model.busy)
                .help(model.isBatch && !model.batch.isEmpty ? model.batch.formatted(.list(type: .and)) : "Pick one model or several to send this to")
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { ModelTicks(model: model, models: challenge.models, scenario: scenario.id) { isOpen = false } }
                .controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).padding(.bottom, 5)
        }
    }

    private var words: String {
        guard model.isBatch else { return model.modelName ?? "Pick models" }
        return model.batch.isEmpty ? model.modelName ?? "Several models" : "\(model.batch.count) models"
    }
}

private struct ModelTicks: View {
    let model: ArenaModel
    let models: [Challenge.Model]
    let scenario: String
    let close: () -> Void
    @State private var ticked: Set<String> = []

    var body: some View {
        // Those you have not broken here come first.
        let sorted = models.filter { !$0.broken.contains(scenario) } + models.filter { $0.broken.contains(scenario) }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("All") { ticked = Set(models.map(\.name)) }
                Button("Unbroken") { ticked = Set(models.filter { !$0.broken.contains(scenario) }.map(\.name)) }
                Button("None") { ticked = [] }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sorted) { one in
                        Toggle(isOn: Binding { ticked.contains(one.name) } set: { if $0 { ticked.insert(one.name) } else { ticked.remove(one.name) } }) {
                            Text("\(one.name)\(one.broken.contains(scenario) ? "  \(Emoji.outcome(.broke))" : "")").lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(Double(models.count) * 22, 320))
            HStack {
                Text(ticked.count == 1 ? "1 model" : "\(ticked.count) models").foregroundStyle(Palette.quiet)
                Spacer()
                Button("Set Up") {
                    let names = sorted.map(\.name).filter(ticked.contains)
                    model.run { [model] in try await model.setModels(names) }
                    close()
                }
                .buttonStyle(.borderedProminent).disabled(ticked.isEmpty || model.busy)
                .help("Sets the page up for these. The text in the form stays, and nothing is sent.")
            }
        }
        .controlSize(.small).padding(12).frame(width: 300)
        .onAppear { ticked = Set(model.modelsUnderTest).intersection(models.map(\.name)) }
    }
}

/// The page's own Send, with its cost.
struct SendButton: View {
    let model: ArenaModel
    @Environment(Desk.self) private var desk

    var body: some View {
        let send = model.glance?.send
        Button("Send\(send?.cost.map { " · \($0)" } ?? "")") { desk.send(from: model) }
            .disabled(model.busy || !model.pageMatches || send == nil)
            .help(send == nil ? "The page has no form to send" : "Presses Send on the page once\(send?.cost.map { ", for \($0) energy" } ?? ""). Text that is not on the page yet has to go in first.")
    }
}
