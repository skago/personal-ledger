# P2 data-safety screens — 账页 / Ledger 1.8.7 (20)

These are raw screenshots from the isolated UI-test fixture on an **iPhone 17 Pro simulator (iOS 26.5, 1206 × 2622)**. They contain only isolated demo data; no real ledger is present. Captured from the final 1.8.7 build by `testDataManagementP2SafetyCopyAndCSVEntryPoints`.

- [01 — Data Management / in-app backup reminder](01-data-management-reminder.png): default 30-day reminder, no blocking modal, direct full-backup export and “remind later” action.
- [02 — Safety copies list](02-safety-copies.png): creation time, readable count, date range, file size; explanatory note that copies are local-only and never auto-deleted.
- [03 — Safety copy detail](03-safety-copy-detail.png): metadata, readable summary, export / restore / delete actions and the local-only warning.

Reproduce: `.build/verify-v187-ui.log` / `.build/verify-v187-ui.xcresult`; attachments exported under `.build/verify-v187-ui-attachments/`. Screenshot files here were copied from that final run.
