# Ad placement plan (#1167)

Plan only. No ad code is in this change. Written 2026-12-20 against `main` at `b185882`.

## Summary

Ads stay (owner decision 2026-11-27) and must be tasteful. InvTrack is a finance app, so the trust cost of a bad ad is high and the revenue at today's size is small.

**Policy correction (2026-12-23).** AdMob's rewarded ad rules need a real reward, described before the ad, and forbid wording such as "watch this ad to support our business" ([rewarded ad policy](https://support.google.com/admob/answer/7313578), [program policies](https://support.google.com/admob/answer/48182)). So:

1. The live after-export prompt ("Help keep InvTrack free?", "One short ad helps pay for it") gives no reward and asks for support. It breaks those rules and should be turned off. The owner decides.
2. The earlier "Support InvTrack" Settings row is dropped. Do not build it.
3. Build first: one native card labelled "Sponsored" at the bottom of the Tips sheet (opened from the bell), dismissible.
4. A rewarded ad comes back only when there is a real in-app reward to give. Never put the user's own data export behind it.

Rough size of the prize (assumptions, not data): about 250 users and a few Tips-sheet opens give well under ₹500 a month. The spots are cheap to build, so they are worth doing, but growth work earns far more than ad tuning until the user count is several thousand.

## Rules for every spot

- Never on a screen that shows an amount, a return or a date of money. Never beside an input (add, edit, duplicate, import, goal and FIRE setup).
- Never in the first 7 days, never while Privacy mode is on, and never before consent is handled (`privacy_options.dart`, Settings "Ad privacy choices").
- Always labelled "Sponsored" (native) or clearly user-started (rewarded). A native card has a dismiss button.
- The user is never blocked: if no ad loads, the screen looks exactly as it does without ads.
- Share one daily budget with the export ad: at most 3 ad views a day in total (`AdPolicy`, `lib/core/ads/rewarded_export_gate.dart`). No second counter.
- No new `FeatureFlag` (owner decision 2026-11-24). To stop ads fast, pause the ad unit in AdMob; the app already shows nothing when no ad loads.
- Analytics: counts and a placement name from a fixed list only. Never amounts, names or paths (rule 7).

## Spot by spot

| Where | Format | Decision | Why |
|---|---|---|---|
| After CSV/ZIP/Tax-Year export | Rewarded, opt-in | Turn off (owner decides) | No reward and "support" wording: against AdMob rules. |
| Settings, "Support InvTrack" row | Rewarded, opt-in | No | Same policy problem. |
| Tips sheet (bell), after the last tip | Native, "Sponsored", dismissible | Build first | Opened on purpose, no amounts. Gives the first native format a safe test. |
| Daily tip card on Overview | Native | No | Sits under the hero card with amounts. |
| Monthly recap and past summaries | Native | No | Both show money. Overrides the older note that the recap could host a card. |
| Investment list, detail, goals, upcoming, held-with, FIRE | Any | No | Amounts on screen, and this is where users decide things. |
| Add, edit, duplicate, import, goal and FIRE setup | Any | No | Money entry. An ad here risks wrong taps and wrong data. |
| Onboarding, sign-in, passcode, account deletion | Any | No | Trust moments. |
| Help and FAQ, About | Native | Later, low value | Safe but rarely opened. Only if Tips card performs. |
| Between screens, on app open | Interstitial, app-open | Never | Breaks flow, hurts retention, easy mis-taps. |
| Banner on the main tabs | Banner | Never | Always on screen next to money. |
| Partner or affiliate cards | Native | Last | SEBI/RBI advice risk. Needs a lawyer or CA first (see the partner cards ticket). |

Flag-gated features (portfolio health, predictive alerts, peer benchmarking, AI assistant) are all off by default today, so they get no ad work. The feature list in #1167 is out of date: the Reports tab, Income Guardian, first-investment flow and the other flags it names are no longer flags. Re-check this table whenever a flag default is turned on in a release PR.

## Build order

1. Turn off the after-export prompt: small, remove the three export call sites.
2. Tips-sheet native card: medium (native ad factory on Android, card widget, dismiss, label, privacy and age rules, tests). Needs a mock in `design/` first (CLAUDE.md), including dark mode and the dismissed state.

Each is its own PR. Neither touches amounts, so each merges after a separate agent review and green CI. Treat the consent and privacy-mode checks as risky and test them first.

## How we know it is safe

Watch for four weeks after each spot ships, then decide the next one:

- Day-7 retention and crash-free users do not drop (stop if day-7 retention falls by 2 points or more against the four weeks before).
- Play reviews: no new reviews that mention ads. Any one is read, and a trend pauses the spot.
- Per spot: prompt shown, opened, dismissed and earned counts (one native shown/dismissed pair).
- Revenue per user per month, to decide whether more spots are worth the risk.

## Open questions for the owner

- Turn off the after-export prompt?
- Does the owner still want the Play Data safety form, AdMob payment and category blocks, and the no-AD_ID device check done before any new spot ships? They are listed as the owner's in the ads decision note.
