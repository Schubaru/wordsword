# App Store readiness — wordsword — 2026-11-15

Previous report: [2026-11-13-readiness.md](2026-11-13-readiness.md). Requirements fetched today: [requirements-snapshot-2026-11-15.md](requirements-snapshot-2026-11-15.md). Listing copy: [app-store-listing.md](app-store-listing.md).

## Verdict
**The code has no known blockers, but App Store Connect does.** This is the first run that looked inside App Store Connect itself (signed in through Chrome, app ID 6833128996). Several required sections there were never filled in, so the **Add for Review** button stays greyed out. Each one is a few clicks, and each is an answer or a legal declaration that only you can make. The list is under Blockers.

Approval is never guaranteed. Reviewers use judgment, and this audit covers the repo, App Store Connect as it stood today, and the guidelines as published today.

## Requirements freshness
| Source | Status | Apple's last-updated |
|---|---|---|
| App Store Review Guidelines | Fetched (4.x and earlier read word for word; 5.x from a summary) | October 16, 2026 [summary]. No change since 11-13. |
| Upcoming requirements | Fetched in full | Newest item Sept 9, 2026. No change. |
| Screenshot specifications | Fetched (the iPhone section came from a summary) | No change. |
| Required-reason API codes (JSON) | Fetched | CA92.1 is unchanged. |

**Toolchain:** Xcode 26.6 with the iOS 26.5 SDK meets "Xcode 26 or later … SDK for iOS 26". The iOS 17 target meets "iOS 13 or later".

## Since last run (2026-11-13)
**App code:** nothing changed. `git diff 436d36a HEAD -- Wordsword project.yml` is empty, so build 3 is still current.

**App Store Connect, as found:**
- **Already done:** name, subtitle, categories (Reference, plus Games → Word), privacy policy URL, 9 screenshots in the 6.3" slot, and promotional text, description and keywords (they match the listing character for character, Haiklu included). Also support and marketing URLs, copyright "© 2026 N00B-Labs", **build 3** selected, and **manual release**.
- **TestFlight build 3:** 1 install, 10 sessions, no crashes. Its status reads "Waiting for Review", which is the external-testing beta review and doesn't affect App Store submission.

**Fixed in App Store Connect this run:**
- **"Sign-in required" unticked** on the version page. It was ticked but had no demo account, so App Review would have bounced the app with "we need a demo account". The app needs no login, and Sign in with Apple can't be given to a reviewer as a username and password anyway.
- **Review Notes filled in** with listing §7 (1,640 characters, saved).
- **App Privacy answered "No, we do not collect data"** and saved. It is **not published**. Publishing asks you to agree that the answers are accurate and lawful, which is your declaration to make.

## Blockers
All of these are in App Store Connect. Add for Review stays disabled until they're done.

- **B1. App Privacy isn't published.** In App Privacy, click **Publish**. The "Data Not Collected" answer is already saved.
- **B2. No price is set.** In Pricing and Availability, click **Add Pricing**, choose **$0.00**, then **Next** and **Confirm**. I started this, but the permission check stopped me. Nothing was saved.
- ~~**B3. App availability isn't set up, and the EU needs your trader status.**~~ **Closed later on 11-15.** You chose to skip the EU for now, so availability is set to **148 countries or regions**: all 175 minus the 27 EU member states. Each one shows "Available on App Release". To add the EU later, declare your trader status in App Information → Digital Services Act, then use **Manage Availability**.
- **B4. Age ratings haven't been answered.** In App Information, click **Set Up Age Ratings**. The draft answers are in listing §8. The Apps page says there are **new social media questions**. For wordsword they should be No, because nobody can post, follow or message other users.
- **B5. Content Rights isn't set.** In App Information, click **Set Up Content Rights Information**. The app shows third-party content (Wiktionary and WordNet definitions, credited in Settings under CC BY-SA and the WordNet licence). The honest answer is "Yes, it contains third-party content", and you confirm you have the rights to use it. This is a legal declaration, so it's yours.
- **B6. The App Review contact is empty.** On the version page, under App Review Information, fill in first name, last name, phone and email. Then click Save.

## Likely rejection — reviewer discretion
- **R1. 4.1(a) comparison with Wordle and Connections.** Still low and unchanged. If it comes up, reply in the Resolution Center: the marks, colours, share format and labels are your own, and every game ends on a word's meaning.

## Polish (carried over)
- **P1. Datamuse needs an API key from 2027-02-01** (`Dictionary.swift:231`). Definitions stop working on that date (5.2.2).
- **P2. Haiklu has 60 haiku.** They run out on Jan 8.
- **P3. A cold model can miss the 8-second timeout** (`Simplifier.swift:177`).
- **App Accessibility** (the new section in the sidebar) is empty. The page reads like an optional showcase ("Showcase Your Accessibility Support"), and I didn't fetch a rule that makes it required. **UNVERIFIED**: if Add for Review still complains after B1–B6, this is the next place to look.

## Unverified
These need you and your iPhone:
- **Sign in with Apple on build 3:** sign in, sign out, delete account, and revoke access in iOS Settings. Build 3 has 10 TestFlight sessions, but I can't tell whether this flow was one of them. **It's the one flow that has never been confirmed on a release-signed build.**
- The mic and speech permission prompts, including what happens if you deny them.
- How the share text looks in Messages.

## N/A — checked, does not apply
- **3.1.1 / 3.1.2:** no StoreKit and no paywall.
- **4.8:** Sign in with Apple is the only login.
- **5.1.2(i) third-party AI:** the model runs on the device.
- **1.2 user-generated content:** none.
- **Third-party SDKs:** none.
- **iPad:** the app is iPhone only.
- **Encryption:** exempt (`ITSAppUsesNonExemptEncryption` false), so no documentation is needed.

## Needs your decision
1. **D1. Selling in the EU.** Decided: skip the EU for now (see B3). It's still open for later. A trader declaration puts your address, phone and email on the EU product page. A non-trader declaration is possible if the app isn't a business activity for you.
2. **D2. Mac App Store.** In Pricing and Availability, "Make this app available" on Apple silicon Macs is **ticked** (that's the default). The app has never been tested on a Mac. Untick it if you'd rather launch on iPhone only.
3. **D4. Datamuse email.** It's still open, and it needs to happen before 2027-02-01.

## Next steps (in order)
1. On your iPhone, run the Sign in with Apple checks on TestFlight build 3.
2. Do B1, B2, B4, B5 and B6. They take about 10 minutes, and nothing needs to be rebuilt.
3. Decide D2 (Mac).
4. On the version page, click **Add for Review**, then **Submit**. Release is set to manual, so nothing goes live until you press Release.
5. After approval: replace the "coming soon" chip with the App Store link (`docs/index.html:91`). The app's ID is 6833128996, so the link is `https://apps.apple.com/app/id6833128996`.
