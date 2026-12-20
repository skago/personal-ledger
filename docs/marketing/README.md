# Launch and community kit — 账页 / Ledger

> **P0/P1 were implemented per the owner decision of 2026-12-20 (1.8.6): all current features are free; Pro is not for sale yet.** See the [product charter](../product/PRODUCT.md) and [engineering audit](../product/ENGINEERING-AUDIT.md).

> [简体中文](README.zh-CN.md) · Drafts only · Prepared 2026-12-20

**Do not start public promotion yet.** The app has no public TestFlight or App Store listing. Every draft here uses a placeholder for the listing link and must be checked against the live listing before posting. The right time to start is **after a TestFlight round and App Store approval**, not on the strength of the build alone.

## One narrative

> **账页 / Ledger is a local-first personal ledger for iPhone. No account, no ads, no tracking.**

In Chinese: **一个本地优先的 iPhone 个人账本：无账号、无广告、无追踪。**

The proof points are the app's actual behavior: one-page entry, a draggable category pie / tappable bar ranking, search, manual multi-currency, full JSON and scoped backups, optional snapshots to a folder you choose, and a local App Lock. The limits are also the story: manual rates, no cloud sync, no account, no server, backups are plaintext, App Lock is not encryption.

## Channel files

| File | Use |
| --- | --- |
| [demo-30s.zh-CN.md](demo-30s.zh-CN.md) · [demo-30s.md](demo-30s.md) | 30-second screen-capture script with time codes and captions. |
| [china-community.zh-CN.md](china-community.zh-CN.md) | V2EX, 少数派, 小红书 and 知乎 drafts. |
| [english-community.md](english-community.md) | Product Hunt, Show HN and r/iosapps drafts. |
| [campaign-links.zh-CN.md](campaign-links.zh-CN.md) · [campaign-links.md](campaign-links.md) | Per-channel App Store Connect campaign links and the metrics to read. |
| [social-preview.png](social-preview.png) | 1280×640 social-preview draft to upload manually (GitHub has no API for this setting). |
| [../screenshots/app-store/](../screenshots/app-store/) | 1206×2622 screenshots for App Store and posts. |

## Rules for every post

- Disclose that you are the developer. “I made this” / “利益相关：本人是开发者” is not something to hide.
- Link only to a real listing or a real TestFlight invite. If neither exists, link to the GitHub source or landing page and state the listing is pending. Never publish a placeholder link.
- Say “local-first”, not “cloud sync”. Say “optional backup to a folder you choose”, not “automatic cloud backup”. Say “App Lock” and add “not database encryption” when explaining security. Say “manual exchange rates”, not “automatic rates”.
- Do not claim an App Store review result, a real-device pass, a Sandbox purchase pass or a China filing number that you do not have.
- No review swaps, purchased reviews, upvote rings, fake accounts, keyword stuffing, competitor-name lists, or “please upvote” requests. Ask for feedback, not votes.
- Use the app's own screenshots and App icon. Do not use third-party fonts, icons, stock photos or another app's UI. Do not show a real ledger, real notes, notifications, email addresses, account IDs or device identifiers; use the isolated demo data.
- One channel, one honest version. Adapt the opening to the venue rather than copy-pasting one advert everywhere. Reply to questions, especially about limitations.
- Don't post a price or availability you cannot honour; prices vary by storefront. All current features are free; Ledger Pro keeps a one-time model but no Pro benefit is approved yet, so it is not for sale.

## Suggested order after approval

1. Replace `<APP_STORE_LINK>` in the release notes / README with the real listing; check the privacy/support URLs return 200.
2. Publish the GitHub release and pin the repo landing page. Ask existing testers for honest feedback in a private channel, not for five-star reviews.
3. Start with one community where the privacy/local-first angle is on-topic (for example V2EX 分享创造 or r/iosapps). Read its rules on the day.
4. Space other posts by several days. Publish Product Hunt and Show HN only when there is a working way to try the app and you can be around to answer questions.
5. Read the acquisition numbers after at least 24 hours (and remember Apple hides campaign metrics under 5 in a date range). Adjust the next post's message, not the facts.

## Pre-post check

- [ ] The App Store or TestFlight link opens on a real phone and shows version **1.8.6** (or the actual live version).
- [ ] The current App Store screenshots match the build; the V1.3 GIF is not used as current UI.
- [ ] Claims match [Store metadata](../app-store/README.md), [privacy policy](../privacy/index.md) and [known limitations](../../README.md#known-limitations).
- [ ] No real ledger data or personal identifier appears in the capture.
- [ ] The post includes “I am the developer” and one link to the repo/app; no fake urgency or awards.
- [ ] The channel's current self-promotion rules allow the post; use the correct flair/label and do not cross-post the identical block to many subreddits.
- [ ] Someone is available to answer comments for the next several hours.
