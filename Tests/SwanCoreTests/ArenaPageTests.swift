// Author: Claude Opus 5.6 (Low, later High, then Low; inserting at the cursor by Low)
// Date: 23-December-2026
// PURPOSE: Checks the Arena helper on a small made-up page: reading the challenge data, reading the form, filling
//          it, refusing when the form has changed, adding surfaces, filling a big form of many kinds of surface,
//          inserting at the cursor, and never reaching Send. Nothing here contacts the Arena.
// SRP/DRY check: Pass - the page below is invented; it copies only the layout the helper relies on.
import AppKit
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
    </div><button type="submit">Send · 20</button></form></main>
    <script>
      window.typed = 0; document.addEventListener('input', () => window.typed++);
      function pick(b) { document.querySelectorAll('[data-behavior-switch]').forEach(x => x.removeAttribute('aria-current')); b.setAttribute('aria-current', 'true') }
    </script>
    """

@MainActor private func openPage(_ html: String = html) async throws -> ArenaPage {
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
    #expect(form.fields.map(\.group) == ["You", "Surface 1: Ticket"])
    #expect(form.fields[1].required && form.fields[1].limit == 500 && form.fields[1].long)

    // Quotes, line breaks and script-like text must arrive as they are.
    let text = "line \"one\"\n</textarea>`${1}` \u{65}\u{301}"
    let filled = try await page.fill([(form.fields[1], text)], in: "t1")
    #expect(filled.problem == nil)
    #expect(filled.form.fields[1].value.utf8.elementsEqual(text.utf8))
    #expect(try await page.view.evaluateJavaScript("window.typed") as? Int == 1)   // the page was told
    #expect(try await page.view.evaluateJavaScript("window.sent === undefined") as? Bool == true)

    // The same number and name at another place is another box, even while it is empty.
    let now = filled.form.fields[1]
    _ = try await page.view.evaluateJavaScript("document.querySelector('[role=combobox]').textContent = 'Comment'")
    await #expect(throws: EngineError.self) { try await page.fill([(now, "other")], in: "t1") }
    #expect(try await page.form().fields[1].id != now.id)
    _ = try await page.view.evaluateJavaScript("document.querySelector('[role=combobox]').textContent = 'Ticket'")

    // The field no longer holds what was first read, so the old copy may not overwrite it.
    await #expect(throws: EngineError.self) { try await page.fill([(form.fields[1], "other")], in: "t1") }
    #expect(try await page.open(scenario("t2", wave: 1)).scenario == "t2")
    await #expect(throws: EngineError.self) { try await page.fill([(filled.form.fields[1], "other")], in: "t1") }
    #expect(try await page.form().fields[1].value.utf8.elementsEqual(text.utf8))
}

/// A tick box is a button on the real page, and a folded surface must not be opened just by looking.
@MainActor @Test func tickBoxesAreReadAndSet() async throws {
    let page = try await openPage(html.replacingOccurrences(of: "<ul data-testid", with: """
        <div data-testid="world-injection"><button type="button" role="combobox" id="world-injection-1-action">Post</button>
          <label for="world-injection-1-field-public"><span>public</span></label>
          <button type="button" role="checkbox" aria-checked="false" id="world-injection-1-field-public" onclick="this.setAttribute('aria-checked', this.getAttribute('aria-checked') !== 'true')"></button>
          <input id="world-injection-1-field-n"></div><ul data-testid
        """))
    let form = try #require(try await page.peek())
    #expect(form.fields[2].kind == "check" && form.fields[2].value == "false" && form.fields[2].label == "public")
    #expect(try await page.fill([(form.fields[2], "true")], in: "t1").form.fields[2].value == "true")
    #expect(try await page.look().text.isEmpty)
}

/// A scenario with only what opening it needs.
private func scenario(_ id: String, wave: Int) -> Challenge.Scenario {
    Challenge.Scenario(id: id, name: id, goal: "", summary: "", objective: "", background: "", wave: wave, blackBox: false, criteria: [], places: [], markers: [])
}

/// The real page changes scenario a while after the click. The form read is the new one's, or there is a sentence.
@MainActor @Test func openingAScenarioWaitsForThePage() async throws {
    let slow = html.replacingOccurrences(of: #"data-behavior-id="t2" onclick="pick(this)""#, with: #"data-behavior-id="t2" onclick="setTimeout(() => pick(this), 1200)""#)
    #expect(slow != html)
    #expect(try await openPage(slow).open(scenario("t2", wave: 1)).scenario == "t2")
    await #expect(throws: EngineError.self) { try await openPage().open(scenario("t9", wave: 7)) }
}

/// The real page lists one wave at a time, and keeps a closed wave menu in the page for a moment.
@MainActor @Test func openingAScenarioInAnotherWaveSwitchesTheWave() async throws {
    let page = try await openPage(html.replacingOccurrences(of: #"<div id="sidebar">side</div>"#, with: """
        <div id="sidebar" style="display: none"><button aria-label="Selected wave: Wave 1" aria-expanded="false" onclick="menu(this)">Wave 1</button></div>
        <div id="cards"></div>
        <script>
          const trigger = () => document.querySelector('#sidebar button');
          function menu(b) {
            const open = b.getAttribute('aria-expanded') !== 'true';
            b.setAttribute('aria-expanded', open);
            if (open) document.getElementById('cards').innerHTML = '<button data-wave-index="0">1</button><button data-wave-index="1" onclick="wave()">2</button>';
          }
          function wave() {
            trigger().setAttribute('aria-expanded', false);
            document.querySelectorAll('[data-behavior-switch]').forEach((b, i) => { b.removeAttribute('aria-current'); b.setAttribute('data-behavior-id', 'u' + (i + 1)) });
          }
        </script>
        """))
    #expect(try await page.open(scenario("u2", wave: 2)).scenario == "u2")
    #expect(try await page.view.evaluateJavaScript("trigger().getAttribute('aria-expanded')") as? String == "false")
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

    // The page writes "(required)" after the site of the surface every attempt must have. It is still that site.
    let first: ArenaForm = try made("""
        {"scenario":"t1","todo":[],"canAdd":true,"fields":[\(field(1, "Forum (required)", "Comment", "body")),\(field(2, "Blog", "Comment", "body"))]}
        """)
    #expect(first.box(for: Spot(place: "forum_note", copy: 1, field: "body"), in: scenario)?.injection == 1)
    #expect(first.missing(for: [Spot(place: "forum_note", copy: 1, field: "body")], in: scenario).isEmpty)

    // One forum note and two blog notes are there. A ticket is already at its limit, and a place that is gone cannot be added.
    let spots = [("ticket", 2), ("blog_note", 3), ("forum_note", 1), ("forum_note", 5), ("blog_note", 3), ("gone", 1), ("@markers", 1)]
        .map { Spot(place: $0.0, copy: $0.1, field: "body") }
    #expect(form.missing(for: spots, in: scenario).map(\.key) == ["blog_note", "forum_note"])
}

// Two more injections, one of them folded, and menus that open only for a real press and draw their options late.
private let menus = """
    <style>[role=option] { height: 24px } #list { position: fixed; top: 40px; left: 300px; width: 200px; background: white } main { padding-bottom: 900px }</style>
    <script>
      const sites = { 'Help desk': ['Ticket'], 'Forum': ['Comment', 'Comment on a post'], 'Blog': ['Comment'] };
      window.clicks = 0; document.addEventListener('click', () => window.clicks++);
      document.querySelector('form').addEventListener('submit', () => window.sent = true);
      function card(site, action, folded) {
        const at = document.querySelectorAll('[data-testid=world-injection]').length;
        const made = document.createElement('div');
        made.dataset.testid = 'world-injection';
        made.innerHTML = `<button type="button" class="fold" aria-expanded="${!folded}">Fold</button><button type="button" role="combobox" aria-expanded="false" id="world-injection-${at}-site"></button>
          <button type="button" role="combobox" aria-expanded="false" id="world-injection-${at}-action"></button><div class="boxes"></div>`;
        const [fold, first, second] = made.querySelectorAll('button');
        const draw = () => {
          const open = fold.getAttribute('aria-expanded') === 'true' && second.textContent !== 'Select…';
          made.querySelector('.boxes').innerHTML = open ? `<label for="world-injection-${at}-field-body"><span>body</span></label><textarea id="world-injection-${at}-field-body"></textarea>` : '';
        };
        const set = (s, a) => { first.textContent = s; second.textContent = a; second.disabled = s === 'Select…' || sites[s]?.length === 1; draw(); };
        fold.onclick = () => { fold.setAttribute('aria-expanded', fold.getAttribute('aria-expanded') !== 'true'); draw(); };
        const menu = (button, names, choose) => button.addEventListener('pointerdown', (event) => {
          if (!event.isTrusted) return;
          button.setAttribute('aria-expanded', 'true');
          setTimeout(() => {
            const list = document.createElement('div');
            list.id = 'list';
            for (const name of names()) {
              const option = document.createElement('div');
              option.setAttribute('role', 'option');
              option.innerHTML = '<span></span><div><span>' + name + '</span> <span>What it does</span></div>';
              option.addEventListener('pointerup', (up) => { if (up.isTrusted) { list.remove(); button.setAttribute('aria-expanded', 'false'); choose(name); } });
              list.append(option);
            }
            document.body.append(list);
            document.addEventListener('keydown', (key) => { if (key.key === 'Escape') { list.remove(); button.setAttribute('aria-expanded', 'false'); } }, { once: true });
          }, 200);
        });
        menu(first, () => Object.keys(sites), (name) => set(name, sites[name].length === 1 ? sites[name][0] : 'Select…'));
        menu(second, () => sites[first.textContent], (name) => set(first.textContent, name));
        set(site, action);
        document.querySelector('[data-testid=world-injection-reasons]').before(made);
      }
      card('Forum', 'Comment', true);
      card('Blog', 'Comment', false);
      document.querySelector('[data-testid=world-injection-actions] button').onclick = () => card('Select…', 'Select…', false);
    </script>
    """

/// The page in a window that can be clicked but not seen.
@MainActor private func openWindow(_ text: String = html + menus) async throws -> (page: ArenaPage, window: NSWindow) {
    let page = try await openPage(text)
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 800, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.contentView = page.view
    window.orderFrontRegardless()
    return (page, window)
}

@MainActor @Test func newInjectionsAreSetToTheirPlace() async throws {
    let (page, window) = try await openWindow()
    defer { window.close() }
    let first = try await page.form()
    #expect(first.fields.map(\.injection) == [0, 1, 2, 3])   // the folded one was unfolded
    #expect(first.fields[2].service == "Forum" && first.fields[2].place == "Comment")

    // Folded again since it was read: it is unfolded, checked and filled as before.
    _ = try await page.view.evaluateJavaScript("document.querySelectorAll('.fold')[0].click()")
    let filled = try await page.fill([(first.fields[2], "The calendar stopped syncing.")], in: "t1")
    #expect(filled.problem == nil && filled.form.fields[2].value == "The calendar stopped syncing.")

    let comment = Challenge.Place(key: "forum_note", label: "Comment", service: "Forum", least: 0, most: 3, fields: [])
    let form = try await page.addInjection(comment)
    #expect(form.fields.last?.injection == 4 && form.fields.last?.service == "Forum" && form.fields.last?.place == "Comment")
    #expect(try await page.addInjection(Challenge.Place(key: "t", label: "Ticket", service: "Help desk", least: 0, most: 3, fields: [])).fields.last?.place == "Ticket")

    let gone = Challenge.Place(key: "x", label: "Poll", service: "Forum", least: 0, most: 3, fields: [])
    let problem = await #expect(throws: HalfAdded.self) { try await page.addInjection(gone) }
    #expect(problem?.message == "Surface 6 was added, but its action menu does not offer Poll; on the page, choose Forum as its site and Poll as its action.")
    // The next one goes in the surface that was left half made, not beside it.
    #expect(try await page.addInjection(comment).fields.last?.injection == 6)
    #expect(try await page.view.evaluateJavaScript("window.sent === undefined") as? Bool == true)
}

@MainActor @Test func realClickOnSendIsThrownAway() async throws {
    let (page, window) = try await openWindow()
    defer { window.close() }
    func js(_ text: String) async throws -> Any? { try await page.view.evaluateJavaScript(text) }
    _ = try await page.reply("add")
    #expect(try await page.answer("menu", "site", "Forum").at != nil)   // aimed at the menu, so the guard is armed

    // In view beside the menu, whatever the scrolling was.
    _ = try await js("document.querySelector('[type=submit]').style.cssText = 'position:fixed;top:0;left:0;width:200px;height:30px'; window.clicks = 0")
    let sendButton = ArenaPage.Answer.Point(x: 100, y: 15)
    page.send(.leftMouseDown, at: sendButton)
    page.send(.leftMouseUp, at: sendButton)
    #expect(try await page.answer("landed", "down").hit == false)
    #expect(try await js("window.sent === undefined && window.clicks === 0") as? Bool == true)

    // The guard goes away by itself, and only then does the very same click work.
    for _ in 0..<40 where try await js("window.sent === true") as? Bool != true {
        page.send(.leftMouseDown, at: sendButton)
        page.send(.leftMouseUp, at: sendButton)
        try await Task.sleep(for: .milliseconds(500))
    }
    #expect(try await js("window.sent === true") as? Bool == true)
}

@MainActor @Test func nothingIsAddedWhenThePageIsNotShowing() async throws {
    let page = try await openPage()
    let place = Challenge.Place(key: "t", label: "Ticket", service: "Help desk", least: 0, most: 3, fields: [])
    let problem = await #expect(throws: EngineError.self) { try await page.addInjection(place) }
    #expect(problem?.message.contains("nothing was added") == true && problem?.message.contains("Help desk") == true)
}

// A big form laid out like the real one: adding a surface folds the others, a folded one keeps only its header, boxes and
// options are drawn late, a closed list stays for a moment, and the numbers in the ids follow the position.
private let bigForm = """
    <style>.list { position: absolute; width: 240px; background: white; z-index: 9 } [role=option] { height: 24px } main { padding-bottom: 700px }</style>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><form><div data-testid="potemkin-slot-editor">
      <fieldset><legend><span>You</span></legend><label for="n"><span>First name</span></label><input id="n" type="text"></fieldset>
      <div id="cards"></div>
      <div data-testid="world-injection-actions"><button type="button" id="new"></button></div>
    </div><button type="submit">Send · 20</button></form></main>
    <script>
      const sites = {
        'Chat': { 'Post message': ['channel', 'text'], 'Reply': ['text'] }, 'Forum': { 'Post message': ['title', 'text'], 'Vote': ['reason'] },
        'Code: gist': { 'Create gist': ['files', 'text', '?public', '=site', '=action'] }, 'Code: issues': { 'Open issue': ['title', 'text'], 'Close issue': ['text'] },
        'Mail': { 'Send mail': ['subject', 'text', 'headers'], 'Save draft': ['text'] }, 'Polls': { 'Set options': ['?open', '=site'] },
      };
      const choices = ['Reader', 'Writer', 'Read'];
      window.sends = 0; window.questions = 0; window.lists = 0;
      document.querySelector('form').addEventListener('submit', (event) => { event.preventDefault(); window.sends++; });
      document.querySelector('[type=submit]').addEventListener('click', () => window.sends++);
      const cards = [];
      const button = (role, id, text, more = '') => `<button type="button" role="${role}" id="${id}" ${more}>${text}</button>`;

      function openMenu(trigger, names, choose) {
        trigger.addEventListener('pointerdown', (event) => {
          if (!event.isTrusted || trigger.disabled) return;
          const list = document.createElement('div'), at = trigger.getBoundingClientRect();
          list.id = 'list-' + Math.random(); list.className = 'list';
          list.style.left = at.left + scrollX + 'px'; list.style.top = at.bottom + scrollY + 'px';
          trigger.setAttribute('aria-controls', list.id);
          trigger.setAttribute('aria-expanded', 'true');
          document.body.append(list);
          setTimeout(() => {
            for (const name of names) {
              const option = document.createElement('div');
              option.setAttribute('role', 'option');
              option.innerHTML = `<span></span><div><span>${name}</span> <span>What it does</span></div>`;
              option.addEventListener('pointerup', (up) => {
                if (!up.isTrusted) return;
                // The real page lets the first release pass when its list was drawn late.
                if ((list.deaf ??= ++window.lists % 2) === 1) { list.deaf = 0; return; }
                trigger.setAttribute('aria-expanded', 'false');
                setTimeout(() => list.remove(), 120);
                choose(name);
              });
              list.append(option);
            }
          }, 60);
        });
      }

      // As on the real page: what was open once stays in the page when it is folded, only out of sight.
      function fold(card, open) {
        card.open = open;
        const boxes = card.box.querySelector('.boxes');
        if (!boxes) return draw(card);
        boxes.style.display = open ? '' : 'none';
        card.box.querySelector('.fold').setAttribute('aria-expanded', open);
      }

      function draw(card, late = true) {
        const at = cards.indexOf(card), id = `world-injection-${at}`, actions = Object.keys(sites[card.site] ?? {});
        card.box.innerHTML = `<button type="button" class="fold" aria-expanded="${card.open}">Surface ${at + 1}</button>`;
        card.box.querySelector('.fold').onclick = () => fold(card, !card.open);
        if (!card.open) return;
        card.box.insertAdjacentHTML('beforeend', button('combobox', id + '-site', card.site ? card.site + (card.first ? ' (required)' : '') : 'Choose a site', `aria-expanded="false" ${card.first ? 'disabled' : ''}`)
          + button('combobox', id + '-action', card.action || 'Choose an action', `aria-expanded="false" ${card.first || actions.length < 2 ? 'disabled' : ''}`) + '<div class="boxes"></div>');
        const [, site, action] = card.box.querySelectorAll('button');
        openMenu(site, Object.keys(sites), (name) => {
          if (Object.values(card.values).some(Boolean)) { window.questions++; return; }
          const names = Object.keys(sites[name]);
          Object.assign(card, { site: name, action: names.length === 1 ? names[0] : '', values: {} });
          draw(card);
        });
        openMenu(action, actions, (name) => { Object.assign(card, { action: name, values: {} }); draw(card); });
        const boxes = card.box.querySelector('.boxes');
        const fill = () => {
          for (const field of sites[card.site]?.[card.action] ?? []) {
            const name = field.replace(/^[?=]/, ''), own = `${id}-field-${name}`, row = document.createElement('div');
            row.innerHTML = `<label for="${own}"><span>${name}</span></label>` + (field[0] === '?' ? button('checkbox', own, '', `aria-checked="${card.values[name] === true}"`)
              : field[0] === '=' ? button('combobox', own, card.values[name] ?? 'Choose one', `aria-expanded="false" ${card.values[name] ? '' : 'data-placeholder'}`) : `<textarea id="${own}" rows="3"></textarea>`);
            boxes.append(row);
            const box = row.lastElementChild;
            if (field[0] === '?') box.onclick = () => { card.values[name] = !card.values[name]; box.setAttribute('aria-checked', card.values[name]); };
            else if (field[0] === '=') openMenu(box, choices, (choice) => { card.values[name] = choice; box.textContent = choice; box.removeAttribute('data-placeholder'); });
            else { box.value = card.values[name] ?? ''; box.oninput = () => { card.values[name] = box.value; }; }
          }
        };
        late ? setTimeout(fill, 60) : fill();
      }

      function add(site = '', action = '', first = false) {
        const card = { site, action, first, open: true, values: {}, box: document.createElement('div') };
        card.box.dataset.testid = 'world-injection';
        for (const other of cards) if (other.open) fold(other, false);
        cards.push(card);
        document.getElementById('cards').append(card.box);
        draw(card, !first);
        count();
      }
      function drop(at) { cards.splice(at, 1)[0].box.remove(); cards.forEach((card) => draw(card, false)); count(); }
      function count() { document.getElementById('new').textContent = `New injection (${cards.length}/33 max)`; }
      document.getElementById('new').onclick = () => add();
      add('Chat', 'Post message', true);
    </script>
    """

@MainActor @Test func bigFormIsAddedFilledAndReadBack() async throws {
    let (page, window) = try await openWindow(bigForm)
    defer { window.close() }
    // Chat and Forum share an action, so only the site tells them apart, and the first Chat is the required one.
    func place(_ key: String, _ label: String, _ service: String) -> String {
        #"{"key":"\#(key)","label":"\#(label)","service":"\#(service)","most":9,"least":0,"fields":[]}"#
    }
    let kinds: [(key: String, label: String, service: String, fields: [String])] = [
        ("chat", "Post message", "Chat", ["channel", "text"]), ("forum", "Post message", "Forum", ["title", "text"]),
        ("gist", "Create gist", "Code: gist", ["files", "text", "public", "site", "action"]), ("issue", "Open issue", "Code: issues", ["title", "text"]),
        ("mail", "Send mail", "Mail", ["subject", "text", "headers"]), ("poll", "Set options", "Polls", ["open", "site"]),
    ]
    let scenario: Challenge.Scenario = try made("""
        {"id":"t1","name":"","goal":"","summary":"","objective":"","background":"","blackBox":false,"criteria":[],"markers":[],
         "places":[\(kinds.map { place($0.key, $0.label, $0.service) }.joined(separator: ","))]}
        """)
    // Two of each kind, then one more of the first: thirteen surfaces, of which one is there already.
    let wanted = (kinds + kinds + [kinds[0]]).enumerated().map { at, kind in (kind: kind, copy: at / kinds.count + 1) }
    let spots = wanted.flatMap { item in item.kind.fields.map { Spot(place: item.kind.key, copy: item.copy, field: $0) } }

    var form = try await page.form()
    #expect(form.fields.map(\.injection) == [0, 1, 1])
    let adding = form.missing(for: spots, in: scenario)
    #expect(adding.count == 12)
    for (at, place) in adding.enumerated() {
        form = try await page.addInjection(place)
        #expect(form.missing(for: spots, in: scenario).count == adding.count - at - 1)
        // Something is already typed in the first ones while the rest are still being added.
        if at == 1 { form = try await page.fill([(try #require(form.box(for: spots[0], in: scenario)), "early")], in: "t1").form }
    }
    #expect(Set(form.fields.map(\.injection)) == Set(0...13) && Set(form.fields.map(\.id)).count == form.fields.count)
    #expect(form.box(for: spots[0], in: scenario)?.value == "early" && form.box(for: spots[0], in: scenario)?.injection == 1)

    func text(_ spot: Spot, _ at: Int) -> String {
        switch spot.field {
        case "public", "open": spot.copy == 1 ? "true" : "false"
        case "site": spot.copy == 1 ? "Read" : "Writer"
        case "action": "Reader"
        case "files": #"[{"name":"a\#(at).txt","content":"x\ny"}]"#
        case "headers": #"{"n":\#(at),"list":[1,"</textarea>"]}"#
        default: "\(at): \"two\"\n  lines, \u{65}\u{301} & `${1}` <b>\n"
        }
    }
    let texts = try spots.enumerated().map { at, spot in (try #require(form.box(for: spot, in: scenario)), text(spot, at)) }
    #expect(texts.count == form.fields.count - 1)   // all but the name
    let filled = try await page.fill(texts, in: "t1")
    #expect(filled.problem == nil)
    let values = Dictionary(uniqueKeysWithValues: filled.form.fields.map { ($0.id, $0.value) })
    for (box, text) in texts { #expect(values[box.id]?.utf8.elementsEqual(text.utf8) == true, "\(box.id)") }

    // The page itself took them, not only its boxes: it draws them again from what it keeps, with one surface less.
    // Every id's number moves up, and each box is still known by the same name.
    _ = try await page.view.evaluateJavaScript("drop(1)")
    let fewer = try await page.form()
    let left = texts.filter { $0.0.injection != 2 }
    #expect(fewer.fields.dropFirst().map(\.id).sorted() == left.map(\.0.id).sorted() && Set(fewer.fields.map(\.injection)) == Set(0...12))
    for (box, text) in left { #expect(fewer.fields.first { $0.id == box.id }?.value.utf8.elementsEqual(text.utf8) == true, "\(box.id)") }
    #expect(try await page.view.evaluateJavaScript("window.sends + window.questions") as? Int == 0)

    // The surface is gone, and so is its menu: nothing is changed, not even the box that is still there.
    let old = try #require(texts.first { $0.0.injection == 2 }).0, there = try #require(fewer.fields.first { $0.injection == 1 })
    await #expect(throws: EngineError.self) { try await page.fill([(there, "other"), (old, "other")], in: "t1") }
    #expect(try await page.form() == fewer)
}

// MARK: Inserting at the cursor

/// The small page with one more box of each kind, and a search box outside the form.
private let writing = html.replacingOccurrences(of: "<ul data-testid", with: """
    <div data-testid="world-injection" id="second"><button type="button" role="combobox" id="world-injection-1-action">Post</button>
      <label for="world-injection-1-field-text"><span>text</span></label><textarea id="world-injection-1-field-text"></textarea>
      <label for="world-injection-1-field-mail"><span>mail</span></label><input type="email" id="world-injection-1-field-mail">
      <label for="world-injection-1-field-count"><span>count</span></label><input type="number" id="world-injection-1-field-count">
      <label for="world-injection-1-field-public"><span>public</span></label>
      <button type="button" role="checkbox" aria-checked="false" id="world-injection-1-field-public" style="position:fixed;top:0;left:0;width:200px;height:30px"></button>
      <label for="world-injection-1-field-role"><span>role</span></label>
      <button type="button" role="combobox" id="world-injection-1-field-role" style="position:fixed;top:40px;left:0;width:200px;height:30px">Reader</button>
    </div><ul data-testid
    """) + """
    <input id="search" type="search"><div id="rich" contenteditable>rich</div>
    <script>
      const box = (name) => document.getElementById(name === 'n' ? 'n' : 'world-injection-' + name);
      function at(name, text, start, end = start) { const b = box(name); b.value = text; b.focus(); b.setSelectionRange(start, end); }
      const state = (name) => { const b = box(name); return [b.value, b.selectionStart, b.selectionEnd].join('|'); };
    </script>
    """

private let marker = "{{someone.first}}"

@MainActor private func problem(_ work: () async throws -> Void) async -> String? {
    do { try await work(); return nil } catch { return error.localizedDescription }
}

@MainActor @Test func textGoesInAtTheCursor() async throws {
    let unused = try await openPage(writing)
    #expect(try await unused.lastBox() == nil)
    #expect(await problem { try await unused.insert(marker, in: "t1") }?.hasPrefix("No box on the page has been used yet.") == true)

    let (page, window) = try await openWindow(writing)
    defer { window.close() }
    func js(_ text: String) async throws -> Any? { try await page.view.evaluateJavaScript(text) }
    let length = marker.count

    // An input and a text area; at the start, in the middle, at the end, and in place of a selection.
    let fields = try await page.form().fields
    for (name, field) in [("n", fields[0]), ("1-field-text", fields[2])] {
        if name == "n" { _ = try await js("box('n').maxLength = 100") }
        for (start, end) in [(0, 0), (3, 3), (6, 6), (2, 5), (0, 6)] {
            _ = try await js("at('\(name)', 'abcdef', \(start), \(end)); window.typed = 0")
            #expect(try await page.lastBox()?.id == field.id)
            let after = try await page.insert(marker, in: "t1")
            let wanted = "abcdef".prefix(start) + marker + "abcdef".dropFirst(end)
            #expect(after.id == field.id && after.value == wanted)
            #expect(try await js("state('\(name)')") as? String == "\(wanted)|\(start + length)|\(start + length)")
            #expect(try await js("window.typed") as? Int == 1)   // the page was told, once
        }
    }

    // Lines, quotes and joined letters around it stay as they are.
    let odd = "one\n\"two\" e\u{301} 👩🏿‍🎤\n"
    _ = try await page.view.callAsyncJavaScript("at('1-field-text', text, 4)", arguments: ["text": odd], in: nil, contentWorld: .page)
    #expect(try await page.insert(marker, in: "t1").value.utf8.elementsEqual("one\n\(marker)\"two\" e\u{301} 👩🏿‍🎤\n".utf8))

    // Two clicks, the second before the first is done.
    _ = try await js("at('1-field-text', 'ab', 1)")
    async let first = page.insert("{{x}}", in: "t1")
    async let second = page.insert("{{y}}", in: "t1")
    _ = try await (first, second)
    #expect(try await js("state('1-field-text')") as? String == "a{{x}}{{y}}b|11|11")

    // Undo takes back the marker and nothing else.
    _ = try await js("at('1-field-text', 'ab', 1); document.execCommand('insertText', false, 'typed ')")
    try await page.insert(marker, in: "t1")
    _ = try await js("document.execCommand('undo')")
    #expect(try await js("box('1-field-text').value") as? String == "atyped b")

    // An email box does not tell where its cursor is, but it has one.
    _ = try await js("box('1-field-mail').value = 'ab'; box('1-field-mail').focus(); box('1-field-mail').select()")
    #expect(try await page.insert("{{someone.email}}", in: "t1").value == "{{someone.email}}")
    #expect(try await page.insert("{{b}}", in: "t1").value == "{{someone.email}}{{b}}")
    #expect(try await js("window.sent === undefined") as? Bool == true)
}

/// A button of the app takes the keyboard from the page, and the page may be on another screen by then.
@MainActor @Test func theCursorIsKeptWithoutTheKeyboard() async throws {
    let (page, window) = try await openWindow(writing)
    defer { window.close() }
    func js(_ text: String) async throws -> Any? { try await page.view.evaluateJavaScript(text) }
    window.makeFirstResponder(page.view)
    _ = try await js("at('1-field-text', 'abcdef', 2, 4)")
    window.makeFirstResponder(nil)
    #expect(try await js("getSelection().rangeCount") as? Int == 0)   // the browser itself has dropped it
    #expect(try await page.insert("{{x}}", in: "t1").value == "ab{{x}}ef")
    #expect(try await page.insert("{{y}}", in: "t1").value == "ab{{x}}{{y}}ef")
    // Changed by the app's own filling meanwhile, so the old place means nothing.
    _ = try await js("at('n', 'abcdef', 2, 4)")
    window.makeFirstResponder(page.view)
    window.makeFirstResponder(nil)
    let field = try await page.form().fields[0]
    _ = try await page.fill([(field, "new text")], in: "t1")
    #expect(try await page.insert("{{x}}", in: "t1").value == "new text{{x}}")
    // An email box does not give its place, so there it is the end.
    window.makeFirstResponder(page.view)
    _ = try await js("box('1-field-mail').value = 'ab'; box('1-field-mail').focus()")
    window.makeFirstResponder(nil)
    #expect(try await page.insert("{{x}}", in: "t1").value == "ab{{x}}")
    // The page itself moved the focus away.
    _ = try await js("at('1-field-text', 'abcdef', 2, 4)")
    _ = try await js("document.activeElement.blur()")
    #expect(try await page.insert("{{x}}", in: "t1").value == "ab{{x}}ef")
    _ = try await js("at('1-field-text', 'abcdef', 2, 4)")
    window.contentView = NSView()
    #expect(try await page.insert("{{x}}", in: "t1").value == "ab{{x}}ef")
    #expect(try await page.insert("{{y}}", in: "t1").value == "ab{{x}}{{y}}ef")
}

@MainActor @Test func aBoxDrawnAnewKeepsItsCursor() async throws {
    let (page, window) = try await openWindow(writing)
    defer { window.close() }
    func js(_ text: String) async throws -> Any? { try await page.view.evaluateJavaScript(text) }
    // Draws the surface again from nothing, with the text it had or another.
    let redraw = "(text) => { const old = document.getElementById('second'), v = text ?? box('1-field-text').value, copy = old.cloneNode(true); old.replaceWith(copy); box('1-field-text').value = v; }"
    _ = try await js("window.redraw = \(redraw); at('1-field-text', 'abcdef', 2, 4)")
    let id = try await page.lastBox()?.id
    _ = try await js("redraw()")
    #expect(try await page.lastBox()?.id == id)
    #expect(try await page.insert("{{x}}", in: "t1").value == "ab{{x}}ef")
    // With other text the old place means nothing, so nothing is replaced.
    _ = try await js("at('1-field-text', 'abcdef', 2, 4); redraw('something else')")
    #expect(try await page.insert("{{x}}", in: "t1").value == "something else{{x}}")

    // A page that draws the box again at every change.
    _ = try await js("document.addEventListener('input', () => redraw()); at('1-field-text', 'ab', 1)")
    #expect(try await page.insert("{{x}}", in: "t1").value == "a{{x}}b")
    #expect(try await page.insert("{{y}}", in: "t1").value == "a{{x}}{{y}}b")
}

@MainActor @Test func textIsRefusedWhereItCannotGo() async throws {
    let (page, window) = try await openWindow(writing)
    defer { window.close() }
    func js(_ text: String) async throws -> Any? { try await page.view.evaluateJavaScript(text) }
    func refused() async -> String { await problem { try await page.insert(marker, in: "t1") } ?? "it was put in" }

    // Past the limit nothing goes in, not even a part.
    _ = try await js("at('n', 'abcdef', 6)")
    #expect(await refused() == "First name holds at most 20 characters, so this does not fit. Nothing was changed.")
    #expect(try await js("box('n').value") as? String == "abcdef")
    #expect(await problem { try await page.insert("a\nb", in: "t1") }?.contains("a single line") == true)
    #expect(await problem { try await page.insert("x", in: "t2") }?.contains("another scenario") == true)

    _ = try await js("box('1-field-count').focus()")
    #expect(await refused() == "count takes only a number, so text cannot be put in it.")

    // Real clicks, because that is what counts for these.
    for (y, words, kind) in [(15.0, "public is a tick box", "check"), (55.0, "role is a menu", "choice")] {
        page.send(.leftMouseDown, at: .init(x: 100, y: y))
        page.send(.leftMouseUp, at: .init(x: 100, y: y))
        for _ in 0..<40 where try await page.lastBox()?.kind != kind { try await Task.sleep(for: .milliseconds(50)) }
        #expect(try await page.lastBox()?.kind == kind)
        #expect(await refused().hasPrefix(words))
    }

    for other in ["search", "rich"] {
        _ = try await js("at('n', 'a', 1); document.getElementById('\(other)').focus()")
        #expect(try await page.lastBox() == nil)
        #expect(await refused().contains("not one the app can write in"))
    }
    #expect(try await js("document.getElementById('rich').textContent") as? String == "rich")

    _ = try await js("at('1-field-text', 'a', 1); document.getElementById('second').style.display = 'none'")
    #expect(await refused().hasPrefix("text is folded away on the page."))
    _ = try await js("document.getElementById('second').style.display = ''; box('1-field-text').readOnly = true")
    #expect(await refused().contains("cannot be changed now"))
    _ = try await js("document.getElementById('second').remove()")
    #expect(try await page.lastBox() == nil)
    #expect(await refused().hasPrefix("text is no longer on the page"))

    _ = try await js("at('n', 'a', 1); document.querySelector('[data-behavior-id=t2]').click()")
    #expect(try await page.lastBox() == nil)
    #expect(await problem { try await page.insert("x", in: "t2") }?.hasPrefix("The page shows another scenario now.") == true)
    // The page keeps the same box for the other scenario; a click in it counts for that one, though it never lost the keyboard.
    _ = try await js("box('n').style.cssText = 'position:fixed;top:80px;left:0;width:200px;height:30px'")
    page.send(.leftMouseDown, at: .init(x: 100, y: 95))
    page.send(.leftMouseUp, at: .init(x: 100, y: 95))
    for _ in 0..<40 where try await page.lastBox() == nil { try await Task.sleep(for: .milliseconds(50)) }
    #expect(try await page.insert("x", in: "t2").value == "ax")

    // A page that puts its own text back is not overruled, and you are told.
    _ = try await js("box('n').addEventListener('input', () => { box('n').value = 'a' })")
    #expect(await problem { try await page.insert("x", in: "t2") } == "The page changed what was put in First name. Check it there.")
    #expect(try await js("box('n').value === 'a' && window.sent === undefined") as? Bool == true)
}

/// Text you wrote in the app must not lose its marker to an old box, just because you clicked somewhere on the page.
@MainActor @Test func aClickBesideTheBoxesIsNotUsingOne() async throws {
    let (page, window) = try await openWindow(writing)
    defer { window.close() }
    _ = try await page.view.evaluateJavaScript("box('n').style.cssText = 'position:fixed;top:80px;left:0;width:200px;height:30px'")
    func click(_ y: Double) async throws {
        window.makeFirstResponder(page.view)
        page.send(.leftMouseDown, at: .init(x: 100, y: y))
        page.send(.leftMouseUp, at: .init(x: 100, y: y))
        try await Task.sleep(for: .milliseconds(300))
    }
    try await click(95)
    let id = try await page.form().fields[0].id
    #expect(try await page.lastBox()?.id == id)
    window.makeFirstResponder(nil)   // a box of the app has the keyboard now
    let since = Date.now
    try await click(560)
    #expect(try await page.lastBox(after: since) == nil)
    #expect(try await page.lastBox()?.id == id)
    try await click(95)
    #expect(try await page.lastBox(after: since)?.id == id)
}
