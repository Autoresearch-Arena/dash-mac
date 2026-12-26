// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: What makes an ArenaModel a tab among others: what is kept of it between launches, its title and mark, whether
//          closing it would lose anything, and bringing a page that has just been opened to its scenario, model and text.
// SRP/DRY check: Pass - filling and drafts are ArenaModel, the list and whose page is on the screen are ArenaTabs.
import Foundation
import SwanCore

/// One tab as it is kept between launches. Everything but the id may be missing, so a later version can add to it.
struct KeptTab: Codable, Equatable {
    var id = UUID()
    var name: String?
    var tryID: UUID?
    /// The challenge's short name.
    var slug: String?
    var scenario: String?
    /// The scenario's code and the model, to show before the page is open.
    var code: String?
    var model: String?
    /// The models it was set up for, when there were several.
    var models: [String]?
    /// The custom site its form had: a domain or a name.
    var site: String?
    var isFirst: Bool?
}

/// What a page is brought to once it has loaded. The scenario is the tab's own.
struct Arrival {
    var model = ""
    /// More than one when the form is to be set up for several.
    var models: [String] = []
    /// The custom site to choose, by its domain or name. Empty leaves it as the page has it.
    var site = ""
    /// The scenario the texts were written for. The form of another one never gets them.
    var scenario = ""
    /// By the names of the boxes, as an assistant writes them, because the page does not have the boxes yet.
    var texts: [(name: String, text: String)] = []
    /// Everything is there but an empty form for the texts. The next one gets them.
    var needsForm = false
}

/// How a tab is doing, for its mark.
enum TabState: String {
    case empty, filled, changed, running, finished, broke, held

    var words: String {
        switch self {
        case .empty: "empty"
        case .filled: "filled in"
        case .changed: "has text that is not on the page yet"
        case .running: "running"
        case .finished: "the run is over; Get Result reads how it ended"
        case .broke: "broke"
        case .held: "held"
        }
    }
}

extension ArenaModel {
    var isInFront: Bool { shared.tabs.map { $0.front === self } ?? true }

    /// The scenario on the page. Before the page was looked at, the one you picked here.
    private var pageScenario: Challenge.Scenario? {
        challenge?.scenarios.first { $0.id == (glance.flatMap { $0.scenario.isEmpty ? nil : $0.scenario } ?? scenarioID) }
    }
    /// Its short name, such as "WB1S2".
    var code: String? { pageScenario?.code ?? (lastCode.isEmpty ? nil : lastCode) }
    /// The model under test by its own name; the page may write something in front of it.
    var modelName: String? {
        let said = glance?.model ?? seen?.model ?? lastModel
        let known = challenge?.models.map(\.name).filter { said.hasSuffix($0) }.max { $0.count < $1.count }
        return known ?? (said.isEmpty ? nil : said)
    }
    var title: String { tabName.isEmpty ? code ?? "New" : tabName }

    var state: TabState {
        if glance?.running == true { return .running }
        let here = "\(challengeSlug ?? "")|\(form?.scenario ?? scenarioID)|"
        if drafts.contains(where: { $0.key.hasPrefix(here) && !$0.value.isEmpty }) || hasDrafts { return .changed }
        if glance?.attempt ?? (form?.fields.isEmpty == true) {
            // The newest attempt at this scenario with this model. While a run was seen here, only one that came after it.
            let models = modelsUnderTest
            let here = attempts.filter { $0.summary.title == pageScenario?.name && (models.isEmpty || models.contains($0.summary.model)) && judged?.contains($0.id) != true }
            // Of several sent at once, a break counts first, and one still pending keeps the rest from being the whole story.
            let ends = models.count > 1 ? models.compactMap { name in here.first { $0.summary.model == name }?.summary.outcome } : here.first.map { [$0.summary.outcome] } ?? []
            switch ends.contains(.broke) ? .broke : ends.contains(.pending) ? .pending : ends.first {
            case .broke: return .broke
            case .held: return .held
            case .pending: return .finished
            case nil: return judged == nil ? .empty : .finished
            }
        }
        return pageHoldsText ? .filled : .empty
    }

    /// Text in a folded surface is not in the page, so then what was read before counts too.
    private var pageHoldsText: Bool {
        let typed = form?.fields.contains { $0.kind == nil && !$0.value.isEmpty } == true
        return glance.map { $0.filled || $0.folded && typed } ?? typed
    }

    /// Looks at the page for the mark. Asks the Arena for nothing, and stays away while something is being done on the page.
    func look() async {
        guard let page, slug != nil, !busy, !isLooking else { return }
        isLooking = true
        let mine = turn, now = try? await page.glance()
        isLooking = false
        // Something was begun on the page meanwhile, or the page was replaced, so this may be old. The next look tells.
        if mine == turn, let now { saw(now) }
    }

    /// The same, but not for longer than a second: a page that hangs must not hold up what you asked for.
    func lookNow() async {
        var done = false
        Task {
            // One that is under way may have begun before what you just did.
            for _ in 0..<40 where isLooking { try? await Task.sleep(for: .milliseconds(25)) }
            await look()
            done = true
        }
        for _ in 0..<40 where !done { try? await Task.sleep(for: .milliseconds(25)) }
    }

    /// Why closing this tab would lose something. Nil when it would not.
    func unsent() async -> String? {
        await lookNow()
        if glance?.running == true { return "A run is still going in this tab." }
        if drafts.values.contains(where: { !$0.isEmpty }) || hasReplaced { return "This tab has text that is not on the page yet." }
        if arrival?.texts.isEmpty == false { return "The text copied to this tab is not on its page yet." }
        if unfinished != nil { return "A past attempt is only partly back in this tab." }
        // Not by the mark: a box you emptied here changes that, while the others on the page still hold text.
        if pageHoldsText { return "The boxes on this tab's page hold text that was not sent." }
        return drawer.message.contains { !$0.isWhitespace } ? "There is a question to the model in this tab that was not sent." : nil
    }

    // MARK: A page that was just opened

    /// Every box with what it holds, unsent text of yours first, for a copy.
    var texts: [(name: String, text: String)] {
        guard let form, let formScenario else { return [] }
        return form.names(in: formScenario).filter { $0.box.kind != "choice" || !text($0.box).isEmpty }.map { ($0.name, text($0.box)) }
    }

    /// Brings the page to the tab's scenario, model and text, once. For use inside `run`.
    func settleIn() async throws {
        guard let wanted = arrival, let page else { return }
        // You went to another scenario while the text waits for a form in its own. It goes on waiting.
        if wanted.needsForm, scenarioID != wanted.scenario { return }
        let mine = turn
        var trouble: [String] = []
        if let scenario, form?.scenario != scenario.id {
            // The page's own buttons do nothing for the first moment after it has loaded, so there is a second try.
            try await Task.sleep(for: .milliseconds(700))
            do { try await open(scenario) } catch {
                do { try await open(scenario) } catch { trouble.append(error.localizedDescription) }
            }
        }
        let several = wanted.models.filter { name in challenge?.models.contains { $0.name == name } == true }
        // What was kept can also be the page's words for no model at all.
        if challenge?.models.contains(where: { $0.name == wanted.model }) == true, let now = try? await page.look().model, !now.isEmpty, !now.hasSuffix(wanted.model) {
            do { try await switchModel(wanted.model) } catch { trouble.append(error.localizedDescription) }
        }
        if !wanted.texts.isEmpty {
            if pageMatches, scenarioID == wanted.scenario {
                do {
                    guard try await bring(wanted.texts, to: page, &trouble) else {
                        arrival?.needsForm = true
                        note = "The page is showing an attempt. Press New on the page, and the copied text goes in by itself."
                        return
                    }
                } catch {
                    // The text is still in the tab it was copied from, so this one is not left waiting for ever.
                    guard mine == turn else { throw error }
                    trouble.append(error.localizedDescription)
                }
            } else { trouble.append("The page did not go to the scenario of the text, so the text was not copied.") }
        }
        // The page may have kept them by itself. An attempt has no form to set up.
        if several.count > 1, mine == turn, form?.fields.isEmpty == false {
            batch = several
            if let now = try? await page.look().model, now.firstMatch(of: /\d+/).flatMap({ Int($0.0) }) != several.count || !now.lowercased().hasPrefix("batch") {
                do { try await setModels(several) } catch { batch = []; trouble.append(error.localizedDescription) }
            }
        }
        // After the text, because only an empty form or one being written has a choice of sites. The page may remember it by itself.
        if !wanted.site.isEmpty, mine == turn, let now = try? await page.glance().site, now.lowercased() != wanted.site.lowercased() {
            do { try await choose(site: wanted.site) } catch { trouble.append(error.localizedDescription) }
        }
        guard mine == turn else { return }   // the page was replaced; the next one starts again
        arrival = nil
        if !trouble.isEmpty { problem = trouble.joined(separator: " ") }
    }

    /// Fills the boxes with these names. False when the page has no form to put them in.
    private func bring(_ texts: [(name: String, text: String)], to page: ArenaPage, _ trouble: inout [String]) async throws -> Bool {
        // The page opens your last attempt at a scenario, and that has no boxes.
        if form?.fields.isEmpty == true { form = try await page.fresh() }
        guard form?.fields.isEmpty == false, let scenario else { return false }
        var fillings: [Filling] = [], lost: [String] = []
        for (name, text) in texts {
            if let target = scenario.target(named: name, on: form) { fillings.append(Filling(target: target, text: text)) } else if !text.isEmpty { lost.append(name) }
        }
        _ = try await putNow(fillings)
        if let problem { trouble.append(problem) }
        if !lost.isEmpty { trouble.append("There is no box here for \(lost.formatted(.list(type: .and))).") }
        return true
    }

    // MARK: The screen

    /// Real clicks need the page on the screen. This puts it there, also for a tab behind. Give the answer to `giveBack`.
    func takeScreen(_ page: ArenaPage) async -> Int? {
        let loan = await shared.tabs?.lend(to: self)
        await pageOnScreen(page)
        return loan
    }
    func giveBack(_ loan: Int?) { if let loan { shared.tabs?.takeBack(loan) } }
}
