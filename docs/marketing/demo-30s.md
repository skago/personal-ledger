# 30-second demo script — 账页 / Ledger

> [简体中文](demo-30s.zh-CN.md) · 30 seconds · Vertical short video / Product Hunt gallery · Draft

**Before recording:** use the real 1.8.5 interface and the isolated `-uiTesting -seedDemo` data (28 entries; current-month total 13,227.30). Record with Ledger Pro unlocked if you show automatic backup or scoped backup, and label those as Pro; never imply they are free. Do not record a real ledger, notifications, family-sharing prompts, an Apple Account, device name or location. Re-record on the TestFlight build before a public launch if possible; if you use the simulator first, label it “simulator demo data” and do not imply it came from the App Store.

**Picture:** vertical, understandable without voice-over. Keep captions short and below the amounts/categories. Use only licensed background music.

## Shot list

| Time | Real action / picture | On-screen caption | Optional voice-over |
| --- | --- | --- | --- |
| 0:00–0:03 | Open the Ledger home and hold. Show the month summary, date groups and tabs. | No account · No ads · No tracking | This is a bookkeeping app that keeps the ledger on your iPhone. |
| 0:03–0:09 | Tap Add → tap the favourite “午餐” (Lunch) → enter `38.50` on the keypad → tap “添加备注” and type “和朋友吃午饭” → tap Done/Save. Back on Ledger, show the new row at the top. | One-page entry: category, amount, note | Amount, category and note are all on one page. |
| 0:09–0:14 | Tap Charts → tap the pie-chart button at top right to open Category statistics → press and drag around the ring. Stop when the selected category changes; show the center total and the selected category card below. | Drag the ring. Select a category, see its details. | The category pie actually rotates; the total stays in the centre and the pointer selects the category below. |
| 0:14–0:19 | Tap Bar → scroll through the ranking → tap a row (for example 居家) → show the filtered transactions; go back. | Ranking rows open that category’s transactions directly | The bar view ranks categories and its rows go straight to their transactions. |
| 0:19–0:24 | Tap Me → scroll to Data management → open it. Show the free JSON export entry and the Pro entries for automatic / scoped backup (do not complete an export; that opens the system picker). | Full JSON backup is free · automatic backup and scoped backup/merge are Pro | You control backups: full JSON, and optional Pro snapshots to this device, iCloud Drive or another folder chosen in Files. |
| 0:24–0:27 | Back to Me → show the App Lock entry or briefly open its settings. | App Lock: Face ID / Touch ID / device passcode | App Lock is a local UI gate, not database encryption. |
| 0:27–0:30 | End card: existing app icon, “账页 / Ledger”, “A local-first personal ledger for iPhone”. Repository: `github.com/skago/personal-ledger`. Add a store link only if it is live. | Free core · optional one-time Ledger Pro. Local-first. No account, no ads, no tracking. | I am the developer; source and current status are on GitHub. |

## Recording checks

- At 0:09 the ring must visibly rotate and change the selected category; don't use a still. At 0:14 the bar row must really open its transaction detail.
- At 0:19 V1.8.5 Data management shows free Full JSON backup plus Pro entries for Automatic Backup / Custom backup. Never call it cloud sync; keep the Pro disclosure visible.
- Don't claim App Lock encrypts anything; “UI gate, not database encryption” stays in a small caption.
- The end-card link goes in only when a `testflight.apple.com/...` or App Store URL really exists. Otherwise link only GitHub; a shorter 27 seconds is better than a fake download button.
- Keep a clean source recording for repurposing. Before sharing, watch the whole video for notifications or private data.
- Never add “free forever”, “all features free”, “automatic exchange rates”, “cloud sync”, “AI” or “budget”.

## Chinese captions for the same cut

“无账号、无广告、无追踪。” → “一页记一笔：分类、金额、备注。” → “拖动分类饼图，圆心始终是总计。” → “条形排行，点一行直达明细。” → “JSON 备份，可选快照写入你选择的文件夹。” → “应用锁是界面门禁，不是数据库加密。” → “本地优先。无账号、无广告、无追踪。”
