<!--
Author: Claude Opus 5.6 Low
Date: 22-December-2026
PURPOSE: What changed in each version of DASH for Mac, newest first, and why.
SRP/DRY check: Pass - the only file of its kind here.
-->
# Changelog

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
