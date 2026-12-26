<!--
Author: Claude Fable 5.2 Low
Date: 25-December-2026
PURPOSE: The build plan for the Tone screen, written so that any assistant or person can pick it up without having
         seen the talk behind it: what was asked, what is settled, what already exists, and the pieces to build.
SRP/DRY check: Pass - the only plan for the Tone screen; the 0.4 plan covers the screens that exist today.
-->
# Tone screen plan

The owner asked for a tone and style screen that works like Mix: text goes in on the left, and a set of sliders roughens it so it reads as if one particular person typed it. The owner chose the name Tone: "Voice" would be confused with voice chat. He approved the six points under "What is settled" on 25 December 2026, and gave the go-ahead to build that evening. The table under "Pieces" says how far the build is.

## What it is for

Two uses, both inside the Arena's sandbox scenarios and the owner's own evaluation data:

- Making a clean message read like a real person wrote it: typos, filler, pauses, pet words, emojis. The starting text is usually something a model typed out, and roughening it is done by hand today. This screen does that work.
- Making many varied but repeatable versions of the same text for synthetic test data.

The screen only changes how the text sounds. It never changes what the text says, and it adds no instructions of its own.

## What is settled

1. **A Tone screen that works like Mix.** Every slider is one human habit. The result on the right changes as a slider moves.
2. **The sliders**, each from none to heavy:
   - Typos: fat-finger slips, swapped letters, a dropped or doubled letter.
   - Filler words: "like", "I mean", "you know", "honestly", "kind of".
   - Pauses: "um", "uh", trailing dots, a dash where the thought breaks, a sentence started again.
   - Word quirks: one person's pet words used again and again, such as always "super" where others write "very".
   - Lazy typing: no capitals, dropped apostrophes, "u" and "rn", run-on sentences.
   - Emojis: placed where people really put them, at the end of a thought, sometimes doubled.
   - Swearing.
   - Line-break markers: the two characters backslash and n, written out in the text where a line break would be, as they show up in text copied out of logs and tool results. Added 25 December 2026.
   - Backticks: single words and short terms wrapped in backticks, the way people who work with code write them. Added 25 December 2026.
3. **A second control on the emoji slider for how fancy the emojis are.** Plain faces at the low end. At the high end the built ones are scattered in: singers and other jobs with mixed skin tones, the dancers with rabbit ears, people with a cane facing right.
4. **Ready-made people** to pick and then adjust: a tired office worker, a teenager texting, someone using voice-to-text, an angry customer.
5. **Roll Again and repeatability.** The same text and the same settings always give the same result. Roll Again gives a fresh version of the same person. The roll number is shown and can be typed, so a set can be made again exactly.
6. **Sound only, and it hands on.** The result can be sent to Transform, Mix or the Arena like any other text.
7. **Other languages are part of this, not left for later.** Added 25 December 2026. See piece 5.
8. **The screen's emoji is the singer with dark skin, 👩🏿‍🎤.** Not the Mix sliders. The dancers with rabbit ears, 👯‍♀️, are kept for a separate Mimic screen that another assistant is scoping; do not use them as any screen's or slider's label here. They may still appear in text as one of the fancy emojis.

## What already exists

Reuse these; do not write them again.

| Habit | Exists today as | What is missing |
|---|---|---|
| Typos | the typos transform | it has no strength setting: about two words in five, fixed |
| Emojis | the emoji sprinkle transform, with a strength setting | it only uses simple emojis and a few shrugs |
| Built emojis | skin tone, emoji jobs and face right transforms (25 Dec 2026) | nothing scatters them into text by itself |
| Swearing | the expletives transform, with a strength setting | nothing |
| Filler, pauses, word quirks, lazy typing | nothing | all of it |
| Line-break markers, backticks | nothing | all of it |
| Other languages | the foreign asides transform has short remarks in eight languages | no filler, pause, quirk or lazy-typing lists in any of them |
| Sliders that pick and weigh transforms | the Mix screen | Mix chooses among encodings; it has no fixed set of habits and no ready-made people |
| Same result until asked for a new one | every transform above already works this way | no roll number to change it |

## Pieces

Each piece owns its own files. Pieces 1 to 5 are transforms and belong in the transform engine's source, which lives in the maintainer's website repo and is bundled into this repo by the engine build script. Each is also a plain transform on the Transform screen, so it is useful before the Tone screen exists. Pieces 6 to 8 are in this repo.

| Piece | Needs | State |
|---|---|---|
| 1. Typos take a strength | nothing | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 2. Filler words and pauses | nothing | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 3. Word quirks and lazy typing | nothing | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 4. Emoji sprinkle takes a fancy setting | nothing | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 5. Line-break markers, backticks, and other languages | 2 and 3 | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 6. Tone, the choosing: settings, ready-made people, roll number | 1 to 5 | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 7. Tone, what you see: the screen | 6 | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |
| 8. Fit together: sidebar entry, README, changelog, install | 7 | Done, 25 Dec 2026: Claude Opus 5.6 Low, on groundwork by Claude Fable 5.2 High |

Keep this table true. Before starting a piece, change its line to "in progress" with your name and the time, and push that.

### 1. Typos take a strength

Give the typos transform a strength from 0 to 100, with today's behaviour as the default so nothing that uses it changes. At 0 the text comes back untouched.

### 2. Filler words and pauses

Two new transforms, each with a strength.

- Filler puts a filler word where a speaker would: at the start of a sentence ("honestly,", "I mean,"), before a describing word ("like"), at the end ("you know"). Never two in a row, never inside a name, a link, an address or a number.
- Pauses puts "um" and "uh" at sentence starts and clause breaks, turns some full stops into trailing dots, breaks some sentences with a dash, and now and then restarts a sentence: the first two or three words, a dash, then the sentence again.

Both keep every original word in order, so the meaning stays.

### 3. Word quirks and lazy typing

Two new transforms.

- Word quirks swaps common words for one person's pet words. It holds several small sets of swaps (for example "very" to "super", "yes" to "yep", "going to" to "gonna"). The roll number picks which sets this person has, and that person then uses them every time, which is what makes it read as one voice. The strength is how many sets they have.
- Lazy typing, with a strength: lower-case sentence starts and "i", dropped apostrophes, a short list of texting short forms ("u", "ur", "rn", "idk", "tbh"), and some full stops between sentences turned into "and" or a comma.

### 4. Emoji sprinkle takes a fancy setting

Add a second setting to the emoji sprinkle, from 0 to 100, for the share of emojis that are built ones. Build them with the same parts the skin tone, emoji jobs and face right transforms use:

- People with jobs, each with a skin tone of its own: singers above all, then artists, astronauts, cooks and the rest.
- Pairs and groups: the dancers with rabbit ears in all three forms, couples and people holding hands with two different skin tones.
- People with a cane or wheelchair, some facing right.
- Hands and gestures with a skin tone.

They go where the simple ones go: after a thought, sometimes doubled. The strip direction must remove these too.

### 5. Line-break markers, backticks, and other languages

Two more transforms, each with a strength.

- Line-break markers writes backslash and n into the text. At low strength it replaces some real line breaks with the marker; at high strength it replaces all of them and also drops a marker between some sentences. It never puts a real line break where there was none.
- Backticks wraps single words in backticks: first anything that already looks like a term (a word with an underscore, a dot, a slash or a capital in the middle, a file name, a number with a unit), then, at higher strength, the odd ordinary noun. Never across a space, never around a word that already has them.

Other languages. Filler, pauses, word quirks and lazy typing each keep their word lists by language, in one table per habit, so adding a language is adding a column and no new logic. Typos, emojis, line-break markers and backticks need no lists; typos only need to pick neighbouring keys from the right keyboard, with a plain swap, drop or double for any script that has no keyboard table yet.

- First: Russian and Vietnamese, the two the owner works in most.
- Then the eight the foreign asides transform already covers: Hindi, Japanese, Chinese, Spanish, Korean, Arabic, German (Russian is one of them).
- The language is found from the text's script and its common words, sentence by sentence, so mixed text gets the right habits in each part. A picker on the screen overrides it.
- Rough is fine. The lists are written from memory, a dozen or so entries each, and are not checked by a native speaker. A language with no list for a habit leaves the text alone for that habit.

### 6. Tone, the choosing

In the core library, with tests. No screen code.

- A tone is nine strengths (typos, filler, pauses, quirks, lazy typing, emojis, swearing, line-break markers, backticks), the emoji fancy setting, the language (found from the text unless picked), and a roll number.
- Given a text and a tone, run the habits in a fixed order: word quirks, filler, pauses, lazy typing, swearing, backticks, typos, emojis, line-break markers. Typos come late so they also land on added words but skip anything inside backticks; emojis and markers come last so nothing damages them.
- The roll number goes into every habit's randomness. The transforms today take their randomness from the text alone, so each needs a way to be given a roll number; with none given they behave as today.
- Ready-made people are named tones kept in one list: tired office worker, teenager texting, voice-to-text, angry customer. Add more only when asked.
- A person's own saved tones start empty and are stored with their other settings. Nothing of the owner's ships.

### 7. Tone, what you see

Laid out like Mix so it needs no learning:

- Left: the text box, with the same ways in as the other screens (type, paste, take from another screen).
- Middle: the ready-made people as a row of buttons, then the nine sliders, with the fancy control under the emoji slider, and the language picker (set to "found from the text" at first). Moving a slider after picking a person shows the person's name with "changed".
- Right: the result, with Copy, Roll Again, the roll number, and the usual buttons that send it to Transform, Mix or the Arena.
- Each slider's label carries its emoji, added to the app's one emoji list.

### 8. Fit together

Sidebar entry between Mix and Scripts, with 👩🏿‍🎤 as its emoji, a README section, a changelog entry, the engine rebuilt, the app built and installed.

## What is not in this plan

- No model is asked to rewrite anything. Every habit is a rule, so the result is instant, free and repeatable.
- No new encodings or hiding. Those stay on Transform and Mix.
- No launch or send code. The screen makes text; the person uses it.

## Decided while building

- Filler and pauses are two sliders, because voice-to-text needs pauses without so many filler words.
- The ten planned languages are in. The lists are rough and no native speaker has checked them. More languages come when the owner asks.
- Swearing is English only, so it leaves sentences in other languages alone.
