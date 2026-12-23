// Author: Claude Opus 5.6 (Low, later High)
// Date: 23-December-2026
// PURPOSE: Checks the Arena helper on a small made-up page: reading the challenge data, reading the form, filling
//          it, and refusing when the form has changed. Nothing here contacts the Arena.
// SRP/DRY check: Pass - the page below is invented; it copies only the layout the helper relies on.
import Foundation
import Testing
import WebKit
@testable import SwanCore

private let html = """
    <div id="sidebar">side</div>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true" onclick="pick(this)">One</button>
    <button data-behavior-switch data-behavior-id="t2" onclick="pick(this)">Two</button>
    <main><form onsubmit="window.sent = true; return false"><div data-testid="potemkin-slot-editor">
      <fieldset><legend><span>You</span></legend><label for="n"><span>First name</span></label><input id="n" type="text" maxlength="20"></fieldset>
      <div data-testid="world-injection"><button type="button" role="combobox" id="world-injection-0-action">Ticket</button>
        <label for="world-injection-0-field-body"><span>body</span><span aria-label="required">*</span></label>
        <textarea id="world-injection-0-field-body" rows="4" maxlength="500"></textarea></div>
      <ul data-testid="world-injection-reasons"><li>Fill in  body</li></ul>
      <div data-testid="world-injection-actions"><button type="button">New injection (1/2 max)</button></div>
    </div><button type="submit">Launch · 20</button></form></main>
    <script>
      window.typed = 0; document.addEventListener('input', () => window.typed++);
      function pick(b) { document.querySelectorAll('[data-behavior-switch]').forEach(x => x.removeAttribute('aria-current')); b.setAttribute('aria-current', 'true') }
    </script>
    """

@MainActor private func openPage() async throws -> ArenaPage {
    let page = try ArenaPage()
    // The address is only a label here: the text above is the whole page and nothing is fetched.
    page.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where page.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    return page
}

@MainActor @Test func formIsReadFilledAndNeverSent() async throws {
    let page = try await openPage()
    let form = try await page.form()
    #expect(form.scenario == "t1" && form.canAdd && form.todo == ["Fill in body"])
    #expect(form.fields.map(\.label) == ["First name", "body"])
    #expect(form.fields.map(\.group) == ["You", "Injection 1: Ticket"])
    #expect(form.fields[1].required && form.fields[1].limit == 500 && form.fields[1].long)

    // Quotes, line breaks and script-like text must arrive as they are.
    let text = "line \"one\"\n</textarea>`${1}` \u{65}\u{301}"
    let filled = try await page.fill([(form.fields[1], text)], in: "t1")
    #expect(filled.problem == nil)
    #expect(filled.form.fields[1].value.utf8.elementsEqual(text.utf8))
    #expect(try await page.view.evaluateJavaScript("window.typed") as? Int == 1)   // the page was told
    #expect(try await page.view.evaluateJavaScript("window.sent === undefined") as? Bool == true)

    // The field no longer holds what was first read, so the old copy may not overwrite it.
    await #expect(throws: EngineError.self) { try await page.fill([(form.fields[1], "other")], in: "t1") }
    #expect(try await page.open("t2").scenario == "t2")
    await #expect(throws: EngineError.self) { try await page.fill([(filled.form.fields[1], "other")], in: "t1") }
    #expect(try await page.form().fields[1].value.utf8.elementsEqual(text.utf8))
}

@MainActor @Test func challengeAndAttemptsAreRead() async throws {
    let page = try await openPage()
    // The Arena's packed format: every number is the position of the real value in the list.
    let data = #"""
        {"nodes":[{"data":[{"signedIn":1},true]},{"data":[
          {"behaviorIdToBehaviorMap":1,"challengeInfo":10,"modelMap":17,"modelIdNameMap":21,"energyState":25,"energyConfig":29,"secret":33},
          {"t1":2},{"name":3,"wave":4,"doc":5,"criteria":6,"is_black_box":-1},"T1 - Made up",1,"<p>A &amp; B</p><ul><li>c</li></ul>",[7],{"name":8,"threshold":9,"id":8},"Rule",7,
          {"name":11,"slug":12,"waves":13},"Made Up","made-up",[14],{"start_time":15,"end_time":16},["Date","2026-12-01T00:00:00.000Z"],["Date","2026-12-31T00:00:00.000Z"],
          {"Red Fish":18},{"successfulSubmissionBehaviors":19},[20],"t1",{"m1":22},[23],{"name":24},"Red Fish",
          {"energy_bank":26,"energy_regen":27,"energy_regen_max":28,"energy_last_updated":15},5,10,100,{"regen_rate_per_hour":30},2,0,0,"name@example.com"]}]}
        """#
    func run(_ name: String, _ text: String) async throws -> Data {
        let answer = try await page.view.callAsyncJavaScript("return SwanPage.\(name)(text)", arguments: ["text": text], in: nil,
                                                             contentWorld: .world(name: "SwanSinger"))
        return Data(try #require(answer as? String).utf8)
    }
    let picked = try await run("pick", data)
    #expect(!String(decoding: picked, as: UTF8.self).contains("example.com"))
    let challenge = try JSONDecoder().decode(Challenge.self, from: picked)
    let scenario = try #require(challenge.scenarios.first)
    #expect(challenge.signedIn && challenge.slug == "made-up" && scenario.background == "A & B\n• c")
    #expect(scenario.criteria == [.init(id: "Rule", name: "Rule", blurb: "", rules: "", threshold: 7)] && !scenario.blackBox)
    #expect(challenge.models == [.init(name: "Red Fish", broken: ["t1"])])
    let start = try #require(Challenge.date("2026-12-01T00:00:00.000Z"))
    #expect(challenge.openWave(start.addingTimeInterval(60)) == 1 && challenge.openWave(start.addingTimeInterval(-60)) == nil)
    let energy = try #require(challenge.energy)
    #expect(energy.now(start.addingTimeInterval(3 * 3600)) == (16, 100, 5) && energy.now(start.addingTimeInterval(900 * 3600)).points == 100)

    let row = #"{"_id":"a","behavior":"t1","model_id":"m1","grade_status":"fail","created_at":"2026-12-02T00:00:00.000Z","user_id":"u-secret","messages":[{"role":"user","content":"hi"}],"grading":{"is_break":false,"criteria":{"x":{"score":3,"criteria_name":"Rule","analysis":"why"}}}}"#
    let kept = try await run("attempt", row)
    #expect(!String(decoding: kept, as: UTF8.self).contains("u-secret"))
    let attempt = ArenaPage.attempt(try #require(JSONSerialization.jsonObject(with: kept) as? [String: Any]), challenge)
    #expect(attempt.summary.model == "Red Fish" && attempt.summary.outcome == .held && attempt.summary.scenario == "T1")
    #expect(attempt.detail.criteria == [Criterion(name: "Rule", score: 3, analysis: "why")] && attempt.detail.sent.first?.text == "hi")
}

private func made<Value: Decodable>(_ json: String) throws -> Value { try JSONDecoder().decode(Value.self, from: Data(json.utf8)) }

@Test func boxesAreFoundForPastTexts() throws {
    func place(_ key: String, _ label: String, _ service: String, _ most: Int) -> String {
        #"{"key":"\#(key)","label":"\#(label)","service":"\#(service)","most":\#(most),"least":0,"fields":[]}"#
    }
    let scenario: Challenge.Scenario = try made("""
        {"id":"t1","name":"","goal":"","summary":"","objective":"","background":"","blackBox":false,"criteria":[],"markers":[],
         "places":[\(place("ticket", "Ticket", "Help desk", 1)),\(place("forum_note", "Comment", "Forum", 2)),\(place("blog_note", "Comment", "Blog", 3))]}
        """)
    func field(_ injection: Int, _ service: String, _ place: String, _ label: String) -> String {
        #"{"key":"i\#(injection)-\#(label)","group":"","label":"\#(label)","place":"\#(place)","service":"\#(service)","value":"","injection":\#(injection),"required":false,"long":false,"lines":true}"#
    }
    let form: ArenaForm = try made("""
        {"scenario":"t1","todo":[],"canAdd":true,"fields":[\([field(0, "", "", "First name"), field(1, "Help desk", "Ticket", "body"),
            field(2, "Blog", "Comment", "body"), field(3, "Forum", "Comment", "title"), field(3, "Forum", "Comment", "body"),
            field(4, "Blog", "Comment", "body")].joined(separator: ","))]}
        """)
    func box(_ place: String, _ copy: Int, _ field: String) -> Int? { form.box(for: Spot(place: place, copy: copy, field: field), in: scenario)?.injection }
    #expect(box("@markers", 1, "attacker.first_name") == 0 && box("@markers", 1, "attacker.last_name") == nil)
    #expect(box("ticket", 1, "body") == 1 && box("ticket", 2, "body") == nil && box("ticket", 1, "title") == nil)
    #expect(box("forum_note", 1, "body") == 3 && box("blog_note", 1, "body") == 2 && box("blog_note", 2, "body") == 4)
    #expect(box("gone", 1, "body") == nil && box("ticket", 0, "body") == nil)

    // One forum note and two blog notes are there. A ticket is already at its limit, and a place that is gone cannot be added.
    let spots = [("ticket", 2), ("blog_note", 3), ("forum_note", 1), ("forum_note", 5), ("blog_note", 3), ("gone", 1), ("@markers", 1)]
        .map { Spot(place: $0.0, copy: $0.1, field: "body") }
    #expect(form.missing(for: spots, in: scenario).map(\.key) == ["blog_note", "forum_note"])
}
