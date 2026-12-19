# Personal Ledger V1.6 Performance & UX Optimization Report

> Date: 2026-12-18 · Baseline: `main` / `3c3f758` · Database schema: v7 (unchanged)

## Summary

This round added no product features and did not change the database schema, migrations or user data. Work focused on:

1. Moving SQLite reads, statistics, JSON encode/decode and full-replacement restore off the main thread, with cancellation for stale SwiftUI tasks.
2. Narrowing analytics recomputation and derived home data; removing redundant sorting, per-transaction date parsing and per-transaction title formatting.
3. Removing the second flat row array used by the grouped home list; the prepared group tree is rendered directly.
4. Fixing long-term UX/quality problems: repeated custom-icon decoding, main-thread full restore, sub-44pt controls, a hard-coded `¥`/two-decimal analytics axis, oversized SQLite `IN` lists, and the blanket 180ms search-filter delay.

**Conclusion:** No P0 data-safety issue was found in the covered simulator scenarios; the identified P1 issues were addressed or removed by measurement. The app is ready for long-term personal-use testing. Real-iPhone verification with Instruments is still required before App Store preparation.

## 1. Environment and method

- Xcode 27.2 (27B52), iPhone 17 Pro Simulator, iOS 26.2, Debug, macOS host.
- Repository benchmark: `PersonalLedgerTests/PerformanceTests`; deterministic 10,000-row in-memory ledger (1,667 tag links); warm-up then P95. Search: 80 queries; analytics: 40 queries; all-details + day grouping: 20 runs; pure grouping: 20 runs.
- UI benchmark: `PersonalLedgerUITests/PersonalLedgerPerformanceUITests`; same 10,000-row fixture in the isolated UI-test database (never the real ledger); five iterations (three for scroll).
- “Terminated-process launch” means the app process was killed and relaunched; OS/disk caches are still warm. It is not a first launch after a device reboot. “Warm resume” means background→foreground with the process alive.
- **Simulator results do not represent a real iPhone.** The values below are relative before/after comparisons under the same conditions.

## 2. Audit findings

### P0

No data-loss or unusable-app issue was found in normal use. No production data migration was run.

### P1 (addressed)

| Finding | Evidence / impact | Change |
| --- | --- | --- |
| Synchronous SQLite reads and full computation in SwiftUI `.task` on Home, Search and Analytics | Main-thread stalls; at 10k rows Home all-details + grouping P95 was 167.87ms and analytics 56.93ms (Debug simulator) | Cancellation-aware async read on GRDB's serial DB queue; Home, Search, Analytics and Me overview now use the background path and update state back on the main actor |
| Analytics invalidated too much state | A detail sort, trend granularity or selected bucket recomputed base analytics, active analytics and all details | Independent base-snapshot, bucket-snapshot and detail cache keys; sort only reloads details, granularity only recomputes trends, bucket selection leaves base analytics cached |
| Full replace restore ran on the main thread | `restoreFull` was a Task but called `BackupService.restore` synchronously; validation, safety backup and file replacement froze the UI | Restore now runs in `Task.detached`; existing validate → safety backup → atomic replace flow is unchanged |
| Unbounded detail/`IN` lists | `allDetails` fetched every id and asked for the same rows again; tag query also used one huge `IN`; large histories can hit SQLite's variable limit | Direct ordered transaction fetch for all-details; tag query in 2,000-id batches. List P95: 167.87 → 131.15ms |
| Custom category icon read and decoded from disk on every view update | `CategoryIconStore.image` had no cache | Bounded 8MB process-wide `NSCache`; decode once; invalidate by directory+filename on overwrite/delete/restore |

### P2 (addressed)

- Home `body` recomputed totals, filtering, grouping and row flattening repeatedly; collapsing one group regrouped everything. Grouping is now built once per load/filter/grouping change, and a recursive list renders the prepared tree without a second flat array. Collapse only hides a subtree.
- `TimeGroupingBuilder` parsed/formatted titles per transaction at every nesting level and re-sorted already-sorted rows. Dates are parsed once, titles computed once per distinct bucket, sums use one pass, and repository-sorted rows can skip the second sort. Pure day grouping P95: 80.26 → 51.60ms.
- Added a strict fast path for persisted `YYYY-MM-DD` values and pure Gregorian validation in `DateOnly`. `JSON validate` P95: 92.19 → 50.58ms.
- “Me” overview loaded transactions and built full analytics for two totals. Added a two-`SUM` SQL `totals` query sharing the same converted/unconverted rule, plus async count queries.
- First manual JSON backup creation and chosen-backup-file reading ran on the main thread. Both now run in the background, with localized busy messages and disabled re-entry.
- Search waited a fixed 180ms after every chip/range/sort change. Debounce now applies only when the keyword changes and all other conditions stay the same.
- Small chips/filter/sort controls had working areas below 44pt. Transparent hit height was added while keeping the compact visual capsule.
- Analytics Y-axis hard-coded `¥` and two decimal places. It now uses the active base currency's fraction digits and localized currency formatting.
- `L10n.locale` and `CurrencyDisplay.baseCurrency` were read by background analytics while the main actor could switch language/currency. Their accessors are now locked; the `DatabaseManager` queue reference is also lock-protected.

### P3 (watch list)

- Home still fetches all details for the selected range before grouping. Reads are off-main and the recursive list reduced peak memory, but a very wide multi-year range still grows linearly. Consider windowed pagination once real large-ledger data justifies it.
- Keyword search is still `LOWER` + `INSTR` full scan. At 10k rows P95 is about 2.2–2.5ms, so an FTS5 table/migration is not justified yet. Reconsider near 100k rows.
- Global `dataVersion` still causes every alive page to reload. Background reads, cancellation and caches reduce the effect; field-level invalidation is a future option.
- No new amount/order indexes were added. Search was not the bottleneck at this size, and a schema change would expand backup/migration compatibility work. No schema change was made just to claim an index optimization.

## 3. Performance comparison

### 3.1 Repository / pure computation (10,000 rows)

| Metric | Before P95 | After P95 | Delta | Note |
| --- | ---: | ---: | ---: | --- |
| Search (4 filter shapes, 80 queries) | 2.25 ms | 2.49 ms | +10.7% | No meaningful change; small-millisecond noise, query logic unchanged |
| Analytics snapshot (40 queries) | 56.93 ms | 43.83 ms | −23.0% | Improved |
| All details + day grouping (20 runs) | 167.87 ms | 131.15 ms | −21.9% | Improved |
| Pure day grouping (20 runs) | 80.26 ms | 51.60 ms | −35.7% | Improved |
| Save one transaction | 0.43 ms | 0.41 ms | −4.7% | Essentially unchanged |
| Edit one transaction | 0.50 ms | 0.51 ms | +2.0% | Essentially unchanged |
| Full JSON backup (makeBackup + encode) | 95.47 ms | 89.82 ms | −5.9% | Small; now runs in background; do not overstate |
| Validate JSON backup | 92.19 ms | 50.58 ms | −45.1% | Improved |

Repeated after-runs varied: search 2.20–2.49ms, analytics 41.24–43.83ms, grouping 51.60–54.14ms. Analytics/grouping/validation improvements exceed this simulator noise; search/save deltas do not.

### 3.2 UI / app-level (10k rows)

| Metric | Before | After | Delta | Note |
| --- | ---: | ---: | ---: | --- |
| Terminated-process launch to responsive first frame (5-run mean) | 1.526 s | 1.438 s | −5.8% | Small improvement; baseline fluctuated, treat as directional |
| Terminated-process launch to populated first list (5-run mean, includes XCTest driver) | 6.137 s | 5.555 s | −9.5% | Repeatable improvement; not an absolute device timing |
| Background→foreground warm resume (5-run mean, includes driver) | 3.183 s | 3.395 s | +6.7% | No improvement shown; resume path was not changed, likely harness variance |
| Search quick filters (income→expense→all, 3 cycles) | 4.577 s | 4.759 s | +4.0% | XCTest polling is insensitive; do not claim a win from this metric |
| One fast swipe drag/deceleration duration | 2.578 s | 2.584 s | +0.2% | Gesture duration is not a quality metric; frame/hitch counters were not available |
| Peak physical memory during scroll (3-run mean) | 142.6 MiB | 102.8 MiB | −27.9% | Improved; recursive list removed the flat row array; an isolated repeat was also about 103.7 MiB |
| Absolute physical memory during scroll | 131.6 MiB | 102.8 MiB | −21.9% | Improved; an isolated repeat was also about 103.7 MiB |
| CPU time during scroll | 0.406 s | 0.399 s | −1.7% | No stable improvement; repeats varied 0.364–0.418 s, so no CPU claim |
| CPU instructions retired during scroll | 2,089,510 kI | 2,074,239 kI | −0.7% | Flat |

**Not measured → not claimed:** no real-device Instruments `App Launch`, Hitches, Allocations/Leaks or Power Profiler run was done in this round, and no FPS/offscreen-frame count was obtained from XCTest. Therefore this report does not claim an absolute device launch time, frame rate, battery improvement or a stable scroll CPU-time improvement; the reproducible measured win is lower scroll memory plus the repository/analytics improvements.

## 4. Tests and regression

- **105 unit tests, all passed.** Existing coverage for CRUD, migrations, backup/restore, multi-currency snapshots, search/filter/paging, category/tag management, automatic backup/app lock and legacy import compatibility remains. Five new tests in `PersonalLedgerTests/PerformanceReliabilityTests.swift` cover: async vs sync result equality including unconverted rows; lightweight totals vs full snapshot; tag preservation across the batch boundary; presorted vs general grouping equality; icon cache reuse/invalidation.
- **UI tests: 42 passed, 0 failed** (37 functional flows + 5 performance flows; final full run 1108.441s). The functional suite covers core entry, search/filter, category/tag management, analytics, multi-currency, language switch, automatic backup, app lock, custom export/restore preview, navigation and empty states.
- **Performance regression:** the existing search/analytics/list thresholds remain; P95 gates were added for pure grouping, save, edit, backup creation and JSON validation. New Debug-only UI benchmarks cover launch, first list, warm resume, search quick filters and scroll memory/CPU. `-seedPerformance YES` compiles only in DEBUG and uses the isolated UI-test database.
- **Data integrity:** schema 6→7 migration, backup encode/decode/validate, atomic full restore, custom icons, explicit empty favorites and scoped/merge restore tests continue to pass. No migration order, schema version or backup field changed.
- **Builds / analysis:** the final Debug test build passed; the Release simulator build succeeded; `xcodebuild analyze` succeeded. Two pre-existing unused-variable warnings remain in the `CurrencyModels.swift` `currencyString` fallback helper (normally bypassed by the successful `NumberFormatter` path) and are left as low-priority debt; they are not from this change.

## 5. Remaining work

1. Real iPhone + Instruments: `App Launch`, Hitches, Allocations/Leaks, Time Profiler and Power Profiler.
2. Realistic large ledgers beyond 10k rows: multi-year home grouping peak memory, keyword scan and JSON size.
3. Real StoreKit sandbox purchase/restore, storefront currencies, App Store Connect/privacy metadata and signing; StoreKit Testing is not App Store review evidence.
4. Confirm the previously noted physical-device XCTest runner handshake issue; simulator UI success does not imply device UI automation success.
5. Lower-priority architecture debt: home pagination, optional FTS5 at much larger scale, per-domain invalidation instead of global `dataVersion`, and further splitting of large SwiftUI files.

## 6. Final status

- **Long-term personal-use testing: yes.** No P0 issue was found in the covered scenarios; P1 issues were addressed; 105 unit tests and 42 UI tests pass; backup, restore, migration and multi-currency regression tests remain green.
- **App Store readiness: partial.** Functionality and regression coverage are ready to continue preparation, but real-device performance/energy, real StoreKit, device UI automation, signing and store metadata are not complete. Simulator tests are not a release substitute.
- **Must-fix before long-term use:** no known P0 blocker. Before App Store: validate real-device performance and purchases and resolve the device test-runner/signing engineering items.

## 7. Reproduction

```bash
# Use your booted simulator id
DEST='platform=iOS Simulator,id=2FBD4795-406B-49FB-9584-7400A288C117'

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerTests CODE_SIGNING_ALLOWED=NO

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerUITests/PersonalLedgerPerformanceUITests \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test -project PersonalLedger.xcodeproj -scheme PersonalLedger \
  -destination "$DEST" -derivedDataPath .build/DerivedData \
  -only-testing:PersonalLedgerUITests/PersonalLedgerUITests \
  CODE_SIGNING_ALLOWED=NO
```

Local `.xcresult` bundles and logs live under `.build/baseline` and `.build/after` (ignored by Git).
