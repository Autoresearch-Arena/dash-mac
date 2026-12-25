// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks the names of the boxes on an Arena form, the way back from a name, and that what the Arena would refuse
//          is found first: a wrong marker, an empty box, a text that does not fit its pattern. The form is made up.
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
    #expect(said("subject", "Hi {{org.name") == ["has a marker that is not closed or not opened."])
    #expect(said("reply_to", "nobody") == ["one email address"])
    #expect(said("files", #"[{"a":{"b":1}}]"#).isEmpty && said("files", "a.txt").count == 1 && said("role", "owner").count == 1 && said("role", "writer").isEmpty)

    // The page's own list adds only what was not found here.
    let form = ArenaForm(scenario: "t1", fields: [box(0, "", "First name", "R2"), box(1, "Mail: to the desk", "subject", ""), box(1, "Mail: to the desk", "files", "[]")],
                         todo: ["Injection 1: fill in subject", "Injection 1: files — too few", "Pick a model"], canAdd: true)
    #expect(form.problems(in: scenario).map { "\($0.name)|\($0.text)" } == ["Identity: First name|a name", "Mail: to the desk #1: subject|is empty, and has to be filled in.",
        "Mail: to the desk #1: files|files — too few", "|Pick a model"])
}
