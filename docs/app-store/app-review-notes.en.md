# App Review notes — draft

> Paste into App Store Connect → App Review Information → Notes. Keep the real review contact in App Store Connect only; do not commit it. Prepared 2026-12-20 for 1.8.4 (17).

```text
Hello App Review Team,

账页 / Ledger (bundle ID com.personalledger.ios, version 1.8.4, build 17) is a local-first personal bookkeeping app for iPhone. It requires no account or login. There is no subscription, no advertising, no analytics/tracking SDK, no user-generated content and no developer server.

How to test:
1. Launch the app. It opens to an empty ledger. Tap “Add” (记一笔).
2. Enter an amount on the built-in keypad (for example 18.50), choose a category from the picker, and tap Save. The entry appears in Transactions and the month summary. You can also use the calculator keys and add a merchant, note or tag.
3. Tap “Charts” (图表). The income/expense trend is visible. Tap the pie-chart button at top right to open Category statistics; use the visible “Bar / Pie” switch, drag the pie ring to rotate the selected category, and tap the category card or a bar row to open its transactions.
4. Me → Data management offers a full JSON export, scoped exports, restore, and optional automatic backup. All file access happens only after the user taps an action and chooses a location in the system file picker.
5. Me → About → “View tip tiers” loads the optional consumable tips. Tips unlock nothing; every feature works without them. The app does not query StoreKit until that button is tapped. All four product IDs are consumables: coffee.small, coffee.medium, coffee.large, coffee.support. They are submitted with this version. If tips cannot load in your region, the rest of the app is unaffected.
6. Me → App Lock uses iOS LocalAuthentication (Face ID / Touch ID with passcode fallback) as a local UI gate. It does not encrypt the database. On Simulator: Features → Face ID → Enrolled, then match face.

Core bookkeeping works offline and the app makes no business network request. The only network-related function is StoreKit after the user taps “View tip tiers”. Optional backups are snapshots written to a folder the user selects; this is not cloud sync. JSON and .plbackup backups are plaintext, and compression is not encryption.

No account deletion flow exists because there is no account, and no user data is sent to a developer server. App Lock is not database encryption.

Please use the review contact details registered in App Store Connect for any follow-up. Thank you.
```

## Review contact fields (fill in App Store Connect, not in this repo)

- First name / last name: developer's legal name.
- Phone number: a reachable number with country code.
- Email: a reachable mailbox.
- Demo account: not required — there is no account or login.

## Before pasting: facts to re-check

- The four IAP product IDs must exist in App Store Connect, be **Consumable**, be localized, and be attached to this review submission. Confirm their displayed prices in each storefront.
- If the App Store listing name becomes “Ledger: Local-first ledger”, use that listing name consistently in the notes.
- Upload the current “iPhone with Dynamic Island (medium display)” screenshots (for example 1206×2622) and confirm all support/privacy URLs return 200.
- Do not mention a TestFlight/App Store URL until it exists.
