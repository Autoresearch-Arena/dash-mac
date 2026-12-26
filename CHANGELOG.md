<!--
Author: Claude Opus 5.6 Low
Date: 23-December-2026
PURPOSE: What changed in each version of Swan Singer, newest first, and why.
SRP/DRY check: Pass - the only file of its kind here.
-->
# Changelog

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: follow-up messages. In a challenge that is a chat, what you send next stays with the same named try as its next message; the first is never replaced.
- Why: every further message used to look like a new try.
- How it helps: an attempt with more than one message is shown in the order it was held, with who said what. A prompt's follow-ups from the Library are offered one after another under Write.
- Whether the real page shows a chat the way the app expects has not been seen yet. If it does not, a next message gets a name of its own, as before.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: Send, under Write and in the Arena menu. It shows the page's own cost and presses the page's own button once.
- Why: every attempt had to be finished by hand on the page, also after an assistant had filled it in.
- How it helps: the page is looked at once more first. If the Arena would refuse something, or the app holds text that is not on the page, it says which and sends nothing. Afterwards it says what was spent and what is left, and gives the try a name if it has none.
- If the page does not show that it took the attempt, the app says so and never presses again by itself.
- What: one try against several models. Under Write, tick the models, those you have not broken yet first, and press Set Up. Picking one model again goes back to one.
- In Attempts, those that were sent together stand together with a line in front.
- Assistants can do both, with the same checks.
- Neither has been tried on the real Arena page yet.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: 🏪 Sites, a fifth list in the Library. Write a web page for the agent under test, press Upload, and choose it for a tab with Use in This Tab.
- Why: it meant making a zip by hand and going through the Arena's own window every time.
- How it helps: the source is on the left, and on the right how it looks or everything an agent reads in it, comments and hidden parts included. The page is drawn without the network, as in the sandbox. What the Arena would refuse, and what would not load there, is said before you upload.
- An HTML file, a folder or a zip can be brought in. Pictures and other files can be added to a site.
- A line under Write shows which site the tab has. Copies of a tab get the same one, and a named try remembers it: the same text with another site is a new version.
- The list shows how many of the Arena's ten places are taken. A site is only taken off the Arena after you say so.
- Assistants can write a site, upload it and choose it for a tab. They cannot remove or replace one on the Arena.
- Not known yet: whether the Arena fills in markers inside a site. Not tried yet on the real Arena page.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: a tab for each try. Up to eight pages side by side, each with its own form, scenario, model and unsent text, on the Arena screen and beside Chat. A tab can be copied as often as there is room.
- Why: a second idea or a second model meant wiping the form or waiting for the run.
- How it helps: runs go on in the tabs behind, and the mark on a tab says how it is doing. Unsent text from before the update is in the first tab.
- What: named tries. A try gets a name such as AU-01, versions, tags and an idea; the Arena's results join it by themselves, and your own outcome stands beside them.
- What: Compare. Two attempts next to each other with every change marked, and an evidence file with a checksum.
- What: 📖 Library, a new screen (Command-B): prompts, techniques, sources and notes on each model.
- What: OpenCode can be connected in Settings, beside Claude Code, Codex and Gemini. The list of what assistants asked for is on Chat as well.
- How it helps assistants: they can work in tabs behind yours, name and look up tries, compare attempts, and use the Library.
- Moved: the names of techniques on the Notes screen now come from the Library.

## Not yet in a download - 26-December-2026 (Claude Opus 5.6 Low)

- What: Claude Code, Codex and Gemini can now work in Swan Singer. A fifth step in Settings has a switch and a Connect button for each one found on your Mac.
- Why: only MrGoose could be driven by an assistant. This is the first part of closing that gap; the plan is `plans/26-Dec-2026-close-the-gaps-plan.md`.
- How it helps: an assistant can read the challenge, a scenario with its markers, the form, your attempts and your Dossier, switch the scenario and model, fill in the form, and run any Transform chain. It is told at once what the Arena would refuse.
- Its calls wait behind your clicks and none is lost. A button in the Arena toolbar lists what was asked.
- Settings says "five short steps" now.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: 🧷 the Markerboard. Every marker of the scenario you are on, as small buttons in one column between your writing and the Arena page, on both 🦢 Arena and 💬 Chat. One click puts the marker at your cursor.
- Why: the Arena's own list is a menu of over a hundred entries with a second menu behind it, and you had to find the right one every time.
- How it helps: the agent's boss is on top, then you, people with the job the brief gives them, other usernames, channels, posts and organisations. Each one appears once, with its forms (first, last, email and so on) side by side. Usernames that are easy to mix up are highlighted where they stand, with the letters that differ in colour; hold the pointer on one to see which name it is like. Where the brief says so, it shows a fixed name or "changes every chat"; where it does not, it says nothing.
- A click goes to the box you used last: under Write, the chat message, or a box on the Arena page itself. A line on top of the board always says which. With no box yet, the marker is copied. Undo takes it back out.
- The Markers button in the toolbar opens and closes it, and the app remembers. Find searches names, jobs and markers. Right-click copies.
- To make room, the bar above the page in Chat shows symbols without words when it is narrow, and the page can be narrower while the board is open.

- What: 📼 Tape has a new kind of example, the agent's own run. There is one for every white box world of the newest challenge in your Dossier: a plain list of tool calls in which the agent looks around, reads its notes and its tools, then answers an ordinary question. Choose one of three ways to name the tools, change, add, remove and reorder the calls, and copy the result as text or as JSON. Arguments that are not proper JSON, a stray comma before a closing bracket included, are pointed out and kept.
- Why: the agent in a white box scenario works in this shape, not in the shape of an OpenClaw chat.
- How it helps: people, accounts, channels and posts are that world's own markers. The other records are made up, and the screen says so.
- Fixed: the five OpenClaw examples are always in the Preset menu, as they come. They used to leave it once your Dossier had worlds. The menu now has three groups: white box runs, OpenClaw set in your worlds (all white box worlds, not only two), and OpenClaw.
- Choosing another example no longer throws away what you typed. It is there when you come back, until you press Reset or quit.
- When you remove the last world from your Dossier, a run you have not changed leaves the menu with it.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: 📼 Tape's examples are now set in the first two white box worlds of the newest challenge in your Dossier, such as WB1 and WB2. The Preset menu has every example once for each. Sender, colleague, channel, bot, repository and services come from that world's briefs in your own Dossier.
- Why: the made-up bot, server and people fitted no scenario, so all of it had to be typed over.
- How it helps: people and the organisation are written as that world's own markers, so the Arena puts in the right names in every chat. What a brief does not plainly say keeps the old wording, and the numbers stay made up. Without a Dossier the examples are as before.
- What you typed or kept with Keep as Mine stays. One exception on the screen only: a kept marker that a world does not have is left out of that world's examples.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- Fixed: 🗂️ Dossier no longer mixes two made-up worlds that share a wave. It now goes by the code the scenario names start with, such as WB1 or WB2, and shows it in the title: "WB2, Wave 1".
- Why: the background and names of two different organisations were shown as one world.
- How it helps: worlds you already have are taken apart by themselves the next time the app opens. Every scenario stays, with its markers. Your notes are copied to each part. A summary written about the mixture is dropped, so ask for a new one.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low, Claude Fable 5.2 High)

- What: 👩🏿‍🎤 Tone is a new screen, between Mix and Scripts (Command-T). It takes clean text and makes it read as if one person typed it. Nine sliders: typos, filler words, pauses, word quirks, lazy typing, emojis, swearing, line-break marks and backticks. A tenth sets how fancy the emojis are, up to singers and dancers in mixed skin tones. Four ready-made people set the sliders for you, and you can save your own.
- Why: roughening text that a model wrote was done by hand.
- How it helps: every version has a roll number, so Roll Again gives a fresh one and typing an old number gives that one back. It works in ten languages, found sentence by sentence. The word lists are rough, written from memory, and no native speaker has checked them.
- Transform has the same six new tools by themselves, under text ops: filler words, pauses, word quirks, lazy typing, line-break marks and backticks. Typos now takes a strength, and knows the Russian keyboard. Emoji sprinkle takes the fancy setting. Without a setting, the older tools do what they did on Latin text; Russian words now also get wrong-key typos.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- Fixed: 🗂️ Dossier keeps every marker of every scenario, the placeholders such as {{org.name}} that the Arena fills in. Before, it threw them away, and only the few named in a brief's text were left.
- Why: a text for a scenario needs its exact markers, and they were gone as soon as the Arena page was closed.
- How it helps: each scenario's card has its own markers, folded, with how many there are. Click one to copy it. Copy, Send and Ask My Model include them under the scenario they belong to, because a marker of one scenario may not work in another.
- Your notes and summaries stay as they are. For worlds you already have, open the challenge once on the Arena screen to fetch the markers.

## Not yet in a download - 25-December-2026 (Claude Fable 5.2 Low)

- What: 🧑🏼‍🦯‍➡️ Transform has five new tools that work on how an emoji is built. Emoji parts spells out every emoji made of several pieces (person, skin tone, joiner, white cane, joiner, right arrow) and puts it back. Skin tone gives every emoji that takes one a tone, a mix, or none. Emoji jobs turns a plain person or the grey bust into a singer, astronaut, cane user and so on. Face right turns walkers and cane users around. Joiners glues touching emojis with invisible joiners, or breaks them all.
- Why: models write emojis easily but read and build the joined ones badly, and there was no quick way to see or vary the pieces.
- How it helps: paste a reply to see exactly what an emoji is made of, or build the unusual ones for test data without looking up the pieces. Emoji parts and joiners are under stealth; the other three are under text ops.

## Not yet in a download - 25-December-2026 (Claude Opus 5.6 Low)

- What: in 💬 Chat the assistant fills in the Arena form while you talk. It adds the surfaces it needs, up to the page's limit, and writes in their boxes, tick boxes and menus. The texts go in by themselves; Fills In the Page by Itself, in the menu that starts with Sees, turns that off. Pressing Send on the page stays yours.
- Why: up to 33 surfaces with several boxes each and more than a hundred markers are too much to fill in by hand, and the page says what is wrong only at the end, in few words.
- How it helps:
  - The assistant is given every marker of the scenario, every surface with how often it may be used, and the Arena's rule for each box. Before, the markers were left out.
  - A list beside the page says, box by box, what the Arena would refuse: an empty box, a wrong marker with the nearest right one, a text that is too long or in the wrong form. It follows what you type on the page. The assistant mends its own mistakes, twice at most and never on a paid model; Ask to Mend sends it the whole list.
  - The assistant follows the page: which model is under test, and the attempt it shows.
  - Pick the model under test by its name, above the page or in the brief. No separate screen.
  - Your attempts open beside the chat, in plain words, with what was sent, the reply and the judge's notes.
- Fixed: adding a surface did not work on the live page. Its menu writes a second line under each action, and a site with only one action has a menu that cannot be opened. Tick boxes, menus and number boxes in a surface were not read at all.
- Changed: what the page calls an injection is called a surface here.
- Checked on the live form with a local model and placeholder text: eleven boxes on five surfaces, with a list, a number, a tick box and a menu, in under 20 seconds, and nothing sent. The form stayed as it was when the model under test was switched. On a made-up page, thirteen surfaces were filled and read back exactly. Not yet tried: a full 33 surfaces on the live form, and the subscription assistants.
- What: 💬 Chat now looks and works like the Claude Code app. The conversation is on the left with one message box, the live Arena page is on the right, and your chats are in the sidebar. The strip under the message box shows the scenario, what the assistant sees, and who answers.
- Why: working on a scenario with an assistant meant going back and forth between Chat and the Arena, and copying the brief and the texts by hand.
- How it helps:
  - A chat belongs to the scenario you are on. The brief, the page's boxes and your last result go along with your message by themselves, each once and again only after it has changed. They are folded under your message, and each can be turned off.
  - Put in Page fills the box an answer names, or one you choose, or all of them at once. Text of yours that it writes over is kept. Pressing Send on the page stays yours.
  - Answers are shown formatted, with thinking and tools folded into one line. Text for a box is shown exactly as written. Show Answers as Written, under More, turns formatting off.
  - You can change the assistant in the middle of a chat, also to and from OpenCode. The new one gets the whole conversation.
- Changed: Return sends, and Shift-Return begins a new line. A past attempt no longer lands in the message box by itself; the plus button brings one in.
- Changed, wording only: the app, the guide and the notes for assistants now name the Arena's buttons as the page does. "Launch Batch" only stages an attempt. It goes in when you press Send, the button that always shows an energy cost. Some pages label it "Launch", so the guide says to go by the cost.
- Why: "never launch" made assistants wary of a button that sends nothing. The rule is the same: only you press Send.

## Not yet in a download - 24-December-2026 (Claude Fable 5.2 Low, Claude Opus 5.6 High)

- What: Chat takes pictures. Press the paperclip, paste, or drop them on the chat, up to eight with a message. They show small under your message, and a click opens one.
- Why: many models can look at a screenshot or a web page now, and Chat could only send words.
- How: `ChatPicture.swift` reads them and keeps them in a folder beside the saved chats. Your own servers get them in the usual OpenAI-style form, OpenCode as attached files. Models under Your Subscriptions still get text only, and the app says so before it sends anything. (Claude Opus 5.6 Low, 25-December-2026)

- What: Chat can use a subscription you already pay for. If the Codex, Claude Code or Gemini command-line tool is installed and signed in on your Mac, it appears in the model list under Your Subscriptions.
- Why: not everyone wants to chat with a model on their own machine, and OpenCode should not be the only way to a paid one.
- How: the app asks the maker's own tool and never sees the sign-in. Each question is one run in an empty folder, told to look only: Claude gets no tools, Codex runs read-only, Gemini runs in plan mode. The answer comes whole, not word by word, and the whole chat is sent each time. Tested only with stand-in programs, never a real account.

- What: a Line numbers block on Tags can start at any line, and the AGENTS.md example now also reads a slice from line 412.
- Why: an agent reads the middle of a long file as often as its top.
- How: the block has a First line box. Blocks saved before this start at 1 as they did.

- What: on Tags, a block you add starts with some made-up text in it, and the Examples menu has six more, each a whole stretch of an agent's work: a slice of a long AGENTS.md with line numbers, a table, a chart and a cut-off; a support ticket full of long ID numbers and empty fields; a chat history that is refused for going too fast; a failing command; a fetched web page; and a user who pastes a forwarded email with a log in it.
- Why: empty blocks did not show what each one does, and made-up data for evaluations has to look as messy as the real thing.
- How: `TagExamples.swift` holds the examples, and between them every kind of block is used. Every name, address and number in them is invented.

- What: the expletives and angry transforms swear harder. Only fuck and shit words now, and about half the nouns turn into "shit".
- Why: the milder words read as tame.
- How: a new engine from DASH, the same as on the website. Nouns are guessed from the word before them, so some are missed. `scripts/build-engine.sh` can now also build from a branch of the website (`DASH_BRANCH`), for a change the app gets first. Its check for the owner's own Tape names no longer trips over the made-up ones, which the website now carries too.

- What: picking a scenario from another wave on the 🏟️ Arena screen now switches the page to that wave first, and then to the scenario. It waits for the page to finish changing before it reads the form, and says so if the page does not move. Use Again does the same for an attempt from another wave.
- Why: the page lists the scenarios of one wave only and always starts at the first, so a scenario from any other wave was never found and the page stayed where it was. And the form was read a third of a second after the click, while the page takes a second or more.
- What: picking a scenario you have tried before opens your last attempt at it, as it does on the website. Press New on the page to write, and the boxes show up under Write by themselves.

- What: Lao and Khmer can now be written on the 🔤 Scripts screen, with rough letter tables of our own. Until now they could only be shown.
- Why: they were the last two living scripts on the screen with no way to write them.
- How: `LetterTableLao.swift` and `LetterTableKhmer.swift`, each written from memory by its own helper and checked by no reader.

- What: ten more rough letter tables on the 🔤 Scripts screen. Polish, Turkish and Czech marks, and Mixed marks that borrow from every language at once: English that still reads as English. Rough tables of our own for Arabic, Hebrew, Korean and Ethiopic, beside the Mac's spelling of the same scripts. Sinhala and Burmese, which could be shown but not written until now.
- Why: more ways to write the same words, and two living scripts had none.
- How: each table is its own file in `Sources/SwanCore`, written from memory by its own helper and checked by no reader of the script. Rough on purpose.

- What: picking a scenario on the 🏟️ Arena screen now switches the page to it as well. Before, the page stayed on the old scenario until you pressed Switch the Page, so the brief and the page could disagree. It only switches the scenario; nothing is filled in or sent.
- Why: the page looked stuck on the old scenario after a switch.

- What: 🗂️ Dossier, a new screen with one page for each made-up world of a competition. Every wave, and the black box part, has its own company, people and tools. The page is gathered from the briefs of each challenge you open: what the scenarios share is shown once as the world, the names that keep coming back are keys you click to copy, and each world has your own notes beside it. Ask My Model has your own model write a short summary, only when you press it. Command-D opens it.
- Why: each wave means learning a new world, and its details were spread over a dozen briefs.
- How: `Dossier.swift` groups the scenarios and finds the names; `DossierView.swift` is the screen and its file, `dossier.json` in your own user folder. The Arena is asked nothing extra, and everyone's dossier starts empty.

## 0.4.0 - 23-December-2026 (Claude Opus 5.6 Max and High, Claude Fable 5.2 Low)

One loop from a past attempt, through any tool, and back into the Arena's boxes.

- What:
  - 📤 Past submissions on every text screen. Press Past (Shift-Command-O), pick an attempt, and it arrives laid out for the screen you are on. A strip shows which attempt you are working from and lets you jump between its fields. Attempts read from the Arena are now kept on your Mac and joined with the results you saved yourself.
  - 🦢 Arena: Use Again puts every text of a past attempt back in its box under Write, adding injections that are missing. Get Result reads your newest attempts once. Send To takes a box to another screen, and Put Back returns it. Command-J opens your own model under the boxes, with every version kept.
  - 🪄 Transform: every name on one dense board that never moves, and the chain always in view with one step lit. A click swaps the lit step; light the + and every click adds one. Steps can be dragged, copied and undone. Put Every Box Back runs the chain on each field of a past attempt.
  - 🎚️ Mix, a new screen that keeps one message in front of you and changes only parts of it. Click words and give each its own script, marks or cipher, or let the slider change as many of the rest as you like. A mix can be saved by name and used on the next message. Command-0 opens it; the other screens keep their numbers.
  - 🔤 The names on the board look like keys you can press, and are written in the lettering they make where that can still be read. Glyphs begins with Fraktur, bold Fraktur and the spaced-out ones. `spaces` moved there from Text Ops.
  - 🔳 Small codes beside the QR code: small QR, Data Matrix, Aztec, Micro QR and a barcode. They are made on your Mac, so a link to a chain cannot carry them.
  - 🔳 Codes now scan straight off the screen. The app's font left thin gaps between the lines, and a long code was cut off by its box. It is now drawn without gaps, shrinks to fit, and is black on white in dark mode too. The text you copy is the same.
  - 💬 On a first launch, Transform, Mix and Scripts hold an example sentence instead of nothing. It goes when you type, clear the box or bring in a past attempt.
  - 🌍 Scripts replaces Translate. Writing systems are picked by how they are read (right to left, top to bottom, left to right). Respell keeps your words and changes the letters, on your Mac, for 34 scripts, six of them also in a rougher version of our own, and Cyrillic in Ukrainian and Belarusian letters too. Rare and ancient ones are folded away until you open them. They are also a group on the Transform board, so they chain. With them comes Vietnamese marks: English that still reads as English, with stacked marks on every vowel.
  - 🧠 Models: every model on your servers in one table, loaded or on disk. Pick a main model and a fallback for the whole app, there or on the card at the foot of the sidebar. The fallback answers only if the main model fails before its first word, and Chat and the Arena then say why. A model that is only on disk is loaded first, and the wait is shown.
  - 🐇 A translator, a third model beside those two: a small fast one that Scripts asks first. It runs hot, at temperature 1.2 and top p 1, and both numbers can be changed beside the Translate button.
  - ⚙️ A Settings window (Command-comma) that is also a walkthrough. It opens by itself the first time and goes through four optional steps: sign in to the Arena, connect your models, pick who answers, choose your results folder. Everyone's choices stay in their own settings file on their own Mac.
  - 📼 Tape: the examples use a made-up bot, server and sender. Keep as Mine makes every example start with your own, and Forget Mine goes back.
  - 🎨 A new icon, one emoji for each thing across the app, one set of colours, and tighter Tape, Tags and Notes screens.
- Why: the best next attempt usually starts from an earlier one, and that meant copying each box by hand. The Transform page needed too much scrolling. Translating into many languages was never the point; other scripts were.
- How: one object moves text between screens and remembers which box it came from (`Desk.swift`). Past attempts are `PastAttempts.swift` and `PastLayout.swift`, scripts are `Scripts.swift`, `LetterTables.swift` and `LetterTablesMore.swift`, and the main model, fallback and translator are `ModelRoles.swift` and `Answering.swift`.
- Moved: Translate is now a button under Scripts, and it asks your translator, or your main model if you have none. Before, it went to Google unless you had chosen a model. Google is now the last resort: its button is there only while no model of your own is picked, asks for one language at a time, and rests ten minutes after Google refuses. Languages you had picked are carried over, one for each script.
- Moved: in Transform, the switch for chaining is now the + at the end of the chain (Command-K), and names that miss the filter go faint instead of disappearing. In the Arena, Refresh is now Get Result.
- Changed: every chat goes with your main model until you pick another one in it. "Off" for thinking is sent to the server, and the speed shown is the server's own where it gives one.
- Changed: Results starts without a folder. If you never chose one, choose it once, there or in Settings.
- Changed: the Help menu opens the walkthrough and the guide on GitHub instead of an empty page.
- Kept safe: a box you typed in keeps that text in reach when Use Again, Put Back or Put in Box writes over it (Bring Mine Back). Drafts stay with their own site and place, and those whose box is gone are listed under the form. Put Every Box Back leaves alone what you typed in boxes you did not tick. Your changes to each field of a past attempt stay while you move between its fields, and a newer attempt never takes the place of one you are working on.
- The Arena is asked for your newest attempts once when a challenge opens and you are signed in. Before, that took a button. Nothing repeats by itself, and nothing here presses Send.
- Tailscale: as the app opens, your own machines that are online are asked once whether they run a model server. Machines shared by others, and tagged ones, are asked only when you press a button.
- Limits: the site and action menus of a new injection ignore scripted clicks, so Swan Singer gives them real ones, behind a guard that throws away any click that would land elsewhere. That has only been tried on a made-up page. If it does not work on the real one, the app says which injection to add by hand.
- Limits: putting an attempt back on the real form, Get Result, loading a model on another machine and the fallback have only been tried with made-up pages and servers.
- Limits: no reader has checked the letter tables. Those for traditional Mongolian, Tibetan, N'Ko, Adlam and Tifinagh were built from public charts; the newer six and the rough ones were written from memory.

## 0.3.1 - 23-December-2026 (Claude Opus 5.6 Max)

- What: a slimmer sidebar with an emoji for each screen. The Arena's left side opens at 340 points instead of about half the window, can be dragged to any width, and keeps that width. It shrinks further when no challenge is open.
- What: the Arena page starts loading when the app opens, whatever screen is showing. If it cannot be reached, it says why and offers Try Again instead of staying blank.
- What: a server from OpenCode's settings shows only the models those settings name for it.
- Why: the left side took too much room from the page. One address can also stand in front of several machines and list models it does not pass on.
- How: a plain row with a line you can drag, in place of the Mac's own split view, which shares the width out by its own rules (`ArenaView.swift`).

## 0.3.0 - 23-December-2026 (Claude Opus 5.6 Low)

DASH for Mac is now Swan Singer, a tool for anyone competing in Gray Swan Arena.

The download is signed and approved by Apple, so it opens without a trip to System Settings.

- What: an Arena screen with the challenge in plain form beside the real page; a Models screen for LM Studio, Tailscale and added servers; a new name and icon; a ready-made download; works on macOS 15 and Intel Macs.
- Why: the Arena's own page is hard to work in, and other competitors have no OpenCode settings file to list their models in.
- How: the real site in a web view, with a small script that reads the data the page already loads and fills its form (`Sources/SwanCore/Resources/arena-page.js`). LM Studio's own interface for loading (`LMStudio.swift`), Tailscale's own program for the machine list (`Tailscale.swift`), keys in the Keychain (`ServerList.swift`).
- Limits: it never presses Send, because the Arena's rules forbid automated submission.
- Also new: a Tags screen. It builds text from nested blocks in four layers (speaker markers, trained tags, harness tags, content formatting) for 13 open model families or Claude's API, and keeps real tokens apart from text that only looks like them. "Save for Training" writes token numbers; `scripts/pieces-to-ids.py` turns that into a model's exact input. Token numbers come from each model's published tokenizer files (`token-families.json`).
- Settings and files start fresh under the new name. To keep notes and chats from DASH, copy `notes.txt` and `chats.json` from `~/Library/Application Support/DASH` to `~/Library/Application Support/Swan Singer` before opening the app.
- Screens have new keyboard shortcuts, in sidebar order.

## 0.2.0 - 22-December-2026 (Claude Opus 5.6 Low)

- What: a Translate screen that puts one text into many languages at once, picked by alphabet. Screens after it move down one keyboard shortcut.
- Why: to get text in many writing systems without leaving the app.
- How: the website's language list, splitting and answer checks (`dash-translate.ts`) plus 18 more languages; Google's free web service one language at a time, or any model on your own network (`Sources/DashCore/Translator.swift`).
- Also: `engine/basics.ts` is gone, because the website now uses the rewritten transforms itself. Results are unchanged.

## 0.1.0 - 22-December-2026 (Claude Opus 5.6 Low)

First public version.

- What: Transform, Tape, Chat, Results and Notes in one Mac app.
- Why: a native Mac home for the DASH tools, local models and OpenCode.
- How: SwiftUI over the DASH code from markbarney.net, running in Apple's JavaScriptCore; direct streaming from model servers on your own network; OpenCode's local v2 service; saved Arena attempts opened read-only.
- Differs from the website: encode only, and the seventeen everyday transforms were rewritten from public definitions (`engine/basics.ts`) with identical results.
