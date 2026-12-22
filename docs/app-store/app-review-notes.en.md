# App Review notes — draft

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.8): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> Paste into App Store Connect → App Review Information → Notes. Keep the real review contact in App Store Connect only; do not commit it. Prepared 2026-12-22 for 1.8.8 (21).

```text
Hello App Review Team,

账页 / Ledger (bundle ID com.personalledger.ios, version 1.8.8, build 21) is a local-first personal bookkeeping app for iPhone. It requires no account or login. There is no subscription, no advertising, no analytics/tracking SDK, no user-generated content and no developer server.

How to test:
1. Launch the app. It opens to an empty ledger. Tap “Add” (记一笔).
2. Enter an amount on the built-in keypad (for example 18.50), choose a category from the picker, and tap Save. The entry appears in Transactions and the month summary. You can also use the calculator keys and add a merchant, note or tag.
3. Tap “Charts” (图表). The income/expense trend is visible. Tap the pie-chart button at top right to open Category statistics; use the visible “Bar / Pie” switch, drag the pie ring to rotate the selected category, and tap the category card or a bar row to open its transactions.
4. Charts → Monthly review (统计 → 月度回顾) shows the latest complete month's income, spending and change insight. Expand “View calculation” or open “View related bills”. Me → Help & feedback opens the offline statistics explanation. The app has Simplified Chinese, Traditional Chinese and English plus Light/Dark appearance.
5. Me → Data management offers full JSON export and full-replace restore, plus scoped export, selective merge restore and automatic backup — all free. All file access happens only after the user taps an action and chooses a location in the system file picker.
6. This version has no In-App Purchase, no purchasable product and no purchase or Restore Purchases buttons. All current features are free: one-page entry, ledger, search, income/expense and category charts, manual multi-currency, full JSON backup/restore, scoped backup and selective merge, automatic backup, custom category icons and headline metrics, App Lock, language and appearance. Me → About → About the Pro plan is an informational, non-purchasable page only. The app reads StoreKit current entitlements at launch; it does not load a product or show a price now.
7. Me → App Lock uses iOS LocalAuthentication (Face ID / Touch ID with passcode fallback) as a local UI gate. It does not encrypt the database. On Simulator: Features → Face ID → Enrolled, then match face.

Core bookkeeping works offline and the app makes no business network request. StoreKit is used only for the optional Pro entitlement check; there is no IAP product or purchase entry now and no product is loaded. Automatic backup is free and writes snapshots to a location the user chooses; this is not cloud sync. JSON and .plbackup backups are plaintext, and compression is not encryption.

No account deletion flow exists because there is no account, and no user data is sent to a developer server. App Lock is not database encryption.

Please use the review contact details registered in App Store Connect for any follow-up. Thank you.
```

## Review contact fields (fill in App Store Connect, not in this repo)

- First name / last name: developer's legal name.
- Phone number: a reachable number with country code.
- Email: a reachable mailbox.
- Demo account: not required — there is no account or login.

## Before pasting: facts to re-check

- **This version has no In-App Purchase.** Do not create or attach `com.personalledger.ios.pro` to this review and do not set a price. The internal Pro infrastructure remains for a future approved benefit.
- If the App Store listing name becomes “Ledger: Local-first ledger”, use that listing name consistently in the notes.
- Upload the current “iPhone with Dynamic Island (medium display)” screenshots (for example 1206×2622) and confirm all support/privacy URLs return 200.
- Do not mention a TestFlight/App Store URL until it exists.
