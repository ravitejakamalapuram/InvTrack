The Monthly recap screen ("October Recap"): what came in last month, what matures next month, and which open investments still need a current value. A monthly notification opens it.

It is a screen built from existing parts (GlassCard, StatTile styles, EmptyState, Button, Badge chips, PrivacyMask, AmountText); it adds no tokens.

## Layout

- App bar (64dp): a back `TonalIconAction` and the privacy `TonalIconAction` (selected while privacy mode is on; tooltips "Hide amounts" / "Show amounts"), both on `screen-edge` through `leadingWidth: appBarLeadingWidth` and `appBarTrailingGap`, as on Investment detail. The title "October Recap" (Title Case) is `h2` in `text`, with the date range "1 Oct – 31 Oct 2026" under it in `small` and `text-muted`.
- Body on `screen-edge` (16) through `ScreenEdge`, as on Overview and Investment detail. Sections are `section-gap` (24) apart, each with a `ScreenSectionHeader` (`h4`, Title Case) and its cards `list-item-gap` (12) apart. Cards are GlassCards, padding 16, radius 20.
- **Money In**: one card. Label "Payouts received" in `caption`, the total (`AppTypography.number`, Plus Jakarta Sans 28/700, in `text`, `formatSmart`), the caption "3 payouts from 2 investments", then the comparison line 12 below: arrow up and `+₹4,200 more than September` in `success`, arrow down and `-₹1,500 less than September` in `danger`, or a flat arrow and "Same as September" in `text-muted` with no amount. Empty: compact EmptyState "No payouts recorded in October" / "Payouts you add for October will appear here" with the text button "Add a Payout".
- **Coming Up In November**: one tappable card per investment maturing next month: type icon in its tinted 8px tile, name (one line, ellipsis), the type badge and the maturity chip (`MATURES 12 NOV`, ALL CAPS, accent tone, `event` icon), chevron. The tap opens the investment. Empty: one line "Nothing matures in November" in `text-muted`.
- **Needs A Value**: one card per open investment with no current value: hourglass in a `text-muted` icon on a `surface` tile (the same 8px tile as the Coming Up rows), name, "Add a current value to see its XIRR", text button "Update" (48dp target). Hidden when empty.
- Footer: caption "Archived investments are not included."

## Payouts list

Under the Money In card, a `Payouts` section (`h4`, section-gap above) lists every payout of the month, newest first, `list-item-gap` apart: one flat GlassCard per payout with the investment name (`bodyMedium`, one line), the date in `small` / `text-muted`, the amount (`MaskedAmountText`) and a chevron. A row opens the investment. Rows come from the same converted flows as the total, so the rows add up to it. Hidden when there are no payouts.

## Past summaries

Settings > Notifications opens with a "Past summaries" row (`SettingsNavTile`, history icon). It opens a list of the last 12 months before the current one, newest first, only months with payouts: month and year, "3 payouts", the total (masked in privacy mode), chevron. A tap opens that month's recap. Nothing is stored; each recap is built from the month key. Empty: compact EmptyState "No past summaries yet".

## Notifications off

At the top of Settings > Notifications, when the system permission is off: a flat card with `notifications_off`, "Notifications are off for InvTrack", "Reminders and summaries cannot reach you." and a text button "Open settings". The switches below are dimmed. Every switch icon uses one neutral colour from the tokens.

## Tokens

Spacing, type, radius and icon sizes come only from `AppSpacing`, `AppTypography` and `AppSizes` (tile `radius-sm` 8, tile icon 20, inline icons 16). Muted text is `text-muted` (`textSecondaryLight` / `textSecondaryDark`). In privacy mode the comparison wraps rather than forming one long row, so it does not overflow at 1.8x text on a 320dp screen.

## States

Full month (light and dark), privacy mode, quiet month (Money In empty, one line under Coming Up, Needs A Value hidden), and the notification. All are in `preview.html`.

## Notification

Title "Your October recap is ready". Body states counts only: "1 investment matures in November. 2 need a current value." With no fact to state: "See what came in last month." Never an amount, name or percentage, whatever the privacy setting.

## Privacy

- The total is a `MaskedAmountText` (six bullets at 28px) and the comparison amount is masked too.
- In privacy mode the comparison line becomes "Compared with September: •••••" with no arrow, colour or more/less, because direction reveals size.
- Counts, names, types and dates stay visible. The notification never carries amounts, so it does not change.

## Screen reader

- Headline, one stop: "Money in, October: 18,400 rupees. 3 payouts from 2 investments." In privacy mode: "Money in, October: Hidden amount. 3 payouts from 2 investments."
- Comparison: "Up 4,200 rupees from September", "Down 1,500 rupees from September", "Same as September"; in privacy mode "Compared with September: Hidden amount". Amounts read in lakh and crore (`formatCurrencyForScreenReader`).
- A maturing row: "Senior citizen FD, Fixed Deposit, matures 12 November. Opens the investment."

## Consumer provides

The month and its date range, the payout total and the change against the previous month in the base currency (every INCOME and RETURN cash flow converted with `batchConvert` before summing; totals and counts come from `lib/core/calculations`, never re-derived on the screen), the payout and investment counts, the maturing investments (name, type, maturity date) and the open investments with no current value. Archived investments are left out of every section. All copy comes from `app_en.arb`.

## Rules

- Positive and negative differ by arrow and sign as well as colour.
- No XIRR, return % or `0%` on this screen: an investment without a value is listed under Needs A Value, not given a figure.
- Dates are date-only; the month is [1st, 1st of next month).

## Source

`lib/features/digest/presentation/screens/monthly_recap_screen.dart` (behind the `monthly_recap` flag).

## Share card (percentages only)

A `Share` `TonalIconAction` (`ios_share` / `share_rounded`, tooltip "Share this month") sits in the recap app bar before the privacy toggle. It is hidden for a month with no payouts. It opens a bottom sheet with a preview of the card and a filled `Share` button; the button renders the card to a PNG and opens the system share sheet with a one-line caption. Mock: `share-card-preview.html` in this folder (light, dark, privacy mode).

- Card (fixed 360 x 450 logical px, radius 24, brand gradient from `GradientCard`, text `onFill`): "Your October" (`h2`), then one headline line in `number` style: "Payouts up 12%" / "Payouts down 8%" / "Same as September" / "First month with payouts" (no figure when September had none). Under it up to three rows of the investment-type mix: type label, a bar, and "60%". Remaining types fold into "Other types". Footer: "InvTrack" wordmark and "Archived investments are not included."
- **Percentages only.** No amount, no currency symbol, no investment name, no custom type label, no count. Types use the built-in type names, never the user's own label. Percentages are whole numbers that add up to 100 (largest remainder). A change above 999% shows as "999+%". "Other" and the smaller types fold into one last "Other types" row. If September has no net total, the headline is "Your payouts this month".
- **Privacy mode.** The card carries no amount, so sharing stays available, and the preview is identical with privacy mode on or off. The in-app recap keeps masking amounts as before.
- Screen reader: the preview reads "Share preview. October. Payouts up 12%. Fixed Deposit 60 percent, P2P Lending 40 percent." The caption shared with the image says the same in one line.
- Analytics: one event on share, `monthly_recap_shared`, with no parameters.
