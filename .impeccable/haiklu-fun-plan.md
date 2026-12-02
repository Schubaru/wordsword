# Haiklu: more fun, same notebook — build plan

Written 2026-12-02. Decisions from Alex the same day: two labelled banks (classic poets by name, the rest "a wordsword original"), streaks/stats + guess count/scoring + past days all reopened, iOS first, one focused update.

## The thesis

**You pencil your word into someone's poem. The pen only comes out for the right one.**
Everything below serves that: the guess happens *in the poem*, the paper helps a little more with each miss, and the reveal teaches you the word.

## What's wrong today (from the audit and a play-through)

- A score is one number with no direction. "web 61, thread 61" tells you nothing about where to go next.
- Opposites score hot: "noise" scores 93 for *hush* (the embedding puts antonyms close together).
- Four guesses on words like *gossamer*, *rime*, *ochre* means three bits of feedback, then a coin flip.
- The reward for solving is a number. The app is a dictionary, yet the meaning is a tap away.
- The bank runs out: 39 winter poems, so poems repeat from Jan 9. Spring and summer are empty.

## Update A — one release, in this order

### 1. Pencil in the blank
- Typing writes the word into the blank, live, in pencil grey (`ink2`), so you read the poem with your word in it.
- Tap the blank to focus the field.
- A miss: the pencilled word is struck through and drops to its guess line. The right word: the existing slash + pink highlighter.
- Reduce Motion: crossfades.
- Files: `HaikuzyView.swift` (`HaikuPoem` / `HiddenWord` take a `draft`).

### 2. The paper helps (rules change)
- **5 guesses** instead of 4 (`HaikuzyRules.maxGuesses`). Total stays "sum + 100 per unused guess", so the max becomes 500.
- After the 2nd miss the blank turns into one dash per letter. After the 3rd miss the pen writes the first letter. Free; paid hints stay as they are.
- Caption says the direction, not just the temperature: "Warmer" / "Colder" against your last guess (first guess keeps Cold / Lukewarm / Warm / So close).
- Opposites: the near-words script also pulls antonyms (Datamuse `rel_ant`); an antonym is capped at 40 and the caption says "That's the opposite".
- Files: `Haikuzy.swift`, `Scripts/make-haikuzy-near.swift`, `haikuzy-near.txt`, self-checks (`noise → hush < 50`).

### 3. The reveal teaches
- Results becomes a system `.sheet` with detents (deletes the hand-rolled overlay and drag gesture).
- Under the poem: part of speech and a one-sentence definition from `Dictionary.lookup`, and a one-tap "Save to a wordlist". "Look up" stays for the full entry.
- A loss names your closest guess ("Closest: noise, 93") instead of only "Not today".
- Share text gets warmth bars: `Haiklu #23 ▃▅▇█ 388`.

### 4. Tidy the controls
- Hint moves out of the crowded header to a chip beside the field ("Hint · 200"), where the thumb is when you're stuck. Header becomes back · knight · coins · ?.
- Did-you-mean chips grow to 44pt. Placeholder goes to full `ink2` (currently about 4.1:1).
- How to play drops from seven lines to four.

### 5. A quiet record
- One "Record" sheet from results: played, solved, average total, best total, a five-bar "solved in" chart, and "days in a row" shown only at 2 or more. No lost-streak message, nothing on Home, no reminders.
- Data: `save.totals` already exists; add `solvedIn: [Int: Int]`. Old 400-max days are kept as they are.

### 6. Two banks, labelled
- New `haiku-classics.txt`: `season | Poet, year | line / line / line`, each with the Japanese original and its source in a comment above it.
- Poets: Bashō, Buson, Issa, Chiyo-ni, Shiki (all public domain). English is a fresh translation written for wordsword, because published translations (Blyth, Hass, Hamill…) are still in copyright. Same check as the Nov 10 IP review before release.
- **Sundays are classic days**, starting the first Sunday after release. Classic words are plainer (frog, moon, pond), so Sunday is the easy day of the week.
- Under every poem, in `.pron` ink-2: "Bashō, 1686" or "a wordsword original". Same line on the Home card and the share text.
- Day selection: from a cutover day number, the original bank counts only non-Sunday days; days before the cutover keep today's rule so nothing already played changes. Reorder the unplayed tail so *solstice* (Dec 21), *confetti* (Dec 31) and *calendar* (Jan 1) still land on their dates.
- Content I write for Alex's review: 12 winter classics (Sundays to Feb 28) and 40 winter originals (covers Jan 13 – Feb 28). Spring (92 days) is the next batch, due before Mar 1.

### 7. Web parity for the rules only
- The same day must be the same puzzle everywhere, so the rule and data changes (5 guesses, letter reveals, antonym cap, classic Sundays, author label) go to `docs/play/haiklu.js` + `haiklu-bank.json` and are re-copied to `~/haiklu` in the same release. The pencil-in and the record stay iOS-only for now.

## Update B — next, not now
- **Past days**: a notebook index of every haiku so far; missed ones are playable, pay coins, and don't count toward days in a row. Needs the save to hold guesses per day.
- Share as an image card (the poem with the blank still hidden + your bars).
- Web port of the pencil-in and the record.

## Left out on purpose
- User submissions: needs a backend, moderation and licence terms. The bank format carries an author field, so it's ready when that exists.
- Leaderboards, sound, confetti, reminders.

## Checks
- `HaikuzyBank.selfCheck()` extended (classic lines parse, every classic has a poet, pinned dates, days before cutover unchanged, antonym cap). Mac logic tests with `-Onone`.
- Simulator: light, dark, largest Dynamic Type, Reduce Motion, VoiceOver labels for the pencilled blank and the letter reveals.
- After adding resource files: `xcodegen generate`, then `git checkout -- Wordsword/Info.plist`.
