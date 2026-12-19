# Rate and Share InvTrack (Settings)

Mock of two new rows in Settings and one bottom sheet. No new token or shared widget: `SettingsSection`, `SettingsNavTile`, a Material modal bottom sheet, a switch tile, a filled button and an outlined button.

## Settings

A new untitled section sits above "Join our Telegram tips":

```
[★] Rate InvTrack            >    <- opens the Play listing's rating screen
[⇪] Share InvTrack           >    <- opens the sheet below
```

## Share sheet

```
Share InvTrack
Tell a friend who tracks FDs, bonds or chit funds.

┌ Preview (the picture that is sent) ─────────┐
│ [mark] InvTrack                              │
│ I track my FDs, bonds and other investments  │
│ in InvTrack. Free, no bank login.            │
│ XIRR  +9.4%             <- only when ticked  │
│ Free on Google Play                          │
└──────────────────────────────────────────────┘
Fixed 360x360 gradient card (`AppShareCard`), same in any theme.

[ ] Include my XIRR (a percentage, never amounts)   <- off by default
    (hidden when privacy mode is on, or the XIRR is not ready)

[ Share on WhatsApp ]       <- filled, primary
[ More apps ]               <- outlined, system share sheet
```

## Rules

- The XIRR line is opt-in, per share, off every time the sheet opens. It shows a percentage only: no amounts, names or investment titles.
- The figure comes from `ReturnDisplay` (the hero card's rule): shown only for an annualised XIRR. While open investments await a current value, or the XIRR is undefined, or the holding is short, the switch is not offered. "so far" and "Expected" labels are carried over, never dropped.
- Privacy mode on, or sample-data mode: the switch is not offered and the share text has no figure. The sheet says "Turn off privacy mode to share your XIRR." in privacy mode.
- Every link is the Play listing with a `referrer` of `utm_source=invtrack_app&utm_medium=<whatsapp|share_sheet>&utm_campaign=share`, so Firebase attributes `first_open` by source.
- Both buttons send the card as a picture, with the intro, optional XIRR line and tagged Play link as its caption.
- "Share on WhatsApp" opens WhatsApp directly with the picture (Android intent in `MainActivity`). If that fails, the text link opens through `whatsapp://send`, then the system share sheet, so the tap never dead-ends. "More apps" sends the picture through the system share sheet.
- If the card cannot be drawn, the text alone is sent as before.
- Analytics: `share_app_tapped` with `channel` (`whatsapp` or `share_sheet`) and `include_xirr` (1 or 0); `rate_app_tapped`. No text, link or figure is sent.
- Accessibility: each row and button has a 48dp target and a text label; the switch's label says it shares a percentage only.
- Copy is sentence case, from the strings file.
