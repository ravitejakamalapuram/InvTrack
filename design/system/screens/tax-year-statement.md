# Tax-year statement (#800, A60)

Text mock of one new row in Settings > Data & account > Export, and the dialog it opens. Built from existing parts: `SettingsNavTile`, a Material `SimpleDialog` and the share sheet. No new token and no new shared widget.

```
Export
  [doc]     Export as CSV
            Spreadsheet format
  [receipt] Tax-year statement                                  >
            Income, interest and gains for one financial year, for your CA
  [zip]     Export as ZIP
            Full backup with documents
```

Tapping the row:

```
Choose a financial year
  FY 2026-27 (so far)
  FY 2025-26
  FY 2024-25
```

- Only years with at least one transaction are listed, newest first. The year that is not over yet says "(so far)".
- Picking a year opens the share sheet with two CSV files: `InvTrack_FY_2025-26_summary.csv` (one line per investment, totals, notes) and `InvTrack_FY_2025-26_transactions.csv` (every transaction, in its own currency and in the base currency).
- With no transactions: snackbar "No transactions to export yet", no dialog.
- When an exchange rate is missing: snackbar "Couldn't get exchange rates for some transactions. Connect to the internet and try again." Nothing is exported with a guessed rate.
- While it works, the row shows a small spinner in place of the chevron, like the other export rows.
- The screen shows no amounts, so privacy mode needs no mask. The files hold amounts because the user asked for them, like the existing CSV export.
