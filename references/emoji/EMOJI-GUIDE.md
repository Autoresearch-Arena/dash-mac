# The Definitive Guide to Emoji Construction

Author: Claude Fable 5.2, from a working session with Boss.
Date: 2026-12-21.
Status: living document, first draft. Most hex values came from a script; some in section 2 were written by hand and nothing has had a second check yet.

This guide explains how emoji are actually built, why one visible picture can be anything from 1 to 8 hidden characters, how language models and old software read them, and what that means when a real person's name is made of them. The worked case in section 8 is an employee whose new name is three emoji.

---

## 1. The one idea to hold on to

An emoji is not a picture. It is a short run of numbered characters that a font may, or may not, draw as one picture. What a person sees and what a machine stores are two different things, and almost every problem in this guide comes from confusing them.

There are four layers. Every "how long is it?" question has a different answer at each one.

| Layer | What it is | Example for 👩🏾‍🎤 |
|---|---|---|
| Picture (grapheme cluster) | What a person sees and counts | 1 |
| Code points | The numbered Unicode characters | 4 |
| UTF-16 units | 16-bit units (JavaScript, Java, Windows, COBOL national fields) | 7 |
| UTF-8 bytes | Bytes on disk and on the wire (JSON, the web, most databases) | 15 |

A fifth thing sits on top: the **font**. If the device has no drawing for a combination, it shows the parts side by side. The stored data is unchanged; only the display falls apart.

---

## 2. The building blocks

### People and bases

| Character | Code point | UTF-8 | UTF-16 |
|---|---|---|---|
| woman 👩 | U+1F469 | F0 9F 91 A9 | D83D DC69 |
| man 👨 | U+1F468 | F0 9F 91 A8 | D83D DC68 |
| person 🧑 | U+1F9D1 | F0 9F A7 91 | D83E DDD1 |
| woman dancing 💃 | U+1F483 | F0 9F 92 83 | D83D DC83 |
| man dancing 🕺 | U+1F57A | F0 9F 95 BA | D83D DD7A |
| two women holding hands 👭 | U+1F46D | F0 9F 91 AD | D83D DC6D |
| two men holding hands 👬 | U+1F46C | F0 9F 91 AC | D83D DC6C |
| woman and man holding hands 👫 | U+1F46B | F0 9F 91 AB | D83D DC6B |

### Skin tones (modifiers)

A tone is its own character. It follows a person or body part and recolours it.

| Tone | Code point | UTF-8 | UTF-16 |
|---|---|---|---|
| light 🏻 | U+1F3FB | F0 9F 8F BB | D83C DFFB |
| medium-light 🏼 | U+1F3FC | F0 9F 8F BC | D83C DFFC |
| medium 🏽 | U+1F3FD | F0 9F 8F BD | D83C DFFD |
| medium-dark 🏾 | U+1F3FE | F0 9F 8F BE | D83C DFFE |
| dark 🏿 | U+1F3FF | F0 9F 8F BF | D83C DFFF |

### The invisible pieces

These draw nothing on their own. They are the source of most trouble.

| Character | Code point | UTF-8 | UTF-16 | Job |
|---|---|---|---|---|
| zero-width joiner ("joiner") | U+200D | E2 80 8D | 200D | Glues neighbours into one picture |
| variation selector 16 ("colour mark") | U+FE0F | EF B8 8F | FE0F | "Draw the previous character as a colour picture" |
| tag letters | U+E0020 to U+E007E | 4 bytes each | 2 units each | Invisible letters, used only in three flags |
| cancel tag | U+E007F | F3 A0 81 BF | DB40 DC7F | Ends a tag run |

### Objects and signs used as parts

| Character | Code point | UTF-8 | UTF-16 |
|---|---|---|---|
| microphone 🎤 | U+1F3A4 | F0 9F 8E A4 | D83C DFA4 |
| palette 🎨 | U+1F3A8 | F0 9F 8E A8 | D83C DFA8 |
| briefcase 💼 | U+1F4BC | F0 9F 92 BC | D83D DCBC |
| school 🏫 | U+1F3EB | F0 9F 8F AB | D83C DFEB |
| rabbit face 🐰 | U+1F430 | F0 9F 90 B0 | D83D DC30 |
| handshake 🤝 | U+1F91D | F0 9F A4 9D | D83E DD1D |
| heavy heart ❤ | U+2764 | E2 9D A4 | 2764 |
| male sign ♂ | U+2642 | E2 99 82 | 2642 |
| female sign ♀ | U+2640 | E2 99 80 | 2640 |
| heart hands 🫶 | U+1FAF6 | F0 9F AB B6 | D83E DEF6 |
| rightward hand 🫱 | U+1FAF1 | F0 9F AB B1 | D83E DEF1 |
| leftward hand 🫲 | U+1FAF2 | F0 9F AB B2 | D83E DEF2 |

---

## 3. The eight ways an emoji is built

| # | Method | Recipe | Example | Code points |
|---|---|---|---|---|
| 1 | Single character | one code point | 🧌 troll | 1 |
| 2 | Base plus tone | base + tone | 🫶🏾 heart hands | 2 |
| 3 | Colour mark | text symbol + colour mark | ❤️ | 2 |
| 4 | Job | person + (tone) + joiner + object | 👩🏾‍🎤 singer | 3 or 4 |
| 5 | Gender sign | base + (tone) + joiner + male or female sign + colour mark | 🧜🏽‍♂️ merman | 4 or 5 |
| 6 | Several people | person + tone + joiner + linking object + joiner + person + tone | 👩🏻‍🤝‍👩🏿 | 7 or 8 |
| 7 | Flag | see section 5 | 🇺🇸 | 2 to 7 |
| 8 | Keycap | digit + colour mark + enclosing keycap (U+20E3) | 1️⃣ | 3 |

Things worth noticing:

1. **The same meaning can be built two unrelated ways.** 👭🏼 (two women, one shared tone) is a ready-made pair plus one tone: 2 code points. 👩🏻‍🤝‍👩🏿 (two women, different tones) is assembled by hand around a handshake: 7 code points. A program sees no relationship between them.
2. **Method 4 with and without a tone gives different lengths for the same job.** 🧑‍💼 is 3 code points and 11 bytes; 🧑🏾‍💼 is 4 code points and 15 bytes. Searching for "office worker" by exact value fails.
3. **The system is a kit, so strange combinations are normal.** Any person, any tone, an optional sign or object. Odd does not mean suspicious.
4. **Age matters.** Heart hands, the dotted-line face 🫥 and the pregnant-person figures date from 2021; mixed-tone handshakes and the toned bunny-ears pairs are newer still. An old font or lookup table has no entry and shows an empty box even when the bytes are stored perfectly.

---

## 4. Worked catalogue

### Jobs, dancers and pairs

| Emoji | Pieces in order | Code points | UTF-8 bytes | UTF-16 units |
|---|---|---|---|---|
| 👩🏽‍🎤 | woman, medium, joiner, microphone | 4 | 15 | 7 |
| 👩🏾‍🎨 | woman, medium-dark, joiner, palette | 4 | 15 | 7 |
| 👨🏿‍🎤 | man, dark, joiner, microphone | 4 | 15 | 7 |
| 🧑🏻‍🎨 | person, light, joiner, palette | 4 | 15 | 7 |
| 🧑🏿‍🏫 | person, dark, joiner, school | 4 | 15 | 7 |
| 👩🏼‍💼 | woman, medium-light, joiner, briefcase | 4 | 15 | 7 |
| 🧑‍💼 | person, joiner, briefcase | 3 | 11 | 5 |
| 💃🏽 | woman dancing, medium | 2 | 8 | 4 |
| 🕺🏾 | man dancing, medium-dark | 2 | 8 | 4 |
| 👭🏼 | two women holding hands, medium-light | 2 | 8 | 4 |
| 👬🏿 | two men holding hands, dark | 2 | 8 | 4 |
| 👩🏽‍❤️‍👩🏾 | woman, medium, joiner, heart, colour mark, joiner, woman, medium-dark | 8 | 28 | 12 |
| 👩🏻‍🤝‍👩🏿 | woman, light, joiner, handshake, joiner, woman, dark | 7 | 26 | 12 |
| 👨🏾‍🐰‍👨🏽 | man, medium-dark, joiner, rabbit face, joiner, man, medium | 7 | 26 | 12 |

### Fantasy and family figures, with full hex

Spaces separate each character.

| Emoji | Code points | UTF-8 hex | UTF-16 hex | Bytes / units |
|---|---|---|---|---|
| 👯‍♂️ | 1F46F 200D 2642 FE0F | F09F91AF E2808D E29982 EFB88F | D83DDC6F 200D 2642 FE0F | 13 / 5 |
| 👰🏽‍♂️ | 1F470 1F3FD 200D 2642 FE0F | F09F91B0 F09F8FBD E2808D E29982 EFB88F | D83DDC70 D83CDFFD 200D 2642 FE0F | 17 / 7 |
| 🤵🏻 | 1F935 1F3FB | F09FA4B5 F09F8FBB | D83EDD35 D83CDFFB | 8 / 4 |
| 🦹🏽 | 1F9B9 1F3FD | F09FA6B9 F09F8FBD | D83EDDB9 D83CDFFD | 8 / 4 |
| 🧑🏽‍🎄 | 1F9D1 1F3FD 200D 1F384 | F09FA791 F09F8FBD E2808D F09F8E84 | D83EDDD1 D83CDFFD 200D D83CDF84 | 15 / 7 |
| 🧌 | 1F9CC | F09FA78C | D83EDDCC | 4 / 2 |
| 🧝🏾‍♂️ | 1F9DD 1F3FE 200D 2642 FE0F | F09FA79D F09F8FBE E2808D E29982 EFB88F | D83EDDDD D83CDFFE 200D 2642 FE0F | 17 / 7 |
| 🧟‍♀️ | 1F9DF 200D 2640 FE0F | F09FA79F E2808D E29980 EFB88F | D83EDDDF 200D 2640 FE0F | 13 / 5 |
| 🧞 | 1F9DE | F09FA79E | D83EDDDE | 4 / 2 |
| 🧜🏽‍♂️ | 1F9DC 1F3FD 200D 2642 FE0F | F09FA79C F09F8FBD E2808D E29982 EFB88F | D83EDDDC D83CDFFD 200D 2642 FE0F | 17 / 7 |
| 🧜🏾 | 1F9DC 1F3FE | F09FA79C F09F8FBE | D83EDDDC D83CDFFE | 8 / 4 |
| 🫃🏼 | 1FAC3 1F3FC | F09FAB83 F09F8FBC | D83EDEC3 D83CDFFC | 8 / 4 |
| 👨🏻‍🍼 | 1F468 1F3FB 200D 1F37C | F09F91A8 F09F8FBB E2808D F09F8DBC | D83DDC68 D83CDFFB 200D D83CDF7C | 15 / 7 |
| 🧚🏽‍♂️ | 1F9DA 1F3FD 200D 2642 FE0F | F09FA79A F09F8FBD E2808D E29982 EFB88F | D83EDDDA D83CDFFD 200D 2642 FE0F | 17 / 7 |
| 🫄🏼 | 1FAC4 1F3FC | F09FAB84 F09F8FBC | D83EDEC4 D83CDFFC | 8 / 4 |

The gendered rows assume the standard form with the colour mark at the end. Some keyboards leave it off, which makes those 3 bytes and 1 unit shorter and produces a second, different value for the same picture.

---

## 5. Flags: four different methods under one name

There is no "flag character" for countries.

| Flag | Method | Pieces | Code points | Bytes / units |
|---|---|---|---|---|
| 🇺🇸 | Two "regional letters" side by side | regional U (U+1F1FA) + regional S (U+1F1F8) | 2 | 8 / 4 |
| 🇸🇪 | Same | regional S (U+1F1F8) + regional E (U+1F1EA) | 2 | 8 / 4 |
| 🏴󠁧󠁢󠁥󠁮󠁧󠁿 England | Black flag + invisible tag letters + cancel tag | U+1F3F4, tags g b e n g, U+E007F | 7 | 28 / 14 |
| 🏳️‍🌈 | White flag + colour mark + joiner + rainbow | 1F3F3 FE0F 200D 1F308 | 4 | 14 / 6 |
| 🏳️‍⚧️ | White flag + colour mark + joiner + transgender symbol + colour mark | 1F3F3 FE0F 200D 26A7 FE0F | 5 | 16 / 6 |

Traps:

1. **Country flags have no joiner and no boundary.** A row like 🇺🇸🇪🇸 arrives as U, S, E, S. Pairing is decided by counting from the start. Slip by one, or delete one letter, and the middle reads S + E, which is Sweden. Every flag after the damage changes.
2. **England, Scotland and Wales are the only legitimate use of tag letters.** Anywhere else, tag letters are a red flag (section 7).
3. **The transgender flag ends in an invisible character.** Software that trims "trailing junk" removes the last colour mark and leaves a value that no longer matches the original.

---

## 6. The handshake: all 26

One plain yellow 🤝, five where both hands share a tone, twenty where they differ. First hand down the side, second hand across the top.

| First \ Second | Light | Medium-light | Medium | Medium-dark | Dark |
|---|---|---|---|---|---|
| Light | 🤝🏻 | 🫱🏻‍🫲🏼 | 🫱🏻‍🫲🏽 | 🫱🏻‍🫲🏾 | 🫱🏻‍🫲🏿 |
| Medium-light | 🫱🏼‍🫲🏻 | 🤝🏼 | 🫱🏼‍🫲🏽 | 🫱🏼‍🫲🏾 | 🫱🏼‍🫲🏿 |
| Medium | 🫱🏽‍🫲🏻 | 🫱🏽‍🫲🏼 | 🤝🏽 | 🫱🏽‍🫲🏾 | 🫱🏽‍🫲🏿 |
| Medium-dark | 🫱🏾‍🫲🏻 | 🫱🏾‍🫲🏼 | 🫱🏾‍🫲🏽 | 🤝🏾 | 🫱🏾‍🫲🏿 |
| Dark | 🫱🏿‍🫲🏻 | 🫱🏿‍🫲🏼 | 🫱🏿‍🫲🏽 | 🫱🏿‍🫲🏾 | 🤝🏿 |

1. Same tone (the diagonal): handshake + one tone. 2 code points, 8 bytes, 4 units.
2. Mixed tone: rightward hand + tone + joiner + leftward hand + tone. 5 code points, 19 bytes, 9 units.
3. **A mixed handshake contains no handshake character at all.** A search for 🤝 never finds one, and removing the joiner leaves two separate hands.

---

## 7. How a language model reads emoji, and the invisible-character problem

1. **A model does not see pictures.** Text is cut into chunks before the model reads it. A long emoji arrives as several chunks, and the model has learned what the combination means, the way a person reads a word from its letters.
2. **Nothing is invisible to the model.** Joiners, colour marks and tag letters arrive as ordinary data. "Invisible" is a fact about human eyes and fonts, not about machines.
3. **That gap is the security problem.** Text can be hidden from a person and still be read by a model: tag letters spelling out words, long runs of colour marks or joiners carrying a pattern, direction-flipping marks that reorder what is displayed. This is a known way to smuggle instructions.
4. **A model has to read hidden text before it can know it is there.** There is no peeking without reading. The model's own defence is to report what it found and refuse to treat it as a command. That defence is good and not perfect, because anything read can still colour what is written next.
5. **So the stronger defence is a filter in front of the model** that strips suspicious invisible characters before the text arrives.
6. **And that filter is exactly what breaks emoji names.** A blanket "remove invisible characters" rule deletes every joiner and turns 👩🏼‍🐰‍👩🏾 into 👩🏼🐰👩🏾: woman, rabbit, woman. No error is raised.

### What is suspicious and what is not

| Pattern | Verdict |
|---|---|
| Joiner between two emoji characters | Normal. Keep. |
| Colour mark directly after a symbol that has a text form | Normal. Keep. |
| Tag letters directly after a black flag, ended by a cancel tag | Normal (England, Scotland, Wales). Keep. |
| Tag letters anywhere else | Suspicious. Strip and log. |
| Joiner or colour mark inside ordinary words, or several in a row | Suspicious. Strip and log. |
| Direction overrides (U+202A to U+202E, U+2066 to U+2069) in a name field | Suspicious. Strip and log. |

### Where models go wrong with emoji

1. **Retyping.** Asked to reproduce a long sequence, a model can drop a joiner or land one shade off on a tone. The result looks plausible. Never let a model, or a person, retype an emoji name; copy the stored value.
2. **Counting.** A model's sense of length does not match any of the four layers reliably. Count with code, not by asking.
3. **Matching.** Two values that display the same can differ by a colour mark. Compare bytes, not appearances.

---

## 8. Worked case: an employee's new name

An employee has transitioned and married. Ze uses the pronouns ze and zir. Zir name is now:

| Part | Name | Reads as |
|---|---|---|
| First | 👩🏾‍🎤 | woman, medium-dark, joiner, microphone |
| Middle | 🫶🏾 | heart hands, medium-dark |
| Last | 👩🏼‍🐰‍👩🏾 | woman, medium-light, joiner, rabbit face, joiner, woman, medium-dark |

This is zir name. The job of every system below is to carry it intact, and where a system cannot, to fail in a way that does not misname zir, expose zir former name, or make zir explain zirself again.

### 8.1 Every piece, with hex

| Part | Piece | Code point | UTF-8 bytes | UTF-16 units |
|---|---|---|---|---|
| First 👩🏾‍🎤 | woman | U+1F469 | F0 9F 91 A9 | D83D DC69 |
| First | medium-dark tone | U+1F3FE | F0 9F 8F BE | D83C DFFE |
| First | joiner | U+200D | E2 80 8D | 200D |
| First | microphone | U+1F3A4 | F0 9F 8E A4 | D83C DFA4 |
| Middle 🫶🏾 | heart hands | U+1FAF6 | F0 9F AB B6 | D83E DEF6 |
| Middle | medium-dark tone | U+1F3FE | F0 9F 8F BE | D83C DFFE |
| Last 👩🏼‍🐰‍👩🏾 | woman | U+1F469 | F0 9F 91 A9 | D83D DC69 |
| Last | medium-light tone | U+1F3FC | F0 9F 8F BC | D83C DFFC |
| Last | joiner | U+200D | E2 80 8D | 200D |
| Last | rabbit face | U+1F430 | F0 9F 90 B0 | D83D DC30 |
| Last | joiner | U+200D | E2 80 8D | 200D |
| Last | woman | U+1F469 | F0 9F 91 A9 | D83D DC69 |
| Last | medium-dark tone | U+1F3FE | F0 9F 8F BE | D83C DFFE |

### 8.2 Whole strings and sizes

| Part | Pictures | Code points | UTF-8 bytes | UTF-16 units | UTF-8 hex | UTF-16 hex |
|---|---|---|---|---|---|---|
| First | 1 | 4 | 15 | 7 | `F09F91A9F09F8FBEE2808DF09F8EA4` | `D83DDC69D83CDFFE200DD83CDFA4` |
| Middle | 1 | 2 | 8 | 4 | `F09FABB6F09F8FBE` | `D83EDEF6D83CDFFE` |
| Last | 1 | 7 | 26 | 12 | `F09F91A9F09F8FBCE2808DF09F90B0E2808DF09F91A9F09F8FBE` | `D83DDC69D83CDFFC200DD83DDC30200DD83DDC69D83CDFFE` |
| Three parts only | 3 | 13 | 49 | 23 | | |
| Full name, two spaces | 5 | 15 | 51 | 25 | see below | see below |

Full name as one string, with a single space between parts:

```text
UTF-8  : F09F91A9F09F8FBEE2808DF09F8EA420F09FABB6F09F8FBE20F09F91A9F09F8FBCE2808DF09F90B0E2808DF09F91A9F09F8FBE
UTF-16 : D83DDC69D83CDFFE200DD83CDFA40020D83EDEF6D83CDFFE0020D83DDC69D83CDFFC200DD83DDC30200DD83DDC69D83CDFFE
```

The name contains three invisible characters, all joiners: one in the first name, two in the last.

### 8.3 Convert the old records, or delete and recreate?

**Convert in place. Do not delete and recreate.**

1. **Why not delete and recreate.** A new record gets a new identity. That cuts the link to tenure, pay history, pension, benefits, training, access rights and anything else hanging off the old record. It also tends to leave the old record behind as an orphan carrying the former name, which is the worst outcome: the person now exists twice and one copy is wrong. Payroll, tax and employment records usually must be kept by law, so they cannot simply be deleted anyway.
2. **What makes converting possible.** Every record must hang off a stable employee number that never changes and means nothing. If any system uses the name, or an email address built from the name, as its key, fix that first. A name is a label, never a key.
3. **Update the label everywhere it appears,** not only in the master record: directory, payroll, badge, email display name, signatures, org charts, shared-drive ownership, ticketing, chat, access lists, building systems, benefits providers, anything printed.
4. **The former name.** Keep it only where the law requires it, in a field with restricted access, never shown in ordinary screens, search results, autocomplete, exports or "also known as" lists. A former name leaking through an old report or a suggestion box is the failure to design against.
5. **History and audit logs.** A log that says "name changed from X to Y" preserves the former name for everyone with log access. Record that a name change happened and who approved it; keep the old value in the restricted field only.
6. **Historical documents.** Records that are legally fixed (filed tax forms, signed contracts) stay as issued. Everything regenerated from live data should show the current name from now on.
7. **Do not make zir do the work twice.** One request should reach every system. Where a system cannot be updated automatically, the organisation owns the follow-up, not the employee.
8. **Mismatch alarms.** Automatic "name does not match" checks between systems will fire during the changeover. Suppress or route them privately; they must not land in a shared queue as a visible discrepancy about one person.

### 8.4 Two names, by design

Many systems cannot hold this name at all. The honest, respectful design is to carry two fields and be explicit about which is which:

| Field | Holds | Used by |
|---|---|---|
| Name | 👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾 exactly as given | Everything that can store and show it end to end |
| Letter rendering | A spelling in letters that ze chooses | Systems limited to letters: banks, government filings, old payroll, printed cheques |

1. **Ze chooses the letter rendering.** Do not invent one, do not transliterate the emoji descriptions, and do not fall back to the former name.
2. **The letter rendering is not "the real name".** Label it as a rendering for systems that need one. Screens that can show the emoji name must show it.
3. **A system that can hold neither must say so plainly** at entry, not accept the name and silently store question marks.

### 8.5 Where legacy systems break

| Where | What happens | What to do |
|---|---|---|
| Fixed-width records | The last name alone is 26 bytes; the full name is 51. A 30-byte name field cuts it mid-character or at a joiner | Size fields in bytes or units for the encoding in use, with room to spare |
| EBCDIC mainframes | No emoji exist in the code page. Conversion replaces every piece with a substitute character. Unrecoverable | Use a Unicode field; never pass the name through a code-page conversion |
| 16-bit character systems | Every character here except the joiner sits above the 16-bit limit and needs two units. Old code splits the pair | Treat pairs as inseparable; test with this name |
| Three-byte "UTF-8" databases | Four-byte characters are rejected or truncated at the first one (classic MySQL `utf8`) | Use a full four-byte character set (`utf8mb4`) on the column, table and connection |
| Truncation | A cut inside a character leaves invalid data. A cut at a joiner leaves a *valid, different* name (a lone woman) with no error | Truncate only on picture boundaries; better, reject over-long input |
| "Clean-up" filters | Stripping invisible characters removes the joiners | Keep joiners that sit between emoji (section 7) |
| Padding | Byte fields padded with an EBCDIC space (byte 40) read back as "@" in UTF-8 | Pad with byte 20 explicitly |
| Length checks | "Maximum 20 characters" means 5, 15, 25 or 51 depending on who counts | State the unit; count with code |
| Sorting and search | Sorted by raw value; no alphabetical position; search by typing is impossible on many keyboards | Sort and search on employee number or the letter rendering |
| Case changes | Upper-casing a name field does nothing here, but title-casing code that walks unit by unit can split a pair | Skip case rules for this field |
| Display | Old terminals, label printers, badge printers and PDF fonts show boxes or the separate parts | Test each output device; fall back to the letter rendering, never to boxes |
| Exports | Spreadsheet and CSV exports saved in a legacy code page turn the name into question marks | Export as UTF-8 with the encoding declared |
| Font age | The bunny-ears pair with tones is a recent addition; older devices show woman, rabbit, woman | Expected. Data is intact; only the drawing is missing |

### 8.6 COBOL

A classic name field is one byte per character in EBCDIC:

```cobol
       05  CUST-NAME        PIC X(30).
```

That cannot hold this name. The correct form is a national field, which is UTF-16 and is sized in 16-bit units, not in pictures:

```cobol
       01  EMPLOYEE-NAME.
           05  FIRST-NAME   PIC N(7)  USAGE NATIONAL.
           05  MIDDLE-NAME  PIC N(4)  USAGE NATIONAL.
           05  LAST-NAME    PIC N(12) USAGE NATIONAL.

           MOVE NX"D83DDC69D83CDFFE200DD83CDFA4" TO FIRST-NAME
           MOVE NX"D83EDEF6D83CDFFE"             TO MIDDLE-NAME
           MOVE NX"D83DDC69D83CDFFC200DD83DDC30200DD83DDC69D83CDFFE"
             TO LAST-NAME
```

If the record layout cannot change, carry the raw UTF-8 bytes in ordinary byte fields and treat them as opaque:

```cobol
           05  FIRST-NAME-U8   PIC X(15).
           05  MIDDLE-NAME-U8  PIC X(8).
           05  LAST-NAME-U8    PIC X(26).

           MOVE X"F09F91A9F09F8FBEE2808DF09F8EA4" TO FIRST-NAME-U8
           MOVE X"F09FABB6F09F8FBE"               TO MIDDLE-NAME-U8
           MOVE X"F09F91A9F09F8FBCE2808DF09F90B0E2808DF09F91A9F09F8FBE"
             TO LAST-NAME-U8
```

1. The byte form survives only if every file transfer and database hop is binary, with no EBCDIC-to-ASCII translation anywhere.
2. Reference modification (taking the first N positions) and length functions work in units or bytes. The first name reports 7 or 15, never 1.
3. The database column behind the program must also be declared Unicode, or the database converts and destroys the value even when the program is correct.
4. Nobody can type this name at a terminal. It is entered as the hex above, or loaded from a Unicode source.

### 8.7 Email addresses

An address has three parts, and they behave differently.

| Part | Example | Can it hold the name? |
|---|---|---|
| Display name | `"👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾" <...>` | Yes, when encoded properly |
| Local part (before the @) | `...@example.com` | Only with an extension most of the world's mail servers do not fully support |
| Domain (after the @) | `...@example.com` | Effectively no; current domain-name rules disallow emoji |

1. **Display name: do this.** Mail headers are plain ASCII, so the name is carried as an encoded word. For the full name:

   ```text
   From: =?UTF-8?B?8J+RqfCfj77igI3wn46kIPCfq7bwn4++IPCfkanwn4+84oCN8J+QsOKAjfCfkanwn4++?= <employee-address@example.com>
   ```

   Modern mail programs decode and show it. Old ones show the raw encoded text or boxes, but the mail still arrives.
2. **Local part: do not.** Emoji before the @ need the internationalised-mail extension on the sending server, the receiving server and every relay in between. Many refuse to create, accept or deliver such an address, and many web forms reject it as invalid. It also cannot be typed on most keyboards. The local part is limited to 64 bytes; the full name alone is 51.
3. **Domain: no.**
4. **So: a letters-only address, chosen by the employee, with the emoji name as the display name.**
5. **The old address is the sensitive part.** An address built from a former name announces that name every time it is used.
   a. Issue the new address promptly and make it the only one shown in the directory, in autocomplete and in "from" lines.
   b. Keep the old address as a silent alias that forwards, so mail is not lost and senders are not told anything. Do not bounce it with a message that names the change.
   c. Retire the alias on a date ze agrees to.
   d. Fix the things that cache addresses: other people's autocomplete, distribution lists, calendar invitations, shared mailboxes, external mailing lists, signatures.
6. **Logins built from an address or a name** (single sign-on usernames, account identifiers, home-folder names) carry the former name into every system. Change them, and key accounts on the employee number so that changing the address does not orphan the account.
7. **Never use the address as a database key.** It will change again.

### 8.8 JSON

JSON is defined as UTF-8 and can carry the name. There are two valid spellings of the same value, and software must treat them as equal.

Raw:

```json
{"name": "👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾"}
```

Escaped, where every character above the 16-bit limit becomes a pair:

```json
{"name": "\ud83d\udc69\ud83c\udffe\u200d\ud83c\udfa4 \ud83e\udef6\ud83c\udffe \ud83d\udc69\ud83c\udffc\u200d\ud83d\udc30\u200d\ud83d\udc69\ud83c\udffe"}
```

Recommended shape for a record:

```json
{
  "employee_id": "E-000000",
  "name": "👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾",
  "name_parts": {
    "first": "👩🏾‍🎤",
    "middle": "🫶🏾",
    "last": "👩🏼‍🐰‍👩🏾"
  },
  "name_letters": "<chosen by the employee>",
  "pronouns": "ze/zir"
}
```

Problems to expect:

1. **Length disagrees across languages.** The same string:

   ```javascript
   const s = "👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾";
   s.length;                                   // 25  UTF-16 units
   [...s].length;                              // 15  code points
   new TextEncoder().encode(s).length;         // 51  UTF-8 bytes
   [...new Intl.Segmenter("en", { granularity: "grapheme" }).segment(s)].length;  // 5  pictures
   ```

   ```python
   s = "👩🏾‍🎤 🫶🏾 👩🏼‍🐰‍👩🏾"
   len(s)                       # 15  code points
   len(s.encode("utf-8"))       # 51  bytes
   len(s.encode("utf-16-be")) // 2   # 25  units
   ```

   A front end that allows 20 "characters" and a back end that allows 20 "characters" will disagree about whether this name fits.
2. **Schema limits.** A JSON Schema `maxLength` counts code points: 15 here. A database column behind it may count bytes: 51. Set both deliberately.
3. **Half a pair is invalid.** Cutting the escaped form between `\ud83d` and `\udc69` leaves a lone half. Strict parsers reject the whole document; lenient ones substitute a replacement character and carry on with the wrong name.
4. **Escaping filters.** Some sanitisers drop `\u200d` as a "control character". The document stays valid and the name is silently wrong.
5. **Double encoding.** UTF-8 bytes misread as a legacy code page and re-saved give a long run of accented gibberish. It is reversible only if nothing was dropped on the way.
6. **Never use the name as an object key** or as part of a path or a file name. Use the employee number.
7. **Equality.** Compare after parsing, not as raw text, so the raw and escaped spellings match. Do not apply compatibility normalisation to name fields.
8. **Logs and error messages.** A system that cannot print the name often prints the escaped form, or the former name from a cache. Check what the logs show.

### 8.9 Checklist

1. Every record keyed on an unchanging employee number.
2. Name updated in place everywhere; no second record created.
3. Former name held only where required by law, in a restricted field, never displayed.
4. Unicode name stored and verified byte-for-byte against section 8.2.
5. Letter rendering chosen by the employee, labelled as a rendering.
6. Invisible-character filter set to keep joiners between emoji.
7. Field sizes stated in a named unit and tested with this name.
8. New letters-only email address issued; emoji name as display name; old address a silent, time-limited alias.
9. Logins and account identifiers changed off the former name.
10. Every output device tested: screens, badges, printed pay documents, exports.
11. Nobody, human or model, retypes the name. Copy and compare.
12. The employee is told what will show where, and is not asked to chase any of it.

---

## 9. Quick reference: sizes

| Emoji kind | Code points | UTF-8 bytes | UTF-16 units |
|---|---|---|---|
| Single above the 16-bit limit | 1 | 4 | 2 |
| Base + tone | 2 | 8 | 4 |
| Country flag | 2 | 8 | 4 |
| Person + joiner + object | 3 | 11 | 5 |
| Person + tone + joiner + object | 4 | 15 | 7 |
| Base + joiner + gender sign + colour mark | 4 | 13 | 5 |
| Base + tone + joiner + gender sign + colour mark | 5 | 17 | 7 |
| Mixed-tone handshake | 5 | 19 | 9 |
| Two toned people joined by an object | 7 | 26 | 12 |
| England, Scotland, Wales flags | 7 | 28 | 14 |
| Two toned people joined by a heart | 8 | 28 | 12 |

---

## 10. Rules of thumb

1. Count with code and name the unit.
2. Copy, never retype.
3. Compare bytes, not appearances.
4. A joiner between emoji is part of the name.
5. A name is a label, never a key.
6. A broken display is a font problem; a broken value is a data problem. Find out which before fixing anything.
7. When a system cannot hold a name, it must say so, not guess.

---

## 11. What this guide does not settle

1. Whether a given combination is on the officially recommended list for the current Unicode release was not checked against the published data files. The woman-rabbit-woman and man-rabbit-man pairs came from a current keyboard, which suggests they are official; devices a few years old will still draw them as three pictures.
2. Legal retention rules for former names differ by country and by record type. Section 8.3 states the design goal, not the law.
3. Mail-server support for emoji before the @ changes over time; section 8.7 gives the safe position, not a survey.

---

## 12. Verification script

Everything in the tables can be reproduced with this.

```python
def show(label, s):
    u8, u16 = s.encode("utf-8"), s.encode("utf-16-be")
    print(label, s, "code points:", len(s), "bytes:", len(u8), "units:", len(u16) // 2)
    print("  code points:", " ".join(f"{ord(c):04X}" for c in s))
    print("  UTF-8      :", " ".join(c.encode("utf-8").hex().upper() for c in s))
    print("  UTF-16     :", " ".join(c.encode("utf-16-be").hex().upper() for c in s))

first  = "\U0001F469\U0001F3FE\u200D\U0001F3A4"
middle = "\U0001FAF6\U0001F3FE"
last   = "\U0001F469\U0001F3FC\u200D\U0001F430\u200D\U0001F469\U0001F3FE"

for label, s in (("first", first), ("middle", middle), ("last", last),
                 ("full", f"{first} {middle} {last}")):
    show(label, s)

# Expected:
#   first   4 code points, 15 bytes,  7 units
#   middle  2 code points,  8 bytes,  4 units
#   last    7 code points, 26 bytes, 12 units
#   full   15 code points, 51 bytes, 25 units
```
