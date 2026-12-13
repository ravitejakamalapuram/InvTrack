# Upcoming: maturity and payout calendar (#939, #938)

Visual mock: [upcoming-calendar.html](upcoming-calendar.html) (open in a browser).

Text mock of a new read-only screen at `/upcoming`, plus a one-line card on Overview. Built from existing parts: `GlassCard`, `EmptyStateWidget`, `TonalIconAction`, `MaskedAmountText`. No new token and no new shared widget.

```
<  Upcoming
Dates only. Future payments are not counted in your returns until their day.

Matured, still open
[ Old Bond                        > ]
[   Matured 1 Dec 2026              ]

January 2027
[ HDFC FD                 ₹1,251  > ]
[   Payment due · 5 Jan 2027        ]

March 2027
[ HDFC FD                         > ]
[   Matures · 1 Mar 2027            ]
```

Overview card (above the daily tip, hidden when there is nothing):

```
[ Upcoming                          > ]
[   Next: payment from HDFC FD due 5 Jan 2027 ]
```

- Open, not archived investments only (money rule 9). Closed ones drop off.
- Payments are INCOME or RETURN flows dated after today (#1270); one dated today already counts in the returns. They are shown in their own currency, never summed or converted, and masked in privacy mode, including the spoken label.
- A maturity row has no amount: the value at maturity is not known in advance.
- Tapping a row opens the investment. Nothing is created, closed or changed from here.
- Reminders are unchanged: the existing 7-day and 1-day maturity reminders stay as they are.
