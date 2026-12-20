# Current app screenshots — 账页 / Ledger 1.8.6

> [简体中文](README.zh-CN.md) · Captured 2026-12-20

These are raw screenshots from the **iPhone 17 Pro simulator, iOS 26.5, 1206 × 2622**, using the app's isolated `-uiTesting -seedDemo` data. No real ledger or personal data is present. They are the current V1.8.6 UI and replace the V1.3 images for App Store and README use.

The full UI regression sets the simulator status bar to 9:41; all images share that clean status bar. PNG screenshots have no alpha. They are unretouched screens; the App Store copy plan is in [`docs/app-store/screenshot-plan.md`](../../app-store/screenshot-plan.md).

## Files

| File | Screen | XCTest attachment source |
| --- | --- | --- |
| `01-ledger-home.png` | Ledger home / monthly summary | `02-home` |
| `02-one-page-entry.png` | 记一笔 with category and amount filled | `06b-quick-entry-filled` |
| `03-category-pie.png` | Category statistics — rotatable pie | `24b-category-pie-selected` |
| `04-category-bars.png` | Category statistics — bar ranking | `24c-category-bar-ranking` |
| `05-analytics-trend.png` | Analytics — income/expense trend | `03-analytics` |
| `06-data-management.png` | Data management — backup/export entries | `13-data-management` |
| `07-search.png` | Search results and filters (optional upload) | `11-search-keyword` |
| `08-auto-backup.png` | Automatic backup settings (optional upload; demo/test only) | `19-auto-backup` |
| `09-app-lock.png` | App Lock settings (optional upload) | `20-app-lock-settings` |
| `10-about.png` | About — all current features free, Pro plan not for sale | `15-about` |

## Regenerate

1. Boot the iPhone 17 Pro simulator and optionally set `simctl status_bar <udid> override --time 9:41 …`.
2. Run the full `PersonalLedgerUITests` suite (it uses the isolated `-uiTesting` database).
3. Export screenshots from the `.xcresult`:

   ```bash
   xcrun xcresulttool export attachments \
     --path .build/verify-v186-ui.xcresult \
     --output-path .build/verify-v186-ui-attachments
   ```

4. Inspect `manifest.json` for the `suggestedHumanReadableName` values in the table and copy the corresponding image into this folder under the new name. Check size and absence of alpha with `sips -g pixelWidth -g pixelHeight -g hasAlpha`.

The V1.3 screenshots in the parent folder (`home-v1.3.png`, `feature-tour.gif`) are historical and must not be uploaded as current App Store screenshots.
