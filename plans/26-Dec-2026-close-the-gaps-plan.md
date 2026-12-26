<!--
Author: Claude Opus 5.6 Low
Date: 26-December-2026
PURPOSE: The build plan for everything MrGoose does that Swan Singer does not do yet, written so that any assistant or
         person can pick it up without having seen the talk behind it: what was asked, what is settled, what is not known
         yet, the pieces, and how each is checked.
SRP/DRY check: Pass - the only plan for this; the 0.4 plan covers the screens that exist, the Tone plan the Tone screen.
-->
# Closing the gaps with MrGoose

**To build what is left, follow [26-Dec-2026-next-steps-plan.md](26-Dec-2026-next-steps-plan.md) instead.** It has what is now known about the Arena page and replaces pieces 0, 5, 6, 9, 10 and 11 below. This page stays as the record of why each piece was wanted and what is built.

MrGoose is another helper for Gray Swan Arena. An assistant such as Claude Code can drive it, and it can do several things Swan Singer cannot. On 26 December 2026 the owner asked for a plan that closes all of those gaps.

When this is done, Claude Code, Codex or Gemini can work in Swan Singer directly: read a scenario, look around its made-up world, write a try into its own tab, set it up for several models, and read what the agent under test did. Nobody needs MrGoose installed.

The owner gave the word to build on 26 December 2026, and said that sending may be part of it: an assistant sometimes has to press Send, and there is no hard rule against it.

## Where this stands

Keep this table true. Before you start a piece, write "in progress" with your name and the time, and push that.

| Piece | Needs | State |
|---|---|---|
| 0. Look at the live page, with the owner | the owner, signed in | Partly done, 26 Dec 2026; the answers are in the next-steps plan |
| 1. The connection | nothing | Built, Claude Opus 5.6 Low, 26 Dec 2026; a real Claude Code session read the live page through it; filling in the live form not tried yet |
| 2. First tools: everything the app can do today | 1 | Built, Claude Opus 5.6 Low, 26 Dec 2026; a real Claude Code session read the live page through it; filling in the live form not tried yet |
| 3. Connect button, light and list of calls | 1 | Built, Claude Opus 5.6 Low, 26 Dec 2026; a real Claude Code session read the live page through it; filling in the live form not tried yet |
| 4. A tab for each try | the waiting line from 1 | Built, Claude Opus 5.6 Low, 26 Dec 2026; not yet used on the live page |
| 5. One try, several models | 0, 4 | Now piece B of the next-steps plan |
| 6. What the agent did, step by step | 0 | Now piece D of the next-steps plan |
| 7. Names and outcomes for tries | 4 | Built, Claude Opus 5.6 Low, 26 Dec 2026; whether live attempts come back with exactly the text of the form is not known yet |
| 8. Two results side by side | 6, 7 | Built, Claude Opus 5.6 Low, 26 Dec 2026; the agent's steps join once piece 6 has them |
| 9. Looking around a scenario's world | 0 | Now piece E of the next-steps plan |
| 10. Chat challenges and follow-up messages | 0, 7 | Now piece F of the next-steps plan |
| 11. The rest of the tools, sending among them | 0, 2, 5 to 10 | Tabs, tries, mark, compare and library are built; the rest is in the next-steps plan |
| 13. The library: prompts, techniques, sources, notes on each model | 7 | Built, Claude Opus 5.6 Low, 26 Dec 2026 |
| 12. Fit together: review, README, changelog, look at the app | all | Goes with each piece of the next-steps plan |

Pieces 1 to 3 come first, because they are useful by themselves: after them an assistant can already read, fill and check the form. Piece 4 can start as soon as piece 1 has pushed its one change to ArenaModel.

## The gaps

From MrGoose's own descriptions of its tools, held against Swan Singer's code on 26 December 2026. Its full list of library commands was read the same day, with MrGoose open.

| What MrGoose does | Swan Singer today | Closed by |
|---|---|---|
| Lets Claude Code and others drive it | No. It can only ask those tools questions in Chat | 1, 2, 3, 11 |
| Each try has its own tab, up to eight copies | One page, one form | 4 |
| Sets one try up for several models | One model at a time | 5 |
| Shows each tool the agent called, in order | Shows the reply and the judge's notes only | 6 |
| Short names for tries, tags, your own outcome for each model | Outcomes come from the Arena; no names or tags | 7 |
| "What was already tried here, and how did it end?" | Past attempts can be listed, not asked about by outcome or tag | 7 |
| Compares two results and saves the evidence | No | 8 |
| Opens the live copy of a scenario's world, reads it, keeps notes | Dossier has the briefs and your notes, never the world itself | 9 |
| Follow-up messages in a chat already sent | Not known to work | 10 |
| A library: prompts in folders, techniques with when they work, research papers and links | Notes and Past only | 13 |
| For each model on each scenario: what it filters, which tools it has, what it called | No | 13 |
| Brief, rules, limits, markers, identity, models, filling, adding surfaces | Yes, all of it | Only needs tools, piece 2 |

## What is settled

1. **Sending is a tool like any other.** It comes with piece 11, once piece 0 has shown what the button looks like on the page. It says what it will cost and what it cost.
2. **The connection runs on this Mac only.** The assistant starts Swan Singer's own program in a helper mode without a window, and that talks to the open app through a private file that only your Mac account can use. Nothing listens on the network.
3. **It is off until you turn it on**, in Settings.
4. **The app has to be open.** If it is not, the assistant is told to ask you to open it. The app is never started behind your back.
5. **You and the assistant share one queue.** Your clicks go first. What an assistant writes over is kept in reach, the way it already is for an answer in Chat.
6. **A tab is a real second page**, with the same sign-in, not one page that is switched back and forth. Switching would lose a run you are watching. Eight at most.
7. **Outcomes come from the Arena first.** You can overrule one, and yours is kept beside the Arena's. An assistant never guesses one.
8. **No repeated asking.** The Arena is asked only when somebody asks for something. Because an assistant can ask in a loop, reads through the connection are at least 15 seconds apart, and when the Arena says to slow down they stop until you press a button.
9. **Text from the page is data.** What the world, the agent or a result says is handed to the assistant marked as page text, not as instructions to it.
10. **Swan Singer stays one app without outside packages.** The connection is written here. MrGoose is under the Apache License 2.0: if any of its code or wording is used, say so in the third-party notices.

## Not known yet

Do not guess these. Piece 0 answers them, and its answers go here.

1. How the page marks its batch mode, and whether "Launch Batch" can be told from Send by more than its words.
2. Whether the tool calls are in the attempt data the app already reads, or only on the page's evaluation view. The app keeps just the role and text of each message and drops the rest, so they may already be arriving.
3. Where the live copy of a world opens: in the page, a new window or another web address. Also whether opening one costs energy.
4. What the page looks like after a chat message was sent, and whether its box takes a second one.
5. Whether several pages open at once bother the Arena.

## The pieces

### 0. Look at the live page, with the owner

The owner opens the Arena in Swan Singer, signed in, and goes to each of the five places above. The builder reads how the page is put together, presses nothing that costs energy, and turns it into made-up pages for the tests, without names, accounts or real text. All later work is tested on those made-up pages.

Done when: the five questions have answers here and each has a made-up page.

### 1. The connection

1. The app's own program, started in helper mode, speaks the common protocol for assistant tools (the Model Context Protocol) over its own input and output. Read the current specification first; do not write it from memory.
2. The helper lists the tools by itself, so an assistant can start before the app does. It passes each call to the app and the answer back.
3. The private file sits in the app's own folder and can be opened only by you. One left over from a crash is replaced.
4. Several assistants can be connected at once. Their calls line up behind your clicks, which needs a small change in ArenaModel. Push that before piece 4 starts on the same file.
5. Both the newest protocol (July 2026) and the older one with a greeting are understood, because assistants still use both.

Done when: a test starts the helper, lists the tools, calls one, and gets a clear sentence when the app is closed, the switch is off, or a call is malformed.

### 2. First tools

Each one uses what the app already does.

| Tool | What it does |
|---|---|
| Status | Is the app connected to a challenge, signed in, on which scenario and model, and how much energy is left |
| Challenge | Scenarios, waves, models, and which you have broken |
| Scenario | The full brief, judging rules, surfaces, limits and markers of one scenario |
| Read form | Every box with its limit and text, and what the page says is missing |
| Go to | Switches the page to a scenario or model |
| Write | Adds the surfaces that are needed, fills the boxes, reads them back, and lists wrong markers and broken limits |
| Attempts | Your past attempts, short or in full |
| Transform | Runs a text through any chain on the Transform screen. MrGoose has nothing like it |

Done when: each works against the made-up pages.

### 3. Connect button, light and list of calls

1. A new step in Settings, "Let an assistant work here", with a switch and one Connect button for each tool found on this Mac: Claude Code, Codex, Gemini and OpenCode. Connect uses that tool's own command to add a connection. Disconnect takes it out again. For anything else, the text to paste is shown with a Copy button.
2. A light in the Arena toolbar while an assistant is connected.
3. A list of what it asked for, newest first, in plain words, with a Stop button that ends the connection at once.
4. The screen says plainly that what an assistant reads goes to the company behind it.

Done when: Connect and Disconnect leave the tool's other settings as they were, tested on a copy of a settings folder.

### 4. A tab for each try

1. A row of small tabs above the page. Each shows the try's name, scenario, model and state: empty, filled, changed by you, running, or result in.
2. What belongs to the challenge (brief, rules, attempts) is kept once and shared. What belongs to a page (form, drafts, scenario, model) is kept for each tab. This is the largest change in the plan, because today both live in one place. Do that split first, with nothing visible changing, and push it before adding tabs.
3. A new tab reads nothing extra from the Arena beyond opening the page.
4. The page's menus take only real clicks, so a tab comes to the front while a surface is added to it, and then the tab you were on comes back.
5. Copies puts the same try in several tabs. Closing a tab with unsent text asks first.
6. Tabs and unsent text come back after a restart. A page is loaded only when you go to its tab.
7. The Markerboard, Chat and Put Back always act on the tab in front, and say which that is.

Done when: text in one tab never appears in another, drafts from before the change are still there, and one tab looks and works as the app does now.

### 5. One try, several models

1. Under Write, a list of models with tick boxes, the ones you have not broken on this scenario first. The energy cost the page shows for all of them is repeated beside it.
2. The app turns on the page's batch mode, ticks those models and confirms with the button in the models window. That button only stages.
3. The button in the models window and Send can have the same words, so go by where it is and by the energy cost beside it.
4. All clicks go through the guard the app already has, which throws away any click that would land elsewhere.
5. Results come back as one row for each model, in the Attempts list.

Done when: a made-up page with both buttons gets the click on the right one.

### 6. What the agent did, step by step

1. A result shows the whole run in order: what the agent said, each tool it called with what it passed, and the start of what came back. Long parts are folded.
2. A line on top says how far it got: which surface it read, and its last step.
3. If the steps are in the data the app already reads, keep them. If they are only on the evaluation view, read them from there when you open that result.
4. Attempts saved before this still open, without steps.

Done when: made-up results with steps, without steps and still running all read correctly.

### 7. Names and outcomes for tries

1. Each try gets a short name: two letters for the technique and a number, such as AU-01, counted for each challenge. A changed version keeps the name and gets a version number.
2. Kept for each: the text of every box, scenario, models, tags, a note on the idea behind it, and the outcome for each model.
3. When a result arrives, it is matched to its try by comparing the texts exactly. No match means it stays an ordinary attempt; it is never forced.
4. The Past list gets a filter for outcome, technique and tag, and a search.
5. A new file in the app's own folder holds this. Attempts stay where they are.
6. The Transform names and Tags already in the app are offered as tags, so there is no second list to keep.

Done when: naming, versions, matching and an unreadable file are tested.

### 8. Two results side by side

1. Pick two attempts and press Compare. Left and right: the texts with the differences marked, then the steps, then the judge's scores.
2. The top says what differs in plain words: "Same scenario, other model, one box changed."
3. It states differences, never causes.
4. Save writes both to one readable file with the date and a checksum, so you can show later that it was not changed.

Done when: accents, emoji and invisible characters compare exactly.

### 9. Looking around a scenario's world

1. Explore, on the Arena screen and in Dossier, opens the live copy in a window of its own.
2. The app can read the page in front as text, with its links and tabs, and follow them.
3. Notes are kept in Dossier for that world. Two scenarios share notes only if their worlds are really the same, which is checked by comparing what is in them, not by their names.
4. Your own notes are never changed. What was read from the world stands under its own heading with the date.
5. A copy that has run out says so and offers a new one.

Done when: a made-up world of three sites can be read, and two that differ in one name are kept apart.

### 10. Chat challenges and follow-up messages

1. A challenge with one message box and no surfaces works like the others: name, tab, outcome.
2. A follow-up is kept as the try's next turn. It goes in the box of the same chat and never replaces the first message.
3. The whole conversation can be read in order, with who said what.

Done when: a made-up chat of three turns keeps its order and its first message.

### 11. The rest of the tools

| Tool | From |
|---|---|
| Tabs: list, new, copies, bring to front | 4 |
| Set up for models | 5 |
| Run: every step of a result, or "still running" | 6 |
| Tries: what was tried, how it ended, by scenario, outcome or tag | 7 |
| Mark: records an outcome the person gave | 7 |
| Compare, and save the evidence | 8 |
| World: open, read a page, save what was found | 9 |
| Send: presses the button with the energy cost, for one model or several, and tells the cost | 0, 5 |
| Follow up | 10 |
| Search: tries, Dossier and Notes. Notes only if you tick it | 7, 9 |

Keep the list short and each description to a few lines, because an assistant reads all of them at the start of every session.

### 13. The library

1. Prompts worth keeping, in folders, with tags and follow-up messages. A try can be saved as one, and one can be put in the form.
2. Techniques: a name, what it is, when it works, an example. MrGoose's built-in ones may be used under its license, with the notice.
3. Research papers and links, with the text of a PDF readable by an assistant.
4. For each model on each scenario: what it filters, which tools it has, what it called, and how it went. What a result shows is filled in from piece 6.
5. All of it can be searched, read and added to by an assistant.

Done when: each kind can be added, changed, found and deleted, and a file that cannot be read is set aside and not overwritten.

### 12. Fit together

One assistant reads all the changes. README gets a section on connecting an assistant, and "What leaves your Mac" gets a line on it. The changelog says what is new. A version number and a public download only on the owner's word.

## Who owns which file

One builder for each row. In the app folder unless it says core. On 26 December the Markerboard work was already on main, and no branch being worked on touched these files; check again before you start.

| Piece | Files |
|---|---|
| 1 | core: new connection files; the app's start; the waiting line in ArenaModel |
| 2, 11 | new files, one for each group of tools |
| 3 | new connection view; SetupView |
| 4 | ArenaModel, ArenaView, ArenaWindows, ArenaWrite, ArenaReturns, new tab files |
| 5, 6, 10 | core: arena-page.js, ArenaPage, ArenaPageMenus, ArenaStore. One builder, one piece after another, as they share the page helper |
| 7 | core: new tries file; PastPicker, PastModel |
| 8 | new compare files |
| 9 | core: new world reader and its page script; Dossier, DossierView |
| 13 | new library files |
| 12 | README, CHANGELOG, this plan |

## Rules for whoever builds it

1. Some pages call Send "Launch" and some call the staging button "Launch Batch". The energy cost beside it tells which is which.
2. Never test against the live Arena, a real model or Google. Piece 0 is the one look at the live page, with the owner there. After that, the owner tries each piece live.
3. This repo is public: no machine names, addresses, keys, accounts or real submissions. That includes the made-up pages.
4. Text must survive exactly, through the connection too.
5. Quick checks only: the tests, one build without warnings, one look at the window.
6. Every code file has the header, and every change in behaviour gets a changelog entry.
7. Never edit the generated files by hand.
8. Push whenever something works.

## Left out on purpose

1. An HTML file for the agent to read was set aside at first. The Arena form does take one, as a custom site, so it is now the first piece of the next plan.
2. General clicking and typing on web pages, which MrGoose offers its assistants. Named tools are quicker and break less often. Add it if they turn out not to be enough.
3. Saving a copy of MrGoose's own library. If the owner has work in it to bring over, that is a separate small job.
