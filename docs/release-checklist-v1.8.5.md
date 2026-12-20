# 账页 / Ledger 1.8.5 release checklist

> **Historical file: this is the v1.8.5 checklist (its Pro split was not approved), superseded by v1.8.6 P1.** Its Pro gates, product-creation and acceptance text no longer describe current behaviour. Use [product charter](product/PRODUCT.md), [engineering audit](product/ENGINEERING-AUDIT.md) and [release audit](product/RELEASE.md).

> [简体中文](release-checklist-v1.8.5.zh-CN.md) · As of 2026-12-20 · Bundle ID `com.personalledger.ios` · iOS 17+ · iPhone only · schema v7

Legend: **Done** = repository change with a reviewable result; **Owner action** = needs an Apple account, a real device, a verification code, payment, a government filing or a formal submission — not performed here; **Blocker** = do not release / enable that region until this is complete.

## A. Repository work in this pass (done and verified)

- [x] `PrivacyInfo.xcprivacy` now declares `NSPrivacyAccessedAPICategoryUserDefaults` / `CA92.1`; the category-by-category audit found no app use of file-timestamp, disk-space, boot-time or active-keyboard APIs. No tracking or collection was added. Added `PrivacyManifestTests`; see the [required-reason audit](app-store/privacy-manifest-audit.md).
- [x] English and Chinese public [privacy policy](privacy/index.md) and [support](support/index.md) pages describe local storage, user-initiated backup, the StoreKit Ledger Pro purchase, Face ID / passcode, export / restore / delete paths and contact routes.
- [x] Business model is **free download + one non-consumable, one-time Ledger Pro purchase** (`com.personalledger.ios.pro`, not a subscription). The free version keeps entry, ledger, search, trend, category charts, manual multi-currency, full JSON backup/full-replace restore, App Lock, language and appearance. Pro unlocks automatic backup, scoped backup and selective merge, custom category icons and headline-metric customization. `ProStore` trusts StoreKit current entitlements + `Transaction.updates` and includes Restore Purchases; the four old tip products were never created and are removed from code and the local StoreKit config.
- [x] [App Store metadata](app-store/metadata.en-US.md) (both languages), [review notes](app-store/app-review-notes.en.md), the [privacy-label recommendation](app-store/privacy-label.md), [screenshot plan](app-store/screenshot-plan.md) and [IAP setup sheet](app-store/in-app-purchases.md).
- [x] READMEs renamed to 账页 / Ledger, outdated “category charts via More menu” text removed, current screenshots and honest limits added, App Store / TestFlight location stated as not yet available, and documentation links added.
- [x] Fixed the stale About copy that mentioned CSV export: it now describes full JSON backup and JSON / .plbackup restore. English and fallback strings updated with the source.
- [x] Version **1.8.5 (Build 18)** and bilingual CHANGELOG entry; schema remains v7. `v1.8.3` / `v1.8.4` commits and tags unchanged.
- [x] GitHub Actions unit-test CI (XcodeGen + iOS 26.2 simulator + `PersonalLedgerTests`) configured; the 1.8.5 hosted result is recorded at the end. The workflow pins `-testLanguage zh-Hans -testRegion CN` and prefers iOS 26.2 (the default-English locale and the iOS 26.5 simulator xcodebuild StoreKit-config regression previously failed the suite).
- [x] GitHub Pages is enabled and built (`docs/_config.yml`, `docs/_layouts/default.html`, `docs/privacy/`, `docs/support/`, `docs/index.md`): on 2026-12-20 the landing page and the English / Chinese privacy and support pages all returned 200; the internal link check passed. They can be entered in App Store Connect.
- [x] main pushed to origin; the historical `v1.8.3` / `v1.8.4` tags and the new `v1.8.5` tag are pushed; a [GitHub Release v1.8.5](https://github.com/skago/personal-ledger/releases/tag/v1.8.5) exists; repository description / homepage / topics are updated. Social preview has no public API and still needs a manual upload (B7).

### Local verification record

| Check | Result |
| --- | --- |
| Unit tests (iPhone 17, iOS 26.2) | **110 passed / 0 failed** (includes `ProStoreTests`, `PrivacyManifestTests` and the automatic-backup entitlement gate test) |
| UI tests (iPhone 17 Pro, iOS 26.5, full suite) | **47 passed / 0 failed** (includes the new free-gate test; see the delivery record) |
| Built `PersonalLedger.app/PrivacyInfo.xcprivacy` | UserDefaults / CA92.1 present; `NSPrivacyTracking=false`; `NSPrivacyCollectedDataTypes=[]` |
| StoreKit config | only `com.personalledger.ios.pro`, NonConsumable; 5 `ProStoreTests` pass (purchase unlock, entitlement restore, failure, cancel, price) |
| Built app version | `CFBundleShortVersionString 1.8.5`, `CFBundleVersion 18` |
| Manifest syntax | `plutil -lint` passes |
| Physical-device 1.8.5 | **Not verified.** Earlier evidence: v1.8.3 (16) was installed over the previous build on an iPhone 15 Pro and its launch, home screenshot, version, ledger and crash logs were checked. The recent device acceptance did not run full UI automation. |
| Real App Store Connect / StoreKit Sandbox | **Not verified.** Local StoreKit Testing unit tests are not real Sandbox purchases. |
| Paired-device read-only recheck (2026-12-20) | The device still reports **1.8.3 (16)**; the `devicectl copy` ledger passed `PRAGMA integrity_check` with 9,059 transactions, 163 categories and migrations v1–v7; SHA-256 `39c753bc…728319`. The temporary local copy was deleted after checking. This confirms the pre-upgrade baseline, not 1.8.5 device acceptance. |

**v1.8.5 simulator verification:** the full UI run on 2026-12-20 **passed 47 / 47** (0 failures; 42 functional + 5 performance, including the new free-gate test); unit tests **110 / 110 passed**. The five new `ProStoreTests` (StoreKit Testing) pass for the non-consumable `com.personalledger.ios.pro`. An earlier 1.8.4 date-label timing wobble (45/46; passed alone and in a second full run) is retained in the old revision and did not recur in 1.8.5. Logs: `.build/verify-v185-unit.log`, `.build/verify-v185-ui.log`.

## B. Owner actions (in order)

### B1. Apple Developer / App Store Connect account (owner action)

- [ ] Sign in to App Store Connect and confirm agreements, tax and banking (Paid Applications agreement, tax, banking) are active. Ledger Pro is an In-App Purchase; Sandbox is unreliable without these.
- [ ] Confirm the `com.personalledger.ios` App ID belongs to your team in Certificates, Identifiers & Profiles. The app uses no App Group, Push or iCloud capability, so the generic build needs no new entitlement. **Never commit Team ID, certificates, profiles or device UDIDs.**
- [ ] Create the app record: App Store Connect → Apps → + → New App; iOS; primary language Simplified Chinese; name, Bundle ID, SKU, user access.
- [ ] Fill App Information: primary category Finance, optional secondary Productivity; content rights truthfully; age-rating questionnaire (expect 4+, subject to the questionnaire); privacy policy and marketing URLs from section C below once Pages is live.

### B2. One non-consumable Ledger Pro product (owner action)

- [ ] Create **one Non-Consumable** product in App Store Connect. Its product ID **must** be `com.personalledger.ios.pro`.
- [ ] Use the localizations, reference name and price in the [IAP setup sheet](app-store/in-app-purchases.md). 28.00 is only the local StoreKit Testing price, not a commercial price.
- [ ] Enable this Pro product in every storefront where you plan to sell the app: **Mainland China, the U.S., Canada, the U.K. / EU storefronts, Hong Kong, Taiwan, Japan** and any other regions in your final sales scope.
- [ ] Add this product to the 1.8.5 In-App Purchases submission section and confirm it is ready for Sandbox testing.
- [ ] Create dedicated Sandbox testers under Users and Access → Sandbox. Never use real personal Apple Account credentials in tests or in the repo.

### B3. Real device + StoreKit Sandbox (owner action; P0 blocker)

1. **Upgrade in place (do not uninstall):** quit the app, read-only copy `Library/Application Support/PersonalLedger/`, and record the baseline against the previous **9,059 transactions / 163 categories / SHA-256 `39c753bc…728319`** reading (recheck it yourself). Sign a Release build with your team and `xcrun devicectl device install app --device <your-device>` over the app. Launch, confirm 1.8.5 (18), do not add or edit a transaction, copy again and compare the database hash and counts.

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
4. **Free state and Pro gates:** without buying Pro, confirm entry, ledger, search, trend, category charts, manual multi-currency, full JSON export/full-replace restore, App Lock, language and appearance work; automatic backup, scoped backup/selective merge, custom category icons and headline-metric customization open the Ledger Pro screen instead of unlocking directly.
5. **Buy Pro and restore:** make one non-consumable Sandbox purchase; confirm gates disappear and Pro survives a relaunch; reinstall and use Restore Purchases; with nothing owned Restore should say no purchase was found.
6. **Automatic backup to Files / iCloud Drive:** buy Pro on test data, enable automatic backup, choose a local folder and an iCloud Drive folder, write a `.plbackup`, select it back in Data management and restore. Do not call it cloud sync; check provider compatibility; remember backups are plaintext.
7. **Face ID / Touch ID / device passcode:** enable App Lock on a real device, background and re-open, verify the prompt, grace periods and App Switcher cover. Use the passcode fallback if biometrics are unavailable; do not substitute the simulator.
8. **StoreKit Sandbox (continued):** for the single `com.personalledger.ios.pro` product verify success, cancel, the failure branch and the “product not configured/unavailable” state; verify the free core is not locked. Matrix: [IAP setup sheet](app-store/in-app-purchases.md). Record OS, build, storefront, tester account type (not the account) and screenshots/logs. **Do not tick this until the real Sandbox run is complete.**
9. **Real-device UI automation (if possible):** keep the device unlocked and UI Automation enabled in Developer settings. Earlier attempts hit XCTest runner handshake code 74 / auto-lock. If it fails, record the failure; do not replace it with simulator results.
10. **Evidence:** add results to a new acceptance report (no Apple Account, verification codes, Team ID, certificate or device UDID). Record unchanged ledger hash, no new crash log and the correct version.

### B4. Signing, upload and TestFlight (owner action)

- [ ] Select your Team in Xcode; confirm Bundle ID `com.personalledger.ios`, Marketing Version 1.8.5, Build 18; `ITSAppUsesNonExemptEncryption=false` exists (still answer export compliance truthfully).
- [ ] Product → Archive; Organizer → Validate App → Distribute App → App Store Connect → Upload (or your usual signed upload). Confirm the upload / email shows no privacy-manifest warning.
- [ ] Wait for Processing; fill TestFlight test information, compliance and testing groups. Run internal first; external testing follows Beta App Review.
- [ ] Do not change sales regions or submit App Review before you decide. The owner makes the formal submission.

### B5. Store listing and submission (owner action)

- [ ] Enter all fields from [metadata.zh-Hans.md](app-store/metadata.zh-Hans.md) and [metadata.en-US.md](app-store/metadata.en-US.md); check character limits and name availability (if Ledger is unavailable, use `Ledger: Local-first ledger`).
- [ ] Upload current screenshots (1206×2622, iPhone 17 Pro simulator, isolated demo data). **Do not use the V1.3 `home-v1.3.png` / `feature-tour.gif` as current store images.** An English-localized set is recommended; without it the listing may fall back to the primary language.
- [ ] Use the [privacy-label recommendation](app-store/privacy-label.md): “Data Not Collected”. Confirm the submitted build still has no analytics / network / new SDK.
- [ ] Paste the [review notes](app-store/app-review-notes.en.md) and enter the real review contact in App Store Connect (not in the repo). No demo account is needed.
- [ ] Confirm the single **Ledger Pro** non-consumable IAP is in the version submission, attach the build, and submit for review when you decide. **No review submission or sales-region change was made in this session.**
- [ ] After approval choose manual / automatic release and verify the App Store page, privacy URL, support URL and version.

### B6. Mainland China: confirm ICP / App compliance (owner action)

- [ ] Recommended shape: **one app record, one binary**; planned regions include Mainland China, the U.S., Canada, the U.K. / EU, Hong Kong, Taiwan and Japan. Set availability explicitly in App Store Connect.
- [ ] **First confirm whether this app really needs an ICP filing.** Apple's field help says “some apps” need a valid ICP number; a China Internet Society filing FAQ says standalone offline apps / mini-programs need no approval. This app is local-first with no developer server, but has StoreKit Pro and optional iCloud Drive / Files backups. Ask Apple Developer Support / App Store Connect Support about an exemption or whether it is treated as standalone; do not assume exemption merely because there is no server, and do not assume filing is mandatory either.
- [ ] If required: use the MIIT ICP/IP address/domain filing system at `https://beian.miit.gov.cn/` (App filing entry) or your access provider's App-filing process. Typical inputs: real subject documents, contact, app name, Bundle ID / signature information, service category, domain / access details where applicable; follow the current system and provider requirements. GitHub Pages is not a mainland hosting access provider.
- [ ] Once approved, enter the ICP number in App Store Connect → **App Information → App and Compliance Information → ICP number** and match the Simplified Chinese metadata. Reference: <https://developer.apple.com/cn/help/app-store-connect/reference/app-information/app-and-compliance-information>.
- [ ] Do **not** add Mainland China to sales regions or enter an invented number without a valid ICP number (or a confirmed exemption). Other regions are not affected.
- [ ] Complete the 2026 China mainland **App Compliance** declarations in App Store Connect: answer No to AI-generated/synthetic content and No to the security assessment (the app has neither feature). Check whether identity verification is also needed.
- [ ] If you select EU storefronts, answer the DSA trader and other questionnaires truthfully; do not assume automatic compliance.

### B7. Promotion and measurement after approval (owner action)

- [ ] Replace every `<APP_STORE_LINK>` placeholder with the real link; confirm all five Pages URLs return 200.
- [ ] Follow the order in the [marketing kit](marketing/README.md); do not mass-post before review. TestFlight first, public second.
- [ ] After at least 24 hours of app traffic, create per-channel campaigns in Analytics → Acquisition → Campaigns. Do not invent `pt`/`ct`. Read impressions → product page views → first-time downloads / conversion, then retention and crashes; treat small counts as noise. See [campaign links](marketing/campaign-links.md).
- [ ] GitHub → repository Settings → Social preview → upload `docs/marketing/social-preview.png` (1280×640). GitHub exposes no API for this setting, and this desktop session was locked, so no web-UI change was made. Optional; not an App Review blocker.

## C. Remaining launch blockers

| Priority | Risk / outstanding item | Handling |
| --- | --- | --- |
| P0 | Real-device 1.8.5 upgrade, fresh install, language switch, free gates, Pro purchase/restore, automatic backup and Face ID are not accepted | Do B3 and record evidence; do not submit without it |
| P0 | Real App Store Connect / StoreKit Sandbox Pro purchase success, cancel, failure, unconfigured state, Restore Purchases and free gates are not verified; the IAP may not exist yet | Do B2 / B3; local StoreKit Testing is not Sandbox |
| P0 | App Store record, review contact, build upload and TestFlight are owner actions | Do B1 / B4 / B5 in order |
| P0 | Mainland China ICP requirement / exemption is unconfirmed and the App Compliance declaration is not done | Confirm Apple requirements; no Mainland China without a number or confirmed exemption; answer the 2026 compliance declaration truthfully |
| P1 | English App Store name `Ledger` may conflict with an existing name / trademark or be asked to change | Try App Store Connect's per-localization uniqueness check first; fallback `Ledger: Local-first ledger`; do not claim availability |
| P1 | Real-device UI automation has hit XCTest code 74 / auto-lock | Keep unlocked; fall back to manual verification; never substitute simulator results |
| P1 | GitHub Pages must be enabled or the policy/support URLs are 404 | Enable Pages, confirm every URL is 200 before using them in App Store Connect |
| P2 | English-localized store screenshots not prepared yet | Optional but recommended; missing can fall back to primary language; do not claim they are done |
| P2 | Automatic-backup provider compatibility; store listing / screenshots drift on future releases | Verify iCloud Drive and Files on device; re-capture screenshots each release |

## D. Delivery record (update before each release)

- Version / build **1.8.5 (18)**; the `v1.8.5` tag is pushed and a GitHub Release exists; `v1.8.4` / `v1.8.3` stay at their original commits.
- Hosted CI on 2026-12-20: **110 unit tests passed**: <https://github.com/skago/personal-ledger/actions/runs/50591263475>.
- Push state: see `git log --decorate -3` and `git show-ref --tags`. No force push or history tag move was performed.
- Local unit-test log: `.build/verify-v185-unit.log`; final full UI log: `.build/verify-v185-ui.log` (results recorded in the final delivery message).
- Unfinished external work: whatever remains unchecked in B. **This executable checklist is not a submitted app review.**

## E. What must never enter the repo

Team ID, certificates / provisioning profiles, Apple Account, verification codes, device UDID, real ledger contents, receipts, real Sandbox credentials. Tests use isolated demo data only; never uninstall the main app or clear a real ledger.
