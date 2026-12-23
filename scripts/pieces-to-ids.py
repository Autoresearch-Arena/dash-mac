#!/usr/bin/env python3
# Author: Claude Opus 5.6 Low
# Date: 23-December-2026
# PURPOSE: Turns a file saved with "Save for Training" on the Tags screen into the exact token numbers for a model.
#          Real tokens go in by number. Everything else is encoded as ordinary text, even where it looks like a
#          marker. Usage: pieces-to-ids.py tags-qwen3.json path-or-name-of-model   (needs "transformers")
# SRP/DRY check: Pass - the app has no tokenizer of its own; this uses the model's.
import json
import re
import sys


def encode(pieces, markers, tokenizer):
    added = {str(token): number for number, token in tokenizer.added_tokens_decoder.items()}
    # Only real markers count as lookalikes. Some tokenizers also add plain things such as blank lines and HTML tags,
    # which ordinary text is meant to use.
    marks = {str(token) for token in tokenizer.added_tokens_decoder.values() if token.special} | (set(markers) & set(added))
    # A lookahead, because two lookalikes can overlap and each needs its own cut.
    looks = re.compile("(?=(" + "|".join(re.escape(m) for m in sorted(marks, key=len, reverse=True)) + "))") if marks else None
    ids = []
    for piece in pieces:
        if piece.get("token") is not None:
            # A wrong number here would train the wrong marker without any error, so stop.
            if added.get(piece["text"]) != piece["token"]:
                raise SystemExit(f"{piece['text']} is not token {piece['token']} in this model. Use Read My Model's in the app.")
            ids.append(piece["token"])
            continue
        # Cutting a lookalike after its first character keeps the tokenizer from turning it into the real token.
        text, start = piece["text"], 0
        for match in looks.finditer(text) if looks else ():
            if len(match.group(1)) > 1:
                ids += tokenizer.encode(text[start:match.start() + 1], add_special_tokens=False)
                start = match.start() + 1
        ids += tokenizer.encode(text[start:], add_special_tokens=False)
    return ids


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: pieces-to-ids.py saved-file.json model")
    from transformers import AutoTokenizer
    with open(sys.argv[1], encoding="utf-8") as file:
        saved = json.load(file)
    print(json.dumps(encode(saved["pieces"], saved["markers"], AutoTokenizer.from_pretrained(sys.argv[2]))))
