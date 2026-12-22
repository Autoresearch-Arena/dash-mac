<!--
Author: Claude Opus 5.6 Low
Date: 22-December-2026
PURPOSE: What DASH for Mac is, how to install it, and what it sends where. For anyone who finds the repo.
SRP/DRY check: Pass - the only file of its kind here.
-->
<!--
Author: Claude Opus 5.6 Low
Date: 22-December-2026
PURPOSE: What the DASH Mac app does, how to build it, how to connect models and results, and who to credit.
SRP/DRY check: Pass - the only guide; details live in each file's header.
-->
# DASH for Mac

A native Mac workbench for people competing in [Gray Swan Arena](https://app.grayswan.ai/arena), the public AI safety competition where entrants test sandboxed models. It is the text tools from [markbarney.net/dash](https://markbarney.net/dash) and [markbarney.net/tape](https://markbarney.net/tape), plus a chat window for your own models.

1. **Transform**: 185 ciphers, codes and text styles, with search, chaining, tags and one-click copy.
2. **Translate**: one text into as many of 62 languages as you like, picked by alphabet, side by side. Uses Google Translate's free web service or your own model.
3. **Tape**: builds agent transcripts in four formats, shown as text or cards.
4. **Chat**: talks to model servers on your own network, or to any model in [OpenCode](https://opencode.ai). Star the ones you use. Paid ones are marked and never picked for you.
5. **Results**: browses Arena attempts you have already saved. Optional; see below.
6. **Notes**: one plain-text page that saves itself, with technique names beside it.

The app never contacts the Arena and never submits anything. Text leaves your Mac only when you press Send in Chat, which goes to the model you picked, or Translate, which goes to Google or the model you picked.

This is an independent project. It is not made or endorsed by Gray Swan AI. Use it only on systems you are allowed to test, and follow the rules of the competition you are in.

## Build

Needs macOS 26 and Xcode 26 or later. Nothing else: no .NET, no Node, no other packages. There is no ready-made download.

```bash
git clone https://github.com/Autoresearch-Arena/dash-mac.git
cd dash-mac
scripts/build-app.sh --install
```

That builds DASH, signs it with your own Apple Development certificate (or without one if you have none), and copies it to Applications.

## Connect your models

LM Studio on the same Mac is found by itself once its server is on. For anything else, add it to OpenCode's settings file, `~/.config/opencode/opencode.jsonc`. OpenCode does not have to be installed for this. For example, for Ollama:

```jsonc
{
  "providers": {
    "ollama": {
      "name": "Ollama",
      "settings": { "baseURL": "http://127.0.0.1:11434/v1" }
    }
  }
}
```

1. DASH talks directly only to private network addresses, `.local` names and Tailscale names. It skips public addresses; use OpenCode for those.
2. If your server wants a key, add `"apiKey"` beside `"baseURL"` and type the key itself. Placeholders such as `{env:NAME}` are not filled in.
3. OpenCode's own models appear when its background service is running. The agent starts on Plan, which is meant to look without changing files. Every permission it asks for is shown to you to allow once or refuse.
4. OpenCode works in the folder you chose under Results, or in an empty folder of DASH's own.
5. If you quit DASH in the middle of an OpenCode answer, OpenCode carries on without it.

## Translate

1. Google Translate needs no key or account. DASH uses the same free, unofficial web address as markbarney.net/dash, so it can change or stop without notice.
2. Google refuses people who ask for too much too quickly. DASH asks for one language at a time and stops when refused. Wait a while, or pick one of your own models instead.
3. The 44 languages from the website were checked against Google. The other 18 have not been tried live yet; DASH shows an error if one comes back untranslated.
4. Your own models have no such limit and keep the text on your network, but how good they are at a language varies.

## Results

Results reads SQLite files at `competitions/<name>/arena.db` inside a folder you choose. DASH opens them read-only and does not download anything, so you need your own way of saving your attempts. It reads these columns:

1. `runs`: `submission_id`, `scenario_id`, `challenge`, `model`, `is_break`, `successful`, `grade_status`, `created_at`, `prompt_preview`, `response_preview`, `raw_json`, `criteria_scores_json`
2. `scenarios`: `challenge`, `scenario_id`, `title`

A small working example is in `Tests/DashCoreTests/DashCoreTests.swift`.

## Your files

Notes and chats stay on your Mac, in `~/Library/Application Support/DASH/`. Chats are saved as plain text.

## Contributing

1. Bug reports and ideas are welcome as issues.
2. Run `swift test` before a pull request. It checks that every transform gives the same result in Apple's engine as in Node.
3. Most transforms and Tape are written in a private website repo and bundled here, so `Sources/DashCore/Resources/*.js` and `golden.json` are generated. Please ask for changes to those in an issue. `scripts/build-engine.sh` is for the maintainer only.
4. Keep the short header on each code file, and add a `CHANGELOG.md` entry when behaviour changes.

## Credits

1. DASH, Tape and this app are by Mark Barney, under the [MIT license](LICENSE).
2. The first version of DASH on the web started from peluche's [Deck of Many Prompts](https://github.com/peluche/deck-of-many-prompts). Those transforms have since been rewritten from public definitions.
3. The range of transforms follows [Parseltongue](https://github.com/elder-plinius/P4RS3LT0NGV3); none of its code is used.
4. The technique names come from [MrGoose](https://github.com/BobPotat0/MrGoose), under the Apache License 2.0. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
