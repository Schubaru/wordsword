# Requirements snapshot — 2026-11-15

Quotes marked [summary] come from a model summary of the page, not the page's own words.

| # | Source | Status | Last updated |
|---|---|---|---|
| 1 | https://developer.apple.com/app-store/review/guidelines/ | Fetched. ~80k of 114k characters read verbatim (through 4.x); 5.x came as a summary | "October 16, 2026" [summary]. No change since 11-13. |
| 2 | https://developer.apple.com/news/upcoming-requirements/ | Fetched in full | Newest item Sept 9, 2026. No change. |
| 3 | https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/ | Fetched; iPhone section past the truncation, so [summary] | Not shown |
| 4 | https://developer.apple.com/tutorials/data/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons.json | Fetched in full (curl) | Not shown |

## Extracts cited this run
- **2.1(a)** (verbatim): "Submissions to App Review … should be final versions with all necessary metadata and fully functional URLs included; placeholder text, empty websites, and other temporary content should be scrubbed before submission."
- **2.3.7** (verbatim): "App names must be limited to 30 characters."
- **4.1(a)** (verbatim): "Don't simply copy the latest popular app on the App Store, or make some minor changes to another app's name or UI and pass it off as your own."
- **4.1(c)** (verbatim): "You cannot use another developer's icon, brand, or product name in your app's icon or name, without approval from the developer."
- **4.2** (verbatim): "If your App doesn't provide some sort of lasting entertainment value or adequate utility, it may not be accepted."
- **4.8** (verbatim, start): "Apps that use a third-party or social login service … to set up or authenticate the user's primary account with the app must also offer as an equivalent option another login service…"
- **5.1.1(i)** [summary]: "All apps must include a link to their privacy policy in the App Store Connect metadata field and within the app in an easily accessible manner."
- **5.1.1(v)** [summary]: "If your app supports account creation, you must also offer account deletion within the app."
- **5.1.2(i)** [summary]: "You must clearly disclose where personal data will be shared with third parties, including with third-party AI, and obtain explicit permission before doing so."
- **5.2.2** [summary]: "ensure that you are specifically permitted to do so under the service's terms of use."
- **Upcoming requirements** (verbatim): "Apps uploaded to App Store Connect must be built with Xcode 26 or later using an SDK for iOS 26…" (since Apr 28, 2026); "iOS and iPadOS apps uploaded to App Store Connect must target iOS 13 or later." (since Sept 9, 2026).
- **Screenshots** [summary]: required "At least one screenshot for iPhone with Dynamic Island (medium display)" — 1179×2556 or 1206×2622. Large display (1260×2736, 1290×2796, 1320×2868) optional. "Images can't include alpha channels or transparencies." iPhone Duo: "Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later."
- **CA92.1** (verbatim): "Declare this reason to access user defaults to read and write information that is only accessible to the app itself."

## Fetch notes
The `/documentation/bundleresources/privacy-manifest-files/…json` and `/tutorials/data/…/describing-use-of-required-reason-api.json` URLs return 404 today; the `app-privacy-configuration/nsprivacyaccessedapitypes/…` JSON above (the one used on 11-11) still works.
