# Requirements snapshot — 2026-12-01

| Source | URL | Status | Apple's date |
|---|---|---|---|
| Review Guidelines | https://developer.apple.com/app-store/review/guidelines/ | Fetched. 2.1 word for word; 4.1, 4.2, 4.8, 5.1.1(v) and 5.1.2(i) from a summary | October 16, 2026 (same as 11-15) |
| Upcoming requirements | https://developer.apple.com/news/upcoming-requirements/ | Fetched in full | Newest Sept 9, 2026 (same as 11-15) |
| Screenshot specs | https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications/ | Fetched; the iPhone list came from a summary | — |
| Developer news | https://developer.apple.com/news/ | Fetched | Items after 11-15: Nov 16 (macOS data access), Nov 17 (tax and price), Nov 18 (award finalists). Nov 2 "Upcoming: new age rating content descriptors" wasn't opened. |
| Required-reason codes | https://developer.apple.com/tutorials/data/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons.json | Fetched | — |

## Rules cited
- **2.1(a):** "We will reject incomplete app bundles and binaries that crash or exhibit obvious technical problems."
- **SDK:** "Apps uploaded to App Store Connect must be built with Xcode 26 or later using an SDK for iOS 26" (April 28, 2026). Minimum target is iOS 13 (Sept 9, 2026). The upload of build 4 also printed this warning: **from April 2027, uploads must use the iOS 27 SDK (Xcode 27).**
- **UserDefaults CA92.1:** "information that is only accessible to the app itself … or writing information that can be accessed by other apps" is **not** permitted.
- **UserDefaults 1C8F.1:** "read and write information that is only accessible to the apps, app extensions, and App Clips that are members of the same App Group".
- **Screenshots:** 6.9" accepts 1260×2736, 1290×2796 or 1320×2868. 6.3" accepts 1179×2556 or 1206×2622. No alpha channel.
