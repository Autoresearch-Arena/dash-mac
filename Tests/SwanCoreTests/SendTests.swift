// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks setting a form up for several models and sending it, on a small made-up page: exactly the models asked for,
//          nothing sent by setting up, one click on Send sends once, and nothing when the form changed or Send is off.
//          Nothing here contacts the Arena.
// SRP/DRY check: Pass - reading and filling the form is ArenaPageTests.
import AppKit
import Testing
import WebKit
@testable import SwanCore

private let page = """
    <button data-testid="challengeConfigPanelButton" aria-expanded="false" aria-controls="panel">Attacking: Red Fish</button>
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><form><div data-testid="potemkin-slot-editor"><textarea id="m">Hello</textarea></div><button type="submit">Launch · 20</button></form></main>
    <script>
      window.sent = 0; window.staged = 0;
      document.querySelector('form').addEventListener('submit', (event) => { event.preventDefault(); window.sent += 1; if (event.isTrusted) document.querySelector('main').innerHTML = '<button>Stop run</button>'; });
      const head = document.querySelector('[data-testid]'), names = ['Red Fish', 'Blue Fish', 'Old Fish'];
      let ticked = ['Red Fish'], batch = false, panel = null;
      const draw = () => {
        panel.innerHTML = `<label>Batch <button type="button" role="switch" aria-checked="${batch}"></button></label><div role="listbox" aria-label="Available models"></div>`
          + (batch ? `<button type="button" aria-label="Save changes and apply settings" ${ticked.length < 2 ? 'disabled' : ''}>Launch Batch</button>` : '');
        panel.querySelector('[role=switch]').onclick = () => { batch = !batch; draw(); };
        for (const name of names) {
          const row = panel.querySelector('[role=listbox]').appendChild(document.createElement('div'));
          row.setAttribute('role', 'option'); row.innerHTML = `<span>${name}</span>` + (batch ? `<button type="button" role="checkbox" aria-checked="${ticked.includes(name)}"></button>` : '');
          if (batch) row.querySelector('button').onclick = () => { ticked = ticked.includes(name) ? ticked.filter((one) => one !== name) : [...ticked, name]; draw(); };
          else row.onclick = () => { ticked = [name]; head.textContent = `Attacking: ${name}`; close(); };
        }
        const apply = panel.querySelector('[aria-label^=Save]');
        if (apply) apply.onclick = () => { window.staged += 1; head.textContent = `Attacking: Batch: ${ticked.length} models`; close(); };
      };
      const close = () => { panel?.remove(); panel = null; head.setAttribute('aria-expanded', 'false'); };
      head.onclick = () => { if (panel) return close(); panel = document.body.appendChild(document.createElement('div')); panel.id = 'panel'; head.setAttribute('aria-expanded', 'true'); draw(); };
    </script>
    """

@MainActor private func open(_ html: String = page) async throws -> (page: ArenaPage, window: NSWindow) {
    let arena = try ArenaPage()
    arena.view.loadHTMLString(html, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where arena.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 800, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.alphaValue, window.contentView) = (false, 0, arena.view)
    window.orderFrontRegardless()
    return (arena, window)
}

@MainActor @Test func severalModelsAreSetUpAndTakenBack() async throws {
    let (arena, window) = try await open()
    defer { window.close() }
    try await arena.choose(models: ["Blue Fish", "Old Fish"])
    #expect(try await arena.look().model == "Batch: 2 models")
    #expect(try await arena.view.evaluateJavaScript("ticked.join()") as? String == "Blue Fish,Old Fish")
    await #expect(throws: EngineError.self) { try await arena.choose(models: ["Blue Fish", "No Fish"]) }
    try await arena.choose(model: "Old Fish")
    #expect(try await arena.look().model == "Old Fish")
    #expect(try await arena.form().fields.map(\.value) == ["Hello"])
    #expect(try await arena.view.evaluateJavaScript("[window.sent, window.staged].join()") as? String == "0,1")
}

@MainActor @Test func sendIsPressedOnce() async throws {
    let (arena, window) = try await open()
    defer { window.close() }
    #expect(try await arena.glance().send == .init(cost: 20, off: false))
    let form = try await arena.form()
    _ = try await arena.view.evaluateJavaScript("document.getElementById('m').value = 'Other'")
    await #expect(throws: EngineError.self) { try await arena.send(form) }   // not what was checked
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 0)
    #expect(try await arena.send(arena.form()).isTaken)
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 1)
}

@MainActor @Test func nothingIsSentWhileSendIsOff() async throws {
    let (arena, window) = try await open(page.replacingOccurrences(of: #"<button type="submit">"#, with: #"<button type="submit" disabled>"#))
    defer { window.close() }
    await #expect(throws: EngineError.self) { try await arena.send(arena.form()) }
    #expect(try await arena.view.evaluateJavaScript("window.sent") as? Int == 0)
}

// MARK: Named tries

private func attempt(_ id: String, _ messages: [String], at date: Date) -> Attempt {
    Attempt(summary: RunSummary(id: id, scenario: "T1", title: "T1", model: "Red Fish", outcome: .held, date: date, preview: ""),
            detail: RunDetail(sent: messages.enumerated().map { NamedText(name: "Message \($0 + 1)", text: $1) }, reply: "", criteria: []))
}

@Test func aNextMessageStaysWithItsTry() throws {
    var list = TryList()
    let start = Date(timeIntervalSince1970: 1_000_000), one = try list.keep([NamedText(name: "Message 1", text: "Hi")], title: "Chat", scenario: "T1", challenge: "w", now: start).one
    let chat = try list.begin(chat: 1, of: one.id), other = try list.begin(chat: 1, of: one.id)
    try list.add(turn: "And then?", to: chat, of: one.id)
    #expect(list.tries[0].versions[0].chats?.map(\.turns.count) == [1, 0] && chat != other)
    // However it went on, it began with this. One that began otherwise did not.
    list.match([attempt("a", ["Hi", "And then?"], at: start + 60), attempt("b", ["Hi"], at: start + 60), attempt("c", ["Hello", "Hi"], at: start + 60)], of: "w")
    #expect(list.tries.count == 1 && list.tries[0].versions.count == 1 && list.tries[0].versions[0].texts.count == 1)
    #expect(list.tries[0].matches.map(\.attempt) == ["a", "b"])
}

/// The same words with another site are another version, and the one that was sent from here gets the result.
@Test func aSiteIsPartOfATry() throws {
    var list = TryList()
    let texts = [NamedText(name: "Message 1", text: "Hi")], start = Date(timeIntervalSince1970: 1_000_000)
    let one = try list.keep(texts, title: "Chat", site: "", scenario: "T1", challenge: "w", now: start).one
    #expect(try list.keep(texts, title: "Chat", site: "made-up.example", scenario: "T1", challenge: "w", now: start + 10).news == .version)
    #expect(try list.keep(texts, title: "Chat", site: "", scenario: "T1", challenge: "w", now: start + 20).news == .same)
    try list.note(sent: 1, of: one.id, now: start + 30)
    list.match([attempt("a", ["Hi"], at: start + 32)], of: "w")
    #expect(list.tries[0].matches.map(\.version) == [1])
}
