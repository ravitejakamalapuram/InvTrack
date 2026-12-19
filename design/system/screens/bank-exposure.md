# Held with: money by bank or platform, with the ₹5 lakh deposit-insurance check

Text mock of a new read-only screen at `/held-with`, plus a one-line card on Overview. Built from existing parts: `GlassCard`, `EmptyStateWidget`, `MaskedAmountText`, the warning colour pair (`warningTextLight` / `warningDark` on a `warningBgLight` tint). No new token and no new shared widget.

```
<  Held with
Open investments by the bank or platform you entered, at current value.

[ ⚠ Fixed deposits at 1 bank or platform are above the ₹5 lakh       ]
[   insured limit, if it is a bank                                     ]
[   DICGC insures up to ₹5 lakh per depositor in each bank, interest   ]
[   included. Money above that is not insured.                          ]

[ HDFC Bank                                  ₹6,40,210     41%        ]
[ ████████████████░░░░░░░░░░░░░░░░░░░░░░░░░                            ]
[ ⚠ ₹6,40,210 in fixed deposits, ₹1,40,210 above the ₹5 lakh cover     ]
[   HDFC FD 2025                             ₹4,10,000              >  ]
[   HDFC Tax Saver                           ₹2,30,210              >  ]

[ LenDenClub                                 ₹3,10,000     20%        ]
[ ████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░                            ]
[   P2P pool                                 ₹3,10,000              >  ]

[ SBI                                        ₹2,00,000     13%        ]
[ ...                                                                  ]

[ Not recorded                               ₹4,00,000     26%        ]
[   Add the bank or platform when you edit an investment.              ]
[   Gold coins                               ₹4,00,000              >  ]
[   Old bond                                 Awaiting current value >  ]

Archived investments are not included.
Deposit insurance covers bank deposits only. Company and NBFC fixed
deposits, P2P, bonds and funds are not insured by DICGC.
```

Overview card (below the health score card; hidden until at least one open investment has a bank or platform):

```
[ Held with                                                      > ]
[   ⚠ HDFC Bank: deposits may be above the ₹5 lakh insured limit, if it is a bank ]
```

or, with nothing above the limit:

```
[ Held with                                                      > ]
[   Largest: HDFC Bank, 41% of your money                          ]
```

Rules:

- Open, not archived investments only (money rule 9); the screen says archived ones are left out when there are any. Closed ones hold nothing.
- Each amount is the investment's current value from `lib/core/calculations` (`convertedTerminalValuesProvider`), converted to the base currency before it is added up (money rules 2 and 3). An investment with no current value shows "Awaiting current value" and is not counted, never as 0 (money rule 4).
- Groups are the "Platform/Broker" text as entered, matched without regard to case or extra spaces ("hdfc bank " joins "HDFC Bank"). Names are never guessed or merged beyond that.
- The insurance check counts fixed deposits in INR only, and runs in INR on their values before any conversion: their total at one bank is compared with ₹5 lakh, and the warning shows rupee amounts whatever the base currency. No exchange rate is needed, so rates cannot move it.
- The wording says "if this is a bank": the app cannot tell a bank from an NBFC.
- Privacy mode masks every amount, including spoken labels, and hides the ₹5 lakh warning everywhere (banner, group line, amber bar, Overview card): "above ₹5 lakh" would tell an onlooker how much is held. Percentages stay.
- Nothing is sent to Analytics except the screen view (`held_with`). Bank and platform names never leave the device.
- Read-only: tapping an investment opens it. Nothing is created or changed here.
- Help & FAQ has a "Where can I see how much I hold with each bank?" entry under tracking returns.
