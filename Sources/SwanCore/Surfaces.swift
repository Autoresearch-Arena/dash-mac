// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: The surfaces of an Arena form, which the page calls injections: a name for every box that an assistant can
//          use, the way back from such a name to the box, also when its surface is not on the page yet, and the check of
//          everything filled in against the Arena's own rules, before anybody presses Send. The rules are JavaScript
//          patterns, so the Mac's own JavaScript runs them, exactly as the page does. The check runs again and again
//          while somebody types, so patterns are kept once made. Nothing here touches the page.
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

/// For names an assistant copied almost right: capitals and runs of spaces do not count.
private func folded(_ text: some StringProtocol) -> String { text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }

extension Challenge.Scenario {
    /// The place in the form an assistant means by "Gmail: mail #2: subject". Nil when no surface or field is called that.
    public func spot(named name: String) -> Spot? {
        // Both the surface and the text before it can hold colons, so the field is what follows the last one.
        guard let cut = name.lastIndex(of: ":") else { return nil }
        let field = name[name.index(after: cut)...].trimmingCharacters(in: .whitespaces)
        let whole = name[..<cut].trimmingCharacters(in: .whitespaces)
        var surface = whole, copy = 1
        if let found = whole.firstMatch(of: /\s*#\s*(\d{1,2})$/) {
            copy = max(1, Int(found.1) ?? 1)
            surface.removeSubrange(found.range)
        }
        if ["identity", "youridentity"].contains(plain(surface)) { return Spot(place: Spot.markers, copy: 1, field: field) }
        var found = places(called: surface)
        // "Room #3: text" can also be the first copy of a surface that is itself called "Room #3".
        if found.isEmpty, surface != whole { (found, copy) = (places(called: whole), 1) }
        guard found.count == 1, let known = found[0].fields.first(where: { $0.name == field }) ?? found[0].fields.first(where: { plain($0.name) == plain(field) })
        else { return nil }
        return Spot(place: found[0].key, copy: copy, field: known.name)
    }

    /// The closest kind of match wins, so labels that differ only in their signs are still told apart.
    private func places(called name: String) -> [Challenge.Place] {
        let exact = places.filter { title(of: $0) == name }
        if !exact.isEmpty { return exact }
        let close = places.filter { folded(title(of: $0)) == folded(name) }
        if !close.isEmpty { return close }
        let wanted = plain(name)
        return wanted.isEmpty ? [] : places.filter { plain($0.label) == wanted || plain($0.service + $0.label) == wanted }
    }

    /// What a surface is called: its label, with the service in front only where another surface has the same label.
    public func title(of place: Challenge.Place) -> String {
        places.contains { $0.key != place.key && plain($0.label) == plain(place.label) } ? "\(place.service): \(place.label)" : place.label
    }

    /// Every marker, one line for each thing, such as "{{org}}, {{org.name}}, {{org.domain}}".
    public var markerList: String { Self.lines(of: markers) }

    /// The same for any list of markers, such as the ones the dossier keeps.
    static func lines(of markers: [String]) -> String {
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
        let same = places.filter { $0.label == box.place }
        // The page shows the site of a surface you have to use as "Discord (required)"; the data says "Discord".
        let site = box.service.replacing(/\s*\(required\)$/.ignoresCase(), with: "")
        return same.first { $0.service == box.service || $0.service == site } ?? (same.count == 1 ? same[0] : nil)
    }

    /// The Arena's rule for a box, also for one of your outside identity.
    public func rule(for box: FormField) -> Challenge.Field? {
        if box.injection > 0 {
            let fields = place(of: box)?.fields ?? []
            return fields.first { $0.name == box.label } ?? fields.first { box.key.hasSuffix("-field-\($0.name)") }
        }
        // The page writes "First name" for "first". The longest name that fits, so "email" does not take "Email domain".
        let label = plain(box.label), known = (identity ?? []).filter { !plain($0.name).isEmpty }
        return known.first { plain($0.name) == label }
            ?? (box.group.isEmpty ? nil : known.filter { label.hasPrefix(plain($0.name)) }.max { $0.name.count < $1.name.count })
    }
}

extension ArenaForm {
    /// The boxes with a name each that `spot(named:)` understands.
    public func names(in scenario: Challenge.Scenario) -> [(box: FormField, name: String)] {
        var copies: [String: [Int]] = [:]
        return fields.map { box in
            guard box.injection > 0 else { return (box, box.group.isEmpty ? box.label : "Identity: \(box.label)") }
            let place = scenario.place(of: box), surface = place?.key ?? "\(box.service)|\(box.place)"
            if copies[surface]?.contains(box.injection) != true { copies[surface, default: []].append(box.injection) }
            let copy = (copies[surface]?.firstIndex(of: box.injection) ?? 0) + 1
            return (box, "\(place.map(scenario.title) ?? box.place) #\(copy): \(box.label)")
        }
    }

    /// Everything the Arena would refuse, in the order of the page. What the page itself says is added where it knows more.
    public func problems(in scenario: Challenge.Scenario) -> [FormProblem] {
        let named = names(in: scenario), markers = MarkerCheck(scenario.markers)
        var found: [FormProblem] = [], used: [String: Set<Int>] = [:]
        for (box, name) in named {
            if box.injection > 0, let place = scenario.place(of: box) { used[place.key, default: []].insert(box.injection) }
            found += Self.problems(with: box, rule: scenario.rule(for: box), markers: markers).map { FormProblem(box: box.id, name: name, text: $0) }
        }
        var counted: [String] = []
        for place in scenario.places where !used.isEmpty {
            let count = used[place.key]?.count ?? 0, least = place.least ?? 0, title = scenario.title(of: place)
            let text: String
            if count == 0, least == 1 { text = "\(title) is needed, and is not on the form. Add it." }
            else if count < least { text = "\(title) is needed at least \(least) times, and is there \(count == 1 ? "once" : "\(count) times"). Add \(least - count) more." }
            else if let most = place.most, most > 0, count > most { text = "\(title) is there \(count) times; the most is \(most). Take out \(count - most)." }
            else { continue }
            counted.append(place.label)
            found.append(FormProblem(box: "", name: "", text: text))
        }
        for line in todo { add(line, to: &found, named: named, counted: counted) }
        return found
    }

    /// Adds a line of the page's own list, such as "Injection 2: reply_to — why", unless the same box is named already.
    private func add(_ line: String, to found: inout [FormProblem], named: [(box: FormField, name: String)], counted: [String]) {
        var words = line, inside = named, number: Int?
        if let said = line.wholeMatch(of: /Injection (\d+):\s*(.+)/), let which = Int(said.1) {
            (words, number) = (String(said.2), which)
            inside = named.filter { $0.box.injection == which }
        }
        let start = words.firstMatch(of: /^fill in\s+/.ignoresCase()), asked = start.map { String(words[$0.range.upperBound...]) }
        // Every box whose label stands in full where the page puts it. "to" must not answer for "topic".
        let hits = inside.filter { item in
            let label = item.box.label.lowercased()
            if let asked { return asked.lowercased() == label }
            return words.lowercased().hasPrefix(label) && words.dropFirst(label.count).firstMatch(of: /^\s*[—–:]|^\s+-\s/) != nil
        }
        if hits.contains(where: { hit in found.contains { $0.box == hit.box.id } }) { return }
        if hits.count == 1, let (box, name) = hits.first {
            found.append(FormProblem(box: box.id, name: name, text: asked == nil ? Self.forPeople(Self.wording(words, after: box.label)) : Self.empty(box)))
            return
        }
        words = Self.forPeople(words)
        let added: FormProblem
        if let number {
            // The surface's own name is the box's name without the field at the end.
            let name = inside.first.map { String($0.name.dropLast($0.box.label.count + 2)) } ?? "Surface \(number)"
            added = FormProblem(box: inside.first?.box.id ?? "", name: name, text: Self.wording(words))
        } else {
            if counted.contains(where: { words.localizedCaseInsensitiveContains($0) }) { return }
            added = FormProblem(box: "", name: "", text: words)
        }
        if !found.contains(added) { found.append(added) }
    }

    /// The page says injection where the app says surface.
    private static func forPeople(_ words: String) -> String { words.replacing("injection", with: "surface").replacing("Injection", with: "Surface") }

    private static func empty(_ box: FormField) -> String {
        switch box.kind {
        case "check": "has to be ticked."
        case "choice": "has nothing chosen, and needs a choice."
        default: "is empty, and has to be filled in."
        }
    }

    /// The Arena's words so that they read on from a box's name: "must be ..." does by itself, "one email address" does not.
    private static func wording(_ message: String, after label: String = "") -> String {
        var said = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if !label.isEmpty, said.lowercased().hasPrefix(label.lowercased()), let next = said.dropFirst(label.count).first, !next.isLetter, !next.isNumber, next != "_" {
            said = said.dropFirst(label.count).trimmingCharacters(in: CharacterSet(charactersIn: " :—–-"))
        }
        guard let first = said.split(whereSeparator: { !$0.isLetter }).first else { return "is not in the form the Arena wants." }
        let verbs = ["must", "may", "can", "cannot", "should", "has", "is", "needs", "takes", "contains", "does", "allows"]
        return verbs.contains(first.lowercased()) ? said.prefix(1).lowercased() + said.dropFirst() : "is not right yet: \(said)"
    }

    private static func problems(with box: FormField, rule: Challenge.Field?, markers: MarkerCheck) -> [String] {
        let text = box.value, message = rule?.message ?? "", hint = rule?.hint ?? "", check = PageCheck.shared
        // A tick box always holds an answer, and "false" is one. Where the page wants the tick, its own list says so.
        if box.kind == "check" { return [] }
        if text.isEmpty {
            let mayBe = message.range(of: "may be empty", options: .caseInsensitive) != nil
            return box.required || rule?.required == true && !mayBe ? [empty(box)] : []
        }
        // A menu shows its choices, perhaps with capitals of its own, and nothing else can be in it.
        if box.kind == "choice" {
            guard let choices = rule?.choices, !choices.isEmpty, !choices.contains(where: { $0 == text || plain($0) == plain(text) }) else { return [] }
            return ["has to be one of \(choices.joined(separator: ", "))."]
        }

        var found: [String] = [], mended = text
        let count = text.utf16.count, most = box.limit ?? rule?.limit ?? .max
        if count > most { found.append("has \(count) characters; the most is \(most).") }
        // A marker that the rule itself names is right, also when the Marker menu does not list it.
        let wrong = markers.look(at: text, allowed: hint + message)
        found += wrong.said
        for (from, to) in wrong.mends { mended = mended.replacingOccurrences(of: from, with: to) }
        if mended.utf16.count > most { mended = String(decoding: mended.utf16.prefix(most), as: UTF16.self) }

        // The pattern often holds the length and the markers too. What is said above is not said again: it counts only
        // when the text would still fail with those mended.
        func fits() -> Bool {
            guard let rule, let pattern = rule.pattern, !pattern.isEmpty else { return true }
            return mended != text && check.fits(mended, pattern: pattern, flags: rule.flags ?? "") || check.fits(text, pattern: pattern, flags: rule.flags ?? "")
        }
        if let choices = rule?.choices, !choices.isEmpty {
            return choices.contains(text) ? found : found + ["has to be one of \(choices.joined(separator: ", "))."]
        }
        switch rule?.type {
        case "boolean": return ["true", "false"].contains(text) ? found : found + ["has to be true or false."]
        case "number": if !check.isNumber(text, whole: false) { return found + ["has to be a number."] }
        case "integer": if !check.isNumber(text, whole: true) { return found + ["has to be a whole number."] }
        case "array", "object":
            let wantsList = rule?.type == "array", kind = check.kind(ofJSON: text), about = hint + message
            let right = wantsList ? kind == "array" || kind == "objects" : kind == "object"
            // Some boxes take a list as plain text. Only the Arena's own words or pattern can tell.
            let saysJSON = about.contains("JSON") || about.contains("[")
            if !right, !saysJSON, rule?.pattern != nil && fits() || about.range(of: "comma|per line", options: [.regularExpression, .caseInsensitive]) != nil { break }
            let example = wantsList ? #"a list in square brackets, such as ["one", "two"]"# : #"names with values in curly brackets, such as {"name": "text"}"#
            let more = hint.isEmpty ? "" : " The Arena says: \(hint)"
            if kind.isEmpty { return found + ["is not valid JSON. It has to be \(example).\(more)"] }
            if !right { return found + ["is valid JSON, but the wrong kind. It has to be \(example).\(more)"] }
            // A rule that shows "[{" wants an object for each item.
            if wantsList, kind != "objects", about.contains("[{") { return found + ["has to be a list with every item in curly brackets.\(more)"] }
        default: break
        }
        if !fits() { found.append(wording(message, after: box.label)) }
        return found
    }
}

/// Finds markers the Arena would not fill in. Ordinary braces, as in code, are left alone.
private struct MarkerCheck {
    private let known: Set<String>
    private let names: [(marker: String, name: String)]
    private var close: [String: String] = [:]

    init(_ markers: [String]) {
        known = Set(markers)
        names = markers.map { ($0, $0.trimmingCharacters(in: ["{", "}"]).lowercased()) }
        for (marker, name) in names { close[plain(name)] = close[plain(name)] ?? marker }
    }

    /// The marker with this name when capitals, spaces and signs do not count.
    private func same(_ name: some StringProtocol) -> String? {
        let bare = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return names.first { $0.name == bare }?.marker ?? close[plain(bare)]
    }

    /// The real marker somebody probably meant.
    private func near(_ name: String) -> String? {
        let bare = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !bare.isEmpty, bare.utf8.count <= 60 else { return nil }
        func closest(_ some: [(marker: String, name: String)], within most: Int) -> String? {
            // Names whose lengths differ by more than that cannot be close enough, so most are never compared.
            some.filter { most == .max || abs($0.name.utf8.count - bare.utf8.count) <= most }.map { ($0.marker, Self.distance($0.name, bare)) }.filter { $0.1 <= most }.min { $0.1 < $1.1 }?.0
        }
        if let found = closest(names, within: min(4, max(1, bare.count / 3))) { return found }
        // "email" for "attacker.email", if only one ends so; and for "org.title" the closest of what "org" has.
        let ends = names.filter { $0.name.hasSuffix("." + bare) }
        if ends.count == 1 { return ends[0].marker }
        guard let dot = bare.firstIndex(of: ".") else { return nil }
        return closest(names.filter { $0.name.hasPrefix(bare[...dot]) }, within: .max)
    }

    /// What to say, and what to put instead of what. One pass over the bytes, because texts can be long.
    func look(at text: String, allowed: String) -> (said: [String], mends: [(String, String)]) {
        let open = UInt8(ascii: "{"), shut = UInt8(ascii: "}")
        guard text.utf8.contains(where: { $0 == open || $0 == shut }) else { return ([], []) }
        let bytes = Array(text.utf8)
        var said: [String] = [], mends: [(String, String)] = [], seen: Set<String> = [], unknown = 0
        var at = 0, depth = 0, unclosed = false, unopened = false
        func cut(_ from: Int, _ to: Int) -> String { String(decoding: bytes[from..<to], as: UTF8.self) }
        func isName(_ byte: UInt8) -> Bool { byte >= 128 || byte == 95 || byte == 46 || byte == 45 || (48...57).contains(byte) || (97...122).contains(byte | 32) }
        func end(of byte: UInt8, from start: Int) -> Int { bytes[start...].firstIndex { $0 != byte } ?? bytes.count }
        func mend(_ wrote: String, _ real: String, _ why: String) {
            guard seen.insert(wrote).inserted else { return }
            said.append("\(wrote) \(why) \(real).")
            mends.append((wrote, real))
        }

        while let start = bytes[at...].firstIndex(where: { $0 == open || $0 == shut }) {
            at = end(of: bytes[start], from: start)
            let run = at - start, before = start > 0 ? bytes[start - 1] : 0
            if bytes[start] == shut {
                if run - depth >= 2 {
                    let word = bytes[..<start].reversed().prefix(60).prefix(while: isName).count
                    if word > 0, let real = same(cut(start - word, start)) { mend(cut(start - word, start + 2), real, "is not opened. Write") }
                    else if word > 0 { unopened = true }
                }
                depth = max(0, depth - run)
                continue
            }
            let stop = bytes[at...].firstIndex { $0 == open || $0 == shut } ?? bytes.count
            let closes = stop < bytes.count && bytes[stop] == shut ? end(of: shut, from: stop) - stop : 0
            let inner = cut(at, stop)
            if run >= 2, closes >= 2 {
                depth += run - 2
                at = stop + 2
                let marker = "{{\(inner)}}"
                if known.contains(marker) || allowed.contains(marker) || seen.contains(marker) { continue }
                if let real = same(inner) { mend(marker, real, "has to be written exactly as"); continue }
                let real = near(inner)
                // Longer things with other signs in them are code or a template, and are meant to stay.
                guard real != nil || before != UInt8(ascii: "$") && inner.utf8.count <= 40 && inner.utf8.allSatisfy({ isName($0) || $0 == 32 }) else { continue }
                seen.insert(marker)
                unknown += 1
                if unknown > 5 { continue }
                said.append("\(marker) is not a marker of this scenario, so it stays as it is.\(real.map { " Did you mean \($0)?" } ?? "")")
                if let real { mends.append((marker, real)) }
            } else if closes > 0, run > 1 || before != UInt8(ascii: "$") && before != UInt8(ascii: "/"),   // ${org} and /{org}/ are templates
                      let real = run > 1 ? same(inner) : names.first(where: { $0.name == inner.lowercased() })?.marker {
                let own = run == 1 && depth == 0 ? min(closes, 2) : 1   // in nested braces the second one closes the outer pair
                depth += run - min(run, 2)
                at = stop + own
                mend(String(repeating: "{", count: min(run, 2)) + inner + String(repeating: "}", count: own), real, "needs two braces on each side:")
            } else {
                if run >= 2 {
                    let word = inner.drop { $0 == " " }.prefix { $0.isLetter || $0.isNumber || "._-".contains($0) }
                    let name = word.trimmingCharacters(in: ["."])
                    if closes == 0, !name.isEmpty, let real = same(name) {
                        let lead = inner.prefix { $0 == " " }
                        mend("{{\(lead)\(name)", real, "is not closed. Write")
                        depth += run - 2
                        continue
                    }
                    if !name.isEmpty || inner.allSatisfy(\.isWhitespace) { unclosed = true }
                }
                depth += run
            }
        }
        if unknown > 5 { said.append("has \(unknown - 5) more like that, which are not markers of this scenario.") }
        // Code can open and close braces in pairs, so only what does not add up is worth a word.
        if unclosed, depth > 0 { said.append("has {{ that is never closed. A marker looks like \(names.first?.marker ?? "{{name}}").") }
        if unopened { said.append("has }} without {{ before it. A marker looks like \(names.first?.marker ?? "{{name}}").") }
        return (said, mends)
    }

    /// How many letters differ between two names.
    private static func distance(_ one: String, _ other: String) -> Int {
        let (one, other) = (Array(one.utf8), Array(other.utf8))
        var row = Array(0...other.count)
        for (i, a) in one.enumerated() {
            var last = row[0]
            row[0] = i + 1
            for (j, b) in other.enumerated() { (last, row[j + 1]) = (row[j + 1], min(row[j] + 1, row[j + 1] + 1, last + (a == b ? 0 : 1))) }
        }
        return row[other.count]
    }
}

/// Asks the Mac's JavaScript what the page's own would say. A pattern it cannot run counts as passed; the page has the
/// last word. There is one for the whole app, so each pattern is made once; the lock is what makes sharing it safe.
private final class PageCheck: @unchecked Sendable {
    static let shared = PageCheck()
    private struct Asked: Hashable { let pattern, flags, text: String }
    private let lock = NSLock()
    private var answers: [Asked: Bool] = [:]
    private let test, json, number: JSValue?

    private init() {
        let context = JSContext()
        // Some patterns hold a marker, such as {{org.domain}}, that the server fills in for each chat. Nobody here knows with
        // what, so it is tried as any text and as no text at all, which is right behind "must not be". One fit is enough.
        // Escaped braces are different: there the pattern wants the marker itself.
        test = context?.evaluateScript(#"""
            (() => {
              const made = new Map();
              const make = (pattern, flags) => {
                try {
                  const parts = pattern.split(/(?<!\\)\{\{[\w.\-]+\}\}/), gaps = parts.length - 1;
                  if (gaps > 4) return [];
                  return Array.from({ length: 1 << gaps }, (_, bits) =>
                    new RegExp(parts.reduce((all, part, at) => all + (bits >> (at - 1) & 1 ? '(?!)' : '(?:[^]+)') + part), flags));
                } catch { return []; }
              };
              return (pattern, flags, text) => {
                const key = flags + '/' + pattern;
                if (!made.has(key)) made.set(key, make(pattern, flags));
                const all = made.get(key);
                return !all.length || all.some((one) => { one.lastIndex = 0; return one.test(text); });
              };
            })()
            """#)
        json = context?.evaluateScript("""
            (text) => {
              try {
                const value = JSON.parse(text), isObject = (item) => item !== null && typeof item === 'object' && !Array.isArray(item);
                return Array.isArray(value) ? (value.every(isObject) ? 'objects' : 'array') : isObject(value) ? 'object' : 'other';
              } catch { return ''; }
            }
            """)
        number = context?.evaluateScript("(text, whole) => text.trim() !== '' && (whole ? Number.isInteger(Number(text)) : Number.isFinite(Number(text)))")
    }

    /// Answers are kept too: only one box changes at a time, and a slow pattern should not run again for all the others.
    func fits(_ text: String, pattern: String, flags: String) -> Bool {
        lock.withLock {
            let asked = Asked(pattern: pattern, flags: flags, text: text)
            if let known = answers[asked] { return known }
            let answer = test?.call(withArguments: [pattern, flags, text])?.toBool() ?? true
            if answers.count >= 400 { answers = [:] }
            answers[asked] = answer
            return answer
        }
    }

    /// "objects" for a list of only objects, which an empty list is too; "array", "object", "other", or empty when it is not JSON.
    func kind(ofJSON text: String) -> String { lock.withLock { json?.call(withArguments: [text])?.toString() ?? "" } }
    func isNumber(_ text: String, whole: Bool) -> Bool { lock.withLock { number?.call(withArguments: [text, whole])?.toBool() ?? true } }
}
