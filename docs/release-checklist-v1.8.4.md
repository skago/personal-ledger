# 账页 / Ledger 1.8.4 release checklist

> [简体中文](release-checklist-v1.8.4.zh-CN.md) · As of 2026-12-20 · Bundle ID `com.personalledger.ios` · iOS 17+ · iPhone only · schema v7

Legend: **Done** = repository change with a reviewable result; **Owner action** = needs an Apple account, a real device, a verification code, payment, a government filing or a formal submission — not performed here; **Blocker** = do not release / enable that region until this is complete.

## A. Repository work in this pass (done and verified)

- [x] `PrivacyInfo.xcprivacy` now declares `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1`; the category-by-category audit found no app use of file-timestamp, disk-space, boot-time or active-keyboard APIs. No tracking or collection was added. Added `PrivacyManifestTests`; see the [required-reason audit](app-store/privacy-manifest-audit.md).
- [x] English and Chinese public [privacy policy](privacy/index.md) and [support](support/index.md) pages describe local storage, user-initiated backup, StoreKit tips, Face ID / passcode, export / restore / delete paths and contact routes.
- [x] [App Store metadata](app-store/metadata.en-US.md) (both languages), [review notes](app-store/app-review-notes.en.md), the [privacy-label recommendation](app-store/privacy-label.md), [screenshot plan](app-store/screenshot-plan.md) and [IAP setup sheet](app-store/in-app-purchases.md).
- [x] READMEs renamed to 账页 / Ledger, outdated “category charts via More menu” text removed, current screenshots and honest limits added, App Store / TestFlight location stated as not yet available, and documentation links added.
- [x] Fixed the stale About copy that mentioned CSV export: it now describes full JSON backup and JSON / .plbackup restore. English and fallback strings updated with the source.
- [x] Version **1.8.4 (Build 17)** and bilingual CHANGELOG entry; schema remains v7. `v1.8.3` commit/tag unchanged.
- [x] GitHub Actions unit-test CI (XcodeGen + an available iPhone simulator + `PersonalLedgerTests`). The hosted run on 2026-12-20 (Xcode 26.6, iOS 26.2 simulator, `-testLanguage zh-Hans -testRegion CN`) **passed 109 tests**: <https://github.com/skago/personal-ledger/actions/runs/50580609384>. The first hosted run exposed the default-English/seeded-USD baseline and the iOS 26.5 simulator xcodebuild StoreKit-config regression; the workflow now pins the Chinese test locale/region and prefers iOS 26.2.
- [x] GitHub Pages is enabled and built (`docs/_config.yml`, `docs/_layouts/default.html`, `docs/privacy/`, `docs/support/`, `docs/index.md`): on 2026-12-20 the landing page and the English / Chinese privacy and support pages all returned 200; the internal link check passed. They can be entered in App Store Connect.
- [x] main pushed to origin; the historical `v1.8.3` tag and the new `v1.8.4` tag are pushed; a [GitHub Release v1.8.4](https://github.com/skago/personal-ledger/releases/tag/v1.8.4) exists; repository description / homepage / topics are updated. Social preview has no public API and still needs a manual upload (B7).

### Local verification record

| Check | Result |
| --- | --- |
| Unit tests (iPhone 17, iOS 26.2) | **109 passed / 0 failed** (includes `PrivacyManifestTests` and the existing StoreKit Testing suite) |
| UI tests (iPhone 17 Pro, iOS 26.5, full suite) | **46 passed / 0 failed** (see delivery record at the end; add a new date here if re-run) |
| Built `PersonalLedger.app/PrivacyInfo.xcprivacy` | UserDefaults / CA92.1 present; `NSPrivacyTracking=false`; `NSPrivacyCollectedDataTypes=[]` |
| Built app version | `CFBundleShortVersionString 1.8.4`, `CFBundleVersion 17` |
| Manifest syntax | `plutil -lint` passes |
| Physical-device 1.8.4 | **Not verified.** Earlier evidence: v1.8.3 (16) was installed over the previous build on an iPhone 15 Pro and its launch, home screenshot, version, ledger and crash logs were checked. The recent device acceptance did not run full UI automation. |
| Real App Store Connect / StoreKit Sandbox | **Not verified.** Local StoreKit Testing unit tests are not real Sandbox purchases. |
| Paired-device read-only recheck (2026-12-20) | The device still reports **1.8.3 (16)**; the `devicectl copy` ledger passed `PRAGMA integrity_check` with 9,059 transactions, 163 categories and migrations v1–v7; SHA-256 `39c753bc…728319`. The temporary local copy was deleted after checking. This confirms the pre-upgrade baseline, not 1.8.4 device acceptance. |

**One timing wobble in the first full UI run (kept for the record):** on 2026-12-20 the first full UI run was 45 / 46: `testHomeTimeSpanArrowNeverOpensSearch` timed out in a 30-second idle wait for the range label to change after `previousMonth`. The same test passed when run alone (37.3 s), and the second full UI run passed **46 / 46** at 12:13 with 0 failures. Logs: first `.build/verify-v184-ui.log`, single-test retry `.build/verify-v184-ui-retry.log`, second full `.build/verify-v184-ui-rerun.log`. The first failure is not called a pass; treat it as a simulator/UI timing wobble to watch.

## B. Owner actions (in order)

### B1. Apple Developer / App Store Connect account (owner action)

- [ ] Sign in to App Store Connect and confirm agreements, tax and banking (Paid Applications agreement, tax, banking) are active. Tips are In-App Purchases; Sandbox is unreliable without these.
- [ ] Confirm the `com.personalledger.ios` App ID belongs to your team in Certificates, Identifiers & Profiles. The app uses no App Group, Push or iCloud capability, so the generic build needs no new entitlement. **Never commit Team ID, certificates, profiles or device UDIDs.**
- [ ] Create the app record: App Store Connect → Apps → + → New App; iOS; primary language Simplified Chinese; name, Bundle ID, SKU, user access.
- [ ] Fill App Information: primary category Finance, optional secondary Productivity; content rights truthfully; age-rating questionnaire (expect 4+, subject to the questionnaire); privacy policy and marketing URLs from section C below once Pages is live.

### B2. Four In-App Purchases (owner action)

- [ ] Create all four **Consumable** products in App Store Connect. Product IDs **must** be `coffee.small`, `coffee.medium`, `coffee.large`, `coffee.support`.
- [ ] Use the localized names / descriptions / prices in the [IAP setup sheet](app-store/in-app-purchases.md). The local 6 / 18 / 30 / 68 StoreKit Testing prices are not mandatory commercial prices.
- [ ] Add all four products to the 1.8.4 In-App Purchases submission section and confirm they are ready for Sandbox testing.
- [ ] Create dedicated Sandbox testers under Users and Access → Sandbox. Never use real personal Apple Account credentials in tests or in the repo.

### B3. Real device + StoreKit Sandbox (owner action; P0 blocker)

1. **Upgrade in place (do not uninstall):** quit the app, read-only copy `Library/Application Support/PersonalLedger/`, and record the baseline against the previous **9,059 transactions / 163 categories / SHA-256 `39c753bc…728319`** reading (recheck it yourself). Sign a Release build with your team and `xcrun devicectl device install app --device <your-device>` over the app. Launch, confirm 1.8.4 (17), do not add or edit a transaction, copy again and compare the database hash and counts.

```bash
# Local shell only; never commit DEVICE. Use the actual build you exported.
DEVICE=<your device UDID or name>
xcrun devicectl device copy from --device "$DEVICE" \
  --domain-type appDataContainer --domain-identifier com.personalledger.ios \
  --source "Library/Application Support/PersonalLedger" \
  --destination ./ledger-readonly-before
shasum -a 256 ./ledger-readonly-before/ledger.sqlite
# Install over the app: xcrun devicectl device install app --device "$DEVICE" /path/to/PersonalLedger.app
```

2. **Fresh install:** use a spare iPhone, or a cleared test device only after a recoverable backup and your explicit decision. **Do not uninstall the main app that holds the real ledger.** Check the empty state, first entry, search, charts and language.
3. **Chinese/English switch:** Me → Language, then check static copy and date/number formatting across the main screens. User data and seeded category names not auto-translating is the current known behavior.
4. **Automatic backup to Files / iCloud Drive:** on test data enable automatic backup, choose a local folder and an iCloud Drive folder, write a `.plbackup`, select it back in Data management and restore. Do not call it cloud sync; check provider compatibility; remember backups are plaintext.
5. **Face ID / Touch ID / device passcode:** enable App Lock on a real device, background and re-open, verify the prompt, grace periods and App Switcher cover. Use the passcode fallback if biometrics are unavailable; do not substitute the simulator.
6. **StoreKit Sandbox:** for each of the four products verify success, cancel, the failure branch and the “products not configured/unavailable” state. Matrix: [IAP setup sheet](app-store/in-app-purchases.md). Record OS, build, storefront, tester account type (not the account) and screenshots/logs. **Do not tick this until the real Sandbox run is complete.**
7. **Real-device UI automation (if possible):** keep the device unlocked and UI Automation enabled in Developer settings. Earlier attempts hit XCTest runner handshake code 74 / auto-lock. If it fails, record the failure; do not replace it with simulator results.
8. **Evidence:** add results to a new acceptance report (no Apple Account, verification codes, Team ID, certificate or device UDID). Record unchanged ledger hash, no new crash log and the correct version.

### B4. Signing, upload and TestFlight (owner action)

- [ ] Select your Team in Xcode; confirm Bundle ID `com.personalledger.ios`, Marketing Version 1.8.4, Build 17; `ITSAppUsesNonExemptEncryption=false` exists (still answer export compliance truthfully).
- [ ] Product → Archive; Organizer → Validate App → Distribute App → App Store Connect → Upload (or your usual signed upload). Confirm the upload / email shows no privacy-manifest warning.
- [ ] Wait for Processing; fill TestFlight test information, compliance and testing groups. Run internal first; external testing follows Beta App Review.
- [ ] Do not change sales regions or submit App Review before you decide. The owner makes the formal submission.

### B5. Store listing and submission (owner action)

- [ ] Enter all fields from [metadata.zh-Hans.md](app-store/metadata.zh-Hans.md) and [metadata.en-US.md](app-store/metadata.en-US.md); check character limits and name availability (if Ledger is unavailable, use `Ledger: Local-first ledger`).
- [ ] Upload current screenshots (1206×2622, iPhone 17 Pro simulator, isolated demo data). **Do not use the V1.3 `home-v1.3.png` / `feature-tour.gif` as current store images.** An English-localized set is recommended; without it the listing may fall back to the primary language.
- [ ] Use the [privacy-label recommendation](app-store/privacy-label.md): “Data Not Collected”. Confirm the submitted build still has no analytics / network / new SDK.
- [ ] Paste the [review notes](app-store/app-review-notes.en.md) and enter the real review contact in App Store Connect (not in the repo). No demo account is needed.
- [ ] Confirm all four IAPs are in the version submission, attach the build, and submit for review when you decide. **No review submission or sales-region change was made in this session.**
- [ ] After approval choose manual / automatic release and verify the App Store page, privacy URL, support URL and version.

### B6. Mainland China: MIIT App / ICP filing (owner action; do not block overseas)

- [ ] Recommended shape: **one app record, one binary**; start with the U.S., Canada, U.K., Australia, Singapore, Hong Kong, Taiwan and other overseas/Chinese-language storefronts. Add Mainland China only after the ICP filing.
- [ ] Use the MIIT ICP/IP address/domain filing system at `https://beian.miit.gov.cn/` (App filing entry) or your access provider's App-filing process. Typical inputs: real subject documents, contact, app name, Bundle ID / signature information, service category, domain / access details where applicable; follow the current system and provider requirements. The app has no server — ask the provider whether a pure on-device App filing is accepted in your situation. GitHub Pages is not a mainland hosting access provider.
- [ ] Once approved, enter the ICP number in App Store Connect → **App Information → App and Compliance Information → ICP number** and match the Simplified Chinese metadata. Reference: <https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information>.
- [ ] Do **not** add Mainland China to sales regions or enter an invented number without a valid ICP number. Overseas launch does not depend on this.
- [ ] If you select EU storefronts, answer the DSA trader and other questionnaires truthfully; do not assume automatic compliance.

### B7. Promotion and measurement after approval (owner action)

- [ ] Replace every `<APP_STORE_LINK>` placeholder with the real link; confirm all four Pages URLs return 200.
- [ ] Follow the order in the [marketing kit](marketing/README.md); do not mass-post before review. TestFlight first, public second.
- [ ] After at least 24 hours of app traffic, create per-channel campaigns in Analytics → Acquisition → Campaigns. Do not invent `pt`/`ct`. Read impressions → product page views → first-time downloads / conversion, then retention and crashes; treat small counts as noise. See [campaign links](marketing/campaign-links.md).
- [ ] GitHub → repository Settings → Social preview → upload `docs/marketing/social-preview.png` (1280×640). GitHub exposes no API for this setting, and this desktop session was locked, so no web-UI change was made. Optional; not an App Review blocker.

## C. Remaining launch blockers

| Priority | Risk / outstanding item | Handling |
| --- | --- | --- |
| P0 | Real-device 1.8.4 upgrade, fresh install, language switch, automatic backup and Face ID are not accepted | Do B3 and record evidence; do not submit without it |
| P0 | Real App Store Connect / StoreKit Sandbox success, cancel, failure and unconfigured states are not verified; the four IAPs may not exist yet | Do B2 / B3; local StoreKit Testing is not Sandbox |
| P0 | App Store record, review contact, build upload and TestFlight are owner actions | Do B1 / B4 / B5 in order |
| P0 | Mainland China MIIT App / ICP filing is not done | Ship overseas first; no Mainland China without a number |
| P1 | English App Store name `Ledger` may conflict with an existing name / trademark or be asked to change | Try App Store Connect's per-localization uniqueness check first; fallback `Ledger: Local-first ledger`; do not claim availability |
| P1 | Real-device UI automation has hit XCTest code 74 / auto-lock | Keep unlocked; fall back to manual verification; never substitute simulator results |
| P1 | GitHub Pages must be enabled or the policy/support URLs are 404 | Enable Pages, confirm every URL is 200 before using them in App Store Connect |
| P2 | English-localized store screenshots not prepared yet | Optional but recommended; missing can fall back to primary language; do not claim they are done |
| P2 | Automatic-backup provider compatibility; store listing / screenshots drift on future releases | Verify iCloud Drive and Files on device; re-capture screenshots each release |

## D. Delivery record (update before each release)

- Version / build **1.8.4 (17)**; tag `v1.8.4` points at this release-preparation commit; `v1.8.3` stays at its original commit.
- Push state: see `git log --decorate -3` and `git show-ref --tags`. No force push or history tag move was performed.
- Local unit-test log: `.build/verify-v184-unit.log`; final full UI log: `.build/verify-v184-ui-rerun.log` (the first `.build/verify-v184-ui.log` and single-test `.build/verify-v184-ui-retry.log` wobble is noted above). Results are in the final delivery message.
- Unfinished external work: whatever remains unchecked in B. **This executable checklist is not a submitted app review.**

## E. What must never enter the repo

Team ID, certificates / provisioning profiles, Apple Account, verification codes, device UDID, real ledger contents, receipts, real Sandbox credentials. Tests use isolated demo data only; never uninstall the main app or clear a real ledger.
