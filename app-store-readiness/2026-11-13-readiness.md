# App Store readiness — wordsword — 2026-11-13

Previous report: [2026-11-11-readiness.md](2026-11-11-readiness.md). Requirements fetched today: [requirements-snapshot-2026-11-13.md](requirements-snapshot-2026-11-13.md). Listing copy: [app-store-listing.md](app-store-listing.md).

## Verdict
**No known blockers remain. wordsword is ready to submit.** The build to submit is **1.0 (3)**, archived from `436d36a` and uploaded on 11-11. Its app code is the same as `HEAD`. The only commit since then (`fca65a7`) touched the landing page, a UI-test demo and a script, none of which ship.

Everything left happens in App Store Connect and on your iPhone. The order is: TestFlight build 3, fill in the version page, then submit. This run changed nothing in the code or copy.

Approval is never guaranteed. Reviewers use judgment, and this audit covers the repo plus the guidelines as published today.

## Requirements freshness
| Source | Status | Apple's last-updated |
|---|---|---|
| App Store Review Guidelines | Fetched | October 16, 2026 [summary]. No change since 11-11. |
| Upcoming requirements | Fetched | Newest item Sept 9, 2026. No change. |
| Screenshot specifications | Fetched | No change. iPhone Duo screenshots are still only required for iOS 27.1 SDK builds, from April 2027. |
| Required-reason API codes (JSON) | Fetched | CA92.1 is still listed, with the same wording. |

**Toolchain:** Xcode 26.6 with the iOS 26.5 SDK meets "Xcode 26 or later … SDK for iOS 26". The iOS 17 target meets "iOS 13 or later".

## Since last run (2026-11-11)
**Closed:** nothing was open.

**New code reviewed (`a00be15..HEAD`):**
- **Haikuzy renamed to Haiklu.** Every user-facing string now says Haiklu: the hub row (`GamesHubView.swift:13`), the screen title, the Home card and its VoiceOver text (`HaikuzyView.swift`), the share text (`Haikuzy.swift:422`), the Settings credits (`SettingsView.swift:81`), the listing, and the live privacy and support pages. "Haikuzy" survives only as Swift type and file names, which users never see.
- **Build 3 metadata.** `CFBundleVersion` is 3 and `CFBundleShortVersionString` is 1.0. Encryption is set to exempt (`ITSAppUsesNonExemptEncryption` false). The privacy manifest is unchanged.
- **Screenshots.** The 18 panels, including the new `02-haiklu`, measure 1206×2622 (6.3) and 1320×2868 (6.9). None has an alpha channel. The 6.3 set fills the required "Dynamic Island (medium display)" slot.
- **Landing page (the Marketing URL).** It returns 200 and has no dead button. The `apps.apple.com/app/idXXXXXXXXXX` link exists only in a CSS comment (`docs/index.html:91`). The visible element is a "coming soon" chip, not a link, so it's fine for 2.1(a).
- **Live pages.** https://schubaru.github.io/wordsword/, …/privacy.html (effective November 11, 2026, says Haiklu) and …/support.html all return 200.

**New findings:** none.

## Blockers
None.

## Likely rejection — reviewer discretion
- **R1. 4.1(a) comparison with Wordle and Connections is still low.** This is unchanged from 11-11. If a reviewer raises it, reply in the Resolution Center. Point out that the marks, colours, share format and labels are your own, and that every game ends on a word's meaning.

## Polish (carried over)
- **P1. Datamuse needs an API key from 2027-02-01** (`Dictionary.swift:231`). It isn't a review issue, but definitions stop working on that date (5.2.2 asks you to stay within the service's terms).
- **P2. Haiklu has 60 haiku.** They run out on Jan 8, and then winter repeats.
- **P3. A cold model can miss the 8-second timeout** (`Simplifier.swift:177`). Check it in TestFlight.

## Unverified
This audit can't cover these. They need build 3 on a real iPhone, through TestFlight:
- **Sign in with Apple end to end:** sign in, sign out, delete account, and revoking access in iOS Settings. **It has still never run on a release-signed build.** This is the most important check before you submit.
- The mic and speech permission prompts, and what happens if you deny them.
- "Explain it differently" replies on an Apple Intelligence iPhone (P3).
- The daily games across a real midnight, and how the Haiklu, Plexicon and Linking words share text looks in Messages.
- **Build 3 processing.** I can't see App Store Connect. Check that build 3 is listed under TestFlight and that Apple sent no "issues" email.

## N/A — checked, does not apply
- **3.1.1 / 3.1.2:** no StoreKit and no paywall. Word Wheel coins can't be bought.
- **4.8:** Sign in with Apple is the only login.
- **5.1.2(i) third-party AI:** the model runs on the device.
- **1.2 user-generated content:** nothing passes between users.
- **Third-party SDKs and privacy manifests:** the app has none.
- **iPad:** the app is iPhone only (`TARGETED_DEVICE_FAMILY` 1).

## Fixed automatically
Nothing this run.

## Needs your decision
1. **D4. Datamuse.** Do you want to email them now (I can draft it), or after launch? It needs to happen before 2027-02-01.

## Next steps
Every remaining step is yours, in this order:
1. **TestFlight.** Install build 3 on your iPhone and run every Unverified check. Start with Sign in with Apple.
2. **App Information.**
   - Name: `wordsword: AI Dictionary`.
   - Subtitle: `Thesaurus, flashcards & games`.
   - Categories: Reference, plus Games → Word.
   - Privacy Policy URL: https://schubaru.github.io/wordsword/privacy.html
   - Age rating: answer the questionnaire using the drafts in listing §8.
   - Digital Goods: **No**.
3. **App Privacy:** choose Data Not Collected. **Pricing:** Free.
4. **Version 1.0 page.**
   - Screenshots: upload `screenshots/6.3`, plus `6.9` if you want it.
   - Description, keywords and promotional text: paste them from the listing. **Paste again anything you pasted before 11-11**, because the copy now says Haiklu.
   - Support URL: https://schubaru.github.io/wordsword/support.html
   - Marketing URL: https://schubaru.github.io/wordsword/
   - Copyright: "© 2026 N00B-Labs".
   - Review notes: listing §7.
   - Build: **select build 3**, not build 1 or 2.
5. **Submit for review** with **manual release**.
6. **After approval:** replace the "coming soon" chip on the landing page with the real App Store link (`docs/index.html:91`).
