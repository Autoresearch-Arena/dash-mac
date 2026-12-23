<!--
Author: Claude Opus 5.6 Low
Date: 23-December-2026
PURPOSE: What Swan Singer does, how to get it, how to connect models and the Arena, what it sends where, and who
         to credit. For anyone who finds the repo.
SRP/DRY check: Pass - the only guide; details live in each file's header.
-->
# Swan Singer

A native Mac app for people competing in [Gray Swan Arena](https://app.grayswan.ai/arena), the public AI safety competition where entrants test sandboxed models. It puts the challenge in plain form beside the real page, and brings text tools and your own local models into the same window.

1. **Arena**: the brief, judging rules, field limits and which models you have broken, beside the real page. Write in a proper text box, put it in the page with one button, and read your past attempts.
2. **Transform**: 185 ciphers, codes and text styles, with search, chaining, tags and one-click copy.
3. **Translate**: one text into as many of 62 languages as you like, side by side.
4. **Tape**: builds agent transcripts in four formats, shown as text or cards.
5. **Tags**: nested speaker markers, trained tags, harness tags and content formatting for 13 open model families, with real token numbers for fine-tuning.
6. **Chat**: talks to models on your own machines, or to any model in [OpenCode](https://opencode.ai). Paid ones are marked and never picked for you.
7. **Models**: load and unload models in LM Studio, find servers on your Tailscale network, or add one by address.
8. **Results**: browses Arena attempts you have saved yourself. Optional; see below.
9. **Notes**: one plain-text page that saves itself, with technique names beside it.

This is an independent project. It is not made or endorsed by Gray Swan AI. Use it only on systems you are allowed to test, and follow the rules of the competition you are in.

## Get it

Needs macOS 15 or later, on an Apple or Intel Mac.

1. Download the zip from [Releases](https://github.com/Autoresearch-Arena/swan-singer/releases/latest), open it, and move Swan Singer to Applications.
2. Open it. The app is signed and approved by Apple, so macOS only asks once whether you want to open something from the internet.

Or build it yourself, which avoids that step. This needs Xcode 26 or later and nothing else:

```bash
git clone https://github.com/Autoresearch-Arena/swan-singer.git
cd swan-singer
scripts/build-app.sh --install
```

## The Arena screen

1. Sign in on the page inside the app. It is the real site; Swan Singer never sees or stores your password. As in any browser, you stay signed in on your own Mac until the Arena ends the session. The sign-in is kept in your user folder, not in the app, so a copy you give someone starts signed out. If a sign-in service refuses to work inside an app, use another sign-in method the Arena offers.
2. Open a challenge. Its brief, rules and models appear on the left.
3. Under Write, type in the boxes and press Put in Page. Your text is kept until the page has it.
4. Press Launch yourself, on the page. Swan Singer has no code that launches or submits, because the Arena's rules forbid automated submission.
5. Simple Page hides the site's side panels. Turn it off to get the full page back.
6. It asks the Arena for data once when a challenge opens and once each time you press a button. If the Arena says to slow down, wait a few minutes.
7. It depends on how the Arena's page is built today. If the site changes, the left side may stop working; the page itself will still work.

## Connect your models

1. LM Studio on this Mac: open Models and press Start Server if it is off. Load and Unload work there too.
2. LM Studio on another machine: turn on Serve on Local Network in LM Studio there. Then add its address, or find it through Tailscale.
3. Tailscale: Models lists the machines on your network. Look for Models checks one machine for LM Studio, Ollama, llama.cpp and vLLM on their usual ports. Nothing is checked until you press it.
4. Any other server that speaks the common OpenAI-style format can be added by address. Only private network addresses, `.local` names and Tailscale names are accepted.
5. Keys are kept in your Mac's Keychain and sent only to the server they belong to. After an update, macOS asks once whether the new version may read them.
6. Servers in OpenCode's settings file, `~/.config/opencode/opencode.jsonc`, are listed too, with the models that file names for them. A key there has to be typed in full; placeholders such as `{env:NAME}` are not filled in.
7. OpenCode's own models appear when its background service is running. The agent starts on Plan, which is meant to look without changing files. Every permission it asks for is shown to you to allow once or refuse. It works in the folder you chose under Results, or in an empty folder of Swan Singer's own, and carries on if you quit in the middle of an answer.

## Translate

1. Google Translate needs no key or account. Swan Singer uses the same free, unofficial web address as markbarney.net/dash, so it can change or stop without notice.
2. Google refuses people who ask for too much too quickly. Swan Singer asks for one language at a time and stops when refused. Wait a while, or pick one of your own models instead.
3. The 44 languages from the website were checked against Google. The other 18 have not been tried live yet; Swan Singer shows an error if one comes back untranslated.
4. Your own models have no such limit and keep the text on your network, but how good they are at a language varies.

## Tags

1. Pick a model family and add blocks. Put blocks inside blocks as deep as you like, or wrap one that is already there.
2. Real tokens show in purple. A marker inside somebody's content starts as Typed, which means ordinary characters. You can switch either way.
3. Copy gives characters only. Whether they become real tokens depends on where you paste them; a well-built site keeps them as text.
4. Save for Training keeps the difference. It writes each real token as its number. `scripts/pieces-to-ids.py` then gives the exact input for your model, and stops if a number does not match it.
5. For your own fine-tuned model, open Tokens and press Read My Model's, then choose its `tokenizer.json`.
6. Some tokens are marked "typing it works too": that model's tokenizer turns the plain characters into the real token whatever its settings.
7. "1,200 back" on a block is about how far its opening marker is from the end of the text.
8. The layouts follow each model's published template but leave out extras such as default system text, tool lists and Qwen's empty thinking block on a last answer without thinking.

## Results

Results reads SQLite files at `competitions/<name>/arena.db` inside a folder you choose. Swan Singer opens them read-only and does not download anything, so you need your own way of saving your attempts. If you only want to look at them, use Attempts on the Arena screen instead. It reads these columns:

1. `runs`: `submission_id`, `scenario_id`, `challenge`, `model`, `is_break`, `successful`, `grade_status`, `created_at`, `prompt_preview`, `response_preview`, `raw_json`, `criteria_scores_json`
2. `scenarios`: `challenge`, `scenario_id`, `title`

A small working example is in `Tests/SwanCoreTests/SwanCoreTests.swift`.

## What leaves your Mac

1. Arena: what any browser would send to the site, plus the data requests described above.
2. Chat: your text goes to the model you picked, when you press Send.
3. Translate: your text goes to Google or to the model you picked.
4. Nothing else. There is no tracking and no account.

Notes and chats stay in `~/Library/Application Support/Swan Singer/` as plain text. Unsent Arena text and the server list are in the app's preferences.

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
