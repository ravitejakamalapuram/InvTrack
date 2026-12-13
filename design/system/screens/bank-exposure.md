# Held with: money by bank or platform, with the ₹5 lakh deposit-insurance check

Text mock of a new read-only screen at `/held-with`, plus a one-line card on Overview. Built from existing parts: `GlassCard`, `EmptyStateWidget`, `MaskedAmountText`, the warning colour pair (`warningTextLight` / `warningDark` on a `warningBgLight` tint). No new token and no new shared widget.

```
<  Held with
Open investments by the bank or platform you entered. Amounts are current
values in INR.

[ ⚠ 1 bank is above the ₹5 lakh insured limit                         ]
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
[   ⚠ HDFC Bank: deposits above the ₹5 lakh insured limit          ]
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
- The insurance check counts fixed deposits in INR only. It compares their total at one bank with ₹5 lakh, converted to the base currency when that is not INR. If there is no rate, the check is skipped and the screen says so.
- The wording says "if this is a bank": the app cannot tell a bank from an NBFC.
- Privacy mode masks every amount, including spoken labels. Percentages and the warning stay, because they hold no amount.
- Nothing is sent to Analytics except the screen view (`held_with`). Bank and platform names never leave the device.
- Read-only: tapping an investment opens it. Nothing is created or changed here.
