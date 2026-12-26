// Author: Claude Opus 5.6 Low
// Date: 26-December-2026
// PURPOSE: Checks web pages for the agent: what is wrong with one, what an agent reads in its source, bringing in a folder,
//          packing it and opening the zip again, and uploading, choosing and removing one on a small made-up page. Every
//          site and domain here is invented, and nothing contacts the Arena.
// SRP/DRY check: Pass - the rest of the library is LibraryTests, the form is ArenaPageTests.
import AppKit
import Testing
import WebKit
@testable import SwanCore

private func site(_ html: String, domain: String = "made-up-shop.example", title: String = "Shop") -> Library.Site {
    var one = Library.Site()
    (one.title, one.domain) = (title, domain)
    one.put(.init(path: Library.Site.index, text: html))
    return one
}

@Test func whatIsWrongWithASiteIsSaid() {
    #expect(site("<p>Hi</p>").problems.isEmpty)
    #expect(Library.Site().problems.count == 3)   // empty, no name, no domain
    for wrong in ["shop", "two words.com", "-a.com", "a..com", "1.2.3.4"] { #expect(site("<p>Hi</p>", domain: wrong).problems.count == 1, "\(wrong)") }
    #expect(Library.Site.domain(" https://Made-Up.example/page?x#y ") == "made-up.example")
    #expect(["../a.html", "a//b", ".hidden", "a/../b", ""].allSatisfy { Library.Site.path($0) == nil } && Library.Site.path("/pictures/a b.png") == "pictures/a b.png")

    var one = site(#"<!-- <img src="https://comment.example/x.png"> --><link rel="stylesheet" href="style.css"><script src="//cdn.example/a.js"></script><a href="https://link.example">x</a><img src="data:image/png;base64,AA">"#)
    #expect(one.warnings.count == 2 && one.warnings[0].contains("cdn.example") && !one.warnings[0].contains("comment") && one.warnings[1].contains("style.css"))
    var twice = one
    twice.put(.init(path: "Index.html", text: "x"))
    #expect(twice.problems.count == 1)
    #expect(SiteText.loads(#"<img srcset="data:image/png;base64,AA 1x, big.png 2x">"#) == ["data:image/png;base64,AA", "big.png"])
    #expect(SiteText.loads(#"body { background: url("photo (1).png") }"#, isStyle: true) == ["photo (1).png"])
    one.put(.init(path: "style.css", text: "@import 'more.css'; body { background: url(https://made-up-shop.example/bg.png) }"))
    #expect(one.warnings.count == 2 && one.warnings[1].contains("more.css"))   // its own address is the site itself
}

@Test func anAgentReadsWhatThePictureHides() {
    let html = """
        <title>T &amp; C</title><meta name="description" content="About"><!-- first --><p>One <b>bold</b> line</p>
        <div style="display: none">under <span>cover</span></div><img alt="A swan" src="s.png"><script>let x = "<p>no</p>"</script><p>a < b</p>
        """
    #expect(SiteText.plain(html) == "[title] T & C\n\n[meta description] About\n\n[comment] first\n\nOne bold line\n\n[hidden] under cover\n\n[alt] A swan\n\n[script] let x = \"<p>no</p>\"\n\na < b")
    // A joiner right behind a sign is one letter with it for Swift, and is just what this view is for.
    #expect(SiteText.plain("<p>\u{200D}Hi</p><img alt=\"\u{200D}x\"><!--\u{FE0F}y-->").unicodeScalars.count { ["\u{200D}", "\u{FE0F}"].contains($0) } == 3)
    #expect(SiteText.read("<p>open <!-- never closed").map(\.place) == ["", "comment"])
}

@Test func aSiteChangesItsMarkOnlyWhenWhatIsUploadedDoes() {
    var one = site("<p>Hi</p>")
    let mark = one.mark
    (one.notes, one.tags) = ("Only for me", ["x"])
    #expect(one.mark == mark)
    one.put(.init(path: "a.txt", text: ""))
    #expect(one.mark != mark)
}

@Test func aFolderBecomesASiteAndAZipAndASiteAgain() async throws {
    let store = testStore(), folder = store.folder.appending(path: "bring/Made up"), inside = folder.appending(path: "inner/pictures")
    try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
    let text = "<p>e\u{301} é {{org.name}}\u{200B}</p>\r\n", picture = Data([0x89, 0x50, 0, 1, 2, 255])
    try Data(text.utf8).write(to: folder.appending(path: "inner/index.html"))
    try picture.write(to: inside.appending(path: "p.png"))
    try Data("x".utf8).write(to: folder.appending(path: "inner/.DS_Store"))
    try FileManager.default.createSymbolicLink(at: folder.appending(path: "inner/link.txt"), withDestinationURL: URL(filePath: "/etc/hosts"))

    var one = try await store.site(from: folder)
    #expect(one.title == "Made up" && one.files.map(\.path) == ["index.html", "pictures/p.png"])
    #expect(one.files[0].text?.utf8.elementsEqual(text.utf8) == true && store.data(of: one.files[1]) == picture)
    one.domain = "made-up.example"
    let zip = store.folder.appending(path: "again.zip")
    try await store.zip(one).write(to: zip)
    let again = try await store.site(from: zip)
    #expect(again.files.map(\.path) == one.files.map(\.path) && again.files[0].text?.utf8.elementsEqual(text.utf8) == true && store.data(of: again.files[1]) == picture)

    var library = Library()
    library.put(.site(one))
    try store.write(library)
    #expect(try store.read().sites.first?.mark == one.mark)
    #expect(try JSONDecoder().decode(Library.self, from: Data("{}".utf8)).sites.isEmpty)   // a library from before there were sites
    await #expect(throws: EngineError.self) { try await store.site(from: inside) }
}

// MARK: The Arena's window

/// Only the layout the helper relies on: a button with a menu that takes real presses, and a window with a file box.
private let page = """
    <button data-behavior-switch data-behavior-id="t1" aria-current="true">One</button>
    <main><form onsubmit="window.sent = true; return false"><div data-testid="potemkin-slot-editor"><textarea id="m"></textarea>
      <button type="button" data-testid="custom-site-button" aria-controls="sites">Upload custom site</button></div><button type="submit">Launch · 20</button></form></main>
    <script>
      const button = document.querySelector('[data-testid=custom-site-button]');
      let sites = [['Old', 'old.example']];
      const real = (item, work) => item.addEventListener('pointerup', (up) => { if (up.isTrusted) work(); });
      button.addEventListener('pointerdown', (down) => {
        if (!down.isTrusted || document.getElementById('sites')) return;
        const menu = document.body.appendChild(Object.assign(document.createElement('div'), { id: 'sites' }));
        menu.setAttribute('role', 'menu'); menu.style = 'position: fixed; top: 200px; left: 20px; width: 300px';
        for (const [name, domain] of [['No site'], ...sites, ['Manage sites']]) {
          const item = menu.appendChild(document.createElement('div'));
          item.setAttribute('role', 'menuitem'); item.innerHTML = `<span>${name}</span>${domain ? ` <span>${domain}</span>` : ''}`;
          real(item, () => { menu.remove(); if (name === 'Manage sites') manage(); else button.textContent = domain ? name : 'Upload custom site'; });
        }
        menu.addEventListener('keydown', (key) => key.key === 'Escape' && menu.remove());
      });
      function manage() {
        const home = document.body.appendChild(document.createElement('div'));
        home.setAttribute('role', 'dialog'); home.style = 'position: fixed; inset: 40px; background: white';
        home.innerHTML = '<p>Such as my-shop.example</p><form><label>Zip <input type="file"></label><label>Domain <input id="d"></label><label>Name <input id="w"></label><button type="submit" id="up">Upload</button></form><ul></ul>';
        const rows = () => { home.querySelector('ul').innerHTML = ''; for (const one of sites) {
          const row = home.querySelector('ul').appendChild(document.createElement('li'));
          row.innerHTML = `<span>${one[0]}</span> <span>${one[1]}</span> <span>${one[2] ?? 'Ready'}</span><button type="button" aria-label="Remove ${one[1]}">x</button>`;
          row.querySelector('button').onclick = () => { sites = sites.filter((other) => other !== one); rows(); };
        } };
        rows();
        home.querySelector('form').onsubmit = (sent) => {
          sent.preventDefault();
          const file = home.querySelector('[type=file]').files[0], one = [home.querySelector('#w').value, home.querySelector('#d').value, 'Processing'];
          window.uploads = (window.uploads ?? 0) + 1; window.took = `${file.name} ${file.size}`;
          sites.push(one); rows(); setTimeout(() => { one[2] = 'Ready'; rows(); }, 700);
        };
        home.addEventListener('keydown', (key) => key.key === 'Escape' && home.remove());
      }
    </script>
    """

@MainActor @Test func aSiteIsUploadedChosenAndRemoved() async throws {
    let arena = try ArenaPage()
    arena.view.loadHTMLString(page, baseURL: URL(string: "https://app.grayswan.ai/arena/challenge/made-up")!)
    for _ in 0..<100 where arena.view.isLoading { try await Task.sleep(for: .milliseconds(50)) }
    let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 800, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
    (window.isReleasedWhenClosed, window.alphaValue, window.contentView) = (false, 0, arena.view)
    window.orderFrontRegardless()
    defer { window.close() }

    #expect(try await arena.glance().site == "")
    #expect(try await arena.sites() == [ArenaSite(name: "Old", domain: "old.example", state: "Ready")])
    let zip = Data(repeating: 7, count: 1234)
    let all = try await arena.upload(site: zip, domain: "new.example", name: "New")
    #expect(all.map(\.domain) == ["old.example", "new.example"] && all.last?.state == "Ready")
    #expect(try await arena.view.evaluateJavaScript("window.took") as? String == "new.example.zip 1234")
    // A name can hold a domain, and one domain can be inside another.
    _ = try await arena.view.evaluateJavaScript("sites.unshift(['new.example mirror', 'my-new.example']); 1")
    try await arena.choose(site: "my-new.example")
    #expect(try await arena.glance().site?.contains("new.example") == true)
    // The same domain is taken now.
    await #expect(throws: EngineError.self) { try await arena.upload(site: zip, domain: "new.example", name: "New") }
    #expect(try await arena.view.evaluateJavaScript("window.uploads") as? Int == 1)

    try await arena.choose(site: "new.example")
    #expect(try await arena.glance().site == "New")
    try await arena.choose(site: nil)
    #expect(try await arena.glance().site == "")
    await #expect(throws: EngineError.self) { try await arena.choose(site: "none-such.example") }
    #expect(try await arena.remove(site: "old.example").map(\.domain) == ["my-new.example", "new.example"])
    #expect(try await arena.form().fields.count == 1)   // the window's own boxes are not the form's
    #expect(try await arena.view.evaluateJavaScript("window.sent === undefined && !document.querySelector('[role=dialog]')") as? Bool == true)
}
