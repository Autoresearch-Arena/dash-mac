<!--
Author: Claude Opus 5.6 Max
Date: 23-December-2026
PURPOSE: Where an assistant starts in this repo: what it is, where the current plan is, and the rules that matter most.
SRP/DRY check: Pass - pointers only; the plan, the README and CODING_STANDARDS.md hold the detail. CLAUDE.md imports it.
-->
# Start here

Swan Singer is a native Mac app for people competing in Gray Swan Arena, a public AI safety competition. The [README](README.md) says what it does.

1. **What to work on:** [plans/23-Dec-2026-version-0.4-plan.md](plans/23-Dec-2026-version-0.4-plan.md). Its "Where this stands" table says what is done, what is taken and what is next. Claim a part there before you start it, and keep the table true.
2. **How to write code here:** [CODING_STANDARDS.md](CODING_STANDARDS.md). Every code file has the short header, and every change in behaviour gets a [CHANGELOG](CHANGELOG.md) entry.
3. **How to check it:** `swift test`, then `scripts/build-app.sh`, both without warnings. Never test against the live Arena, a real model or Google.
4. **This repo is public.** No machine names, addresses, keys, accounts or real submissions, in code, commits or plans.
5. **Swan Singer fills in fields; the person presses Send.** On the Arena page, "Launch Batch" sends nothing: it only stages the attempt. The attempt goes in only when someone presses Send, the button that always shows an energy cost. Go by the energy cost, not the word: some challenge pages label that same button "Launch", with the cost beside it. "Submit Break", which hands in a finished attempt, is the person's to press too. The Arena asks competitors to do that by hand, so the app has no code that presses Send.
6. **Never edit by hand:** `dash-engine.js`, `prelude.js` and `golden.json`. They are generated.
7. **Commit and push as you go**, so the next person can carry on from where you stopped.
