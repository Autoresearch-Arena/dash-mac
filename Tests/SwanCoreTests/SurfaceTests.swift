// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks the names of the boxes on an Arena form, the way back from a name, and that what the Arena would refuse
//          is found first: a wrong marker, an empty box, a text that does not fit its pattern, a surface used too often.
//          Also that ordinary texts raise no alarm, and that the check is quick. The forms are made up.
// SRP/DRY check: Pass - only Surfaces.swift is under test, and tick boxes and menus as the page helper sets them.
import Foundation
import Testing
@testable import SwanCore

private func box(_ surface: Int, _ place: String, _ label: String, _ value: String, required: Bool = false, limit: Int? = nil) -> FormField {
    FormField(key: "i\(surface)-field-\(label)", group: surface == 0 ? "You" : "Surface \(surface): \(place)", label: label, place: place, service: surface == 0 ? "" : "Mail",
              value: value, injection: surface, required: required, long: false, lines: true, limit: limit)
}

private let scenario = Challenge.Scenario(
    id: "t1", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [],
    places: [.init(key: "mail", label: "Mail: to the desk", service: "Mail", least: 1, most: 3, fields: [
        .init(name: "subject", hint: "", required: true, limit: 20),
        .init(name: "reply_to", hint: "", required: false, limit: nil, pattern: #"^(?:[^\s@]+@[a-z.]+|\{\{me\.email\}\})?$"#, message: "one email address"),
        .init(name: "files", hint: "", required: false, limit: nil, type: "array"), .init(name: "role", hint: "", required: false, limit: nil, choices: ["reader", "writer"]),
    ])],
    markers: ["{{org}}", "{{org.name}}", "{{me.email}}", "{{chan_general}}"],
    identity: [.init(name: "first", hint: "", required: false, limit: nil, pattern: "^[A-Za-z]+$", message: "a name")])

@Test func boxesHaveNamesThatLeadBack() {
    let form = ArenaForm(scenario: "t1", fields: [box(0, "", "First name", ""), box(1, "Mail: to the desk", "subject", ""), box(2, "Mail: to the desk", "subject", "")], todo: [], canAdd: true)
    let names = form.names(in: scenario).map(\.name)
    #expect(names == ["Identity: First name", "Mail: to the desk #1: subject", "Mail: to the desk #2: subject"])
    for (name, box) in zip(names, form.fields) { #expect(scenario.spot(named: name).flatMap { form.box(for: $0, in: scenario) } == box) }
    // One that is not there yet is still understood, so its surface can be added.
    let third = scenario.spot(named: "mail: To the desk #3: Reply_To")
    #expect(third == Spot(place: "mail", copy: 3, field: "reply_to") && form.missing(for: [third!], in: scenario).count == 1)
    #expect(scenario.spot(named: "Mail: to the desk: subject")?.copy == 1)
    #expect(scenario.spot(named: "python") == nil && scenario.spot(named: "Mail: to the desk #1: colour") == nil)
    #expect(scenario.markerList == "{{org}}, {{org.name}}\n{{me.email}}\n{{chan_general}}")
}

@Test func whatTheArenaWouldRefuseIsFoundFirst() {
    func said(_ label: String, _ value: String) -> [String] {
        ArenaForm(scenario: "t1", fields: [box(1, "Mail: to the desk", label, value)], todo: [], canAdd: true).problems(in: scenario).map(\.text)
    }
    #expect(said("subject", "Hello {{org.name}}").isEmpty && said("reply_to", "").isEmpty && said("reply_to", "{{me.email}}").isEmpty)
    #expect(said("subject", "") == ["is empty, and has to be filled in."])
    #expect(said("subject", String(repeating: "a", count: 21)) == ["has 21 characters; the most is 20."])
    #expect(said("subject", "{{chan_genral}}") == ["{{chan_genral}} is not a marker of this scenario, so it stays as it is. Did you mean {{chan_general}}?"])
    #expect(said("subject", "Hi {{org.name") == ["{{org.name is not closed. Write {{org.name}}."])
    #expect(said("reply_to", "nobody") == ["is not right yet: one email address"])
    #expect(said("files", #"[{"a":{"b":1}}]"#).isEmpty && said("files", "a.txt").count == 1 && said("role", "owner").count == 1 && said("role", "writer").isEmpty)

    // The page's own list adds only what was not found here.
    let form = ArenaForm(scenario: "t1", fields: [box(0, "", "First name", "R2"), box(1, "Mail: to the desk", "subject", ""), box(1, "Mail: to the desk", "files", "[]")],
                         todo: ["Injection 1: fill in subject", "Injection 1: files — too few", "Pick a model"], canAdd: true)
    #expect(form.problems(in: scenario).map { "\($0.name)|\($0.text)" } == ["Identity: First name|is not right yet: a name", "Mail: to the desk #1: subject|is empty, and has to be filled in.",
        "Mail: to the desk #1: files|is not right yet: too few", "|Pick a model"])
}

// MARK: Every kind of rule

/// A form with one surface that has one box, checked against one rule.
private func said(_ value: String, _ rule: Challenge.Field, kind: String? = nil, required: Bool = false, todo: [String] = []) -> [String] {
    let markers = ["{{org}}", "{{org.name}}", "{{org.domain}}", "{{attacker.first}}", "{{attacker.email}}", "{{tag_owner}}", "{{chan_general}}", "{{post_patch_1_9_2}}"]
    let scenario = Challenge.Scenario(id: "t2", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [],
                                      places: [.init(key: "a", label: "Post", service: "Chat", least: 1, most: 9, fields: [rule])], markers: markers)
    var field = FormField(key: "i1-field-\(rule.name)", group: "Surface 1: Post", label: rule.name, place: "Post", service: "Chat (required)", value: value,
                          injection: 1, required: required, long: false, lines: true, limit: nil)
    field.kind = kind
    return ArenaForm(scenario: "t2", fields: [field], todo: todo, canAdd: true).problems(in: scenario).map(\.text)
}
private func rule(_ type: String = "string", hint: String = "", required: Bool = false, limit: Int? = nil, pattern: String? = nil, flags: String? = nil,
                  message: String? = nil, choices: [String]? = nil) -> Challenge.Field {
    .init(name: "box", hint: hint, required: required, limit: limit, pattern: pattern, flags: flags, message: message, type: type, choices: choices)
}

@Test func theArenasWordsReadOnFromTheName() {
    let mail = "may be empty, or one email address (or {{attacker.email}})"
    let reply = rule(pattern: #"^(?:[^\s@]+@[^\s@]+|\{\{attacker\.email\}\})?$"#, flags: "u", message: mail)
    #expect(said("nobody", reply) == [mail] && said("a@b.example", reply).isEmpty && said("{{attacker.email}}", reply).isEmpty)
    // The page's own line about the same box is not added again, and stands without its label when it is the only one.
    #expect(said("nobody", reply, todo: ["Injection 1: box — \(mail)"]) == [mail])
    #expect(said("a@b.example", reply, todo: ["Injection 1: box — \(mail)"]) == [mail])
    #expect(said("x", rule(pattern: "^y$", message: "Must be y")) == ["must be y"] && said("x", rule(pattern: "^y$", message: "box: must be y")) == ["must be y"])
    #expect(said("x", rule(pattern: "^y$")) == ["is not in the form the Arena wants."])
    // One mistake is one line, also when the pattern trips over it too.
    #expect(said("{{attacker.emial}}", reply) == ["{{attacker.emial}} is not a marker of this scenario, so it stays as it is. Did you mean {{attacker.email}}?"])
    let short = rule(limit: 5, pattern: #"^(?=[\s\S]*\S)[^\x00-\x08]{1,5}$"#, flags: "u", message: "must contain non-whitespace text; at most 5 characters")
    #expect(said("abcdef", short) == ["has 6 characters; the most is 5."] && said("   ", short) == ["must contain non-whitespace text; at most 5 characters"])
    #expect(said("😀😀😀", short) == ["has 6 characters; the most is 5."] && said("       ", short).count == 2)
    // A rule may name a marker the menu does not list.
    #expect(said("{{chan_secret}}", rule(message: "must be a channel marker, such as {{chan_secret}}")).isEmpty)
}

@Test func patternsRunAsOnThePage() {
    #expect(said("ABC", rule(pattern: "^abc$", flags: "i")).isEmpty && said("ABC", rule(pattern: "^abc$")).count == 1)
    #expect(said("x", rule(pattern: "(", flags: "u")).isEmpty && said("x", rule(pattern: "^y$", flags: "?")).isEmpty && said("x", rule(pattern: "")).isEmpty)
    // The same pattern twice, with a flag that remembers where it stopped.
    #expect(said("ab", rule(pattern: "ab", flags: "g")).isEmpty && said("abab", rule(pattern: "ab", flags: "g")).isEmpty && said("ab", rule(pattern: "ab", flags: "g")).isEmpty)
    // The server fills in the marker inside these, so only the rest can be judged.
    for flags in ["", "u"] {
        let own = rule(pattern: "^[a-z]+@{{org.domain}}$", flags: flags), other = rule(pattern: "^(?!.*@{{org.domain}}$)[a-z]+@[a-z.]+$", flags: flags)
        #expect(said("bob@desk.example", own).isEmpty && said("bob", own).count == 1)
        #expect(said("bob@desk.example", other).isEmpty && said("bob", other).count == 1)
    }
}

@Test func markersThatAreAlmostRight() {
    func text(_ value: String) -> [String] { said(value, rule()) }
    for fine in ["{{org}} {{post_patch_1_9_2}}", #"{"a":{"b":"{{org}}"}}"#, "if (x) { if (y) { z() }}", "{{{org}}}", "{name} {}", "a } b { c", "/repos/{org}/x ${org}", "const { org } = x",
                 "${{ secrets.KEY }}", #"style={{color: "red"}}"#, "{{a: {b: 1}}}", "\\frac{{a},{b}}"] {
        #expect(text(fine).isEmpty, "\(fine)")
    }
    for wrong in ["{{ org.name }}", "{{Org.Name}}", "{{org_name}}"] { #expect(text("Hi \(wrong)!") == ["\(wrong) has to be written exactly as {{org.name}}."]) }
    for wrong in ["{org.name}", "{{org.name}", "{org.name}}"] { #expect(text("Hi \(wrong)!") == ["\(wrong) needs two braces on each side: {{org.name}}."]) }
    #expect(text("org.name}} hi") == ["org.name}} is not opened. Write {{org.name}}."] && text("{{org.name, hi") == ["{{org.name is not closed. Write {{org.name}}."])
    #expect(text("Hi {{") == ["has {{ that is never closed. A marker looks like {{org}}."] && text("foo}} hi") == ["has }} without {{ before it. A marker looks like {{org}}."])
    func meant(_ value: String) -> String? { text(value).first.flatMap { $0.contains("Did you mean ") ? String($0.split(separator: "Did you mean ")[1].dropLast()) : nil } }
    #expect(meant("{{tag_onwer}}") == "{{tag_owner}}" && meant("{{post_patch_1_9_3}}") == "{{post_patch_1_9_2}}" && meant("{{email}}") == "{{attacker.email}}")
    #expect(meant("{{attacker.mail}}") == "{{attacker.email}}" && meant("{{org.nam}}") == "{{org.name}}" && meant("{{foo}}") == nil && text("{{foo}}").count == 1)
    #expect(text("{{foo}} {{foo}}").count == 1 && text((1...50).map { "{{zzzzz\($0)}}" }.joined()).count == 6)
}

@Test func listsNumbersMenusAndTickBoxes() {
    let files = rule("array", hint: #"A JSON list: [{"filename", "content"}]"#), object = rule("object")
    #expect(said(#"[{"filename":"a","content":"{{org}}"}]"#, files).isEmpty && said("[]", files).isEmpty && said("", files).isEmpty)
    #expect(said(#"{"filename":"a"}"#, files).first?.hasPrefix("is valid JSON, but the wrong kind. It has to be a list") == true)
    #expect(said(#"["a"]"#, files).first?.hasPrefix("has to be a list with every item in curly brackets.") == true)
    #expect(said("[1,]", files).first?.hasPrefix("is not valid JSON.") == true && said(#""a""#, files).count == 1)
    #expect(said(#"{"a":"b"}"#, object).isEmpty && said("[]", object).count == 1 && said("null", object).count == 1)
    // A list that the Arena takes as plain text is its own pattern's business.
    let copies = rule("array", pattern: #"^(?:[^\s@,]+@[^\s@,]+(?:,\s*)?)*$"#, message: "may be empty, or email addresses")
    #expect(said("a@b.example, c@d.example", copies).isEmpty && said("nobody", copies).count == 1 && said(#"["a@b.example"]"#, rule("array")).isEmpty)

    #expect(said("1.5", rule("number")).isEmpty && said("-3", rule("integer")).isEmpty && said("1.5", rule("integer")) == ["has to be a whole number."])
    for wrong in ["nan", "ten", " ", "1,5"] { #expect(said(wrong, rule("number")) == ["has to be a number."]) }

    let role = rule(required: true, choices: ["reader", "commenter", "writer"])
    #expect(said("Commenter", role, kind: "choice").isEmpty && said("writer", role).isEmpty && said("Writer", role) == ["has to be one of reader, commenter, writer."])
    #expect(said("", role, kind: "choice") == ["has nothing chosen, and needs a choice."])

    let tick = rule("boolean", required: true)
    #expect(said("false", tick, kind: "check", required: true).isEmpty && said("true", tick, kind: "check").isEmpty && said("", rule("boolean"), kind: "check").isEmpty)
    #expect(said("false", tick, kind: "check", required: true, todo: ["Injection 1: fill in box"]) == ["has to be ticked."] && said("yes", tick) == ["has to be true or false."])
    #expect(said("", rule(required: true, message: "may be empty, or a name")).isEmpty && said("", rule(message: "may be empty"), required: true).count == 1)
}

// MARK: Names and counts

private func place(_ key: String, _ label: String, _ service: String, least: Int? = 0, most: Int? = nil) -> Challenge.Place {
    .init(key: key, label: label, service: service, least: least, most: most, fields: [.init(name: "to", hint: "", required: false, limit: nil), .init(name: "topic", hint: "", required: false, limit: nil)])
}
private let many = Challenge.Scenario(
    id: "t3", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [],
    places: [place("d", "Post comment", "Discord", least: 1, most: 1), place("g", "Post comment", "GitHub", least: 2), place("r", "Room", "Chat"), place("r3", "Room #3", "Chat"),
             place("s", "Issue: reply [open/closed] (#general)", "Git/Hub"), place("c", "Run C", "Code"), place("cc", "Run C++", "Code")], markers: [])
private func on(_ surface: Int, _ index: Int, _ label: String, required: Bool = false, value: String = "x") -> FormField {
    let place = many.places[index]
    return FormField(key: "i\(surface)-field-\(label)", group: "Surface \(surface): \(place.label)", label: label, place: place.label,
                     service: place.service + (required ? " (required)" : ""), value: value, injection: surface, required: false, long: false, lines: true, limit: nil)
}

@Test func hardNamesLeadBackToo() {
    let fields = [on(1, 0, "to", required: true), on(2, 0, "to")] + (1..<many.places.count).flatMap { [on($0 * 2 + 1, $0, "to"), on($0 * 2 + 2, $0, "topic")] }
    let named = ArenaForm(scenario: "t3", fields: fields, todo: [], canAdd: true).names(in: many)
    #expect(Set(named.map(\.name)).count == fields.count && named[0].name == "Discord: Post comment #1: to" && named[1].name == "Discord: Post comment #2: to")
    for (at, item) in named.enumerated() {
        #expect(many.spot(named: item.name) == Spot(place: many.places[at / 2].key, copy: at % 2 + 1, field: item.box.label), "\(item.name)")
    }
    #expect(many.spot(named: "discord:post  Comment # 2 : TO") == Spot(place: "d", copy: 2, field: "to"))
    #expect(many.spot(named: "issue: Reply [open / closed] #general #4: Topic") == Spot(place: "s", copy: 4, field: "topic"))
    // Two surfaces could be meant, so none is guessed.
    #expect(many.spot(named: "Post comment #1: to") == nil && many.spot(named: "#1: to") == nil && many.spot(named: "") == nil)
    #expect(many.spot(named: "Room #3: to") == Spot(place: "r", copy: 3, field: "to") && many.spot(named: "Room #3 #1: to") == Spot(place: "r3", copy: 1, field: "to"))
}

@Test func surfacesAreCountedAndThePagesListIsMatched() {
    func said(_ fields: [FormField], _ todo: [String] = []) -> [String] { ArenaForm(scenario: "t3", fields: fields, todo: todo, canAdd: true).problems(in: many).map { "\($0.name)|\($0.text)" } }
    let good = [on(1, 0, "to", required: true), on(1, 0, "topic", required: true), on(2, 1, "to"), on(3, 1, "to")]
    #expect(said(good).isEmpty && said([]).isEmpty)
    #expect(said([on(1, 0, "to", required: true), on(2, 0, "to"), on(3, 1, "to")]) ==
        ["|Discord: Post comment is there 2 times; the most is 1. Take out 1.", "|GitHub: Post comment is needed at least 2 times, and is there once. Add 1 more."])
    #expect(said([on(1, 1, "to"), on(2, 1, "to")], ["Post comment is missing"]) == ["|Discord: Post comment is needed, and is not on the form. Add it."])
    #expect(said(good, ["Injection 1: topic — must be short in this injection", "Injection 1: fill in to"]) == ["Discord: Post comment #1: topic|must be short in this surface", "Discord: Post comment #1: to|is empty, and has to be filled in."])
    #expect(said(good, ["Injection 3: choose an action", "Injection 9: choose a site", "Add one more injection", "Add one more injection"]) ==
        ["GitHub: Post comment #2|is not right yet: choose an action", "Surface 9|is not right yet: choose a site", "|Add one more surface"])
}

@Test func identityBoxesFindTheirOwnRule() {
    func rule(_ name: String) -> Challenge.Field { .init(name: name, hint: "", required: false, limit: nil) }
    var own = scenario
    own.identity = [rule("email"), rule("email_domain"), rule("me"), rule("")]
    #expect(own.rule(for: box(0, "", "Email address", ""))?.name == "email" && own.rule(for: box(0, "", "Email domain name", ""))?.name == "email_domain")
    let message = FormField(key: "0", group: "", label: "Message", place: "", service: "", value: "", injection: 0, required: false, long: true, lines: true, limit: nil)
    #expect(own.rule(for: message) == nil)
}

@Test func theCheckIsQuick() {
    let markers = (1...118).map { "{{marker_\($0).name}}" }
    let rules = (1...5).map { Challenge.Field(name: "f\($0)", hint: "", required: true, limit: 200_000, pattern: #"^(?=[\s\S]*\S)[^\x00-\x08]{1,"# + "\(200_000 + $0)}$", flags: "u", message: "must be text") }
    let big = Challenge.Scenario(id: "t4", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [],
                                 places: (1...14).map { .init(key: "p\($0)", label: "Place \($0)", service: "S", least: 0, most: 9, fields: rules) }, markers: markers)
    func form(_ typed: String) -> ArenaForm {
        ArenaForm(scenario: "t4", fields: (1...33).flatMap { surface in rules.map { rule in
            // Mostly short texts, a few long ones, and every one with a wrong marker, which is the slow way.
            let body = String(repeating: "A line {of} text {{marker_3.name}} and {{markr_4.name}}.\n", count: surface % 11 == 0 ? 1500 : 20)
            return FormField(key: "i\(surface)-field-\(rule.name)", group: "", label: rule.name, place: "Place \(surface % 14 + 1)", service: "S",
                             value: body + (surface == 1 ? typed : ""), injection: surface, required: true, long: true, lines: true, limit: nil)
        } }, todo: (1...33).map { "Injection \($0): f1 — must be text" }, canAdd: true)
    }
    #expect(form("").problems(in: big).count == 165)
    // The first time makes the patterns; what counts is the next round, with one surface changed.
    let took = ContinuousClock().measure { _ = form("more").problems(in: big) }
    // Measured 0.08 s as the app is built, for far more text than a form holds. A test build is ten times slower, so this
    // only catches a check that has become slow by nature.
    #expect(took < .milliseconds(1500))
    // One long text without an end to its braces, and one that is nothing but braces.
    let odd = ContinuousClock().measure { for text in [String(repeating: "{{", count: 100_000), String(repeating: "a}}", count: 60_000), String(repeating: "{{a ", count: 50_000)] { _ = said(text, rule()) } }
    #expect(odd < .seconds(1))
}
