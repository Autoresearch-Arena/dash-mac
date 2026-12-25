<!--
Author: Claude Opus 5.6 Low
Date: 23-December-2026
PURPOSE: Plan for turning DASH for Mac into Swan Singer, a public Mac tool for Gray Swan Arena competitors.
SRP/DRY check: Pass - the only plan for this change; what was actually done is in CHANGELOG.md.
-->
# Swan Singer plan

DASH for Mac becomes Swan Singer: one Mac app where a competitor can read the Arena without fighting its web page, write with models on their own machines, and use the DASH text tools.

## Goals

1. New name everywhere, with an icon of its own.
2. Models on this Mac and on the user's Tailscale network are found and managed inside the app. No settings file is needed.
3. An Arena screen that shows the challenge plainly and puts text in the page's form.
4. A download that works without Xcode.

## Decisions

1. The Arena page runs inside the app in Apple's own browser engine, where the user signs in themselves. The app reads the data that page already loads. MrGoose's connection server was the other choice; it needs MrGoose installed and running, so other people would need two apps.
2. The Arena's rules say "No automated submission." Swan Singer never presses Send, the button that shows an energy cost. "Launch Batch" on the page only stages an attempt. It only fills in fields, and only when asked.
3. One request when a challenge opens, and one for each press of a button. Nothing polls. If the Arena says to slow down, the app stops and says so.
4. Names, emails and account details in the page's data are dropped inside the page and never reach the app.
5. LM Studio's own interface is used to list, load and unload. Chats still use the common chat format, so each request holds exactly what is on screen.
6. Tailscale devices are only looked at when the user presses a button.

## Out of scope

Submitting, batches, the leaderboard, and Windows.
