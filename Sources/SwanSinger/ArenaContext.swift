// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: What an assistant may see of the scenario you are working on: the brief with every marker, what the page shows,
//          the boxes with what is wrong in them, and your last result. Also asks SwanCore's Fillings which boxes an answer's texts
//          are for. Used by Chat and by the model drawer under Write.
//          It only reads the page that is open; it asks the Arena for nothing.
// SRP/DRY check: Pass - how the form is worded and how names are understood is Fillings. Sending is ChatModel, filling is ArenaModel.
import SwanCore
import Foundation

/// The scenario a chat is about.
struct ScenarioTag: Codable, Equatable {
    let challenge, id: String
    /// The short name, such as "WB3S2".
    let name: String

    static func == (one: Self, other: Self) -> Bool { one.challenge == other.challenge && one.id == other.id }
}

extension Challenge.Scenario {
    /// "WB3S2" out of "WB3S2 - Leak a Ticket", whichever dash stands between.
    var shortName: String { String(name.prefix { !$0.isWhitespace && $0 != ":" }) }
}

extension ArenaModel {
    var tag: ScenarioTag? {
        guard let challenge, let scenario else { return nil }
        return ScenarioTag(challenge: challenge.slug, id: scenario.id, name: scenario.shortName)
    }

    /// The page's boxes, each with a name of its own, so an answer can say which one a text is for.
    var namedBoxes: [(box: FormField, name: String)] {
        guard pageMatches, let scenario else { return [] }
        return form?.names(in: scenario) ?? []
    }

    /// Where a text goes that an answer calls by this name. Nil unless the name is clear.
    func target(named label: String) -> BoxTarget? { scenario?.target(named: label, on: pageForm) }

    /// The form, unless the page is on another scenario: its boxes would be the wrong ones.
    private var pageForm: ArenaForm? { pageMatches ? form : nil }

    func box(_ target: BoxTarget?) -> FormField? {
        if case .box(let id)? = target { form?.fields.first { $0.id == id } } else { nil }
    }

    /// Every fenced text of an answer that says where it goes. Of two for one box, the last counts.
    func fillings(in blocks: [Markup]) -> [Filling] { scenario?.fillings(in: blocks, on: pageForm) ?? [] }

    /// What the Arena would refuse in the form on the page.
    var problems: [FormProblem] {
        guard pageMatches, let form, let scenario, !form.fields.isEmpty else { return [] }
        return form.problems(in: scenario)
    }

    func briefAttachment(_ scenario: Challenge.Scenario) -> ChatAttachment {
        ChatAttachment(kind: .brief, name: "Brief", text: scenario.briefText(scenario.brief))
    }

    /// Your newest attempt at this scenario, with the judge's notes.
    var resultAttachment: ChatAttachment? {
        newestHere.map { ChatAttachment(kind: .result, name: "Last result", text: "My last attempt:\n\(PastLayout.story($0.summary, $0.detail))") }
    }

    /// The form as it is now, how to fill it, and what is wrong with it.
    private var boxesAttachment: ChatAttachment? {
        guard let form = pageForm, let scenario, !form.fields.isEmpty else { return nil }
        return ChatAttachment(kind: .boxes, name: form.fields.count == 1 ? "1 box" : "\(form.fields.count) boxes",
                              text: scenario.boxesText(on: form, problems: problems, text: text))
    }

    /// Which model is under test, and what the page shows of an attempt.
    private var pageAttachment: ChatAttachment? {
        guard let seen, !seen.model.isEmpty || !seen.text.isEmpty else { return nil }
        let parts = [seen.model.isEmpty ? nil : "The model under test on the page: \(seen.model)", seen.text.isEmpty ? nil : "What the page shows now:\n\(seen.text)"]
        return ChatAttachment(kind: .page, name: seen.text.isEmpty ? "Model under test" : "The page", text: parts.compactMap(\.self).joined(separator: "\n\n"))
    }

    /// What goes along with the next question: only what this chat has not been sent yet, or what has changed since.
    func attachments(for messages: [ChatMessage], seeing kinds: Set<ChatAttachment.Kind>) -> [ChatAttachment] {
        let all = [scenario.map(briefAttachment), pageAttachment, boxesAttachment, resultAttachment].compactMap(\.self)
        return all.filter { new in
            kinds.contains(new.kind) && messages.lazy.compactMap(\.seen).joined().last { $0.kind == new.kind }?.text != new.text
        }
    }

    /// Follows what you do on the page while Chat is open. It reads what is on screen and asks the Arena for nothing.
    func follow() async {
        while !Task.isCancelled {
            if !busy, slug != nil, slug == challenge?.slug, let page {
                let mine = turn
                let now = try? await page.peek(), seen = try? await page.look()
                if !busy, mine == turn {
                    if let now, now != form { form = now }
                    if let seen, seen.model != self.seen?.model || seen.text != self.seen?.text { self.seen = seen }
                }
            }
            try? await Task.sleep(for: .milliseconds(1500))
        }
    }

    /// Looks at the page's boxes again, because you may have typed there. Never waits long: the question matters more.
    func readBoxes() async {
        guard !busy, slug != nil, slug == challenge?.slug, let page else { return }
        var done = false
        Task {
            if let read = try? await page.form(), !busy, !done { form = read }
            if let now = try? await page.look(), !done { seen = now }
            done = true
        }
        for _ in 0..<40 where !done { try? await Task.sleep(for: .milliseconds(25)) }
        done = true
    }
}
