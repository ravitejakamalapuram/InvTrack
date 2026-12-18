# Renew a matured FD in one tap

Text mock. It extends the maturity card of the investment page (`matured-still-open.md`) and adds one bottom sheet. Built from existing parts only: `GlassCard`, `TextButton`, `FilledButton`, the app's text fields and bottom sheet. No new token and no new shared widget.

## Maturity card, from the maturity day

```
Maturity Date                               Matured today
Dec 13, 2026
Matured on Dec 13, 2026. Still open?
[ Renew ]  [ Record the payout ]  [ Mark it closed ]
```

- The line now shows from the maturity day itself, not only after 7 days, so the maturity reminder leads straight to an action.
- "Renew" shows only for a fixed deposit (the type that has auto-renewal on its form). Other types keep the two existing buttons.
- Never for a closed or archived investment, or before maturity. Dates only, so privacy mode needs no mask.

## Renew sheet

```
Renew this FD
Renews on Dec 13, 2026, the maturity date.

Paid out at maturity        [ 1,07,186.00 ]   prefilled with the estimate, if there is one
Amount renewed              [ 1,07,186.00 ]   prefilled with the amount paid out
New rate (% p.a.)           [ 7.10 ]          prefilled with the current rate
New tenure (months)         [ 12 ]            prefilled with the current tenure
New maturity: Dec 13, 2027

[ Cancel ]                              [ Renew ]
```

- Saving keeps the same investment. It records the payout as a RETURN and the renewed amount as an INVEST, both dated the maturity date, and moves the start date, tenure, maturity date and rate to the new term. All of it is one write.
- The same-day RETURN and INVEST net out in XIRR and in paid-in capital (MOIC, absolute return; CALC-07). The gross "Invested" total still counts the renewed amount again (pre-existing CALC-07 behaviour, follow-up).
- A manual current value is cleared (it is of the old term). The estimate restarts from the renewed amount at the new rate.
- In privacy mode the prefilled amounts are left empty.
- After saving, the investment page closes (it holds the old term) and the list shows the new maturity.
- Amounts are in the investment's currency, shown as its symbol next to each field.
