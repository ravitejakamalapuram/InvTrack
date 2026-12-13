# Home-screen widget (Android)

Text mock of one 2x1 Android home-screen widget. It uses the app's own colours (`card`, `primary`, ink and muted text) and no new token or shared widget. It is drawn in native Android XML, so it cannot reuse Flutter widgets.

```
Normal                               Privacy mode on
+---------------------------+        +---------------------------+
| InvTrack                  |        | InvTrack            lock  |
| Net worth                 |        | Amounts hidden            |
| ₹12,45,300                |        | Open InvTrack to view     |
| Next: HDFC FD · 14 Jan    |        |                           |
+---------------------------+        +---------------------------+

Signed out / no data                 Awaiting current value
+---------------------------+        +---------------------------+
| InvTrack                  |        | InvTrack                  |
| Open InvTrack to see      |        | Net worth                 |
| your portfolio            |        | —                         |
|                           |        | Next: HDFC FD · 14 Jan    |
+---------------------------+        +---------------------------+
```

- Net worth is the sum of current values in the user's base currency, taken from `lib/core/calculations`. If any open investment has no current value, the widget shows "—", never a partial or 0 figure (money rule 4).
- Next line is the earliest upcoming payout or maturity date of an open, not archived investment: name and date only, no amount, so it leaks little. It comes from the maturity calendar's data source.
- Privacy mode hides the amount and the investment name, including the widget's content description, and the widget redraws when privacy mode is toggled.
- Sign-out and account deletion clear the stored widget data and redraw the widget as signed out. The widget stores only the strings shown, in app-private storage.
- Tapping the widget opens the app. Only one size (2x1); no configuration screen.
