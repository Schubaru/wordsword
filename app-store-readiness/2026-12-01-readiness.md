# App Store readiness — wordsword — 2026-12-01

Previous report: [2026-11-15-readiness.md](2026-11-15-readiness.md). Requirements fetched today: [requirements-snapshot-2026-12-01.md](requirements-snapshot-2026-12-01.md).

## Verdict
**Submitted.** wordsword 1.0, **build 4**, was submitted for App Review on 2026-12-01 at 2:38 PM. Its status is **Waiting for Review**, and Apple says reviews take up to 48 hours. Release is **manual**, so nothing goes live until you press Release after approval.

Approval is never guaranteed. Reviewers use judgment.

## Requirements freshness
| Source | Status | Apple's last-updated |
|---|---|---|
| Review Guidelines | Fetched. 2.1 read word for word; the rest from a summary | October 16, 2026. No change. |
| Upcoming requirements | Fetched in full | Newest item Sept 9, 2026. No change. |
| Screenshot specs | Fetched, partly as a summary | No change. |
| Required-reason codes (JSON) | Fetched | Used for the 1C8F.1 fix below. |
| Developer news | Fetched | Nothing new for submission since 11-15. |

**Toolchain:** Xcode 26.6 with the iOS 26.5 SDK. That meets the current rule ("Xcode 26 or later … SDK for iOS 26"). **The upload also warned that from April 2027 uploads need the iOS 27 SDK (Xcode 27).**

## Since last run (11-15)
**Code:** 16 commits went in after build 3: widgets, Haiklu coin hints with a shared wallet, the new search row, and the define-chat redesign. Build 3 no longer matched the app, so **build 4** was archived from `2c2210a` and uploaded. It's the build that was submitted.

**Fixed in code:**
- **Privacy manifest and App Group.** The new widgets read the word of the day from the App Group suite `group.com.alexschumacher.Wordsword` (`Wordsword/WordOfTheDaySchedule.swift:38`). The app's manifest only declared `CA92.1`, which Apple's text limits to defaults "only accessible to the app itself". It now also declares **`1C8F.1`**, the App Group reason. The widget extension compiles the same file, and it now has its own `WordswordWidgets/PrivacyInfo.xcprivacy` declaring `1C8F.1`. Verified that both manifests end up inside the built `.app` and `.appex`.
- **Build number 3 → 4** in both targets (`project.yml`), with your OK.

**Done in App Store Connect, with your OK:**
| Item | What was entered |
|---|---|
| Price | **$0.00** (Free), all storefronts |
| App Privacy | **Data Not Collected**, published |
| Content Rights | "Yes, it contains third-party content and I have the necessary rights" (Wiktionary CC BY-SA, WordNet) |
| Age ratings | All No/None except **Profanity: Infrequent** and **Mature/Suggestive themes: Infrequent**, because definitions show whatever word is looked up. Calculated rating: **9+** |
| Availability | **China mainland removed**, which leaves 147 storefronts (the EU was already out). China now requires a Security Assessment and an AIGC filing before distribution. |
| Mac and Vision Pro | Both unticked, so the app is iPhone only |
| Review contact | Alex Schumacher, +1 904 476 9666, abschuzy@gmail.com |
| Review notes | Updated: coins are now a shared wallet (earned in Word Wheel and Haiklu, spent on hints in either), plus a paragraph on the widgets |
| Build | 3 swapped for **4** |

## Blockers
None. Submission was accepted.

## Likely rejection — reviewer discretion
- **R1. 4.1 comparison with Wordle and Connections.** Low risk, unchanged. If it comes up, answer in the Resolution Center: the marks, colours, share format and labels are your own, and every game ends on a word's meaning.
- **R2. The Home screenshot shows the old search layout.** Build 4 has the floating search row, but `09-home` predates it. That's a small 2.3 accuracy risk. If you change the panel, you can do it in the next version.

## Polish (carried over)
- **P1. Datamuse needs an API key from 2027-02-01** (`Dictionary.swift:231`). Definitions stop working on that date.
- **P2. Haiklu has 60 haiku, and they run out around Jan 8.** That could be only weeks after launch.
- **P3. A cold model can miss the 8-second timeout** (`Simplifier.swift:177`).
- **P4. iOS 27 SDK from April 2027.** Updates after that need Xcode 27.

## Unverified
- **Sign in with Apple on a release-signed build** (sign in, sign out, delete account, revoke). It has still never been confirmed on a phone. Build 4 is on TestFlight, so run through it now, before the reviewer does.
- The widgets on a real device, including whether the App Group meanings show up.
- The mic and speech permission prompts.

## N/A — checked, does not apply
3.1.1/3.1.2 (no StoreKit; coins can't be bought), 4.8 (Sign in with Apple is the only login), 5.1.2(i) (the model runs on the device), third-party SDKs (none), iPad (iPhone only), encryption (exempt).

## Needs your decision
- **D1. EU and China.** Both are excluded for now. To add the EU, declare trader status. China needs government filings.
- **D4. Datamuse API key.** Needed before 2027-02-01.
- **Korea (FYI).** The age-rating screen says some apps need a GRAC game-rating number to sell in Korea. wordsword's primary category is Reference, so it may not apply. If Apple asks, the fix is the same as China: remove Korea.

## Next steps
1. Install build 4 from TestFlight and run the Sign in with Apple checks, plus the widgets.
2. Watch for the review email (up to 48 hours). If anything is rejected, paste the message here.
3. Once approved, press **Release**, then change the "coming soon" chip on the site to `https://apps.apple.com/app/id6833128996` (`docs/index.html:91`).
4. Push `workbench` and `main`. Commit `2c2210a` (the manifest fix and build 4) is local only.
