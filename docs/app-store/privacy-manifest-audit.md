# Required-reason API privacy manifest audit

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.6): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> [简体中文](privacy-manifest-audit.zh-CN.md) · Audited 2026-12-20 · Applies to 1.8.6 (Build 19) · Database schema v7

## Conclusion

The app's own code uses only one class of required-reason API: **UserDefaults**. `PrivacyInfo.xcprivacy` now declares:

| API category | Reason | Use |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1` | Read/write preferences available only to this app: time-range selection, the quick-entry currency switch, automatic-backup status and bookmarks, app-lock flags/grace period, and the UI-test-only named suite. |

`NSPrivacyTracking=false`, `NSPrivacyTrackingDomains=[]` and `NSPrivacyCollectedDataTypes=[]` are unchanged. No data collection or tracking was added.

## How the audit was done

1. Compared the five API categories and symbol lists in Apple's [TN3183](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest) and [Describing use of required reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api).
2. Searched all Swift sources under `PersonalLedger/` for `UserDefaults`, `@AppStorage`, file-timestamp APIs, disk-space APIs, boot-time APIs and `activeInputModes`.
3. Checked the source and bundled `PrivacyInfo.xcprivacy` of the SwiftPM dependencies (GRDB 7.12.1, ZIPFoundation 0.9.21).
4. After building, inspected `PrivacyInfo.xcprivacy` and `Info.plist` inside `PersonalLedger.app`. See “Verification” below.

## Results by category

| Category | App code | Evidence / notes |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | **Used, declared with CA92.1** | `AppModel`, `EntryCurrencyPreference`, `TimeRangeSelection`, `AutoBackupController`, `AppLockController`; `@AppStorage` in `CurrencySettingsViews` and `EntryFlowView`. All are the app's own `UserDefaults.standard` or an in-app named suite; there is no App Group, cross-app sharing or MDM configuration read. |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | Not used | No `creationDate` / `modificationDate` / `contentModificationDateKey` / `getattrlist` / `stat` calls in app code. The one `URL.resourceValues` call asks only for `.isDirectoryKey` (to check a backup folder); it does not read timestamps. |
| `NSPrivacyAccessedAPICategoryDiskSpace` | Not used | No capacity keys, `statfs` / `statvfs` / `systemFreeSize` calls. Backup failures are reported by the write error; the app does not preflight disk space. |
| `NSPrivacyAccessedAPICategorySystemBootTime` | Not used | No `systemUptime`, `mach_absolute_time` or similar calls. |
| `NSPrivacyAccessedAPICategoryActiveKeyboards` | Not used | No `UITextInputMode.activeInputModes` call; standard SwiftUI keyboard types are used. |

### Dependency manifests

- **GRDB 7.12.1**: its source contains none of the above required-reason APIs; its bundled manifest has an empty `NSPrivacyAccessedAPITypes` array.
- **ZIPFoundation 0.9.21**: its bundled manifest declares `NSPrivacyAccessedAPICategoryFileTimestamp` / `0A2A.1`. That is the SDK's own declaration and stays in its resource bundle; the app manifest does not duplicate a file-timestamp declaration for an API the app does not call directly.
- There are no analytics, advertising, crash-reporting, attribution or other third-party SDKs. Apple frameworks (SwiftUI, Swift Charts, StoreKit, LocalAuthentication and so on) are not SDKs to declare in the app manifest.

## Scope and boundaries

- UserDefaults holds preferences and state, not the ledger body. The ledger body is in `Library/Application Support/PersonalLedger/ledger.sqlite`.
- App Lock stores only its enabled flag and grace period in UserDefaults. It stores no biometric data or passcode and does not encrypt the database.
- When the user explicitly enables “back up to a folder”, the app accesses the folder through a security-scoped bookmark and writes `.plbackup` files. That is user-authorised file access, not disk-space or timestamp collection.
- If a future change introduces another required-reason API, update this audit, the manifest and `PrivacyManifestTests` together. Audit any new SDK's manifest and data behaviour first.

## Verification

- `plutil -lint PersonalLedger/Resources/PrivacyInfo.xcprivacy` passes.
- `PrivacyManifestTests.testUserDefaultsIsDeclaredAndNoDataIsCollectedOrTracked` asserts that the app bundle contains the manifest, that it declares only UserDefaults/CA92.1, and that tracking and collected-data arrays are empty.
- The simulator build's `PersonalLedger.app/PrivacyInfo.xcprivacy` matches the source manifest. Test results are recorded in the v1.8.6 delivery report.

## References

- [TN3183: Adding required reason API entries to your privacy manifest](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)
- [Describing use of required reason API (category and reason wording)](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
- [App privacy configuration / NSPrivacyAccessedAPITypes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes)
