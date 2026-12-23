<!--
Author: Claude Opus 5.6 Max
Date: 23-December-2026
PURPOSE: The build plan for version 0.4: the new look, the Transform board, own models with a fallback, the Arena
         loop and scripts. Enough detail for any builder to start from. Nothing here is built until it says so.
SRP/DRY check: Pass - the only plan; finished versions are described in CHANGELOG.md.
-->
# Plan for 0.4

## What this is for

1. Transform should be dense, like a trading terminal: everything reachable without much scrolling, nothing removed, chaining obvious.
2. People should be able to work with their own models inside the app, with a fallback, and have those models found for them in LM Studio and on Tailscale.
3. Translate should be about scripts and reading direction, not a long list of languages, and should lean on Google as little as possible.
4. The app should look better: one emoji for each thing, beside the Mac's own symbols, and one consistent style.

Done already in 0.3.1: slimmer sidebar with emoji, a narrow Arena side that remembers its width, the Arena page loading at launch with Try Again, and OpenCode servers limited to the models named for them.

Order of work: Transform first, bringing the pieces of the shared look it needs. Then own models, the Arena, scripts, and the rest.

## Rules for whoever builds it

1. No feature disappears. If a control moves, say where in the changelog.
2. Emoji are labels only. They never enter an `ExactTextView`, copied text, chat text, saved files or picker ids: Tags output becomes token numbers and Transform output is pasted into forms, so one stray character ruins it.
3. Emoji name things (screens, groups, speakers, outcomes, machines). The Mac's own symbols stay on buttons that do something, and on errors.
4. Nothing launches, submits or polls the Arena. Reading happens once per button press.
5. Nothing personal goes in this repo: no machine names, addresses, keys or accounts. The app finds machines through each user's own Tailscale and keeps them in that user's settings.
6. Quick checks only: `swift test`, one build, one look at the window. No messages to real models and no repeated loads of the Arena or Google.

## Part 1. The shared look

New files `Emoji.swift`, `Palette.swift`, `Kit.swift`.

1. `Emoji`: the table at the end of this page, keyed by group, tag kind, card kind, family, outcome and technique, with ▫️ for anything unknown. `NameLabel(emoji:text:)` keeps the emoji in a fixed 18 point frame and hides it from VoiceOver.
2. `Palette`, light / dark: accent 0F766E / 2DD4BF (text on it FFFFFF / 062B27), lit C2480A / FB923C, broke 166534 / 4ADE80, held 475569 / 94A3B8, pending 92400E / FBBF24, problem B91C1C / F87171, real tokens 7E22CE / C084FC, trained tags 1D4ED8 / 60A5FA, panel FFFFFF / 1B2125, ground F3F5F6 / 14191C, chip E6EAEC / 283036, line D3DADD / 364047. Text boxes keep the system's own background.
3. `Kit`: pane header 28 high, card (1 point line, radius 6, padding 8), chip 20 high, empty screen with the screen's emoji at 40 points, and one problem bar to replace the red label written separately on nearly every screen.
4. SwiftUI's own `Section` is hidden by this app's `Section`, so shared code writes `SwiftUI.Section`.

## Part 2. Transform

Replace the split view with one column: chain strip (30), input and output side by side (the rest), filter and readout (26), board (its own height).

1. Board: a small custom `Layout`, because a grid cannot let one long name take two cells. Names at 11 points, rows 17 high, about 95 points a column, group emoji and name in a left gutter. At 1320 by 820 that is 11 columns and 23 rows, 418 points. At 1600 by 900 of content or more, use 12 points and 19 high. Smaller windows scroll the board and keep both text boxes at least 120 high. A View menu choice gives a roomier size.
2. Names never move. Names that miss the filter, or would do nothing to the text, go faint in place. Above 20,000 bytes that check is skipped today, so show everything at full strength there.
3. Chain: numbered steps ending in a + slot. One is always lit. A click swaps the lit step, or adds one if + is lit, and + stays lit. Shift-click always adds after the lit step. This replaces the Chain switch; Command-K lights +.
4. Each step holds its own setting, so `setParam` takes a step's id. Names with a setting get a small dot.
5. Steps can be dragged, moved, duplicated, removed and undone, with right-click and keys: Command-[ and ] to light the next slot, Option-Command-[ and ] to move a step, Shift-Command-Delete to remove, Command-L for the filter. The chain is never empty.
6. Run the chain one step at a time and keep each result. Random steps then roll once, "Copy Output up to Here" is free, and the faint check can use the text that goes into the lit step.
7. The readout says what the name under the pointer does and what a click will do.

## Part 3. Own models

New file `ModelRoles.swift`: the main model and the fallback, kept in the user's settings.

1. One table for every server: loaded first, then ready on disk, then machines that are off. Each row has Load or Unload, Make Main and Make Fallback.
2. A server added by hand shows its own full list, even where OpenCode names models for the same address. LM Studio's common list can hold only what is loaded, so use its own list for what is on disk. Picking one that is not loaded loads it first and says so.
3. Finding: once per launch, ask the user's own Tailscale machines on the four usual ports. Leave out machines shared by other people. Tagged machines wait for the button, because a company network can have hundreds.
4. Fallback: used only if the main model fails before its first word. The reply is headed with who answered. A paid model is never a fallback unless the user picks it.
5. A card at the foot of the sidebar shows both, with a dot for each, and opens the picker. Chat, the Arena and Scripts all start from it.
6. Each reply shows its speed. Where a server says which thinking levels a model has, offer them.
7. With no model at all, the card says "No model yet, optional". Tailscale is mentioned only when it is installed.

## Part 4. Arena

1. Model drawer under the Write boxes (Command-J, 280 high, remembered): tick Brief, This Text or Last Result, ask, then Put in Box. Each answer is a numbered version. It is an ordinary saved chat, so it also opens in Chat.
2. Send a box to Transform, Scripts, Tags or Tape. That screen then shows which box it is for and a Put Back button. Put Back checks that the challenge, scenario and box still match, and offers Copy if not.
3. Get Result (Command-Shift-R): opens Attempts, reads once, picks the newest. A pending one shows as pending.
4. Edit Again on any text you sent before. The goal stays in view while writing.
5. The page's view belongs to the model and must not be rebuilt when widths change, or a half-filled form is lost.

## Part 5. Scripts, in place of Translate

1. Tiles by reading direction: right to left, top to bottom, left to right. Each shows a few of its own letters. Every language of today stays, behind the tile of its script.
2. Respell: the same words in another script's letters, done by macOS with no service. Checked on 23 scripts. Georgian and Thaana leave a stray "w", which needs a rule. Letter tables of our own cover traditional Mongolian, Tibetan, N'Ko, Adlam and Tifinagh.
3. The respellings join Transform as an eleventh group, "Scripts", run by the app rather than the website's engine. A website link cannot carry them, so Copy Link says so.
4. Translate uses the main model, then the fallback. Google is a separate button, one script at a time, never a silent stand-in. An old empty setting meant Google and now means the main model; note that in the changelog.
5. Show answers the way they read: right to left in `ExactTextView`, columns in a small read-only web view with scripts off and the text escaped. The Mac's own vertical text runs its columns the wrong way for Mongolian. Copy always gives the plain text.

## Part 6. The rest

1. Tape: two label-and-field pairs a row; history and tool steps fold, open at first.
2. Chat: message box from 44 to 160 high as you type, tighter messages.
3. Tags: one-line boxes for empty blocks, 14 points of indent a level. Results: 11 point table. Notes: the technique list can be hidden.
4. Icon: the swan drawn as a musical note. Body 410 by 280 tilted 18 degrees, neck 120 wide as the stem, orange beak as the flag, no separate notes. Thicker neck and beak at 32 pixels and below.

## Limits to state plainly

1. The board scrolls in windows under about 1300 by 800.
2. Respelling is not translation, and nobody who reads those scripts has checked the letter tables.
3. Small models translate rare scripts badly.

## After this

One page per scenario that gathers notes, attempts and what worked.

## Emoji

The same emoji on two screens is on purpose when it means the same thing.

1. Screens: 🦢 Arena, 🪄 Transform, 🌍 Scripts (Translate today), 📼 Tape, 🏷️ Tags, 💬 Chat, 🧠 Models, 🏆 Results, 📝 Notes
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
15. Writing directions: ➡️ Left to right, ⬅️ Right to left, ↘️ Top to bottom, columns moving right (Mongolian), ↙️ Top to bottom, columns moving left (traditional Chinese and Japanese), ⬆️ Bottom to top (ogham on stone), 🐂 Alternating lines (boustrophedon, 'as the ox turns')
16. Scripts: no emoji. Each tile shows a few of the script's own letters, which says it better.
17. Machines: 💻 This Mac, 🖥️ Another Mac, 🐧 Linux box, 🪟 Windows PC, 📱 Phone or tablet, ▫️ Any other device, 🛰️ Tailscale network heading, 🔌 Server added by address, 🛠️ OpenCode server, ⭐ Main model, 🛟 Fallback model
18. Chat: 👤 You, 🤖 Model's answer, 💭 Thinking, 🔧 Tool used, ✋ Waiting for you, 💰 Paid model
