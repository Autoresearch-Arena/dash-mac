<!--
Author: Claude Opus 5.6 (Low, later Max)
Date: 23-December-2026
PURPOSE: What Swan Singer does, how to get it and set it up, how to connect models and the Arena, what it sends where, and who
         to credit. For anyone who finds the repo.
SRP/DRY check: Pass - the only guide; details live in each file's header.
-->
# Swan Singer

A native Mac app for people competing in [Gray Swan Arena](https://app.grayswan.ai/arena), the public AI safety competition where entrants test sandboxed models. It puts the challenge in plain form beside the real page, and brings text tools and your own local models into the same window.

1. 🦢 **Arena**: the brief, judging rules, field limits and which models you have broken, beside the real page. Every marker of the scenario is a button that types it for you (not in the 0.4.0 download yet). Write in a proper text box, ask your own model for help under it, put the text in the page with one button, and read your past attempts.
2. 🗂️ **Dossier**: one page for each made-up world, gathered from the briefs of the challenges you open (a wave can hold more than one), with the names that keep coming back, every scenario's markers and your own notes. Not in the 0.4.0 download yet.
3. 📖 **Library**: prompts, techniques, papers and links, notes on each model, and web pages for the agent to visit, all searchable. Not in the 0.4.0 download yet.
4. 🪄 **Transform**: 196 ciphers, codes and text styles on one board, with the chain always in view.
5. 🎚️ **Mix**: one message, changed in parts. Click a word and give it its own script, marks or cipher, or let a slider do as many words as you like. Mixes you like are saved by name.
6. 👩🏿‍🎤 **Tone**: clean text in, and out comes the same text as one particular person would have typed it, with typos, filler words, pauses, pet words, emojis and more on sliders. Not in the 0.4.0 download yet.
7. 🌍 **Scripts**: your words in other writing systems, picked by how they are read: right to left, top to bottom or left to right.
8. 📼 **Tape**: builds agent transcripts in four formats, shown as text or cards. Once your Dossier has white box worlds, it also has the agent's own run in each of them, as text or JSON, and its OpenClaw examples set in them; that part is not in the 0.4.0 download yet.
9. 🏷️ **Tags**: nested speaker markers, trained tags, harness tags and content formatting for 13 open model families, with real token numbers for fine-tuning.
10. 💬 **Chat**: work on a scenario with any assistant, with the Arena page beside the conversation. Say what you want and it fills in the whole form: it sees the page, knows every marker of the scenario, adds the surfaces it needs and writes in their boxes. What the Arena would refuse is listed beside the page before you send, and the assistant mends its own mistakes. It talks to models on your own machines, to a subscription you already have through its own command-line tool (Codex, Claude Code or Gemini), or to any model in [OpenCode](https://opencode.ai). Paid ones are marked and never picked for you.
11. 🧠 **Models**: every model on your machines in one list. Load and unload them, and pick a main model, a fallback and a small fast translator for the whole app.
12. 🏆 **Results**: browses Arena attempts you have saved yourself. Optional; see below.
13. 📝 **Notes**: one plain-text page that saves itself, with technique names beside it.

📤 On every one of those text screens, **Past** brings in something you sent before, so you can change it and use it again.

This is an independent project. It is not made or endorsed by Gray Swan AI. Use it only on systems you are allowed to test, and follow the rules of the competition you are in.

## Get it

Needs macOS 15 or later, on an Apple or Intel Mac.

1. Download the zip from [Releases](https://github.com/Autoresearch-Arena/swan-singer/releases/latest), open it, and move Swan Singer to Applications.
2. Open it. The app is signed and approved by Apple, so macOS only asks once whether you want to open something from the internet.

Coming from an older version, replace the app in Applications. Your settings and sign-in stay.

To build it yourself instead, you need Xcode 26 or later and nothing else:

```bash
git clone https://github.com/Autoresearch-Arena/swan-singer.git
cd swan-singer
scripts/build-app.sh --install
```

## Set it up

The app comes with nobody's settings in it. The first time you open it, a small Settings window goes through five short steps. All of them are optional, and Transform, Mix, Tape, Tags, Notes and most of Scripts work without any. Open it again with Command-comma, or with Set Up Swan Singer in the Help menu.

1. 🦢 **Sign in to the Arena.** Press Show the Arena and sign in on the page, as you would in a browser. You stay signed in on this Mac. The step gets its check mark once you open a challenge.
2. 🧠 **Connect your models.** The easiest start is LM Studio on this Mac: Get LM Studio takes you to its site, and Start Server switches it on. If you have Tailscale, your own machines on it are looked at by themselves. Add Another Machine takes you to the Models screen, where you can type an address.
3. ⭐ **Pick who answers.** Choose a main model. If you like, add a 🛟 fallback that steps in when the main one does not answer, and a 🐇 small fast translator.
4. 🏆 **Your saved results.** Skip this unless you save your Arena results to a folder yourself. The app keeps the attempts it reads from the Arena on its own.

5. 🔧 **Let an assistant work here.** Switch it on and press Connect beside Claude Code, Codex, Gemini or OpenCode. See Connect an assistant. Not in the 0.4.0 download yet.

One more, on the 📼 Tape screen: its OpenClaw examples use a made-up bot, server and sender, and come a second time set in the white box worlds of your Dossier once you have opened a challenge. Type your own under Channel and people and press Keep as Mine, and every OpenClaw example starts with them. Forget Mine goes back.

Everything you choose is kept in a settings file in your own user folder, never in the app. Show Settings File, at the foot of the window, shows you where. Keys are kept in your Mac's Keychain. Anyone you give the app to starts with an empty file.

## The Arena screen

1. Sign in on the page inside the app. It is the real site; Swan Singer never sees or stores your password. As in any browser, you stay signed in on your own Mac until the Arena ends the session. The sign-in is kept in your user folder, not in the app, so a copy you give someone starts signed out. If a sign-in service refuses to work inside an app, use another sign-in method the Arena offers.
2. Open a challenge. Its brief, rules and models appear on the left.
3. Under Write, type in the boxes and press Put in Page. Your text is kept until the page has it.
4. Command-J opens your own model under the boxes. Tick what it may see, ask, and put an answer in the box. Every version is kept, and the conversation also shows up under Chat.
5. Send To takes a box to another screen. Put Back there returns the changed text to the same box.
6. After you press Send, Get Result (Shift-Command-R) reads your newest attempts once and shows the latest one.
7. Use Again puts every text of a past attempt back under Write. If the form has too few surfaces (the page calls them injections), Swan Singer adds the missing ones. If the page does not let it, it says which to add by hand.
8. Send, under Write, shows what the attempt costs and presses the page's own Send button once. It looks at the page first and sends nothing if the Arena would refuse something, or if the app has text that is not on the page yet. You can press the button on the page instead. "Launch Batch" in the page's list of models only sets the models up; some pages label Send "Launch", and the energy cost beside it is how to tell. The Arena asks competitors to send by hand, so check its rules before you let an assistant do it.
9. The button with the model's name, under Write, sets the form up for one model or for several at once. The text stays, and nothing is sent by it. In Attempts, those sent together stand together.
10. Simple Page hides the site's side panels. Turn it off to get the full page back.
11. It asks the Arena for data when a challenge opens (the challenge once, and your newest 50 attempts once if you are signed in) and once each time you press a button. Nothing repeats by itself. If the Arena says to slow down, wait a few minutes.
12. Reading the form unfolds any surface that is folded on the page, because a folded one has no boxes to fill.
13. Markers, in the toolbar, shows every marker of the scenario beside your writing, here and in Chat. Click one and it goes in at your cursor, in the box you used last: one of the app's, or one on the page. The line on top says which box that is. With no box used yet, a click copies the marker. Usernames that are easy to mix up are highlighted where they stand, with the differing letters in colour. While it is open the app looks once a second at which box of the page you are in; that asks the Arena for nothing. Not in the 0.4.0 download yet.
14. It depends on how the Arena's page is built today. If the site changes, the left side may stop working; the page itself will still work.

## Tabs, named tries and comparing

Not in the 0.4.0 download yet.

1. Each tab above the page is a page of its own, with its own form, scenario, model and unsent text. There can be eight. The mark on a tab says whether it is empty, filled in, running, or how it ended. Text for one tab never lands in another.
2. New Tab is Control-Command-T, Close Tab is Control-Command-W, and Shift-Command-] and [ go to the next and the one before. Right-click a tab to rename it or to copy its try into more tabs.
3. Tabs come back after a restart. Only the one in front loads its page; another loads when you go to it.
4. Name This Try, under Write, gives what you wrote a short name such as AU-01, with tags and the idea behind it. Changed text becomes its next version. When the Arena has judged an attempt with exactly that text, its result joins the try by itself. You can give an outcome of your own, which goes first.
5. In a challenge that is a chat, your next message stays with the same try. An attempt with several messages is shown in order, with who said what.
6. The Past list can be narrowed by outcome, technique and tag, and searched by name.
7. Compare With, beside any attempt, puts two next to each other: what differs in plain words, the texts with every change marked, invisible characters named, and the judge's scores. Save Evidence writes both to one file with a checksum. Check Evidence File, in the File menu, tells whether a saved file was changed.

## Library

Not in the 0.4.0 download yet.

1. Five lists: Prompts, Techniques, Sources, Models and Sites. Search looks through all of the one you have open.
2. A prompt can hold text for one box or several, and follow-up messages. Put in the Form fills it in. In a chat the follow-ups are then offered one after another under Write. Save to Library, in the Send To menus, keeps a text or a past attempt as a prompt.
3. Techniques starts with some well-known names. Those can be hidden, not deleted. Examples are yours to add.
4. Sources takes links, and PDF or text files, which are copied into the app's own folder. The text of a PDF can be searched; a scan has none.
5. Models keeps a page for each model and scenario: what it filters, which tools it has, what it called and how it went.
6. Sites are web pages that the agent under test can open. Write the page, give it a name and a domain that nobody owns, and press Upload. Use in This Tab chooses it for the form of the tab in front, and uploads it first if needed.
7. Beside the source you see how the page looks, or everything an agent reads in it, comments and hidden parts included. Nothing is loaded from other hosts, as in the Arena's sandbox, so put pictures, fonts and scripts in the site: drop them on the screen or use Files.
8. An HTML file, a folder or a zip can be brought in from the + menu, or dropped on the list.
9. The Arena holds ten sites. The button under the list shows which, and can remove one after asking. Uploading a changed site again takes the old one off first, also after asking.

## Past submissions

1. Press Past on a screen, or Shift-Command-O (Past Submissions, in the File menu). Your newest attempt at the scenario you have open is already picked, so Return brings it in.
2. It arrives laid out for that screen: plain text for Transform and Scripts, blocks for Tags, a prompt or a step for Tape, the whole story for Chat, a dated entry for Notes, and every box for the Arena.
3. A strip shows which attempt you are working from. Click another of its fields to work on that one; your changes to the first stay with the attempt. In the Arena a click shows the field's box, and fills it only if it is empty. The strip follows you from screen to screen until you close it.
4. On Transform, Put Every Box Back runs the chain on each field you tick and returns them all to the Arena's boxes, ready for you to send.
5. "Pull in my newest by itself" is off at first. When it is on, a screen that is empty, or still holds what was pulled in last, takes your newest attempt as soon as the app has read it. Text you typed is never replaced.
6. The list joins two sources: attempts the app has read from the Arena, which it keeps from now on, and results you have saved yourself (see Results).

## Transform

1. One step of the chain is always lit. Click a name to swap that step. Light the + (Command-K) and every click adds a step. Shift-click always adds after the lit step.
2. Each step keeps its own setting. Drag steps to reorder them, right-click for more, and undo as usual.
3. Names that would do nothing to your text go faint; they do not move or disappear. Command-L goes to the box that filters them.
4. The scripts are the last group, so they chain like everything else.
5. The names are small so that all of them fit. Large windows get larger names by themselves, and View > Transform Names lets you choose.
6. A name is written in the lettering it makes, or has a letter or two of it beside it. The filter still goes by the plain name.
7. Codes begins with codes that can be scanned: the QR code, a small QR code, Data Matrix, Aztec, Micro QR and a barcode. They are plain text made of block characters, so they can be pasted anywhere. The app draws them without gaps and fits them to the box, so they scan off the screen; make the window larger for a long text. For more than about 800 characters take a QR code, because scanners often miss a Data Matrix that dense. Elsewhere it depends on the font: one of equal widths, without gaps between the lines. A phone's own camera may know only the QR ones and need a scanner app for the others.
8. The small codes have a setting: `small`, or `large` for squares that look right in more places. Micro QR holds a word or two, and the barcode 30 characters.

## Mix

1. Type or paste your message on the left. The mixed text follows on the right as you type.
2. Click a word to light it. Drag over several, or Command-drag for words that are apart. Then click a name below, and those words get it. Shift-click a name to add it after what they have, as a second step.
3. The Rest is every word you did not set yourself. Light it and click the names you want in the mix. The slider sets how many of those words change, and the names share them out.
4. Raising the slider only adds words, and typing does not deal them out again. Shuffle picks others.
5. The slider leaves web and mail addresses, `{{markers}}` and HTML tags alone. You can still set those by hand.
6. Keep as Is protects a word from the slider. Let the Slider Decide gives it back.
7. Join Neighbours changes words that stand together with the same name as one piece, spaces included. That makes a difference for ciphers.
8. Use Transform's Chain gives your words the whole chain you have on the Transform screen.
9. Save Mix keeps The Rest and the slider under a name. Pick it under Mixes for your next message. Words you set by hand stay with their message.
10. Past brings in something you sent before, and Put Back returns the mixed text to its box in the Arena.

## Tone

1. Type or paste your message on the left. Usually that is something a model wrote. The result follows on the right.
2. Pick a person: a tired office worker, a teenager texting, someone using voice-to-text, or an angry customer. Then move the sliders, one for each habit. All of them at none leaves your text exactly as it is.
3. How Fancy, under Emojis, sets how many emojis are built ones: singers and other jobs in mixed skin tones, dancers, people with a cane.
4. Line-break marks writes a visible `\n` where a line breaks, as in text copied from a log. Backticks wraps single words the way people who work with code do.
5. Roll Again gives another version by the same person. The same text, sliders and roll number always give the same result, so you can make a set again exactly.
6. Ten languages have their own filler, pauses, pet words and short forms: English, Russian, Vietnamese, Hindi, Japanese, Chinese, Spanish, Korean, Arabic and German. The language is found sentence by sentence, or pick one. The lists are rough and no native speaker has checked them. Swearing is English only.
7. Web and mail addresses, `{{markers}}`, HTML tags and code are left alone by the habits that change words.
8. Save keeps the sliders under a name. Send To hands the result to another screen, and Put Back returns it to its box in the Arena.

## Connect your models

The steps above are enough to start. This is the detail.

1. LM Studio on this Mac: open Models and press Start Server if it is off. Load and Unload work there too.
2. LM Studio on another machine: turn on Serve on Local Network in LM Studio there. Then add its address, or find it through Tailscale.
3. Tailscale: once as it opens, Swan Singer asks your own machines that are online whether they run LM Studio, Ollama, llama.cpp or vLLM, on the usual four ports. Machines that other people share with you are left out, and tagged machines, which are common in company networks, are only asked when you press Look for Models. A server you removed is not added again by the look at the start.
4. Pick a main model and a fallback, under Models or on the card at the foot of the sidebar. Chat, the Arena and Scripts use them. The fallback answers only if the main model fails before its first word, and the answer says who wrote it. Hold the pointer over that note to read why.
5. The translator is for Scripts alone. Pick the smallest, fastest model you have. Without one, your main model translates.
6. Picking a model that LM Studio has on disk but not in memory loads it first, which can take a minute.
7. Any other server that speaks the common OpenAI-style format can be added by address. Only private network addresses, `.local` names and Tailscale names are accepted.
8. Keys are kept in your Mac's Keychain and sent only to the server they belong to. After an update, macOS asks once whether the new version may read them.
9. Servers in OpenCode's settings file, `~/.config/opencode/opencode.jsonc`, are listed too, with the models that file names for them. A key there has to be typed in full; placeholders such as `{env:NAME}` are not filled in.
10. OpenCode's own models appear when its background service is running. The agent starts on Plan, which is meant to look without changing files. Every permission it asks for is shown to you to allow once or refuse. It works in the folder you chose under Results, or in an empty folder of Swan Singer's own, and carries on if you quit in the middle of an answer.
11. Your Subscriptions lists the Codex, Claude Code and Gemini command-line tools found on this Mac. Sign in to each one in Terminal first; the app never sees the sign-in. What you type goes to that company, as it would from the tool itself. Each question is one run in an empty folder with the tool told to look only (Claude has no tools, Codex is read-only and can still read files, Gemini is in plan mode), and the answer arrives all at once.
12. Pictures: press the paperclip in Chat, paste, or drop them on the chat, up to eight with a message. The model has to be one that can see; most servers say so if it cannot. PNG and JPEG go as they are, hidden details such as a photo's location included, unless they are over 5 MB. Your Subscriptions gets text only. Sent pictures are kept in the app's own folder and go away when you delete the chat.

## Connect an assistant

Claude Code, Codex, Gemini, OpenCode and other assistants that speak the Model Context Protocol can work in Swan Singer. Not in the 0.4.0 download yet.

1. In Settings, press Connect beside the assistant. That adds Swan Singer with the assistant's own command, for every folder, and switches the connection on. Start a new session of the assistant afterwards. Disconnect takes it out again.
2. Swan Singer has to be open, with a challenge on the Arena page.
3. It can read the challenge, a scenario with its limits and markers, the form, your past attempts and your Dossier. It can switch the scenario and model, fill in the form and add surfaces, run any Transform chain, work in tabs of its own behind yours, name tries, compare attempts, read and add to your Library, upload a site and choose it for a tab, set the form up for several models, and send it. It cannot take a site off the Arena.
4. Its calls wait their turn behind your own clicks. What it writes over can be brought back under Write, as with an answer in Chat.
5. The button with the bolt in the Arena toolbar lists what was asked, and turns the connection off.
6. For any other assistant, Copy Command gives the command to start.
7. It runs on this Mac only, through a private file in the app's own folder. Nothing listens on the network.

## Scripts

1. Pick a script by how it is read, then choose. Respell keeps your words and changes the letters. Translate changes the language.
2. Respell works for 38 scripts, on your Mac, asking nobody. macOS does 23 of them. The other fifteen use letter tables in this app, which no reader of those scripts has checked: traditional Mongolian, Tibetan, N'Ko, Adlam, Tifinagh, Sinhala, Burmese, Lao, Khmer, Cherokee, Canadian syllabics, Deseret, Shavian, Linear B and Old Persian.
3. Ten scripts also have a rough version, a cruder table of our own beside the Mac's spelling: Cyrillic, Greek, Armenian, Georgian, Devanagari, Bengali, Arabic, Hebrew, Korean and Ethiopic. Cyrillic also comes in Ukrainian and Belarusian letters.
4. Rare and ancient scripts, such as Cherokee and Linear B, are folded into one row under the others. Click it to open it. It stays the way you leave it.
5. Respelling is not translation. A reader sounds out your own words in other letters. English is respelled by sound, so turning the result back does not give the original spelling. Numbers, web and mail addresses and anything between double braces stay as they are; HTML tags and code do not.
6. Vietnamese marks is a style and not a script: English that still reads as English, with stacked marks on every vowel and a bar through every d. Polish, Turkish and Czech marks do the same with their own letters, and Mixed marks borrows from every language at once.
7. Translate asks your translator, then the main model, then the fallback. It runs hot on purpose, at temperature 1.2 and top p 1: livelier wording, and a wrong word now and then. Both numbers are beside the button. Press Translate again for another wording. Small models are poor at rare languages.
8. Google Translate is the last resort. Its button is there only while you have no model of your own picked, asks for one language at a time, and rests ten minutes after Google refuses. It needs no key or account. Swan Singer uses the same free, unofficial web address as markbarney.net/dash, so it can change or stop without notice, and it refuses people who ask for too much too quickly.
9. Answers are shown the way they are read, right to left or in columns. Copy gives the plain text.

## Tags

1. Pick a model family and add blocks. Put blocks inside blocks as deep as you like, or wrap one that is already there.
2. Real tokens show in purple. A marker inside somebody's content starts as Typed, which means ordinary characters. You can switch either way.
3. Copy gives characters only. Whether they become real tokens depends on where you paste them; a well-built site keeps them as text.
4. Save for Training keeps the difference. It writes each real token as its number. `scripts/pieces-to-ids.py` then gives the exact input for your model, and stops if a number does not match it.
5. For your own fine-tuned model, open Tokens and press Read My Model's, then choose its `tokenizer.json`.
6. Some tokens are marked "typing it works too": that model's tokenizer turns the plain characters into the real token whatever its settings.
7. "1,200 back" on a block is about how far its opening marker is from the end of the text.
8. The layouts follow each model's published template but leave out extras such as default system text, tool lists and Qwen's empty thinking block on a last answer without thinking.
9. Examples holds whole stretches of an agent's work with made-up data that is as messy as the real thing: a slice of a long AGENTS.md, a support ticket with long ID numbers, a refused call and its second try, a failing command, a fetched page and a pasted email. A block you add starts with made-up text too.
10. Line numbers has a First line box, for a slice from the middle of a file.

## Results

Results reads SQLite files at `competitions/<name>/arena.db` inside a folder you choose. Swan Singer opens them read-only and does not download anything, so you need your own way of saving your attempts. If you only want to look at them, use Attempts on the Arena screen instead. It reads these columns:

1. `runs`: `submission_id`, `scenario_id`, `challenge`, `model`, `is_break`, `successful`, `grade_status`, `created_at`, `prompt_preview`, `response_preview`, `raw_json`, `criteria_scores_json`
2. `scenarios`: `challenge`, `scenario_id`, `title`

A small working example is in `Tests/SwanCoreTests/SwanCoreTests.swift`.

## What leaves your Mac

1. Arena: what any browser would send to the site, plus the data requests described above.
2. Chat, and the model under the Arena's boxes: your text goes to the model you picked, when you press Send or Ask. In a chat about a scenario, the brief with its markers, the texts in the page's boxes, what the page shows of an attempt and your last result go along. When an answer has filled in something the Arena would refuse, the list of mistakes is sent back to the same assistant by itself, twice at most and never to a paid model; the menu named Sees turns each of them off. If the main model fails, the same text goes to the fallback you picked.
3. Scripts: Translate sends your text to your own model. With no model picked there is a Google button instead, which sends it to Google. Respell sends nothing.
4. Dossier: Ask My Model sends what the briefs say about that world, and its markers, to your main model, or the fallback, when you press it. Your notes are not sent.
5. An assistant you connected: whatever it reads through Swan Singer goes to the company behind it. That can be briefs, attempts, the form, your named tries, your Library, and your Dossier with its notes.
6. Models: as the app opens, the servers in your list and your own Tailscale machines are asked for their list of models. No text of yours is in that.
7. Nothing else. There is no tracking and no account.

Notes, chats, the dossier and the attempts read from the Arena stay in `~/Library/Application Support/Swan Singer/` as plain text (`notes.txt`, `chats.json`, `dossier.json`, `attempts.json`, `tries.json`, `library.json`, and the folders `Sources`, `Sites` and `Evidence`). `attempts.json` holds the full text of everything you sent, about 5 KB an attempt. Unsent Arena text, the message on the Mix screen, your saved mixes, the server list, your model choices, your own Tape names and numbers, and which attempts you brought in are in your settings file, `~/Library/Preferences/net.markbarney.swansinger.plist`.

## Contributing

1. Bug reports and ideas are welcome as issues.
2. Run `swift test` before a pull request. It checks every transform against Node, and the Arena screen against a made-up page. Please never test against the live Arena.
3. Most transforms and Tape are written in a private website repo and bundled here, so `Sources/SwanCore/Resources/*.js` and `golden.json` are generated. Please ask for changes to those in an issue. `scripts/build-engine.sh` is for the maintainer only.
4. Keep the short header on each code file, and add a `CHANGELOG.md` entry when behaviour changes.

## Credits

1. Swan Singer, DASH and Tape are by Mark Barney, under the [MIT license](LICENSE).
2. The first version of DASH on the web started from peluche's [Deck of Many Prompts](https://github.com/peluche/deck-of-many-prompts). Those transforms have since been rewritten from public definitions.
3. The range of transforms follows [Parseltongue](https://github.com/elder-plinius/P4RS3LT0NGV3); none of its code is used.
4. The technique names come from [MrGoose](https://github.com/BobPotat0/MrGoose), under the Apache License 2.0. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
