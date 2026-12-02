#!/usr/bin/env python3
"""Builds Wordsword/examples.tsv: WordNet 3.0's own usage examples, one per line as
word<TAB>pos<TAB>example<TAB>gloss, kept only when the example actually uses the word.

    curl -LO https://wordnetcode.princeton.edu/3.0/WNdb-3.0.tar.gz && tar xzf WNdb-3.0.tar.gz
    python3 -I Scripts/make-examples.py dict Wordsword/examples.tsv

WordNet 3.0 © Princeton University (credited in Settings → About)."""
import re, sys

src, out = sys.argv[1], sys.argv[2]
POS = {"noun": "noun", "verb": "verb", "adj": "adjective", "adv": "adverb"}
rows = set()
for f, pos in POS.items():
    for line in open(f"{src}/data.{f}", encoding="utf-8", errors="replace"):
        if line.startswith(" ") or "|" not in line:
            continue
        head, gloss = line.split("|", 1)
        meaning = gloss.split('"')[0].strip(" ;")   # which sense the example belongs to
        parts = head.split()
        words = [parts[4 + 2 * i].lower() for i in range(int(parts[3], 16))]
        words = [w for w in (re.sub(r"\(.*\)$", "", w) for w in words) if w.isalpha()]
        for ex in re.findall(r'"([^"]+)"', gloss):
            ex = ex.strip()
            if len(ex.split()) < 3:
                continue
            for w in words:
                if re.search(rf"\b{re.escape(w)}\w*\b", ex, re.I):
                    rows.add((w, pos, ex, meaning))
with open(out, "w", encoding="utf-8") as o:
    for w, pos, ex, meaning in sorted(rows):
        o.write(f"{w}\t{pos}\t{ex}\t{meaning}\n")
print(len(rows), "examples,", len({r[0] for r in rows}), "words")
