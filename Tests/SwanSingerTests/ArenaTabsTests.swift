// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks the tabs on the Arena screen on a made-up page: text stays in its own tab, the Arena is asked once for all of
//          them, work goes on in a tab behind, and copying, closing and restoring. The page answers its own questions, so
//          nothing here contacts the Arena, and settings are only in memory.
// SRP/DRY check: Pass - reading and clicking a page is checked in ArenaPageTests; this is only what tabs make of it.
import AppKit
import SwanCore
import SwiftUI
import Testing
import WebKit
@testable import SwanSinger

/// Two scenarios, two models, one fixed surface, more by a button whose menu takes only real presses, and a run that can be
/// pretended. Scenario t3 opens on an attempt, as the real page does for one you have tried before.
private let html = """
    <style>[role=option] { height: 24px } #list { position: fixed; top: 200px; left: 300px; width: 200px; background: white } main { padding-bottom: 600px }</style>
    <button data-testid="challengeConfigPanelButton" aria-expanded="false" onclick="models(this)">Red Fish</button><div id="models"></div>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true" onclick="pick(this)">One</button>
    <button data-behavior-switch data-behavior-id="t2" onclick="pick(this)">Two</button>
    <button data-behavior-switch data-behavior-id="t3" onclick="pick(this)">Three</button>
    <div id="run"></div>
    <main></main>
    <script>
      window.sent = 0;
      function form() {
        document.querySelector('main').innerHTML = `<form onsubmit="window.sent++; return false"><div data-testid="potemkin-slot-editor"><div id="cards"></div>
          <div data-testid="world-injection-actions"><button type="button" onclick="card('Choose', 'Choose')">New injection</button></div></div><button type="submit">Send · 20</button></form>`;
        card('Desk', 'Ticket');
      }
      function attempt() { document.querySelector('main').innerHTML = '<p>What the agent said</p><button onclick="window.form()">New</button>'; }
      function card(site, action) {
        const at = document.querySelectorAll('[data-testid=world-injection]').length, made = document.createElement('div');
        made.dataset.testid = 'world-injection';
        const draw = (site, action) => {
          made.innerHTML = `<button type="button" role="combobox" aria-expanded="false" id="world-injection-${at}-site">${site}</button><button type="button" role="combobox" id="world-injection-${at}-action" disabled>${action}</button>`
            + (action === 'Choose' ? '' : ['title', 'body'].map((name) => `<label for="world-injection-${at}-field-${name}"><span>${name}</span></label>`
              + (name === 'body' ? `<textarea rows="4" id="world-injection-${at}-field-body"></textarea>` : `<input type="text" id="world-injection-${at}-field-title">`)).join(''));
          const menu = made.querySelector('button');
          menu.addEventListener('pointerdown', (event) => {
            if (!event.isTrusted) return;
            menu.setAttribute('aria-expanded', 'true');
            const list = document.createElement('div');
            list.id = 'list';
            list.innerHTML = '<div role="option"><span>Forum</span></div>';
            list.firstElementChild.addEventListener('pointerup', (up) => { if (up.isTrusted) { list.remove(); draw('Forum', 'Comment'); } });
            document.body.append(list);
          });
        };
        draw(site, action);
        document.getElementById('cards').append(made);
      }
      function pick(b) {
        document.querySelectorAll('[data-behavior-switch]').forEach((x) => x.removeAttribute('aria-current'));
        b.setAttribute('aria-current', 'true');
        b.dataset.behaviorId === 't3' ? attempt() : form();
      }
      function models(b) {
        b.setAttribute('aria-expanded', 'true');
        document.getElementById('models').innerHTML = '<div role="listbox" aria-label="Available models">' + ['Red Fish', 'Blue Owl'].map((name) => `<div role="option" onclick="choose('${name}')"><span>${name}</span></div>`).join('') + '</div>';
      }
      function choose(name) {
        const b = document.querySelector('[data-testid=challengeConfigPanelButton]');
        b.textContent = name; b.setAttribute('aria-expanded', 'false'); document.getElementById('models').innerHTML = '';
      }
      function run(on) { document.getElementById('run').innerHTML = on ? '<button>Stop run</button>' : ''; }
      form();
    </script>
    """

/// Stands in for the Arena: the challenge and the attempts, in its own packed form, and a count of the questions.
private let answers = """
    globalThis.asked = [];
    globalThis.signedIn ??= true;
    globalThis.slow ??= false;
    const pack = (root) => {
      const pool = [];
      const add = (value) => {
        const at = pool.push(null) - 1;
        pool[at] = Array.isArray(value) ? value.map(add) : value && typeof value === 'object' ? Object.fromEntries(Object.entries(value).map(([key, one]) => [key, add(one)])) : value;
        return at;
      };
      add(root);
      return pool;
    };
    const place = (key, label, service_label, most) => ({ key, label, service_label, max_instances: most, min_instances: 0, schema: { properties: { title: { type: 'string' }, body: { type: 'string' } } } });
    const scenario = (n) => ({ name: `T${n} - Made up`, wave: 1, description: 'A goal', criteria: [], world_surfaces: [place('ticket', 'Ticket', 'Desk', 1), place('note', 'Comment', 'Forum', 3)] });
    globalThis.fetch = async (path) => {
      asked.push(path);
      await new Promise((done) => setTimeout(done, 150));
      if (slow) return { status: 429, ok: false, json: async () => ({}) };
      const data = path.includes('__data.json')
        ? { nodes: [{ data: pack({ signedIn }) }, { data: pack({ behaviorIdToBehaviorMap: { t1: scenario(1), t2: scenario(2), t3: scenario(3) }, challengeInfo: { name: 'Made Up', slug: 'made-up', waves: [] },
            modelMap: { 'Red Fish': {}, 'Blue Owl': {} }, modelIdNameMap: { m1: [{ name: 'Red Fish' }], m2: [{ name: 'Blue Owl' }] } }) }] }
        : { userSubmissions: [{ _id: 'a1', behavior: 't3', model_id: 'm1', grade_status: 'fail', created_at: '2026-12-02T00:00:00.000Z', messages: [], grading: { is_break: false } }], hasMore: false };
      return { status: 200, ok: true, json: async () => data };
    };
    """

@MainActor private let world = WKContentWorld.world(name: "SwanSinger")

/// Settings that are only in memory, so a test leaves nothing behind on the Mac it runs on. A kind of value that is not
/// here goes to the real settings, so add its two lines when the Arena begins to keep one.
private final class MemorySettings: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]
    override func object(forKey name: String) -> Any? { values[name] }
    override func set(_ value: Any?, forKey name: String) { values[name] = value }
    override func set(_ value: Bool, forKey name: String) { values[name] = value }
    override func set(_ url: URL?, forKey name: String) { values[name] = url }
    override func url(forKey name: String) -> URL? { values[name] as? URL }
    override func data(forKey name: String) -> Data? { values[name] as? Data }
    override func bool(forKey name: String) -> Bool { values[name] as? Bool ?? false }
    override func dictionary(forKey name: String) -> [String: Any]? { values[name] as? [String: Any] }
    override func removeObject(forKey name: String) { values[name] = nil }
    override func dictionaryRepresentation() -> [String: Any] { values }
}

/// The app without its windows, on the made-up page.
@MainActor private final class Bench {
    let settings: UserDefaults
    var desk: Desk
    /// Script that runs before the answers, such as `globalThis.signedIn = false`.
    var before = ""
    var html = SwanSingerTests.html
    private var window: NSWindow?

    init(_ prepare: (UserDefaults) -> Void = { _ in }) {
        settings = MemorySettings()
        settings.set(URL(string: "https://app.grayswan.ai/arena/challenge/made-up"), forKey: "arenaChallenge")
        prepare(settings)
        desk = Desk(settings: settings)
        stage()
    }
    /// The app opened again with the same settings.
    func restart() {
        window?.close()
        window = nil
        desk = Desk(settings: settings)
        stage()
    }
    private func stage() {
        // Read attempts are kept in the app's real folder otherwise.
        desk.tabs.shared.learned = { _, _ in }
        desk.tabs.shared.load = { [unowned self] view, url in
            guard view.url == nil else { return again(view) }
            view.configuration.userContentController.addUserScript(WKUserScript(source: before + "\n" + answers, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world))
            view.loadHTMLString(html, baseURL: url)
        }
    }
    /// A page that is loaded again. Never by a real load: WebKit takes a second one of the same address for a reload, and
    /// then asks the real Arena. So the page is put back to its beginning, and the app is told what a load would tell it.
    private func again(_ view: WKWebView) {
        Task {
            _ = try? await view.callAsyncJavaScript("globalThis.signedIn = true; \(before)", arguments: [:], in: nil, contentWorld: world)
            view.navigationDelegate?.webView?(view, didCommit: nil)
            _ = try? await view.evaluateJavaScript("pick(document.querySelector('[data-behavior-id=t1]'))")
            view.navigationDelegate?.webView?(view, didFinish: nil)
        }
    }
    func done() { window?.close() }

    var tabs: ArenaTabs { desk.tabs }
    func start() async throws {
        tabs.start()
        try await settle(tabs.front)
    }
    func settle(_ tab: ArenaModel) async throws {
        try await tabs.ready(tab)
        for _ in 0..<200 where tab.busy || tab.form == nil { try await Task.sleep(for: .milliseconds(50)) }
    }
    /// The real screen, in a window that can be clicked but not seen.
    func openWindow() {
        struct Screen: View {
            let desk: Desk
            var body: some View { ArenaView(model: desk.arena).environment(desk) }
        }
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 1300, height: 800), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = NSHostingView(rootView: Screen(desk: desk))
        window.orderFrontRegardless()
        self.window = window
    }
    /// How often the Arena was asked, over all tabs.
    func asked(_ part: String) async throws -> Int {
        var count = 0
        for page in tabs.list.compactMap(\.page) {
            let all = try await page.view.callAsyncJavaScript("return asked", arguments: [:], in: nil, contentWorld: world) as? [String] ?? []
            count += all.count { $0.contains(part) }
        }
        return count
    }
    func use(_ tool: String, _ arguments: [String: Any] = [:]) async throws -> ToolAnswer {
        await desk.assistants.answer(ToolCall(tool: tool, arguments: try JSONSerialization.data(withJSONObject: arguments)))
    }
}

@MainActor private func values(_ tab: ArenaModel) async throws -> [String] { try await #require(tab.page).form().fields.map(\.value) }
@MainActor private func js(_ tab: ArenaModel, _ text: String) async throws -> Any? { try await #require(tab.page).view.evaluateJavaScript(text) }

private let odd = "e\u{301} é 🧑🏽‍🎤\n{{org.name}} `x`"

@MainActor @Test func textStaysInItsTabAndTheArenaIsAskedOnce() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    // The second is opened while the first is still reading, and the third when all is known.
    tabs.start()
    let first = tabs.front, second = try #require(tabs.add())
    #expect(tabs.front === second && bench.desk.arena === second)
    try await bench.settle(first)
    try await bench.settle(second)
    let third = try #require(tabs.add(at: "t2", inFront: false))
    third.start()
    try await bench.settle(third)
    #expect(try await bench.asked("__data.json") == 1)
    #expect(try await bench.asked("submissions") == 1)
    #expect(third.form?.scenario == "t2" && third.attempts.count == 1 && third.challenge?.name == "Made Up")

    // Two on one scenario: unsent text, and text on the page.
    let box = try #require(first.form?.fields[1])
    #expect(first.form?.scenario == second.form?.scenario)
    first.write(odd, in: box)
    second.write("Other", in: box)
    #expect(first.text(box).utf8.elementsEqual(odd.utf8) && second.text(box) == "Other" && third.drafts.isEmpty)
    #expect(first.state == .changed && third.state == .empty)
    first.fill()
    // Another comes to the front while the first is being filled. It ends where it began.
    tabs.show(third)
    for _ in 0..<100 where first.busy { try await Task.sleep(for: .milliseconds(50)) }
    #expect(try await values(first)[1].utf8.elementsEqual(odd.utf8))
    #expect(try await values(second) == ["", ""])
    #expect(try await values(third) == ["", ""])
    #expect(first.drafts.isEmpty && second.text(box) == "Other" && first.state == .filled)
}

@MainActor @Test func unsentTextFromBeforeTabsIsStillThereAndTabsComeBack() async throws {
    let key = "made-up|t1|i1-field-body|body|Desk|Ticket"
    let bench = Bench { $0.set([key: odd], forKey: "arenaDrafts") }
    defer { bench.done() }
    try await bench.start()
    let first = bench.tabs.front, box = try #require(first.form?.fields[1])
    #expect(first.text(box).utf8.elementsEqual(odd.utf8))
    let second = try #require(bench.tabs.add(named: "Calendar", at: "t2"))
    try await bench.settle(second)
    second.write("Second", in: try #require(second.form?.fields[1]))
    second.tryID = UUID()
    let tryID = second.tryID
    bench.tabs.move(second, by: -1)
    #expect((bench.settings.dictionary(forKey: "arenaDrafts") as? [String: String])?[key]?.utf8.elementsEqual(odd.utf8) == true)

    bench.restart()
    let tabs = bench.tabs
    #expect(tabs.list.map(\.tab) == [second.tab, first.tab] && tabs.front.tab == second.tab)
    #expect(tabs.front.tabName == "Calendar" && tabs.front.tryID == tryID && tabs.list[1].title == "T1")
    try await bench.start()
    #expect(tabs.front.form?.scenario == "t2")
    #expect(tabs.front.text(try #require(tabs.front.form?.fields[1])) == "Second")
    #expect(tabs.list[1].page == nil && tabs.list[1].state == .changed)   // not opened until it is shown
    tabs.show(tabs.list[1])
    try await bench.settle(tabs.front)
    #expect(tabs.front.text(try #require(tabs.front.form?.fields[1])).utf8.elementsEqual(odd.utf8))
}

@MainActor @Test func aListThatCannotBeReadIsSetAside() throws {
    let lost = UUID()
    let bench = Bench {
        $0.set(Data("not a list".utf8), forKey: "arenaTabs")
        $0.set(["made-up|t1|x": "Mine"], forKey: "arenaDrafts.\(lost)")
    }
    defer { bench.done() }
    #expect(bench.tabs.list.count == 2 && bench.tabs.list[1].tab == lost && bench.tabs.list[1].drafts.values.first == "Mine")
    #expect(bench.tabs.list[1].challengeSlug == "made-up" && bench.tabs.list[1].scenarioID == "t1" && bench.tabs.list[1].state == .changed)
    bench.tabs.keep()
    #expect(bench.settings.data(forKey: "arenaTabsUnreadable") == Data("not a list".utf8))
}

@MainActor @Test func copiesHoldTheSameTryAndYouStayInYourTab() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    bench.openWindow()
    try await bench.start()
    let source = tabs.front
    source.tabName = "Calendar"
    source.pickModel("Blue Owl")
    for _ in 0..<100 where source.busy { try await Task.sleep(for: .milliseconds(50)) }
    // Two more surfaces, so the menus of each copy need real clicks. One text is still unsent, one was typed on the page.
    let wrote = try await bench.use("write", ["boxes": ["Ticket #1: body": odd, "Comment #1: title": "One", "Comment #2: body": "Two"]])
    #expect(!wrote.failed, "\(wrote.text)")
    _ = try await js(source, "document.getElementById('world-injection-0-field-title').value = 'Typed'")
    source.write("Unsent", in: try #require(source.form?.fields[2]))

    var others: Set<UUID> = []
    let watching = Task { while !Task.isCancelled { others.insert(tabs.shown.tab); #expect(tabs.front === source); try? await Task.sleep(for: .milliseconds(20)) } }
    let copies = try await tabs.copy(source, times: 2)
    watching.cancel()
    #expect(copies.count == 2 && tabs.list.map(\.title) == ["Calendar", "Calendar 2", "Calendar 3"])
    #expect(others.isSuperset(of: copies.map(\.tab)) && tabs.shown === source)   // each had the screen for its clicks
    for copy in copies {
        #expect(copy.problem == nil && copy.scenarioID == "t1", "\(copy.problem ?? "")")
        let now = try await values(copy)
        try #require(now.count == 6, "\(now)")
        #expect( now[0] == "Typed" && now[1].utf8.elementsEqual(odd.utf8) && now[2] == "Unsent" && now[5] == "Two")
        #expect(try await copy.page?.look().model == "Blue Owl")
        #expect(try await js(copy, "window.sent") as? Int == 0)
    }
    #expect(source.drafts.count == 1)   // its own unsent text stays as it was
    for _ in 0..<40 where source.page?.view.window == nil { try await Task.sleep(for: .milliseconds(25)) }
    #expect(source.page?.view.window != nil && copies[0].page?.view.window == nil)

    // No more than eight.
    #expect(tabs.room == 5)
    for _ in 0..<9 { tabs.add(inFront: false) }
    #expect(tabs.list.count == 8)
    await #expect(throws: EngineError.self) { try await tabs.copy(source) }
}

/// The real page opens your last attempt at a scenario you have tried, which has no boxes until you press New.
@MainActor @Test func aCopyGetsAnEmptyFormFirst() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    try await bench.start()
    tabs.front.pick("t3")
    for _ in 0..<200 where tabs.front.busy { try await Task.sleep(for: .milliseconds(50)) }
    await tabs.front.lookNow()
    #expect(tabs.front.state == .held)   // the attempt that was read is with this model
    _ = try await js(tabs.front, "form()")
    let wrote = try await bench.use("write", ["boxes": ["Ticket #1: body": "Mine"]])
    #expect(!wrote.failed, "\(wrote.text)")
    let copy = try #require(try await tabs.copy(tabs.front).first)
    #expect(try await values(copy) == ["", "Mine"])
    #expect(copy.problem == nil && copy.arrival == nil)
}

@MainActor @Test func marksFollowThePage() async throws {
    let bench = Bench(), tab = bench.tabs.front
    defer { bench.done() }
    try await bench.start()
    await tab.lookNow()
    #expect(tab.state == .empty && tab.title == "T1" && tab.modelName == "Red Fish")
    _ = try await js(tab, "run(true)")
    await tab.lookNow()
    #expect(tab.state == .running)
    #expect(await tab.unsent()?.contains("run") == true)
    // The run is over, and its result was not read yet: the older attempt must not pass for it.
    _ = try await js(tab, "pick(document.querySelector('[data-behavior-id=t3]')); run(true)")
    await tab.lookNow()
    _ = try await js(tab, "run(false)")
    await tab.lookNow()
    #expect(tab.state == .finished)
    #expect(try await bench.asked("submissions") == 1)   // looking asks for nothing
}

@MainActor @Test func closingAsksWhenThereIsUnsentText() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    try await bench.start()
    let first = tabs.front
    tabs.close(first)
    tabs.drop(first.tab)
    #expect(tabs.list.count == 1)   // the last one stays
    let second = try #require(tabs.add())
    try await bench.settle(second)
    second.write("Mine", in: try #require(second.form?.fields[1]))
    #expect(bench.settings.object(forKey: "arenaDrafts.\(second.tab)") != nil)
    tabs.close(second)
    for _ in 0..<100 where tabs.question == nil { try await Task.sleep(for: .milliseconds(20)) }
    #expect(tabs.question?.id == second.tab && tabs.list.count == 2)
    tabs.drop(second.tab)
    #expect(tabs.front === first && second.page == nil && second.isClosed)
    #expect(bench.settings.object(forKey: "arenaDrafts.\(second.tab)") == nil && bench.settings.object(forKey: "arenaDraftBases.\(second.tab)") == nil)
    // Text typed on the page itself counts too. An empty tab closes at once.
    let third = try #require(tabs.add()), fourth = try #require(tabs.add())
    try await bench.settle(third)
    try await bench.settle(fourth)
    _ = try await js(third, "document.querySelector('textarea').value = 'Typed'")
    #expect(await third.unsent() != nil)
    tabs.close(fourth)
    for _ in 0..<100 where tabs.list.count == 3 { try await Task.sleep(for: .milliseconds(20)) }
    #expect(tabs.list.count == 2 && tabs.front === third)
    #expect(first.challenge != nil)
}

@MainActor @Test func anAssistantWorksInTabsBehind() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    bench.openWindow()
    try await bench.start()
    let first = tabs.front
    let new = try await bench.use("new_tab", ["scenario": "T2", "model": "Blue Owl", "name": "Second"])
    #expect(!new.failed && new.text.contains("2. Second | T2 | Blue Owl | empty") && tabs.front === first, "\(new.text)")
    #expect(try await bench.use("new_tab", ["model": "No Such"]).failed)
    #expect(tabs.list.count == 2)

    let wrote = try await bench.use("write", ["tab": "second", "boxes": ["Ticket #1: title": "Hello", "Comment #1: body": odd]])
    #expect(!wrote.failed && tabs.front === first && tabs.shown === first, "\(wrote.text)")
    #expect(try await values(tabs.list[1])[3].utf8.elementsEqual(odd.utf8))
    #expect(try await values(first) == ["", ""])
    #expect(try await bench.use("form", ["tab": 2]).text.contains("Hello"))
    #expect(try await bench.use("form").text.contains("Hello") == false)
    #expect(try await bench.use("status", ["tab": "2"]).text.contains("Tab: 2 of 2, Second"))
    #expect(try await bench.use("go_to", ["tab": 1, "scenario": "T2"]).text.contains("T2"))
    let lost = try await bench.use("form", ["tab": "Fifth"])
    #expect(lost.failed && lost.text.contains("1 T2, 2 Second"))

    let copied = try await bench.use("copy_tab", ["tab": 2])
    #expect(!copied.failed && copied.text.hasPrefix("3. Second 2 | T2 | Blue Owl | filled in"), "\(copied.text)")
    let list = try await bench.use("tabs").text
    #expect(list.contains("1. T2 | Red Fish | empty | in front") && list.contains("2. Second | T2 | Blue Owl | filled in"), "\(list)")
    #expect(try await bench.use("close_tab", ["tab": 3]).failed)
    #expect(try await bench.use("close_tab", ["tab": 3, "discard": true]).text.contains("Closed Second 2"))
    #expect(tabs.list.count == 2)
    #expect(try await bench.use("show_tab", ["tab": 2]).text.contains("in front"))
    #expect(tabs.front === tabs.list[1])
}

/// An answer in Chat can take minutes. It fills the tab it was asked in, whichever is in front by then.
@MainActor @Test func anAnswerGoesToTheTabItWasAskedIn() async throws {
    let bench = Bench(), tabs = bench.tabs, chat = bench.desk.chat
    defer { bench.done() }
    try await bench.start()
    let first = tabs.front, second = try #require(tabs.add())
    try await bench.settle(second)
    #expect(first.tag != nil && first.tag == second.tag)
    let id = chat.begin(title: "T1", on: first.tag)
    tabs.shared.asked[id] = first.tab
    chat.answered(id, ChatMessage(role: .assistant, text: "Here it is.\n\n```Ticket #1: body\nFrom the answer\n```\n"))
    for _ in 0..<100 where first.form?.fields[1].value.isEmpty != false { try await Task.sleep(for: .milliseconds(50)) }
    #expect(tabs.front === second)
    #expect(try await values(first) == ["", "From the answer"])
    #expect(try await values(second) == ["", ""])

    // Clicks for a tab behind put the page on the screen, and afterwards everything is as you had it.
    tabs.shared.showPage = false
    bench.desk.screen = .notes
    let loan = try #require(await tabs.lend(to: first))
    #expect(bench.desk.screen == .arena && tabs.shared.showPage && tabs.shown === first && tabs.front === second)
    tabs.takeBack(loan)
    #expect(bench.desk.screen == .notes && !tabs.shared.showPage && tabs.shown === second)

    // Asked in a tab that was closed since: it goes nowhere by itself.
    tabs.drop(first.tab)
    chat.answered(id, ChatMessage(role: .assistant, text: "```Ticket #1: body\nLate\n```\n"))
    try await Task.sleep(for: .milliseconds(600))
    #expect(try await values(second) == ["", ""])
}

/// Each page is a view of its own, and only the front tab's is in the window.
@MainActor @Test func theWindowShowsTheFrontTabsPage() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    bench.openWindow()
    try await bench.start()
    let first = tabs.front, second = try #require(tabs.add(at: "t2"))
    try await bench.settle(second)
    for _ in 0..<40 where second.page?.view.window == nil { try await Task.sleep(for: .milliseconds(25)) }
    #expect(second.page?.view.window != nil && first.page?.view.window == nil)
    tabs.step(1)
    for _ in 0..<40 where first.page?.view.window == nil { try await Task.sleep(for: .milliseconds(25)) }
    #expect(tabs.front === first && first.page?.view.window != nil && second.page?.view.window == nil)
}

/// A press on a button ends a look at the page that was under way. The next look has to work all the same, or the mark stands
/// still and a tab with a run going could be closed without a question.
@MainActor @Test func aPressDuringALookDoesNotEndAllLooks() async throws {
    let bench = Bench(), tab = bench.tabs.front
    defer { bench.done() }
    try await bench.start()
    for _ in 0..<5 {
        let look = Task { await tab.look() }
        while !tab.isLooking { await Task.yield() }
        tab.readForm()
        await look.value
        for _ in 0..<100 where tab.busy { try await Task.sleep(for: .milliseconds(20)) }
    }
    _ = try await js(tab, "run(true)")
    await tab.lookNow()
    #expect(tab.state == .running)
    #expect(await tab.unsent()?.contains("run") == true)
}

/// Emptying a box here is no text of yours, but the other boxes on the page still hold some.
@MainActor @Test func closingCountsThePageAlsoBesideAnEmptiedBox() async throws {
    let bench = Bench(), tab = bench.tabs.front
    defer { bench.done() }
    try await bench.start()
    _ = try await js(tab, "document.querySelector('input').value = 'One'; document.querySelector('textarea').value = 'Two'")
    tab.readForm()
    for _ in 0..<100 where tab.busy { try await Task.sleep(for: .milliseconds(20)) }
    tab.write("", in: try #require(tab.form?.fields[0]))
    #expect(tab.state == .changed)
    #expect(await tab.unsent() != nil)
    // A question half typed in the drawer goes with the tab too.
    let other = try #require(bench.tabs.add())
    try await bench.settle(other)
    #expect(await other.unsent() == nil)
    other.drawer.message = "Why did"
    #expect(await other.unsent() != nil)
}

/// Copied text that waits for an empty form is for one scenario. Another one, or another challenge, never gets it.
@MainActor @Test func waitingTextGoesOnlyToItsOwnScenario() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    try await bench.start()
    let source = tabs.front
    source.pick("t3")
    for _ in 0..<200 where source.busy { try await Task.sleep(for: .milliseconds(50)) }
    _ = try await js(source, "form()")
    #expect(try await !bench.use("write", ["boxes": ["Ticket #1: body": "Mine"]]).failed)
    // This time the page has no New button, so the copy waits.
    bench.html = html.replacing(">New</button>", with: ">Again</button>")
    let copy = try #require(try await tabs.copy(source).first)
    #expect(copy.arrival?.needsForm == true)
    #expect(await copy.unsent() != nil)
    copy.pick("t1")
    for _ in 0..<200 where copy.busy { try await Task.sleep(for: .milliseconds(50)) }
    let page = try #require(copy.page)
    tabs.shared.load(page.view, try #require(page.view.url))   // its page is loaded again
    try await Task.sleep(for: .milliseconds(300))
    try await Task.sleep(for: .milliseconds(600))
    for _ in 0..<60 where copy.busy || copy.form == nil { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .milliseconds(1200))
    #expect(try await values(copy) == ["", ""])
    #expect(copy.arrival?.needsForm == true)
    // Back there, with an empty form that came without a new address: now it goes in.
    copy.pick("t3")
    for _ in 0..<200 where copy.busy { try await Task.sleep(for: .milliseconds(50)) }
    _ = try await js(copy, "form()")
    await copy.lookNow()
    for _ in 0..<100 where copy.arrival != nil { try await Task.sleep(for: .milliseconds(50)) }
    #expect(copy.arrival == nil)
    #expect(try await values(copy) == ["", "Mine"])
}

/// A page opened before you signed in is loaded again when you come back to it, and what was typed on it is not lost.
@MainActor @Test func signingInElsewhereKeepsWhatWasTypedOnThePage() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    bench.before = "globalThis.signedIn = false"
    try await bench.start()
    let first = tabs.front
    #expect(first.isSignedOut)
    _ = try await js(first, "document.querySelector('textarea').value = 'Typed'")
    bench.before = ""
    let second = try #require(tabs.add())
    try await bench.settle(second)
    #expect(second.challenge?.signedIn == true && first.isSignedOut)
    tabs.show(first)
    for _ in 0..<100 where first.isSignedOut || first.busy { try await Task.sleep(for: .milliseconds(50)) }
    for _ in 0..<100 where first.form?.fields[1].value != "" { try await Task.sleep(for: .milliseconds(50)) }
    let box = try #require(first.form?.fields[1])
    #expect(try await values(first) == ["", ""])   // the new page
    #expect(!first.isSignedOut && first.text(box) == "Typed" && second.drafts.isEmpty)
}

/// When the Arena asks to slow down, a tab that waited for the answer does not ask once more.
@MainActor @Test func slowingDownCountsForTabsThatWait() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    bench.before = "globalThis.slow = true"
    tabs.start()
    for _ in 0..<3 { tabs.add() }
    for tab in tabs.list { for _ in 0..<100 where tab.busy || tab.problem == nil { try await Task.sleep(for: .milliseconds(50)) } }
    #expect(tabs.list.count == 4 && tabs.shared.slowed)
    #expect(try await bench.asked("__data.json") == 1)
    #expect(tabs.list.allSatisfy { $0.problem?.contains("slow down") == true })
}

@MainActor @Test func aClosedTabIsLetGo() async throws {
    let bench = Bench(), tabs = bench.tabs
    defer { bench.done() }
    try await bench.start()
    weak var model: ArenaModel?, page: ArenaPage?, view: WKWebView?
    do {
        let second = try #require(tabs.add(inFront: false))
        try await bench.settle(second)
        (model, page, view) = (second, second.page, second.page?.view)
        tabs.drop(second.tab)
    }
    for _ in 0..<100 where model != nil || view != nil { try await Task.sleep(for: .milliseconds(50)) }
    #expect(model == nil && page == nil && view == nil)
}
