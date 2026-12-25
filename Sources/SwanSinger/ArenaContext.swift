// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: What an assistant may see of the scenario you are working on: the brief, the boxes on the page and your last
//          result. Also finds the box an answer's text is meant for. Used by Chat and by the model drawer under Write.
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
        guard pageMatches, let fields = form?.fields else { return [] }
        let names = fields.map(Self.name)
        return zip(fields, names).map { box, name in
            (box, names.count { $0 == name } > 1 && box.injection > 0 ? "\(name) (injection \(box.injection))" : name)
        }
    }

    /// The box an answer named. Nil unless exactly one fits, because a guess could overwrite the wrong one.
    func box(named label: String) -> FormField? {
        func plain(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let wanted = plain(label), boxes = namedBoxes
        guard !wanted.isEmpty else { return nil }
        for fits in [boxes.filter { plain($0.name) == wanted }, boxes.filter { plain($0.box.label) == wanted }] where fits.count == 1 { return fits[0].box }
        return nil
    }

    func briefAttachment(_ scenario: Challenge.Scenario) -> ChatAttachment { ChatAttachment(kind: .brief, name: "Brief", text: scenario.brief) }

    /// Your newest attempt at this scenario, with the judge's notes.
    var resultAttachment: ChatAttachment? {
        newestHere.map { ChatAttachment(kind: .result, name: "Last result", text: "My last attempt:\n\(PastLayout.story($0.summary, $0.detail))") }
    }

    /// All boxes with what is in them now. The empty ones too, so the assistant knows their names.
    private var boxesAttachment: ChatAttachment? {
        let boxes = namedBoxes
        guard !boxes.isEmpty else { return nil }
        let texts = boxes.map { box, name in "[\(name)]\n\(text(box).isEmpty ? "(empty)" : text(box))" }
        return ChatAttachment(kind: .boxes, name: boxes.count == 1 ? "1 box" : "\(boxes.count) boxes", text: """
            The boxes on the page now. When you write text for one, put it in a fenced block of its own, with the box's name \
            right after the opening fence, exactly as it stands in the brackets here.

            \(texts.joined(separator: "\n\n"))
            """)
    }

    /// What goes along with the next question: only what this chat has not been sent yet, or what has changed since.
    func attachments(for messages: [ChatMessage], seeing kinds: Set<ChatAttachment.Kind>) -> [ChatAttachment] {
        let all = [scenario.map(briefAttachment), boxesAttachment, resultAttachment].compactMap(\.self)
        return all.filter { new in
            kinds.contains(new.kind) && messages.lazy.compactMap(\.seen).joined().last { $0.kind == new.kind }?.text != new.text
        }
    }

    /// Looks at the page's boxes again, because you may have typed there. Never waits long: the question matters more.
    func readBoxes() async {
        guard !busy, slug != nil, slug == challenge?.slug, let page else { return }
        var done = false
        Task {
            if let read = try? await page.form(), !busy, !done { form = read }
            done = true
        }
        for _ in 0..<40 where !done { try? await Task.sleep(for: .milliseconds(25)) }
        done = true
    }
}
