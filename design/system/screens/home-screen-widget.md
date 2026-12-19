# Home-screen widget (Android)

Text mock of one Android home-screen widget in two sizes: 2x1 and, when the user stretches it taller (140dp or more), a list. It uses the app's own colours (`card`, `primary`, ink and muted text) and no new token or shared widget. It is drawn in native Android XML, so it cannot reuse Flutter widgets.

Small size, four states:

```
Normal                          Privacy mode on
+---------------------------+   +---------------------------+
| Net worth                 |   | Amounts hidden            |
| ₹12.45 L                  |   | Open InvTrack to view     |
| HDFC FD · in 32 days      |   |                           |
+---------------------------+   +---------------------------+

Signed out                      Awaiting current value
+---------------------------+   +---------------------------+
| InvTrack                  |   | Net worth                 |
| Open InvTrack to see      |   | —                         |
| your portfolio            |   | 2 need a value            |
+---------------------------+   +---------------------------+
```

Taller size, normal state:

```
+---------------------------------------+
| Net worth                             |
| ₹12.45 L                              |
| HDFC FD · in 32 days                  |
| Gold chit · in 47 days                |
| P2P loan · in 61 days                 |
| 2 need a value, 1 matured, still open |
+---------------------------------------+
```

A fifth state, "Open InvTrack to refresh", replaces the figures when the portfolio could not be read, so old figures are never left on screen unmarked.

- Net worth is the sum of current values in the user's base currency, taken from `lib/core/calculations`, in the compact style of the currency (lakh and crore for INR). Cash flows dated in the future are left out of the value, as everywhere else. If any open investment has no current value, or has one in another currency, the widget shows "—", never a partial or 0 figure (money rules 2 and 4).
- The list is the next three payouts or maturities of open, not archived investments: name and countdown ("today", "tomorrow", "in N days"), no amount. It comes from the maturity calendar's data source. The 2x1 size shows only the first.
- An attention line counts open investments with no current value and open investments past their maturity date: "2 need a value, 1 matured, still open". It shows only when there is something to count. Counts and no names. On the 2x1 size it takes the place of the next event when the net worth is "—", so it says why.
- The app sends every upcoming event and the future maturity dates. The phone picks the next three that have not passed and counts maturities that passed since the last update, so the widget stays right while the app is closed.
- The widget redraws itself every 6 hours (no network, it only re-words the stored dates) and also whenever the app runs, the portfolio changes, privacy mode is toggled or the widget is resized.
- Privacy mode hides the amount and the investment names, including the widget's content description. In privacy mode the app sends no portfolio data at all.
- Sign-out and account deletion clear the stored widget data and redraw the widget as signed out. The widget stores only the names and dates it shows, plus the net worth text, in app-private storage.
- Tapping the widget opens the app. No configuration screen.
