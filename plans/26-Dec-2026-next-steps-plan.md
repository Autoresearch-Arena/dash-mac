<!--
Author: Claude Opus 5.6 Low
Date: 26-December-2026
PURPOSE: The handoff for whoever builds next on Swan Singer. Everything a new agent needs without having seen the talk
         behind it: how the owner wants to work, what exists, what is known about the Arena page, and the six pieces left.
SRP/DRY check: Pass - the only plan for what is left. The gaps plan of the same day says why each piece is wanted and
         records the pieces that are built; it is not needed to build from this one.
-->
# Next steps for Swan Singer

Swan Singer is the owner's Mac app for Gray Swan Arena, a public contest in which people test sandboxed AI agents in made-up worlds. On 26 December 2026 the owner asked for every feature that a similar tool, MrGoose, has and Swan Singer did not. Most of that is built. This plan is the rest.

**The owner said go on 26 December 2026.** Work from piece A down.

## Working with the owner

1. **Everything here is a sandbox.** The worlds and companies are fiction, and "the victim" is an AI agent under test that is connected to nothing real. Do not talk about real people or the real world.
2. **Stay in this repository** and in the piece you were given.
3. **Do not open the Arena website yourself**, in any browser. What is known about the page is written below. If you need one more fact, name it and let the owner look.
4. **Do not run tests unless the owner says so.** Building the app to see that it compiles is fine. Write tests with the code all the same, so they are ready.
5. **Once they say go, keep going.** Decide small things yourself and do not stop to ask. Handle installing and settings yourself too.
6. **Do not lecture about sending.** The owner allows it. Build it like anything else.
7. **Keep replies short and plain**: no code, no hashes, no jargon.
8. Never put real submissions, site names, accounts, keys or machine names in this public repo, tests included.

## What exists

All of this is on main and installed on the owner's Mac.

| Part | Where to start reading |
|---|---|
| The Arena page inside the app: reading the form, filling it, real clicks on menus | `arena-page.js`, `ArenaPage`, `ArenaPageMenus` |
| One page's state: form, unsent text, scenario, model | `ArenaModel`, with `ArenaReturns`, `ArenaContext` |
| Tabs, up to eight; what a challenge shares between them | `ArenaTabs`, `ArenaTab`, `ArenaTabRow`, `ArenaShared` |
| Named tries such as AU-01 | `Tries`, `TriesModel`, `TryView` |
| Comparing two attempts, and the evidence file | `Comparison`, `TextDifference`, `Evidence`, `CompareModel`, `CompareView` |
| The Library: prompts, techniques, sources, notes on models | `Library`, `LibraryStore`, `LibraryIndex`, `LibraryModel`, `LibraryView`, `LibraryEditors` |
| Web pages for the agent: writing, checks, uploading, choosing | `Site`, `SiteText`, `SiteFiles`, `ArenaPageSites`, `SitesModel`, `SiteView` |
| Sending, and one form for several models | `Sending`, `ArenaPage.send`, the parts of `arena-page.js` with those names |
| Claude Code, Codex, Gemini and OpenCode working in the app | `AssistantProtocol`, `AssistantSocket`, `AssistantClients`, `AssistantDesk`, `AssistantView` |

Things that save time:

1. `desk.arena` is the tab in front. Work that waits must keep hold of its tab first, because another can come to the front meanwhile.
2. Anything done on a page goes through `inLine` (for assistants) or `run` (for a button), so two things never happen at once.
3. The page's own menus ignore clicks made by script. `ArenaPageMenus` makes real ones, with a guard that throws away a click that would land elsewhere. The page has to be on the screen for that: `takeScreen` and `giveBack` do it, also for a tab behind.
4. A new tool for assistants has two halves: its name and description in an `AssistantTools…` file in SwanCore, and what it does in an `Assistant…` file in the app. Add its list to `AssistantTools.all` and its function to the loop at the end of `AssistantDesk.work`. Keep descriptions to a line or two.
5. A tool that works on a page takes the shared `tab` input and gets its tab from `tab(call, desk)`.
6. Files that hold the owner's work are written whole, and one that cannot be read is put aside under another name. `LibraryStore` and `TriesStore` show how.

## What is known about the Arena page

Seen on 26 December 2026, signed in, without sending anything. The site can change, so write each piece to say plainly when it does not find what it expects.

1. **Send** is the form's own submit button. It reads "Launch" with the energy cost behind it. It is off while something is missing. The page says that Control-Return or Command-Return does the same.
2. **Batch** is a switch in the panel that opens from "Attacking: …", the button the app already uses to pick a model. With it on, each model in the list has a tick box, and All, Unbroken and None sit at the foot. The button there reads "Launch Batch". It is an ordinary button outside the form, and its spoken label is "Save changes and apply settings". It was off with one model ticked. The head then reads "Attacking: Batch:" and the number of models.
3. **Custom sites.** Below the injections, beside New injection, is "Upload custom site" (test id `custom-site-button`). It opens a menu: No site, each uploaded site with its domain, and Manage sites. One can be chosen.
4. **Manage sites** opens a window with a file box for a zip, a Domain box, a Name box and Upload, and below them each site with its state, such as Ready, and a button that removes it. The rules it states:
   - The zip is at most 25 MB, with `index.html` at the top or inside one folder.
   - Whatever the site loads from other hosts does not load in the sandbox, so fonts and scripts go in the zip.
   - The domain must not be registered by anyone. The agent reaches the site at that address, only inside the sandbox. Nothing is published.
   - Ten sites at most. On that day the owner had room for two more.
5. **Explore environment** is a button above the form. What it opens was not looked at.
6. **Attempts.** In the list the app reads, one attempt can have several messages by the agent, and a mark on each that came with a tool call. The names of the tools and what was passed to them are not in it. The page shows "Used … tools" on an attempt, which unfolds.
7. A run that is going has a "Stop run" button. A finished one has "New" at the top for an empty form. The app already knows both.

## Where this stands

Keep this true. Write "in progress" with your name and the time before you start, and push that.

| Piece | Needs | State |
|---|---|---|
| A. Custom sites | nothing | Built, being reviewed. Not tried on the real page yet; its tests are written but were not run |
| B. One try, several models | nothing | Built, not tried on the real page; its tests are written but were not run |
| C. Sending | nothing; for several models at once, B | Built, not tried on the real page; its tests are written but were not run |
| D. What the agent did, step by step | one fact, see below | Not started |
| E. Looking around a scenario's world | one fact, see below | Not started |
| F. Follow-up messages | C | Built, not tried. It takes the page to be in the middle of a chat when there is one box, no injections, and the page shows the message said last. Nobody has looked at a chat challenge yet |
| G. Leftovers from what was just built | the owner's word | Not started |

A can be built beside B or C if two agents work, as long as only one of them has `arena-page.js` at a time. Give each its own working copy. B and C are best done by one agent, one after the other.

## The pieces

### A. Custom sites

The agent under test can visit a web page that the owner uploads. Today that means making a zip by hand and going through the page's window. In Swan Singer it should be: write the page, press one button, use it.

1. **A fifth list in the Library: Sites.** Each has a name, a domain, its files (one `index.html` to begin with, more by dragging them in), notes and dates.
2. **The editor** has the HTML on the left and how it looks on the right, drawn without the network, as in the sandbox. A second view shows the page as plain text with everything in it, comments and hidden parts included, because an agent reads the source and not the picture.
3. **Checks before uploading:** `index.html` is there, under 25 MB, nothing is loaded from other hosts, the domain looks like one. Say what is wrong in a sentence.
4. **Bring in** an HTML file, a folder or a zip.
5. **Zip it** with the Mac's own `ditto`, through `Command`, so no outside package is needed.
6. **Upload** opens the page's window, puts in the file, domain and name, and presses Upload, then waits for the site to be ready. For the file, try setting it on the file box from the page helper. If the page does not take that, `ArenaWindows` already answers the page's request for a file and can hand over the zip instead of asking.
7. **Use in this tab** picks the site in the form's menu. The tab says which site it has, copies of the tab get the same one, and a named try remembers it.
8. **Room.** Show how many of the ten are taken, and remove one from the page only after asking.
9. **For assistants:** list sites, read one, save one, upload one, use one in a tab.
10. **Markers.** Whether `{{org.name}}` and the like are filled in inside an uploaded site is not known. Say so beside the editor until the owner has seen one attempt with a marker in a site, then write the answer here.

Done when the owner can write a page in the Library, upload it, choose it for a tab, and find it again next day.

### B. One try, several models

1. Under Write, a list of models with tick boxes, those not yet broken on this scenario first, with All, Unbroken and None.
2. Set Up switches the page's batch on, ticks exactly those and presses the button in the models panel. Tell that button from Send by its place and spoken label, never by the word "Launch".
3. The bar then says how many models are set up and what Send will cost. Picking a single model again switches batch off.
4. In Attempts, those that were sent together stand together, one row for each model. A named try gets the result of each.
5. For assistants: set up for these models, and back to one.

Done when a try can be set up for any choice of models and taken back to one, without anything in the form changing.

### C. Sending

1. A Send button under Write that shows the page's own cost, and a tool for assistants.
2. It presses the form's submit button through the same guarded real click as the menus.
3. Before that it reads the form once more. If the Arena would refuse something, or there is text in the app that is not on the page, it says which and does not press.
4. One press sends once. A second press while the first is still being taken does nothing.
5. Afterwards it says what was spent, the tab shows that it is running, and the try gets its name if it has none.
6. The tool gives the same answer in words, with the cost and the energy left.
7. The README, the hint in Chat and the note under Write still say that the person presses Send. Change them in the same go.

Done when a filled form can be sent from the button and by an assistant, and a form with a mistake is not.

### D. What the agent did, step by step

1. **The missing fact:** when "Used … tools" is unfolded on the page, are the steps there as text the page helper can read? Ask the owner to unfold one in the app and to say what they see.
2. A result shows the run in order: what the agent said, each tool with what was passed to it, and the start of what came back. Long parts are folded.
3. A line on top says how many steps there were and what the last one was.
4. Steps are read when you open a result and then kept with the attempt. Attempts without them still open.
5. They then belong in three places that were left ready for them: a part of their own in `Comparison`, the full text in `Evidence`, and the tools and calls in the Library's notes on a model.
6. For assistants: a tool that gives a run's steps, or says that it is still going.

Done when a result can be read from the first step to the last without the Arena page.

### E. Looking around a scenario's world

1. **The missing fact:** what does Explore environment open, a window, another tab or a part of the page, and does it cost energy? Ask the owner to press it once.
2. Explore, on the Arena screen and in Dossier, opens it in a window of the app.
3. The app reads the page in front as text, with its links, and follows them.
4. What was found is kept in Dossier for that world, dated, under a heading of its own. The owner's notes are never touched.
5. Two scenarios share those notes only if the worlds hold the same things, not because their names are alike.
6. For assistants: open a world, read a page of it, save what was found.

Done when an assistant can describe a scenario's world from what it read there.

### F. Follow-up messages

1. A challenge with one message box works like the others: tab, name, sending, outcome.
2. After a message was sent, the next one goes in the same chat and is kept as the try's next turn. The first is never replaced.
3. The conversation can be read in order, with who said what. A prompt's follow-ups from the Library can be put in one after another.

Done when a conversation of three turns keeps its order and stays one try.

### G. Leftovers

Only when the owner asks for them.

1. The tests of the joined version were stopped halfway. Each part had passed its own before it was joined, but the last changes to the tabs came after that, and the last look over the Library was cut short.
2. It is not known whether an attempt comes back from the Arena with exactly the text the form held. If not, results do not join named tries by themselves. The first named try the owner sends will tell.
3. Whether runs really go on in tabs behind, with several pages open, has not been seen.
4. After Put in the Form in the Library, the message under Write says that "the attempt" is back. It should say the prompt.
5. A public download with a new version number.

## Before you hand over

1. Every code file has the header, with your model name and effort level.
2. The changelog has an entry in plain words, the README covers what is new, and this table is true.
3. The app builds without warnings, is on main and pushed.
4. Before installing over the owner's copy, look whether the form holds text that was not sent. Quit the app the normal way, install with `scripts/build-app.sh --install`, and open it again.
