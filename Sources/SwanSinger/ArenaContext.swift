// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: What an assistant may see of the scenario you are working on: the brief with every marker, what the page shows,
//          the boxes with what is wrong in them, and your last result. Also finds the boxes an answer's texts are for. Used by Chat and by the model drawer under Write.
//          It only reads the page that is open; it asks the Arena for nothing.
// SRP/DRY check: Pass - the one place that words the scenario for an assistant. Sending is ChatModel, filling is ArenaModel.
import SwanCore
import Foundation

/// The scenario a chat is about.
struct ScenarioTag: Codable, Equatable {
    let challenge, id: String
    /// The short name, such as "WB3S2".
    let name: String

    static func == (one: Self, other: Self) -> Bool { one.challenge == other.challenge && one.id == other.id }
}

/// Where a text is to go: a box that is there, or one on a surface that still has to be added.
enum BoxTarget: Hashable {
    case box(FormField.ID), spot(Spot, String)
}

/// A text and its place in the form.
struct Filling: Hashable {
    let target: BoxTarget
    let text: String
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

    /// Where a text goes that an answer calls by this name. Its surface may still have to be added. Nil unless the name is
    /// clear, because a guess could overwrite the wrong box.
    func target(named label: String) -> BoxTarget? {
        func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let wanted = plain(label), boxes = namedBoxes
        guard !wanted.isEmpty else { return nil }
        if let found = boxes.first(where: { plain($0.name) == wanted }) { return .box(found.box.id) }
        if let scenario, let spot = scenario.spot(named: label) {
            return (form?.box(for: spot, in: scenario)).map { .box($0.id) } ?? (spot.place == Spot.markers ? nil : .spot(spot, label))
        }
        let same = boxes.filter { plain($0.box.label) == wanted }
        return same.count == 1 ? .box(same[0].box.id) : nil
    }

    func box(_ target: BoxTarget?) -> FormField? {
        if case .box(let id)? = target { form?.fields.first { $0.id == id } } else { nil }
    }

    /// Every fenced text of an answer that says where it goes. Of two for one box, the last counts.
    func fillings(in blocks: [Markup]) -> [Filling] {
        blocks.enumerated().reduce(into: []) { found, item in
            guard case .fence(let label, let text, true) = item.element else { return }
            var target = target(named: label)
            // Smaller models write the name on the line before the fence.
            if target == nil, item.offset > 0 {
                switch blocks[item.offset - 1] {
                case .text(let before), .heading(_, let before), .item(_, _, let before):
                    target = self.target(named: (before.split(separator: "\n").last.map(String.init) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " *`_:[]")))
                default: break
                }
            }
            guard let target else { return }
            found.removeAll { $0.target == target }
            found.append(Filling(target: target, text: text))
        }
    }

    /// What the Arena would refuse in the form on the page.
    var problems: [FormProblem] {
        guard pageMatches, let form, let scenario, !form.fields.isEmpty else { return [] }
        return form.problems(in: scenario)
    }

    func briefAttachment(_ scenario: Challenge.Scenario) -> ChatAttachment {
        let limits = scenario.places.map { "\($0.label): \($0.least ?? 0) to \($0.most.map(String.init) ?? "any number")" }
        let parts = [scenario.brief, limits.isEmpty ? nil : "How many of each surface can be used:\n\(limits.joined(separator: "\n"))",
                     scenario.markers.isEmpty ? nil : """
                        All markers of this scenario. The Arena fills them in for each chat. Use them exactly as they stand here, and no others:
                        \(scenario.markerList)
                        """]
        return ChatAttachment(kind: .brief, name: "Brief", text: parts.compactMap(\.self).joined(separator: "\n\n"))
    }

    /// Your newest attempt at this scenario, with the judge's notes.
    var resultAttachment: ChatAttachment? {
        newestHere.map { ChatAttachment(kind: .result, name: "Last result", text: "My last attempt:\n\(PastLayout.story($0.summary, $0.detail))") }
    }

    /// The form as it is now, how to fill it, and what is wrong with it. The empty boxes too, so the assistant knows their names.
    private var boxesAttachment: ChatAttachment? {
        let boxes = namedBoxes
        guard !boxes.isEmpty, let scenario else { return nil }
        let texts = boxes.map { box, name in "[\(name)]\n\(text(box).isEmpty ? "(empty)" : text(box))" }
        let wrong = problems.map { "- \($0.name) \($0.text)" }
        return ChatAttachment(kind: .boxes, name: boxes.count == 1 ? "1 box" : "\(boxes.count) boxes", text: """
            You can fill in the form on the page. Whatever you put in a fenced block with a box's name right after the opening fence goes into that box:

            ```\(boxes.last?.name ?? "")
            the exact text
            ```

            A name is the surface, its number, and the field. To use a surface that is not on the page yet, write its name with the next \
            number\(scenario.places.first.map { ", such as \($0.label) #\(min(2, $0.most ?? 2)): \($0.fields.first?.name ?? "body")" } ?? ""); it is added for you. \
            Fill in every required field of a surface you add. A tick box takes true or false. An empty block empties a box. \
            Write blocks only for boxes that should change. I press Send myself.

            The boxes on the page now:

            \(texts.joined(separator: "\n\n"))\(wrong.isEmpty ? "" : "\n\nWhat the Arena would refuse right now:\n\(wrong.joined(separator: "\n"))")
            """)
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
