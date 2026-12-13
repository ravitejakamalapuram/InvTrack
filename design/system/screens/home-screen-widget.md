# Home-screen widget (Android)

Text mock of one Android home-screen widget in two sizes: 2x1 and, when the user stretches it taller, 4x2. It uses the app's own colours (`card`, `primary`, ink and muted text) and no new token or shared widget. It is drawn in native Android XML, so it cannot reuse Flutter widgets.

```
Normal                               Privacy mode on
+---------------------------+        +---------------------------+
| InvTrack                  |        | InvTrack            lock  |
| Net worth                 |        | Amounts hidden            |
| ₹12,45,300                |        | Open InvTrack to view     |
| Next: HDFC FD · in 32 days    |        |                           |
+---------------------------+        +---------------------------+

Signed out / no data                 Awaiting current value
+---------------------------+        +---------------------------+
| InvTrack                  |        | InvTrack                  |
| Open InvTrack to see      |        | Net worth                 |
| your portfolio            |        | —                         |
|                           |        | Next: HDFC FD · in 32 days    |
+---------------------------+        +--------------------------Taller size (4x2), normal state:

```
+-----------------------------------+
| Net worth                         |
| ₹12,45,300                        |
| HDFC FD · in 32 days              |
| Gold chit · in 47 days            |
| P2P loan · in 61 days             |
| 2 need a value, 1 matured, still open |
+-----------------------------------+
```

- Net worth is the sum of current values in the user's base currency, taken from `lib/core/calculations`. If any open investment has no current value, the widget shows "—", never a partial or 0 figure (money rule 4).
- The list is the next three payouts or maturities of open, not archived investments: name and countdown ("today", "tomorrow", "in N days"), no amount. It comes from the maturity calendar's data source. The 2x1 size shows only the first.
- An attention line counts open investments with no current value and open investments past their maturity date: "2 need a value, 1 matured, still open". It shows only when there is something to count. Counts and no names. On the 2x1 size it takes the place of the next event when the net worth is "—", so it says why.
- The widget redraws itself every 6 hours (no network, it only re-words the stored dates), drops events that have passed, and keeps the countdown right without the app being opened.
- Privacy mode hides the amount and the investment names, including the widget's content description, and the widget redraws when privacy mode is toggled.
- Sign-out and account deletion clear the stored widget data and redraw the widget as signed out. The widget stores only the names and dates it shows, plus the net worth text, in app-private storage.
- The countdown is worded on the phone at draw time. It refreshes when the app runs or the widget is resized; there is no periodic refresh.
- Tapping the widget opens the app. No configuration screen.
