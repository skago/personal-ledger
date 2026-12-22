# Required-reason API privacy manifest audit

> [简体中文](privacy-manifest-audit.zh-CN.md) · Audited 2026-12-22 · Applies to 1.8.8 (Build 21) · Database schema v7
>
> P4.1.3 pre-submission correction (2026-12-22): the 2026-12-20 audit missed `SafetyBackupStore`'s reads of safety-copy file timestamps. `NSPrivacyAccessedAPICategoryFileTimestamp` / `C617.1` is now declared in `PrivacyInfo.xcprivacy`, and `PrivacyManifestTests` was extended.

## Conclusion

The app's own code uses **UserDefaults** and **FileTimestamp** required-reason APIs. `NSPrivacyAccessedAPITypes` now declares:

| API category | Reason | Use |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | `CA92.1` | App-only preferences: time range, entry currency toggle, automatic-backup state and bookmarks, App Lock flags, UI-test suite, etc. |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `C617.1` | `SafetyBackupStore` reads `creationDateKey` / `contentModificationDateKey` (and `fileSizeKey`) of the app-generated files in its own `SafetyBackups/` container folder to display and sort local safety copies. Only app-container files created by the app are read. |

`NSPrivacyTracking=false`, `NSPrivacyTrackingDomains=[]`, `NSPrivacyCollectedDataTypes=[]` are unchanged. No collection, tracking or network was added.

## Five categories

| Category | App code | Evidence |
| --- | --- | --- |
| `NSPrivacyAccessedAPICategoryUserDefaults` | **Used; CA92.1 declared** | `AppModel`, `EntryCurrencyPreference`, `TimeRangeSelection`, `AutoBackupController`, `AppLockController`, `@AppStorage` in settings/entry. App-only standard defaults or an app-local named suite; no App Group or MDM. |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | **Used; C617.1 declared** | `Services/SafetyBackupStore.swift:55-63` uses `.creationDateKey` / `.contentModificationDateKey` / `.fileSizeKey` to list and sort local safety copies in `Application Support/PersonalLedger/SafetyBackups/`. `AutoBackupController` only reads `.isDirectoryKey` (no timestamp). No timestamps outside the app container are read. |
| `NSPrivacyAccessedAPICategoryDiskSpace` | Not used | No capacity keys / `statfs` / `statvfs`; write errors are reported. |
| `NSPrivacyAccessedAPICategorySystemBootTime` | Not used | No `systemUptime` / `mach_absolute_time`. |
| `NSPrivacyAccessedAPICategoryActiveKeyboards` | Not used | No `UITextInputMode.activeInputModes`. |

### Bundled dependency manifests

- **GRDB 7.12.1**: its privacy manifest has an empty `NSPrivacyAccessedAPITypes` array.
- **ZIPFoundation 0.9.21**: declares `NSPrivacyAccessedAPICategoryFileTimestamp` / `0A2A.1` for its own archive file-time usage. Its manifest stays in its resource bundle; the app does not duplicate the SDK's own purpose.
- No analytics, ads, crash reporting, attribution or other third-party SDK. SwiftUI, Swift Charts, StoreKit and LocalAuthentication are system frameworks, not third-party SDKs.
- No network requests, remote logging or analytics. Business data stays in the app sandbox.

## Verification

- `plutil -lint PersonalLedger/Resources/PrivacyInfo.xcprivacy` passes.
- `PrivacyManifestTests` asserts the bundled manifest declares UserDefaults `CA92.1` and FileTimestamp `C617.1`, with no tracking or collected data types; see the [P4.1.3 test report](../product/P4.1.3-TEST-REPORT.md).
- The built app's `PrivacyInfo.xcprivacy` matches the source manifest (Release build checked separately).
- Re-audit this file, the manifest and tests if any required-reason API, SDK, server, sync or analytics is added.
