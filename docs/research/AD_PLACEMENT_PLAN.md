# Ad placement plan (#1167)

Plan only. No ad code is in this change. Written 2026-12-20 against `main` at `b185882`.

## Summary

Ads stay (owner decision 2026-11-27) and must be tasteful. InvTrack is a finance app, so the trust cost of a bad ad is high and the revenue at today's size is small. Recommendation: **keep the one live spot, add two quiet ones, and ship nothing else until four weeks of data say it is safe.**

1. Live: opt-in rewarded ad after a data export (keep, measure).
2. Build first: a "Support InvTrack" row in Settings that plays one opt-in rewarded ad. Small, no new ad format, reuses the export gate.
3. Build second: one native card labelled "Sponsored" at the bottom of the Tips sheet (opened from the bell), dismissible.
4. Everything else is a "no" for now (table below).

Rough size of the prize (assumptions, not data): about 250 users, one rewarded view per user per month and a few Tips-sheet opens give well under ₹500 a month. The spots are cheap to build, so they are worth doing, but growth work earns far more than ad tuning until the user count is several thousand.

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
| After CSV/ZIP/Tax-Year export | Rewarded, opt-in | Live, keep | User just got value and chooses to say thanks. Already built. |
| Settings, "Support InvTrack" row | Rewarded, opt-in | Build first | No money on screen, user-started, reuses the existing player and gate. |
| Tips sheet (bell), after the last tip | Native, "Sponsored", dismissible | Build second | Opened on purpose, no amounts. Gives the first native format a safe test. |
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

1. Settings "Support InvTrack" row: small (one row, one l10n string, reuse `offerSupportAd`-style path with a user-started entry, one widget test, analytics placement name `settings_support`). No design mock needed for a plain row, but follow `design/system` list-row style.
2. Tips-sheet native card: medium (native ad factory on Android, card widget, dismiss, label, privacy and age rules, tests). Needs a mock in `design/` first (CLAUDE.md), including dark mode and the dismissed state.

Each is its own PR. Neither touches amounts, so each merges after a separate agent review and green CI. Treat the consent and privacy-mode checks as risky and test them first.

## How we know it is safe

Watch for four weeks after each spot ships, then decide the next one:

- Day-7 retention and crash-free users do not drop (stop if day-7 retention falls by 2 points or more against the four weeks before).
- Play reviews: no new reviews that mention ads. Any one is read, and a trend pauses the spot.
- Per spot: prompt shown, opened, dismissed and earned counts (the existing rewarded events, plus one native shown/dismissed pair).
- Revenue per user per month, to decide whether more spots are worth the risk.

## Open questions for the owner

- Is a Settings "Support InvTrack" row acceptable, with no reward beyond saying thanks?
- Does the owner still want the Play Data safety form, AdMob payment and category blocks, and the no-AD_ID device check done before any new spot ships? They are listed as the owner's in the ads decision note.
