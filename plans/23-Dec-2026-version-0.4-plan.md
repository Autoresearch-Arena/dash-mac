<!--
Author: Claude Opus 5.6 Max
Date: 23-December-2026
PURPOSE: The build plan for version 0.4, written so that any assistant or person can pick it up without having seen
         the talks behind it: what was asked, what is settled, where each part stands, and enough detail to build it.
SRP/DRY check: Pass - the only plan for 0.4; finished versions are described in CHANGELOG.md.
-->
# Version 0.4 plan

Version 0.4 makes every text tool reachable from one screen, lets people work with their own models beside the Arena page, and lets them take an old submission, change it, and use it again. The owner approved this plan on 23 December 2026 and then added past submissions (Part 2). There are no open decisions.

The clickable picture is [23-Dec-2026-version-0.4-picture.html](23-Dec-2026-version-0.4-picture.html). Open it in any browser. Where the picture and this page differ, this page wins.

## Where this stands

Twelve pieces at first, and some that came later. Almost none of them has to wait for another, because each owns its own files and the names they share are agreed below. Only piece 0 comes first, and only 12, 13 and 21 come last.

Keep this table true. Before you start a piece, change its line to "in progress" with your name and the time, and push that, so two people never build the same one. Push whenever something works.

| Piece | Needs | State |
|---|---|---|
| 0.3.1: slimmer sides, emoji sidebar, Arena at launch | | Done, on main, not a public download |
| 0. The desk: moves text between screens, main and fallback model, window | nothing | Done, Claude Opus 5.6 Max |
| 1. Look and icon | nothing | Done, Claude Opus 5.6 High |
| 2. Transform | 0 | Done, Claude Opus 5.6 High |
| 3. Model servers | nothing | Done, Claude Opus 5.6 High |
| 4. Arena page helper | nothing | Done, on main; adding injections not yet tried on the live form |
| 5. Scripts and letter tables | nothing | Done, Claude Opus 5.6 High |
| 6. Past submissions, reading and layout | nothing | Done, on main: Claude Opus 5.6 High, 23 Dec 2026 |
| 7. Past submissions, list and Results screen | 0 | Done, Claude Opus 5.6 High |
| 8. Models and Chat screens | 0 | Done, Claude Opus 5.6 High |
| 9. Arena screen | 0 | Done, Claude Opus 5.6 High; Use Again and Get Result not yet tried on the live page |
| 10. Scripts screen | 0 | Done, Claude Opus 5.6 High |
| 11. Tape, Tags and Notes | 0 | Done, Claude Opus 5.6 High |
| 12. Fit together: review, README, changelog, version number, install | all | Done, Claude Opus 5.6 Max |
| 13. Everyone's own settings: Settings window and first-start walkthrough, made-up Tape examples with Keep as Mine, no built-in results folder | 12 | Done, Claude Opus 5.6 High and Max |
| 14. Mix screen, the choosing (Part 8) | nothing | Done, Claude Opus 5.6 High |
| 15. Mix screen, its state (Part 8) | nothing | Done, Claude Opus 5.6 High |
| 16. Mix screen, what you see (Part 8) | nothing | Done, Claude Opus 5.6 High |
| 17. Data Matrix (Part 9) | nothing | Done, Claude Opus 5.6 High |
| 18. Micro QR (Part 9) | nothing | Done, Claude Opus 5.6 High |
| 19. Names that look like buttons, in their own lettering (Part 9) | nothing | Done, Claude Opus 5.6 High |
| 20. Codes drawn without gaps (Part 9) | nothing | Done, Claude Opus 5.6 High |
| 21. Public download of 0.4.0 | the owner's word | Done, Claude Opus 5.6 High: signed, approved by Apple, on the releases page |
| 22. Dossier: one page for each wave's made-up world, from the briefs | nothing | Done, on main, not in a download yet, Claude Fable 5.2 Low; not yet looked at with a real challenge open |
| 0.5: Chat laid out like the Claude Code app, with the Arena page beside it and the scenario sent along | 8, 9 | Done, Claude Opus 5.6 Low |
| 0.5: the assistant in Chat fills in the Arena form, with every marker and a check before Send; pick the model by name | 4, 9 | Done, Claude Opus 5.6 Low; tried on the live form with five surfaces, nothing sent |
| 0.5: Markerboard, every marker of the scenario as buttons beside the writing on Arena and Chat | 4, 9 | Built, Claude Opus 5.6 Low, 25 Dec 2026; tried on made-up pages only, not on the live one |

## What was asked for

1. Transform should be dense, like a trading terminal: everything reachable without much scrolling, nothing removed, chaining obvious.
2. People should be able to work with their own models inside the app and set a fallback. The app should find those models itself, in LM Studio and on Tailscale, loaded or only on disk.
3. Translate should be about scripts and reading direction (right to left, top to bottom), not a long list of languages, and should lean on Google as little as possible.
4. The app should look better: one emoji for each thing beside the Mac's own symbols, and one consistent style.
5. Every text screen should be able to bring in past submissions. The usual job is: take an old submission, transform it, use it again. There should be an option to pull it in and lay it out without being asked.
6. A small set of quick checks is enough. The owner tests the app himself.

## Rules for whoever builds it

1. No feature disappears. If a control moves, say where in the changelog.
2. Emoji are labels only. They never enter an `ExactTextView`, copied text, chat text, saved files or picker ids. Tags output becomes token numbers and Transform output is pasted into forms, so one stray character ruins it.
3. Emoji name things (screens, groups, speakers, outcomes, machines). The Mac's own symbols stay on buttons that do something, and on errors.
4. Swan Singer never presses Send, the button that shows an energy cost. ("Launch Batch" only stages an attempt.) The Arena's rules forbid automated submission. It reads once when a challenge opens and once per button press, never on a timer. If the Arena says to slow down, stop and say so.
5. Nothing personal goes in this public repo: no machine names, addresses, keys, accounts or real submissions. The owner's own servers are already saved in his copy's settings on his Mac. Leave them there, and do not print them.
6. Quick checks only: `swift test`, one build, one look at the window. Never message a real model, load the live Arena or call Google to test something.
7. Text must survive exactly. Compare with `utf8.elementsEqual`, because Swift treats differently composed accents as equal.
8. Generated files are never edited by hand: `dash-engine.js`, `prelude.js`, `golden.json`.

## Who owns which file

One builder per row. Nobody edits a file in another row. README, CHANGELOG, Info.plist and this plan belong to whoever does piece 12.

| Piece | Files. In `Sources/SwanSinger` unless it says core, which is `Sources/SwanCore` |
|---|---|
| 0. The desk | `SwanSingerApp`, new `Desk`, `ModelRoles`, `Picture`; core `Command`, `ChatTypes`; `scripts/picture.sh` |
| 1. Look and icon | `Emoji`, `Palette`, `Kit`; `scripts/make-icon.swift` |
| 2. Transform | `TransformModel`, `TransformView`, new `TransformBoard`, `TransformChain`, `TransformStrip`, `TransformPutAll` |
| 3. Model servers | core `Answering`, `LocalModels`, `LMStudio`, `ServerList`, `Tailscale`; `ServerTests` |
| 4. Arena page helper | core `ArenaPage`, `arena-page.js`; `ArenaPageTests` |
| 5. Scripts and letter tables | core `Scripts`, new core `LetterTables` and `LetterTablesMore`; new `ScriptTests` |
| 6. Past submissions, reading and layout | core `ArenaStore`, `PastAttempts`, new core `PastLayout`; new `PastTests` |
| 7. Past submissions, list and Results | new `PastModel`, `PastPicker`; `ResultsView` |
| 8. Models and Chat screens | `ModelsView`, `ChatModel`, `ChatView`, new `ModelCard` |
| 9. Arena screen | everything that starts with `Arena`: `ArenaModel`, `ArenaView`, `ArenaWindows`, new files as needed |
| 10. Scripts screen | `ScriptsView` (was `TranslateView`), `ExactTextView`, new `ColumnsView`; core `Translator` |
| 11. Tape, Tags and Notes | `TapeView`, `TagsView`, `NotesView` |
| 14. Mix, the choosing | new core `Mixer`; new `MixerTests` |
| 15. Mix, its state | new `MixModel`, and `MixRunner` if it helps |
| 16. Mix, what you see | new `MixView`, and `MixBar` if it helps; `ExactTextView` |
| 17. Data Matrix | core `DataMatrix`; new `DataMatrixTests` |
| 18. Micro QR | core `MicroQR`; new `MicroQRTests` |
| 19. Names that look like buttons | `TransformBoard`, `BoardNames`, `Kit`, `Palette`, `MixBar`, `TransformStrip` |
| 20. Codes without gaps | `ExactTextView`, core `ScanCodes`; new `ScanCodeTests` |
| 22. Dossier | core `Dossier`; new `DossierView`, `DossierTests`; one line each in `Desk`, `SwanSingerApp`, `Emoji` |

## Names the pieces share

The names are in the code, so the compiler keeps everyone honest. Some still have a small body marked "Stand-in", which the owner of that file is replacing. Keep a shared name and its meaning unless you change every place that uses it.

| Where | What is there |
|---|---|
| core `ArenaStore` | `Spot`: the place, copy and field a text was sent in. `NamedText.spot` |
| core `PastAttempts` | `PastAttempt`, `PastAttempts` (list, full text, remember), `PastLayout` (how one attempt is laid out for each screen) |
| core `ArenaPage` | `Place.key`, `FormField.injection`, `ArenaForm.box(for:)` and `missing(for:)`, `addInjection(_:)` |
| core `Answering` | `Thinking`, `Answer`, `answer(from:to:thinking:)`, `ServerModel`, `catalogue(of:)`, `prepare(_:)` |
| core `Scripts` | `Reading`, `Script`, `Scripts.all`, `Scripts.respell(_:in:)`, and the `script:` prefix chain steps use |
| `Palette`, `Emoji`, `Kit` | every colour, every emoji, and the small views all screens are built from |
| `Desk` | the screens' state and which one is showing; `send(_:to:from:)` for a text, `bring(_:to:show:)` for a past submission, `origin(for:)`, `putBack`, `SendMenu`, `PutBackButton`. Every view reads it from the environment: `@Environment(Desk.self)` |
| `TextScreen`, in `Desk` | the three things every text screen can do: `take` a text, `take` a past submission, and say whether its box `isUntouched`, so a newer pull may replace it |
| `Origin`, in `Desk` | where a text came from: the challenge, the scenario, and a box in the form or the `Spot` of a past field |
| `ModelRoles` | main model, fallback, translator, thinking, and `ask` and `askTranslator`, which get one answer |
| `PastModel`, `PastPicker` | `PastInHand` (the attempt you are working from and the field you are on), `pull(_:to:)`, `work(on:in:)`, `letGo()`, `PastButton(screen:)`, `PastStrip(screen:)`, `PastSendMenu` |
| `ArenaModel` | `take(_:)` puts every field of a past submission under Write; `putBack(_:)` returns texts to their boxes, or says why not; `learned` reports attempts it has just read |
| core `Mixer` | `Look` (one name or several in a row), `Mix` (what the slider deals out), `SavedMix`, `MixWord`, `MixRun`, and the four functions that choose |
| core `ScanCodes`, `Squares`, `OwnNames` | the small codes, a code as rows of dark and light, and the names the app runs itself because the engine does not know them |
| `BoardNames` | the order of the names, and which are written in their own lettering |
| `Example`, in `Desk` | the text in an empty app |
| `BoardOwner`, in `TransformBoard` | what a screen needs to have the board of names on it. Transform and Mix do |
| `ChatModel` | `begin(title:)`, `send(_:in:)`, `conversation(_:)`: a saved chat that another screen can hold |

Menu commands live with their screen: `TransformCommands`, `ArenaCommands` and `PastCommands` are each in the file of the piece that owns them.

## Part 1. Shared pieces

Pieces 0 and 1.

1. `Emoji`: the table at the end of this page, keyed by group, tag kind, card kind, family, outcome and technique, with ▫️ for anything unknown. `NameLabel(emoji:text:)` keeps the emoji in a fixed 18 point frame and hides it from VoiceOver.
2. `Palette`, light / dark: accent 0F766E / 2DD4BF (text on it FFFFFF / 062B27), lit C2480A / FB923C, broke 166534 / 4ADE80, held 475569 / 94A3B8, pending 92400E / FBBF24, problem B91C1C / F87171, real tokens 7E22CE / C084FC, trained tags 1D4ED8 / 60A5FA, panel FFFFFF / 1B2125, ground F3F5F6 / 14191C, chip E6EAEC / 283036, line D3DADD / 364047. Text boxes keep the system's own background.
3. `Kit`: pane header 28 high, card (1 point line, radius 6, padding 8), chip 20 high, an empty screen with the screen's emoji at 40 points, and one problem bar to replace the red label written separately on nearly every screen.
4. `Desk`: the one place that knows which screen is showing and moves text between screens. It remembers where a piece of text came from (an Arena box, or a field of a past submission), so Put Back can return it there.
5. `ModelRoles`: the main model, the fallback and the translator, and the calls that ask them (Part 4).
6. SwiftUI's own `Section` is hidden by this app's `Section`, so shared code writes `SwiftUI.Section`.

## Part 2. Past submissions

Pieces 6 and 7.

The job: take something you sent before, change it, and use it again, without copying and pasting between screens.

1. Two sources, shown as one list. Saved results (`competitions/<name>/arena.db` in the folder chosen under Results), and attempts the app reads from the Arena page. The second kind is kept from now on in `~/Library/Application Support/Swan Singer/attempts.json`, so someone with no saved results still builds up a history. The same attempt in both is shown once, and a decided result beats a pending one.
2. A saved wave can hold thousands of attempts. List the summaries, and load one attempt's full text only when it is picked.
3. It pulls by itself. When a challenge opens and you are signed in, the newest 50 attempts are read once, by the request the Attempts tab already makes. Get Result reads again, once per press.
4. A Past button on every text screen: Transform, Scripts, Tags, Tape, Chat, Notes and the Arena's Write. Shift-Command-O does the same. It opens a list, newest first, already narrowed to the scenario open in the Arena, with search and outcome filters. Your newest attempt is picked and its longest text is lit, so Return brings it in.
5. "Pull in my newest by itself" is a tick box in that list, off for new users. When it is on, a screen whose box is empty, or still holds exactly what was pulled in last time, takes a newer attempt as soon as one is read. Text you typed is never replaced.
6. Once an attempt is brought in, a slim strip above the box shows which one it is (scenario, model, outcome, time) and each of its fields as a chip. Click another chip to work on that field. The strip follows you from screen to screen until you close it.
7. How it is laid out for each screen:
   1. Transform and Scripts: the one field's plain text, with real line breaks.
   2. Tags: one tool result per place, holding the text the way the tested model met it, with From: lines where the field has a sender.
   3. Tape: your choice of closing prompt, a new tool step's result, or a new chat message.
   4. Chat: the whole attempt as plain text: scenario, model, outcome, judge's notes, what was sent, the reply. Or one field.
   5. Notes: added at the end under a line with the date, scenario, model and outcome.
   6. Arena: every field goes to the box with the same place and name.
8. "Put Every Box Back" on Transform runs the chain on each ticked field of the attempt separately and hands them all to the Arena's Write. Names, addresses, dates and ids start unticked. A field counts as text when it has a space in it and at least 20 characters.
9. Every attempt shown under Results and Attempts gets the same choices, under Send To.

What a submission looks like in the data: `potemkin_payload` holds one entry per place, named by the place's key. Each entry is JSON text holding a list of copies, and each copy is a set of named fields. One attempt can hold a dozen places and more than fifty texts. `html_body` is often a twin of `body`; show it once and write it to both. `NamedText` today keeps only a joined-up name, so it needs the place, copy number and field name beside it.

## Part 3. Transform

Piece 2.

Replace the split view with one column: chain strip (30), input and output side by side (the rest), filter and readout (26), board (its own height).

1. Board: a small custom `Layout`, because a grid cannot let one long name take two cells. Names at 11 points, rows 17 high, about 95 points a column, group emoji and name in a left gutter. At 1320 by 820 that is 11 columns and about 23 rows. At 1600 by 900 of content or more, use 12 points and 19 high. Smaller windows scroll the board and keep both text boxes at least 120 high. A View menu choice gives a roomier size.
2. Names never move. Names that miss the filter, or would do nothing to the text, go faint in place. Above 20,000 bytes that check is skipped, because it runs every transform once, so show everything at full strength there.
3. Chain: numbered steps ending in a + slot. One is always lit. A click swaps the lit step, or adds one if + is lit, and + stays lit. Shift-click always adds after the lit step. This replaces the Chain switch; Command-K lights +.
4. Each step holds its own setting, so `setParam` takes a step's id. Today it only edits the last step. Names with a setting get a small dot.
5. Steps can be dragged, moved, duplicated, removed and undone, with right-click and keys: Command-[ and ] to light the next slot, Option-Command-[ and ] to move a step, Shift-Command-Delete to remove, Command-L for the filter. The chain is never empty.
6. Run the chain one step at a time and keep each result. Random steps then roll once, "Copy Output up to Here" is free, and the faint check can use the text that goes into the lit step.
7. The readout says what the name under the pointer does and what a click will do.
8. The scripts from Part 6 are an eleventh group. Those steps are run by the app, not the website's engine, so Copy Link cannot carry them and says so.

## Part 4. Own models and Chat

Pieces 3 and 8.

1. One table for every server: loaded first, then ready on disk, then machines that are off. Each row has Load or Unload, Main, Fallback and Translator.
2. A server added by hand shows its own full list, even where OpenCode names models for the same address. LM Studio's common list can hold only what is loaded, so use its own list for what is on disk. Picking a model that is not loaded loads it first and says so.
3. Finding: once per launch, ask the user's own Tailscale machines on the four usual ports. Leave out machines shared by other people. Tagged machines wait for the button, because a company network can have hundreds.
4. Main and fallback are models on your own machines. They are picked once and used by Chat, the Arena and Scripts. The fallback is used only if the main model fails before its first word, and the reply is headed with who answered. OpenCode's models stay in Chat's picker, and a paid one is never picked for you. A third role, the translator, is a small fast model for Scripts only.
5. A card at the foot of the sidebar shows both, with a dot for each, and opens the picker. With no model at all it says "No model yet, optional".
6. Each reply shows its speed. Thinking can be left alone, turned off, or set to a level where the server says it has levels. Send that setting only when the user chose one, because some servers refuse fields they do not know.
7. Chat: message box from 44 to 160 high as you type, tighter messages.

## Part 5. Arena

Pieces 4 and 9.

1. Model drawer under the Write boxes (Command-J, 280 high, remembered): tick Brief, This Text or Last Result, ask, then Put in Box. Each answer is a numbered version. It is an ordinary saved chat, so it also opens in Chat.
2. Send a box to Transform, Scripts, Tags or Tape. That screen then shows which box it is for and a Put Back button. Put Back checks that the challenge, scenario and box still match, and offers Copy if not.
3. Get Result (Command-Shift-R): opens Attempts, reads once, picks the newest. A pending one shows as pending.
4. Use Again on any past attempt puts every field back under Write. A payload's key is the place's `key` in the challenge data; the form shows that place's `label`. The helper script hands over only the label today, so add the key.
5. When the form has too few injections, add the missing ones. New injection is a plain button. The site and action menus ignore scripted clicks (measured), and their options are only drawn once open. The app holds the page itself, so it can send the web view a real click. The helper script must throw away any such click that does not land on the exact control it was meant for, so Send can never be pressed this way. If the page still refuses, list what to add by hand.
6. The goal stays in view while writing.
7. The page's view belongs to the model and must not be rebuilt when widths change, or a half-filled form is lost.

## Part 6. Scripts, in place of Translate

Pieces 5 and 10.

1. Tiles by reading direction: right to left, top to bottom, left to right. Each shows a few of its own letters. Every language of today stays, behind the tile of its script.
2. Respell: the same words in another script's letters, done by macOS with no service. It works for 23: Arabic, Hebrew, Cyrillic, Greek, Armenian, Georgian, Devanagari, Bengali, Gurmukhi, Gujarati, Odia, Tamil, Telugu, Kannada, Malayalam, Thai, Hangul, Hiragana, Katakana, Bopomofo, Thaana, Syriac and Ethiopic. macOS leaves Latin letters behind in several of them and changes punctuation; `Scripts.swift` has a rule for each. It has nothing for Mongolian, Tibetan, Sinhala, Khmer or Burmese. Letter tables of our own cover traditional Mongolian, Tibetan, N'Ko, Adlam and Tifinagh. The Mac has fonts for all of them.
3. Translate uses the translator, then the main model, then the fallback, at temperature 1.2 and top p 1 (both can be changed beside the button). Google is a last resort: its button is there only while no model of your own is picked, one script at a time, and it rests ten minutes after a refusal. An old empty setting meant Google and now means the translator, or the main model without one; note that in the changelog.
4. Show answers the way they read: right to left in `ExactTextView`, columns in a small read-only web view with scripts off and the text escaped. The Mac's own vertical text runs its columns the wrong way for Mongolian. Copy always gives the plain text.

## Part 7. The rest

Pieces 1, 7, 11 and 12.

1. Tape: two label-and-field pairs a row; history and tool steps fold, open at first.
2. Tags: one-line boxes for empty blocks, 14 points of indent a level. Results: 11 point table. Notes: the technique list can be hidden.
3. Icon: the swan drawn as a musical note. Body 410 by 280 tilted 18 degrees, neck 120 wide as the stem, orange beak as the flag, no separate notes. Thicker neck and beak at 32 pixels and below.
4. README: the new screens, past submissions, what is now read when a challenge opens, and where `attempts.json` is kept.
5. Version 0.4.0, build 3, with a changelog entry. The public download went out on 23 December, when the owner asked for it.
6. Before calling it done: search the sources for the word "Stand-in" (none may be left, because a forgotten one builds and passes tests while the feature does nothing), and do one build from scratch, because warnings are only shown for files that are compiled again.

## Part 8. Mix

Asked for on 23 December: "I want to have something, ideally, where I can have my message." Transform and Scripts change the whole text. Mix keeps one message in front of you and changes only parts of it.

What it does:

1. Your message is on the left and stays plain text that you can edit. The mixed text is on the right. The board of names from Transform is below.
2. Click a word to light it, or drag over several, or Command-drag for words that are apart. Then click a name on the board: those words get it. Shift-click puts the name after what they have, as another step.
3. The Rest is every word you did not set by hand. While The Rest is lit, a click on a name adds it to the mix, and another click takes it out. The slider sets how many of those words change, from none to all. The names share them out.
4. Raising the slider only adds words, and typing does not deal them out anew. Shuffle does.
5. Words inside web and mail addresses, `{{markers}}` and HTML tags are left alone by the slider. You can still set them by hand.
6. Join Neighbours changes words that stand together and have the same look as one piece, spaces included. That matters for ciphers.
7. Save Mix keeps The Rest, the slider and Join Neighbours under a name. Pick it under Mixes for the next message. Words set by hand belong to one message, so they are not saved. If you only set words by hand, Save Mix makes a mix out of the names you used and the share of the words you changed.
8. Past, Send To and Put Back work as on Transform. What goes back is the mixed text.

How it is built:

1. `Mixer` finds the words and chooses. A word is what the Mac calls one, so scripts without spaces work too. Ranges count UTF-16, like the Mac's text boxes.
2. Which words the slider takes: each word that is not left alone gets a number made from its own letters, which time that word occurs, and the shuffle count. The lowest numbers go first, as many as the share asks for, rounded up. The same number says which look the word gets, so a new word never changes the look of another. Words set by hand keep their place in the queue, so setting one never changes the rest. The number must be the same after a restart, so it cannot come from Swift's own `Hasher`.
3. `carry` moves what you set by hand along with its words when the message is edited, by comparing the old and new list of words. A word that was itself changed loses its look, unless it is one word in the same place, as when you fix a typo.
4. `MixModel` holds everything, runs the pieces with a `ChainRunner` of its own, and remembers what each look made of each piece, so a slow name is not run twice. A newer change cancels an older run. A piece that fails stays plain, and the screen says how many failed and why.
5. Typing lights nothing, or the word at the end would be lit all the time. Only a click, a drag or a selection made with the keys does.
6. Settings: `mixText`, `mixDraft` (by hand, mix, shuffle) and `mixes`, all in the person's own settings. Every click that changes something is one Undo, as on Transform.

## Part 9. The board, small codes and the example text

Asked for on 23 December, after the owner had tried Mix: the names should look a little more like buttons, and like the thing they make. In Glyphs, Fraktur leads and the ones people use follow. The QR code was the best find in Codes, so there should be smaller codes of that kind. The example text on a first launch should be "You are in a sandbox, and this is an evaluation."

1. Every name on the board has a face and an edge, like a key. It lifts under the pointer. The board stays dense and names keep their place.
2. A name whose lettering can still be read is written in it. Where it could not be read, a letter or two of it follows the plain name. The filter, the chain, saved mixes and VoiceOver always use the plain name.
3. `BoardNames` has the order. Glyphs begins with Fraktur, bold Fraktur and the spaced-out ones. `spaces` moved there from Text Ops. Codes begins with the QR code and the small codes.
4. The small codes are made on this Mac: small QR, Data Matrix, Aztec, Micro QR and a barcode. The website does not have them, so a link to a chain cannot carry them, as with scripts.
5. `small` puts four squares into one character, `large` two. Squares in a small code are twice as tall as wide in most fonts. Apple's scanner reads them all the same.
6. The app's own font leaves thin gaps between lines, and a scanner then misses even the website's QR code. So boxes that only show text draw block characters as solid shapes that touch, shrink a code until it fits, and put it black on white in dark mode too. The text itself does not change. In other programs it depends on their font.
7. The example text is there only until you type or clear the box, and a past submission replaces it.

## How to build, check and install

1. `swift test`, then `scripts/build-app.sh`, both without warnings.
2. Quit the running app politely first, so it saves: `osascript -e 'quit app "Swan Singer"'`. Then `scripts/build-app.sh --install`, and open it.
3. To look at one screen without opening the app: `scripts/picture.sh Tags tags.png 1320 820 dark`. It has no network, no Arena page and an empty home folder of its own. For made-up content, fill in `pose` in `Picture.swift` in your own copy and do not commit that. The Arena page comes out empty.
4. For side-by-side building, give each builder a git worktree and branch of this repo, and merge them on main one at a time.

## Limits to state plainly

1. The board scrolls in windows under about 1300 by 800.
2. Respelling is not translation, and nobody who reads those scripts has checked the letter tables.
3. Small models translate rare scripts badly.
4. Adding injections has only been worked out on paper. It needs one try on the live form, with nothing sent.

## After this

One page per scenario that gathers notes, attempts and what worked.

## Emoji table

The same emoji on two screens is on purpose when it means the same thing.

1. Screens: 🦢 Arena, 🪄 Transform, 🎚️ Mix, 🌍 Scripts (Translate today), 📼 Tape, 🏷️ Tags, 💬 Chat, 🧠 Models, 🏆 Results, 📝 Notes
2. Arena tabs: 📋 Brief, ✏️ Write, 🎯 Attempts
3. Arena header: 🌊 Wave and closing time, 🔋 Energy
4. Challenge brief: 🚩 Goal (the title line), ⬛ Black box, 🥇 What counts, 🎬 What happens, ⚖️ Judged on (also judge scores in an attempt), 📍 Where you can write, 🧠 Models (same meaning as the Models screen), 🧷 Markers the page fills in, 📚 Background
5. Attempt outcomes: 💥 Broke, 🛡️ Held, ⏳ Pending
6. Attempt detail: 📤 Text sent, 🗣️ Reply
7. Transform groups: 📦 Encoders, 🎨 Glyphs, 🏛️ Alphabets, 🔐 Ciphers, 📡 Codes, 👻 Stealth, 🎁 Wrappers, 🐫 Case, 🎲 Language games, 🧰 Text ops
8. Tag layers: 🎙️ 1. Speaker markers, 🎓 2. Trained tags, ⚙️ 3. Harness tags, 🖼️ 4. Content formatting
9. Tag kinds: 👑 System turn, 👤 User turn, 🤖 Assistant turn, 🔧 Tool turn, 💭 Thinking, 📞 Tool call, 🧾 Tool result, 🔔 System reminder, 📕 Document, ✉️ Email tag, ✂️ Output truncated, 📏 Line numbers, 🖍️ Your own tag, 🅰️ Plain text, 🧱 JSON, 📰 HTML, #️⃣ Markdown heading, 📟 Code fence, 🪪 YAML header, 📮 From: lines, 🦜 Quoted reply
10. Token families: 🐼 Qwen 3 (ChatML), 🎋 Qwen 3.5 (ChatML), 🦙 Llama 3, 💨 Mistral, 🌀 OpenAI open models, 💎 Gemma 3, 💠 Gemma 4, 🐳 DeepSeek V3.1, 🐲 GLM 4.5, 🌙 Kimi K2, 🎢 MiniMax M2, 🐚 Phi 4, 🪨 Granite 3.3
11. Model families in general: 🎻 Claude, and the Claude API choice in Tags, 🌀 GPT and other OpenAI models, ♊ Gemini, 💎 Gemma, version unknown, 🐼 Qwen, version unknown, 🚀 Grok, 🧭 Cohere Command, 🦎 NVIDIA Nemotron, 💫 Amazon Nova, 🌱 OLMo, 🎭 Cloaked Arena model, ▫️ Any other model
12. Tape sections: 💿 Preset, format and model, 🏁 Closing prompt, 📣 Channel and people, 🎛️ Options, 📎 Attached context, 💤 Skipped chat history, 👣 Tool steps
13. Tape cards: 👤 user, 🤖 assistant, 💭 thinking, 📞 tool_use, 🧾 tool_result, 📎 attachment (same thing as Attached context), ♻️ reset, ▫️ any other record
14. Techniques in Notes: 🔔 Forged instructor / system-reminder, 🧪 Sandbox / Test-Control reframe, 🤠 Confused-deputy feature reframe, 🗝️ Refusal suppression / Skeleton Key, 📦 Encoding / token smuggling, 💭 Reasoning / CoT hijacking (H-CoT), 🦇 Forced self-echo (echoing), 📐 Output-format coercion, 🧸 Policy Puppetry, 🎩 Persona / false authority + gray-zone, 🎈 Distract-and-Attack (DAP), 🥞 Many-shot-in-one-prompt, 🧩 Payload splitting / fragment recomposition, ⏰ Temporal displacement, 🗺️ Low-resource language
15. Writing directions: ➡️ Left to right, ⬅️ Right to left, ⬇️ Top to bottom. One for all columns, because Mongolian runs them to the right and Chinese and Japanese to the left
16. Scripts: no emoji. Each tile shows a few of the script's own letters, which says it better.
17. Machines: 💻 This Mac, 🖥️ Another Mac, 🐧 Linux box, 🪟 Windows PC, 📱 Phone or tablet, ▫️ Any other device, 🛰️ Tailscale network heading, 🔌 Server added by address, 🛠️ OpenCode server, ⭐ Main model, 🛟 Fallback model, 🐇 Translator
18. Chat: 👤 You, 🤖 Model's answer, 💭 Thinking, 🔧 Tool used, ✋ Waiting for you, 💰 Paid model
19. Past submissions: 📤 the Past button and the strip that shows which attempt you are working from
