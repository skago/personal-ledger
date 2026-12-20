# English community drafts

> Drafts only · Prepared 2026-12-20. **Do not post until a real TestFlight invite or App Store listing exists.** Replace `<APP_STORE_LINK>` with the live link; never post it while it is a placeholder. Read each community's current rules on the day.

## Shared fact sheet

- Name: **账页 / Ledger**; iPhone only, iOS 17+; current version **1.8.5 (Build 18)**; schema v7.
- Local-first: no account, no ads, no analytics/tracking SDK, no developer server, no CloudKit and no business network request. StoreKit checks the optional Ledger Pro entitlement at launch; the product is loaded only when the Pro screen opens.
- Real features: one-page entry; favourite/recent categories; ledger ranges and grouping; search; income/expense trend; category statistics with a draggable donut and a tappable bar ranking; manual multi-currency with opt-in transaction-currency input (off by default); full JSON and scoped backups; optional `.plbackup` snapshots to a folder you choose; App Lock; instant Chinese/English interface switch.
- Not included: cloud sync, accounts, automatic exchange rates, AI, budgeting, subscriptions, an iPad app or a user-facing CSV export. Legacy CSV/XLSX code remains without a UI entry.
- Limits: automatic backup is a snapshot, not sync; backups are plaintext (compression is not encryption); App Lock is a UI gate, not database encryption; user data and seeded category names do not auto-translate.
- Pricing: free download; core bookkeeping is free. One optional non-consumable, one-time **Ledger Pro** purchase (`com.personalledger.ios.pro`; not a subscription) unlocks automatic backup, scoped backup and selective merge, custom category icons and headline-metric customization. Real App Store Connect/Sandbox purchases were not yet verified at the time of writing; do not claim they passed.
- Status: **not yet on the App Store or TestFlight**. No real App Store ID, review result or China filing number can be quoted.
- Current simulator baseline: **110 unit + 47 UI tests**. A physical iPhone 15 Pro install/launch/read-only ledger check exists for v1.8.3; a full recent device UI automation pass and real Sandbox purchases do not.

---

## Product Hunt

### Fields

**Name:** 账页 / Ledger

**Tagline (59 / 60 chars):**

```text
Local-first iPhone ledger. No account, no ads, no tracking.
```

**Short description (229 / 260 chars):**

```text
账页 / Ledger is a private iPhone bookkeeping app: one-page entry, a draggable category pie, manual multi-currency, JSON and .plbackup backups, and an optional App Lock. No account, ads, server or tracking. Free core; optional one-time Ledger Pro.
```

**Topics:** Personal Finance · Privacy · Productivity · iOS

**Links:** Website / GitHub; the real App Store link only when live.

### Maker’s first comment

```text
Hi Product Hunt — I’m the developer of 账页 / Ledger.

I made it because I wanted a small bookkeeping app that did not ask me to create an account, watch an ad, or send every lunch receipt to a server. The ledger lives in a local SQLite database on the iPhone. No account, no analytics or tracking SDK, no developer server, no CloudKit, no business network request.

What is in the current build:
• One-page entry: category, amount with + and − calculation, note, tags and merchant.
• Charts: income/expense trend; a category donut you can drag to select a slice; a bar ranking whose rows open that category’s transactions.
• Manual multi-currency with exchange-rate snapshots. Transaction-currency input is opt-in, off by default.
• Full JSON backup, scoped backups and selective merge, plus optional compressed .plbackup snapshots written to this device or a folder you choose in Files.
• App Lock with Face ID / Touch ID / device passcode, and a quick Chinese/English interface switch.

What is deliberately not here: cloud sync, an account, automatic exchange rates, budgets, AI, a subscription or an iPad app. Automatic backup is a snapshot, not sync. Backups are plaintext; App Lock is a UI gate, not database encryption. The app is free to use, with one optional non-consumable, one-time Ledger Pro purchase for conveniences — not a subscription.

It is open source (MIT): https://github.com/skago/personal-ledger

I’d love to hear which tradeoff matters most to you, especially from people who keep a local ledger today. Thanks for looking.
```

### Launch gallery order

1. Ledger home  
2. One-page entry (filled amount)  
3. Category donut with a selected slice  
4. Bar ranking  
5. Data management  
6. App Lock settings (optional; say “UI gate, not encryption”)

Use the 1206×2622 screenshots in `docs/screenshots/app-store/`; do not stretch or fake them. Product Hunt may crop to its own aspect ratio — check the preview.

### Launch checklist

- [ ] Real App Store or TestFlight link opens and is the same version as the screenshots.
- [ ] The gallery and short description are in English (the app UI can switch to English; demo category names remain Chinese because they are user data).
- [ ] All comments are answered; pricing/limitations are stated honestly; no request for upvotes.
- [ ] No fake accounts, vote rings, paid upvotes or “PH exclusive discount” (there is no discount).
- [ ] Choose a launch date when you can monitor comments for most of the day; Product Hunt’s ranking algorithm is not something you can guarantee.

---

## Show HN

### Title (78 / 80 characters)

```text
Show HN: 账页 / Ledger – a local-first iPhone ledger with no account or tracking
```

**URL:** the live App Store/TestFlight link if there is one; otherwise the GitHub repository or the GitHub Pages landing page. Do not submit a placeholder URL.

### First comment

```text
I’m the developer. 账页 / Ledger (repo: Personal Ledger) is a native SwiftUI app for iPhone, iOS 17+, with GRDB and Swift Charts. I built it because I wanted a bookkeeping tool whose default state was a local database, not an account.

The data model is intentionally boring: SQLite in the app sandbox, exchange-rate snapshots stored with the transaction, full JSON backups and zlib-compressed .plbackup snapshots. The app has no developer server, no CloudKit, no analytics or tracking SDK and no business network request. Optional automatic backup writes to the device or a folder picked with the system Files picker — it is a snapshot, not cloud sync. Optional Ledger Pro is one non-consumable StoreKit purchase and unlocks conveniences; core bookkeeping stays free.

Some implementation details that might be interesting:
• The category donut is draggable and uses a fixed six-o’clock pointer; the centre always stays the total. Its colour allocation follows category colours and resolves collisions deterministically. The bar list uses the same table and rows are direct drilldown links.
• Amounts are integer minor units; conversion uses Decimal and records the rate snapshot. Unconverted foreign amounts are excluded from totals rather than silently treated as 1:1.
• The privacy manifest declares UserDefaults/CA92.1; a category-by-category audit found no file-timestamp, disk-space, boot-time or active-keyboard API use in app code. ZIPFoundation ships its own manifest.
• Backups validate in a temporary database, write a safety copy then swap atomically. Scoped merge is same-base-currency only and matches duplicates by ID, not fuzzy amounts.

Known limits: no cloud sync, no automatic exchange rates, manual rates only, backups are plaintext, App Lock is not encryption, and user data (including seeded category names) is not machine-translated. The simulator suite is 110 unit + 47 UI tests; real-device UI automation and App Store Sandbox purchases are not fully verified. It is not on the App Store yet.

Source and architecture notes: https://github.com/skago/personal-ledger . I’d appreciate technical feedback, especially on the backup model and any failure mode I have missed.
```

### Notes

- HN is a technical audience: talk about invariants and limitations, not “revolutionary” marketing.
- Submit only when there is a real way to try it (TestFlight/App Store, or the repo if you genuinely want source-level feedback). Be present for questions.
- No “please upvote”; no reposting the same link repeatedly; check the current Show HN guidelines first.

---

## r/iosapps

### Title

```text
账页 / Ledger — a local-first iPhone ledger with no account, ads, or tracking (dev post)
```

### Body

```text
Hi r/iosapps — I’m the developer. 账页 (English name: Ledger) is a local-first personal ledger for iPhone, iOS 17+.

I got tired of wanting to record lunch and instead being asked to sign up. The default here is a local SQLite ledger: no account, no ads, no analytics/tracking SDK, no developer server, no CloudKit and no business network request.

What it does today:
• One-page entry: amount keypad with + and − calculation, category sheet, favourites/recent categories, note, tags, merchant, date wheel.
• Ledger and search: year/quarter/month/week/custom ranges, grouping, keyword/category/tag/amount filters.
• Charts: income/expense trend; category stats as a draggable donut (centre always shows the total) and a bar ranking with direct drilldown.
• Manual multi-currency and exchange-rate snapshots. Transaction-currency input is opt-in and off by default.
• Full JSON backups, scoped backups and merge/restore; optional compressed .plbackup snapshots to this device or a folder you pick in Files.
• Face ID/Touch ID/device-passcode App Lock; instant Chinese/English interface switch.
• Free core bookkeeping; one optional non-consumable, one-time Ledger Pro purchase (not a subscription).

What it deliberately does not have: cloud sync, accounts, automatic exchange rates, budgets, AI, subscriptions or an iPad app. Automatic backup is a snapshot, not sync. Backups are plaintext; App Lock is a UI gate, not database encryption. Default category names in demo data stay in Chinese because they are user data; the UI switches language.

It is open source under MIT: https://github.com/skago/personal-ledger . Current version is 1.8.5 (Build 18). Simulator suite: 110 unit + 47 UI tests. A full recent physical-device UI pass and real StoreKit Sandbox purchase tests are still pending, so please treat this as a pre-release post.

<APP_STORE_LINK or TestFlight link when live>

I’m happy to answer questions about the backup model, privacy boundaries or why I chose not to add sync. If the mods prefer a different flair or a self-promo day, I’ll follow that.
```

### Notes

- Read the current subreddit rules and select the correct developer/self-promotion flair. Many subreddits restrict self-promotion or require a history of participation.
- If the rules only allow TestFlight feedback posts, cut the App Store sentence and use the real invite link. If they require a free/no-IAP app, note that the free core has no purchase requirement and the optional one-time Pro is not required to use the app — do not hide the IAP.
- Do not post the same body to several subreddits in one day. No DM solicitations, no “upvote for visibility”.

---

## Comment replies to prepare

**“Does it sync?”** No. There is no cloud sync or account. Optional automatic backups write snapshots to a folder you choose; restoring is a manual action.  
**“Is it encrypted?”** The app relies on the iOS app sandbox/device data protection and does not add database encryption. App Lock is a UI gate; backups are plaintext.  
**“Automatic exchange rates?”** No, rates are manual; transactions store a rate snapshot.  
**“Android/iPad?”** No — iPhone only, iOS 17+.  
**“Why not open source a server too?”** There is no server; that is the design.  
**“Are you selling my data?”** No account, no collection, no tracking SDK; the source is public so you can inspect it. Do not claim “unhackable”.
