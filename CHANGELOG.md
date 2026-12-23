<!--
Author: Claude Opus 5.6 Low
Date: 23-December-2026
PURPOSE: What changed in each version of Swan Singer, newest first, and why.
SRP/DRY check: Pass - the only file of its kind here.
-->
# Changelog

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
- Limits: it never launches or submits, because the Arena's rules forbid automated submission.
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
