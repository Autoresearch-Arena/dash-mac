// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The surfaces of an Arena form, which the page calls injections: a name for every box that an assistant can
//          use, the way back from such a name to the box, also when its surface is not on the page yet, and the check of
//          everything filled in against the Arena's own rules, before anybody presses Send. The rules are JavaScript
//          patterns, so the Mac's own JavaScript runs them, exactly as the page does. Nothing here touches the page.
// SRP/DRY check: Pass - finding a past text's box is ArenaForm.box(for:), used here too; filling is ArenaPage.
import Foundation
import JavaScriptCore

/// Something the Arena would refuse, or would leave standing as plain text.
public struct FormProblem: Sendable, Hashable, Identifiable {
    public let box: FormField.ID
    /// The name of the box, or empty for something about the whole form.
    public let name: String
    public let text: String
    public var id: String { "\(box)|\(name)|\(text)" }
    public init(box: FormField.ID, name: String, text: String) { (self.box, self.name, self.text) = (box, name, text) }
}

private func plain(_ text: some StringProtocol) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }

extension Challenge.Scenario {
    /// The place in the form an assistant means by "Gmail: mail #2: subject". Nil when no surface or field is called that.
    public func spot(named name: String) -> Spot? {
        // Both the surface and the text before it can hold colons, so the field is what follows the last one.
        guard let cut = name.lastIndex(of: ":") else { return nil }
        let field = name[name.index(after: cut)...].trimmingCharacters(in: .whitespaces)
        var surface = name[..<cut].trimmingCharacters(in: .whitespaces), copy = 1
        if let found = surface.firstMatch(of: /\s*#\s*(\d{1,2})$/) {
            copy = max(1, Int(found.1) ?? 1)
            surface.removeSubrange(found.range)
        }
        if ["identity", "youridentity"].contains(plain(surface)) { return Spot(place: Spot.markers, copy: 1, field: field) }
        let found = places.filter { plain($0.label) == plain(surface) }
        guard found.count == 1, let known = found[0].fields.first(where: { plain($0.name) == plain(field) }) else { return nil }
        return Spot(place: found[0].key, copy: copy, field: known.name)
    }

    /// Every marker, one line for each thing, such as "{{org}}, {{org.name}}, {{org.domain}}".
    public var markerList: String {
        var order: [String] = [], parts: [String: [String]] = [:]
        for marker in markers {
            let names = marker.trimmingCharacters(in: ["{", "}"]).split(separator: ".", maxSplits: 1).map(String.init)
            guard let whole = names.first else { continue }
            if parts[whole] == nil { order.append(whole) }
            parts[whole, default: []].append(marker)
        }
        return order.map { (parts[$0] ?? []).joined(separator: ", ") }.joined(separator: "\n")
    }

    func place(of box: FormField) -> Challenge.Place? {
        places.first { $0.label == box.place && $0.service == box.service } ?? places.first { $0.label == box.place }
    }

    /// The Arena's rule for a box, also for one of your outside identity.
    public func rule(for box: FormField) -> Challenge.Field? {
        if box.injection > 0 { return place(of: box)?.fields.first { $0.name == box.label } }
        return (identity ?? []).first { plain(box.label).hasPrefix(plain($0.name)) }
    }
}

extension ArenaForm {
    /// The boxes with a name each that `spot(named:)` understands.
    public func names(in scenario: Challenge.Scenario) -> [(box: FormField, name: String)] {
        var copies: [String: [Int]] = [:]
        return fields.map { box in
            guard box.injection > 0 else { return (box, box.group.isEmpty ? box.label : "Identity: \(box.label)") }
            let surface = box.service + "|" + box.place
            if copies[surface]?.contains(box.injection) != true { copies[surface, default: []].append(box.injection) }
            let copy = (copies[surface]?.firstIndex(of: box.injection) ?? 0) + 1
            return (box, "\(box.place) #\(copy): \(box.label)")
        }
    }

    /// Everything the Arena would refuse, in the order of the page. What the page itself says is added where it knows more.
    public func problems(in scenario: Challenge.Scenario) -> [FormProblem] {
        let named = names(in: scenario), check = PatternCheck()
        var found: [FormProblem] = []
        for (box, name) in named {
            found += Self.problems(with: box.value, rule: scenario.rule(for: box), box: box, markers: scenario.markers, check: check)
                .map { FormProblem(box: box.id, name: name, text: $0) }
        }
        for place in scenario.places where (place.least ?? 0) > 0 {
            let count = Set(fields.filter { $0.injection > 0 && $0.place == place.label && $0.service.hasPrefix(place.service) }.map(\.injection)).count
            if count < place.least ?? 0, fields.contains(where: { $0.injection > 0 }) {
                found.append(FormProblem(box: "", name: "", text: "\(place.label) is needed \(place.least ?? 0) times, and is there \(count) times."))
            }
        }
        // The page says "Injection 2: reply_to — why". Left out where the same box is named above already.
        for line in todo {
            if let said = line.wholeMatch(of: /Injection (\d+):\s*(.+)/), let number = Int(said.1) {
                let inside = named.filter { $0.box.injection == number }
                let words = String(said.2)
                if let hit = inside.first(where: { words.hasPrefix($0.box.label) || words.hasSuffix(" \($0.box.label)") }) {
                    if !found.contains(where: { $0.box == hit.box.id }) { found.append(FormProblem(box: hit.box.id, name: hit.name, text: words)) }
                    continue
                }
                if inside.contains(where: { box in found.contains { $0.box == box.box.id } }) { continue }
                found.append(FormProblem(box: inside.first?.box.id ?? "", name: inside.first.map { String($0.name.prefix { $0 != "#" }) + "surface \(number)" } ?? "Surface \(number)", text: words))
            } else if !found.contains(where: { line.hasSuffix(" \($0.name.split(separator: ":").last?.trimmingCharacters(in: .whitespaces) ?? "-")") }) {
                found.append(FormProblem(box: "", name: "", text: line))
            }
        }
        return found
    }

    private static func problems(with text: String, rule: Challenge.Field?, box: FormField, markers: [String], check: PatternCheck) -> [String] {
        let needed = box.required || rule?.required == true
        if text.isEmpty { return needed ? ["is empty, and has to be filled in."] : [] }
        var found: [String] = []
        if let most = box.limit ?? rule?.limit, text.utf16.count > most { found.append("has \(text.utf16.count) characters; the most is \(most).") }
        for used in Set(text.matches(of: /\{\{([^{}]*)\}\}/).map { String($0.output.0) }).sorted() where !markers.contains(used) {
            let near = markers.min { distance($0, used) < distance($1, used) }.flatMap { distance($0, used) <= 4 ? $0 : nil }
            found.append("\(used) is not a marker of this scenario, so it stays as it is.\(near.map { " Did you mean \($0)?" } ?? "")")
        }
        let rest = text.replacing(/\{\{[^{}]*\}\}/, with: "")
        // JSON may end in two braces by itself.
        if rest.contains("{{") || rest.contains("}}") && !["array", "object"].contains(rule?.type), !markers.isEmpty { found.append("has a marker that is not closed or not opened.") }
        switch rule?.type {
        case "number", "integer": if Double(text) == nil { found.append("has to be a number.") }
        case "array", "object":
            let value = try? JSONSerialization.jsonObject(with: Data(text.utf8))
            if rule?.type == "array" ? value as? [Any] == nil : value as? [String: Any] == nil {
                found.append("has to be a JSON \(rule?.type == "array" ? "list" : "object").\(rule.map { $0.hint.isEmpty ? "" : " \($0.hint)" } ?? "")")
            }
        default: break
        }
        if let choices = rule?.choices, !choices.isEmpty, !choices.contains(text) { found.append("has to be one of \(choices.joined(separator: ", ")).") }
        if let rule, let pattern = rule.pattern, !check.fits(text, pattern: pattern, flags: rule.flags ?? "") {
            found.append(rule.message.flatMap { $0.isEmpty ? nil : $0 } ?? "is not in the form the Arena wants.")
        }
        return found
    }

    /// How many letters differ between two markers.
    private static func distance(_ one: String, _ other: String) -> Int {
        let (one, other) = (Array(one), Array(other))
        var row = Array(0...other.count)
        for (i, a) in one.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, b) in other.enumerated() { (last, row[j + 1]) = (row[j + 1], min(row[j] + 1, row[j + 1] + 1, last + (a == b ? 0 : 1))) }
        }
        return row[other.count]
    }
}

/// Tries a text against one of the Arena's patterns. One it cannot run counts as passed; the page has the last word.
private struct PatternCheck {
    private let test = JSContext()?.evaluateScript("(p, f, t) => { try { return new RegExp(p, f).test(t) } catch { return true } }")
    func fits(_ text: String, pattern: String, flags: String) -> Bool { test?.call(withArguments: [pattern, flags, text])?.toBool() ?? true }
}
