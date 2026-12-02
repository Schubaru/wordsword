# Requirements snapshot — 2026-11-13

Every source returned HTTP 200 and none had moved. Quotes marked [summary] come from a model summary of the page, not the page's own words.

| # | Source | Status | Last updated |
|---|---|---|---|
| 1 | https://developer.apple.com/app-store/review/guidelines/ | Fetched. The first ~40k characters (up to 2.5.8) were read verbatim; 4.x and 5.x came as a summary | "October 16, 2026" [summary]. No change since 11-11. |
| 2 | https://developer.apple.com/news/upcoming-requirements/ | Fetched in full | Newest item is Sept 9, 2026. No change. |
| 3 | https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/ | Fetched (partly a summary) | Not shown |
| 4 | …/nsprivacyaccessedapitypereasons.json | Fetched in full | Not shown |

## Extracts cited this run
- **2.1(a)** (verbatim): "Submissions to App Review, including apps you make available for pre-order, should be final versions"; "We will reject incomplete app bundles and binaries that crash or exhibit obvious technical problems."
- **2.3.7** (verbatim): "App names must be limited to 30 characters."
- **4.1(a)** [summary]: "Don't simply copy the latest popular app on the App Store". **4.1(c)** [summary]: "You cannot use another developer's icon, brand, or product name in your app's icon or name".
- **4.2** [summary]: "If your App doesn't provide some sort of lasting entertainment value or adequate utility, it may not be accepted."
- **4.8** [summary]: "must also offer as an equivalent option another login service…". This applies only to apps that use a third-party login.
- **5.1.1(i)** [summary]: "All apps must include a link to their privacy policy in the App Store Connect metadata field and within the app".
- **5.1.1(v)** [summary]: "If your app supports account creation, you must also offer account deletion within the app."
- **5.1.2(i)** [summary]: "…clearly disclose where personal data will be shared with third parties, including with third-party AI".
- **5.2.2** [summary]: "ensure that you are specifically permitted to do so under the service's terms of use."
- **Upcoming requirements** (verbatim): apps "must be built with Xcode 26 or later using an SDK for iOS 26" (since Apr 28, 2026), and "must target iOS 13 or later" (since Sept 9, 2026).
- **Screenshots:**
  - Required: "At least one screenshot for iPhone with Dynamic Island (medium display)". That's 1179×2556 or 1206×2622.
  - Large display (1260×2736, 1290×2796 or 1320×2868) is optional.
  - iPhone Duo: "Starting in April 2027, screenshots will be required for any app using the iOS 27.1 SDK or later."
- **CA92.1** (verbatim): "Declare this reason to access user defaults to read and write information that is only accessible to the app itself."
