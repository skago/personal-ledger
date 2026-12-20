# App Store campaign links — measure channels without adding a tracking SDK

> [简体中文](campaign-links.zh-CN.md) · Prepared 2026-12-20 · App Store Connect changing UI; verify labels

## What they are

An App Store Connect **campaign link** is a normal App Store product-page URL with Apple-generated `pt` (provider token), `ct` (campaign token) and `mt=8` (iPhone) parameters. Apple attributes a first-time download if it happens within 24 hours of the click; if someone clicks more than one campaign link, the most recent link gets credit. No SDK, IDFA or extra tracking code goes into the app.

Example shape (do not fill with invented values):

```text
https://apps.apple.com/app/id<APP_STORE_ID>?pt=<PROVIDER_TOKEN>&ct=<CAMPAIGN_TOKEN>&mt=8
```

`pt` identifies the developer account and is reused; `ct` identifies one campaign. The App Store redirects a user to their own storefront. A `/us/` path does not restrict the link to the U.S.

## Apple's constraints

- You cannot create a campaign link until the app has analytics/download activity. The Campaigns add button appears after the app has generated data (Apple says to allow at least 24 hours after launch with downloads). You **cannot** use these for the pre-launch TestFlight phase.
- A campaign appears after at least 24 hours. Metrics that do not reach **5** in the selected date range are hidden in the dashboard.
- Use Analytics → Acquisition → **Campaigns** to create links; in Analytics → **Metrics**, add the **Campaign** filter to compare. Sources (App Store Search, App Store Browse, web referrer, etc.) is the overall acquisition view.
- Apple's help: <https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links>

## Suggested tokens

Create one campaign per channel after the listing is live. `ct` allows up to 30 alphanumeric characters/spaces and some punctuation; these lowercase underscore tokens are short and distinguishable.

| Channel / placement | `ct` | Notes |
| --- | --- | --- |
| GitHub README / docs | `github_readme` | Link after the store listing exists; before that link the repo only. |
| GitHub Release notes | `github_release` | Use the same App Store link in the release notes. |
| V2EX | `v2ex` | Link in the post and replies, not in a signature on other posts. |
| 少数派 | `sspai` | Link in the article; disclose the developer relationship. |
| 知乎 | `zhihu` | Link in the answer/article. |
| 小红书 | `xiaohongshu` | Many surfaces do not allow clickable links; use a channel-specific path only if the platform allows a link in bio. Do not invent click attribution. |
| Product Hunt | `producthunt` | Put the campaign URL in the website field/first comment. |
| Show HN | `showhn` | Use the campaign link in the first comment; the submission URL may be the repo/landing page. |
| r/iosapps | `reddit_iosapps` | Put it in the body after following the subreddit's self-promo rules. |
| Website / landing CTA | `website` | Once the site links to the real App Store page. |
| QR / offline card | `offline_test` | Only if an offline placement actually exists; without clicks it won't help. |

Do not use UTM parameters at the end of App Store links instead of Apple's parameters — App Store Connect looks for `pt`/`ct`. Do not put a personal Apple Account, email address or device ID in a campaign token.

## How to create

1. Make sure the app has been live and generating downloads for at least 24 hours; open **Analytics → Acquisition → Campaigns** and click **+**.
2. Enter the campaign name/token (for example `v2ex`), copy the generated link, and keep a spreadsheet of `channel -> ct -> link -> publication date`.
3. Use the same `pt` and `mt=8`; only `ct` changes by channel. Keep one URL per campaign; don't reuse a `ct` for two unrelated placements.
4. Replace `<APP_STORE_ID>`, `<PROVIDER_TOKEN>` and `<CAMPAIGN_TOKEN>` locally. **Do not commit the numeric provider token or real App Store ID into the public repo before the listing exists.** Once the listing exists the App Store URL is public; the token is not a secret, but the repo drafts deliberately remain placeholders.

## What to read

| Question | Where in App Store Connect | Metric |
| --- | --- | --- |
| Did the post generate attention? | Analytics → Acquisition → Campaigns (per campaign) / Metrics + Campaign filter | Impressions, product page views |
| Did attention turn into installs? | same | First-time downloads, conversion rate (product page views to downloads) |
| Is the install retained? | Retention / App usage | Day 1 / Day 7 / Day 28 retention, sessions per active device (as available) |
| Does anyone buy Ledger Pro? | Sales / Analytics monetization | Proceeds/sales of the one-time Ledger Pro — secondary, not the goal |
| Are there crashes/quality problems? | Crashes / app usage | Crash rate/usage metrics |

Also check overall Acquisition → Sources: App Store Search, App Store Browse and web referrers can matter more than a small community post. Do not attribute every download to your post; compare periods and note posting date. Campaign data is delayed and small counts are hidden; treat small differences as noise. A Ledger Pro purchase is an optional convenience and is not a success criterion for this launch.

## What to track outside App Store Connect

- GitHub repository Traffic (views / clones / referrers), issues opened and the questions being asked. This is not a download count.
- Do not add analytics or a tracking pixel to GitHub Pages. We deliberately do not measure readers beyond GitHub's own repository statistics.
- Keep a manual log: date, channel, post URL, campaign link, honest summary, questions, actual outcomes. Delete personal details from screenshots.

## Message test loop

1. Start with one honest post. Let it sit for a few days.
2. Read which comments are actually about: privacy, entry speed, charts, backups or “does it sync?”
3. Change one thing for the next channel (title or first screenshot), not the facts.
4. Avoid manufacturing multiple accounts, paid upvotes or review swaps. They can get the app and the developer account removed, and they corrupt the data you are trying to read.

## References

- [Campaign links — App Store Connect Analytics Help](https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links)
- [Acquisition — App Store Connect Analytics Help](https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition)
- [App analytics filters and dimensions — Campaign definition and thresholds](https://developer.apple.com/help/app-store-connect/reference/reporting/app-analytics-filters-and-dimensions)
