# Portfolio value over time (Overview card)

Mock of one new Overview card: the value of the portfolio at the end of each month, built only from values the app already has (dated values, the current value, and the FD/RD and lending estimates). Built from existing parts: `GlassCard`, `ChoiceChip`, an `fl_chart` `LineChart` (as in the health score trend), the caption style of the Year-over-Year card. No new token and no new shared widget.

Placed on Overview after the open/closed breakdown, before "Monthly Cash Flow Trend".

## Card

```
Portfolio value over time                     [1Y] [All]
Value at each month end. It includes money you added.

 ₹12L ┤                               ╭──●
      │                    ╭──────────╯
 ₹8L  ┤        ╭───╮   ╭───╯
      │   ●    │   ╰───╯
 ₹4L  ┤  ╱ ·   │                           <- gap: no value that month
      └──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──┴──
       Jan      Apr      Jul      Oct  Today

ⓘ 2 months have no value: an investment had no known value then.
  Add or update its values to fill the gaps.
ⓘ Includes estimates for deposits and lending.
ⓘ Other currencies at today’s rates.
ⓘ Archived investments are not included.
```

- One point per month end, and the last point is today. The last point is the same number as the Overview's current value when every open investment has a value.
- A month where any investment that was held had no value is a gap in the line, never a guess and never a zero. A month where nothing was held is a true zero.
- `[All]` appears only when there are more than 12 months of history; `1Y` is the default.
- Touch a point: "31 Oct 2026 / ₹8,40,000" (or "Today / …"). A gap has no point to touch.
- Notes appear only when they apply: gaps, estimates, more than one currency, archived investments. A month unknown only because an exchange rate is missing gets its own note ("a currency could not be converted"), since adding a value would not fill it.
- Other currencies use one rate per currency, today's, for every point. The Overview's current value converts each value at its own date, so with foreign holdings the two can differ slightly; historical rates are #759.
- A closed investment stops counting on the day it was sold or repaid in full. A loan written off (not repaid in full) counts at its outstanding principal until the day it was marked closed, because the app does not know the day it defaulted.
- An open investment that has paid back its cost and has no value shows "so far" figures on the hero card (#954), but here it is a gap: its value is not known.
- The card is hidden while there is nothing to draw (no holdings yet).

## Privacy mode

- The line fades to 15% (like "Monthly Cash Flow Trend"), the axis amounts and the touch tooltip are hidden, and the screen-reader label says "amount hidden".

## Screen reader

- One label for the chart: "Portfolio value over time. 13 points. Latest: 12,40,000 rupees." The notes are read as text.

## Not in this card

- No change % or "growth" figure: the value includes money added, so a rise is not a return. Returns stay on the hero card (XIRR).
- No liabilities: the app does not track loans, so this is the value of investments, not a full net worth.
