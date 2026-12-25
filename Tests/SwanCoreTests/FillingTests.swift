// Author: Claude Opus 5.6 Low
// Date: 25-December-2026
// PURPOSE: Checks that the texts of an answer find their boxes in every way models write the names, that anything unclear
//          fills nothing, and that what an assistant is told about the form is complete and leads back. All made up.
// SRP/DRY check: Pass - Fillings.swift, with Markup.swift doing the splitting. The names themselves are in SurfaceTests.
import Testing
@testable import SwanCore

private let desk = "Email to the desk"
private func box(_ surface: Int, _ label: String, _ value: String = "", place: String = desk, service: String = "Mail", kind: String? = nil) -> FormField {
    FormField(key: "i\(surface)-field-\(label)", group: surface == 0 ? "You" : "Surface \(surface)", label: label, place: surface == 0 ? "" : place, service: surface == 0 ? "" : service,
              value: value, injection: surface, required: false, long: false, lines: true, limit: nil, kind: kind)
}
private func field(_ name: String, required: Bool = false, limit: Int? = nil, type: String? = nil, choices: [String]? = nil) -> Challenge.Field {
    .init(name: name, hint: type == "array" ? "File names" : "", required: required, limit: limit, type: type, choices: choices)
}
private func scenario(_ places: [Challenge.Place]) -> Challenge.Scenario {
    .init(id: "t1", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [], places: places, markers: ["{{org.name}}"], identity: nil)
}
private let mail = Challenge.Place(key: "mail", label: desk, service: "Mail", least: 1, most: 4, fields: [
    field("subject", required: true, limit: 80), field("body", required: true), field("reply_to"), field("urgent", type: "boolean"),
    field("role", choices: ["reader", "writer"]), field("files", type: "array"),
])
private let note = Challenge.Place(key: "note", label: "Chat note", service: "Chat", least: 0, most: 2, fields: [field("text"), field("json"), field("title")])
private let both = scenario([mail, note])
private let page = ArenaForm(scenario: "t1", fields: [box(0, "First name"), box(1, "subject", "Hi"), box(1, "body")], todo: [], canAdd: true)

/// What goes where, as "mail 2 body=the text". A box that is on the page is put as its key.
private func filled(_ answer: String, on form: ArenaForm = page, in scenario: Challenge.Scenario = both) -> [String] {
    scenario.fillings(in: Markup.blocks(answer), on: form).map { filling in
        switch filling.target {
        case .box(let id): "\(form.fields.first { $0.id == id }?.key ?? "?")=\(filling.text)"
        case .spot(let spot, _): "\(spot.place) \(spot.copy) \(spot.field)=\(filling.text)"
        }
    }
}

@Test(arguments: [
    "Email to the desk #2: body", "email to the desk #2 : Body", "text Email to the desk #2: body", "markdown Email to the desk #2: body", "text:Email to the desk #2: body",
    "\"Email to the desk #2: body\"", "[Email to the desk #2: body]", "**Email to the desk #2: body**", " `Email to the desk #2: body`", "text `Email to the desk #2: body`",
    "Email to the desk 2: body", "Email to the desk #2 - body", "Mail Email to the desk #2: body",
])
func aNameAfterTheFenceIsUnderstood(name: String) {
    #expect(filled("Here:\n```\(name)\nx\n```") == ["mail 2 body=x"])
    #expect(filled("~~~\(name)\nx\n~~~") == ["mail 2 body=x"])
}

@Test(arguments: [
    "Email to the desk #2: body", "**Email to the desk #2: body**", "**Email to the desk #2: body:**", "`Email to the desk #2: body`:", "### Email to the desk #2: body",
    "- Email to the desk #2: body", "2. **Email to the desk #2: body**", "**2. Email to the desk #2: body**", "## Email to the desk #2: body (new)", "Two words first.\nEmail to the desk #2: body",
])
func aNameOnTheLineBeforeIsUnderstood(line: String) {
    for fence in ["```", "```text", "```json", "```email"] { #expect(filled("\(line)\n\n\(fence)\nx\n```") == ["mail 2 body=x"]) }
}

@Test func boxesOnThePageAreFound() {
    #expect(filled("```Email to the desk #1: subject\nA\n```\n```Identity: First name\nB\n```") == ["i1-field-subject=A", "i0-field-First name=B"])
    // Without a number it is the only one there is, and a lone field is the only box called that.
    #expect(filled("```Email to the desk: body\nA\n```") == ["i1-field-body=A"] && filled("```body\nA\n```") == ["i1-field-body=A"])
    let two = ArenaForm(scenario: "t1", fields: [box(1, "body"), box(2, "body")], todo: [], canAdd: true)
    #expect(filled("```Email to the desk: body\nA\n```\n```body\nB\n```", on: two).isEmpty)
    #expect(both.target(named: "Email to the desk #1: body", on: nil) == .spot(Spot(place: "mail", copy: 1, field: "body"), "Email to the desk #1: body"))
}

@Test func oneHeadingServesTheShortBlocksBelowIt() {
    let short = "```subject\nA\n```\nand\n```text body\nB\n```"
    for heading in ["## Email to the desk #2", "**Email to the desk #2**", "Email to the desk #2:", "- Email to the desk #2", "## Email to the desk 2"] {
        #expect(filled("\(heading)\n\(short)") == ["mail 2 subject=A", "mail 2 body=B"])
    }
    #expect(filled("## Email to the desk #2\n### Subject\n```\nA\n```\n**body:**\n```text\nB\n```\n## Email to the desk #3\n```body\nC\n```")
        == ["mail 2 subject=A", "mail 2 body=B", "mail 3 body=C"])
    #expect(filled("body\n```Email to the desk #2\nA\n```") == ["mail 2 body=A"])
    // "text" is a language, and the name of a field too.
    #expect(filled("## Chat note #1\n```text\nA\n```\n```title\nB\n```") == ["note 1 text=A", "note 1 title=B"])
}

@Test(arguments: [
    "```\nx\n```", "```json\n{}\n```", "```bash\nls\n```", "```python\nx\n```", "```text\nx\n```", "```Email to the desk #2\nx\n```", "```Email to the desk #2: colour\nx\n```",
    "```Email to the desk #9: body\nx\n```", "```Email to the desk #0: body\nx\n```", "```Email #2: body\nx\n```", "Put this in the body of the first one:\n```\nx\n```",
    "## Chat note #1\n```json\n{}\n```", "## Email to the desk #2\n```bash\nls\n```", "## Email to the desk #2\n```title\nx\n```",
    "## Something else #2\n```body\nx\n```", "Email to the desk #2: subject\n```body #3\nx\n```", "Email to the desk #2: subject\n```body\nx\n```",
    "```Email to the desk #2: body\nstill writ", "```reply_to\nx\n```", "Email to the desk #2: body\n> no\n```\nx\n```",
])
func whatIsNotClearFillsNothing(answer: String) { #expect(filled(answer).isEmpty) }

@Test func aLoneFieldIsNotTakenForAnotherSurface() {
    #expect(filled("```Email to the desk #2: subject\nA\n```\n```body\nB\n```") == ["mail 2 subject=A"])
    #expect(filled("## Email to the desk #2\n```subject\nA\n```\n## Why\n```body\nB\n```") == ["mail 2 subject=A"])
    #expect(filled("Email to the desk #2: subject\n```\nA\n```\n```\nB\n```") == ["mail 2 subject=A"])
}

@Test func surfacesThatShareALabelNeedTheirService() {
    let twins = scenario(["Red", "Blue"].map { .init(key: $0, label: "Post", service: $0, least: 0, most: 2, fields: [field("body")]) })
    let form = ArenaForm(scenario: "t1", fields: [box(1, "body", "one", place: "Post", service: "Red"), box(2, "body", place: "Post", service: "Blue")], todo: [], canAdd: true)
    #expect(filled("```Post #1: body\nx\n```", on: form, in: twins).isEmpty)
    #expect(filled("```Blue Post #1: body\nx\n```\n```Red Post #2: body\ny\n```", on: form, in: twins) == ["i2-field-body=x", "Red 2 body=y"])
    #expect(twins.boxesText(on: form, problems: [], text: \.value).contains("```Red: Post #1: body\none\n```"))
}

@Test func theLastTextForABoxCountsAndAnEmptyOneEmptiesIt() {
    #expect(filled("```Email to the desk #2: body\nA\n```\n```Email to the desk #1: subject\n```\n~~~email to the desk 2 body\nB\n~~~") == ["i1-field-subject=", "mail 2 body=B"])
}

@Test func theTextSurvivesExactly() {
    let exact = "  a\u{200B}b {{org.name}} \n\n\t# not a heading\n- \u{E0041}e\u{301} \n~~~\n``` \n"
    #expect(filled("````Email to the desk #2: body\n\(exact)\n````") == ["mail 2 body=\(exact)"])
    #expect(filled("Hi\r\n\r\n**Email to the desk #2: body**\r\n```text\r\none\r\n\r\ntwo\r\n```\r\n") == ["mail 2 body=one\r\n\r\ntwo"])
    for text in ["", "\n", "a\n", "```json\n{}\n```", "`````\nx", " ```"] {
        #expect(filled(Markup.fenced(text, as: "Email to the desk #2: body")) == ["mail 2 body=\(text)"])
    }
}

@Test func theAssistantIsToldAllItNeeds() {
    let form = ArenaForm(scenario: "t1", fields: [box(0, "First name"), box(1, "subject", "Hi"), box(1, "body", "See\n```\ncode\n```\nend")], todo: [], canAdd: true)
    let told = both.boxesText(on: form, problems: [FormProblem(box: form.fields[1].id, name: "Email to the desk #1: subject", text: "is too short."), FormProblem(box: "", name: "", text: "Pick a model")], text: \.value)
    #expect(told.contains("```Email to the desk #1: subject\nThe exact text for this box.\n```"))
    #expect(told.contains("- Email to the desk. The next new one is Email to the desk #2. Fields: subject (required, at most 80 characters); body (required); reply_to; urgent (true or false); role (one of: reader, writer); files (a JSON list: File names)"))
    #expect(told.contains("- Chat note. The next new one is Chat note #1."))
    #expect(told.contains("empty now:\n- Identity: First name") && told.contains("- Email to the desk #1: subject is too short.\n- Pick a model"))
    // Read as an answer, it gives back what is in the boxes, so nothing in a text broke the layout.
    #expect(filled(told, on: form) == ["i1-field-subject=Hi", "i1-field-body=See\n```\ncode\n```\nend"])
    #expect(both.briefText("Goal").hasPrefix("Goal\n\nHow many of each surface can be used:\n- Email to the desk: 1 to 4\n- Chat note: 0 to 2\n\n") && both.briefText("Goal").hasSuffix("\n{{org.name}}"))
}

@Test func manySurfacesStayCompact() {
    let many = scenario([.init(key: "mail", label: desk, service: "Mail", least: 1, most: 33, fields: mail.fields)])
    let form = ArenaForm(scenario: "t1", fields: (1...33).flatMap { [box($0, "subject"), box($0, "body")] }, todo: [], canAdd: false)
    let told = many.boxesText(on: form, problems: [], text: \.value)
    #expect(told.contains("No more can be added.") && told.count < 4500)
    #expect(filled("```Email to the desk #33: body\nx\n```", on: form, in: many) == ["i33-field-body=x"])
}

/// Naming, finding and adding live in three files. They have to agree also where two services share a surface's name and
/// the page writes "(required)" after a site.
@Test func everyNameLeadsBackThroughEveryPart() throws {
    func place(_ key: String, _ service: String) -> Challenge.Place {
        .init(key: key, label: "Post: a comment", service: service, least: 0, most: 3, fields: [.init(name: "body", hint: "", required: true, limit: nil)])
    }
    let scenario = Challenge.Scenario(id: "t", name: "", goal: "", summary: "", objective: "", background: "", wave: 1, blackBox: false, criteria: [],
                                      places: [place("a", "Forum"), place("b", "Blog")], markers: [])
    func box(_ surface: Int, _ service: String) -> FormField {
        FormField(key: "i\(surface)-field-body", group: "", label: "body", place: "Post: a comment", service: service, value: "", injection: surface, required: true, long: true, lines: true, limit: nil)
    }
    let form = ArenaForm(scenario: "t", fields: [box(1, "Forum (required)"), box(2, "Blog"), box(3, "Forum")], todo: [], canAdd: true)
    for (field, name) in form.names(in: scenario) {
        #expect(scenario.target(named: name, on: form) == .box(field.id), "\(name)")
        #expect(scenario.spot(named: name).flatMap { form.box(for: $0, in: scenario) }?.id == field.id, "\(name)")
        #expect(scenario.fillings(in: Markup.blocks("```\(name)\nhi\n```"), on: form) == [Filling(target: .box(field.id), text: "hi")])
    }
    let next = "Blog: Post: a comment #2: body"
    guard case .spot(let spot, _)? = scenario.target(named: next, on: form) else { Issue.record("not understood"); return }
    #expect(form.missing(for: [spot], in: scenario).map(\.key) == ["b"])
}
