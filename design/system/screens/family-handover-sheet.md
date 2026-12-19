# Family handover sheet

Text mock of one new screen, opened from Settings > Data & Account > Export, and of the PDF it makes. Built from existing parts: `SettingsNavTile`, `TextField`, `FilledButton`. No new token and no new shared widget.

## Screen

```
< Family handover sheet

Make a PDF that lists what you hold and where, with maturity
dates, so a nominee or family member knows where to look.
Closed investments are left out.

7 open investments will be included.

(i) Privacy mode is on, so the PDF will leave out every amount.     <- only while privacy mode is on
    Turn privacy mode off if the family needs the amounts.

+--------------------------------------------------+
| Notes for the family                             |
| For example: who to call, where papers are kept  |
+--------------------------------------------------+
  This note goes into the PDF only. InvTrack does not save it.

(!) Anyone who gets this file can read it. Share it only with
    people you trust, and delete it from chats and downloads
    when it is no longer needed.

Details for your family                                          <- one row per open investment
For each investment, add the nominee, where the papers are and whom to call.
  Bank FD             Add nominee, papers and contact         (+)
  Post office RD      Nominee: Meera                          (edit)

[ Create and share PDF ]
```

Tapping a row opens a bottom sheet: Nominee, Account or folio number ("Only the last 4 characters are saved."), Where the papers are, Whom to contact, [ Save ]. A banner at the top ("Your last sheet is 7 months old. Make a new one...") shows once the last sheet is more than 6 months old; the Data & Account row then reads "Last made over 6 months ago".

- The button builds the PDF on the device and opens the system share sheet. Nothing is uploaded, stored or sent to analytics.
- Privacy mode (money rule 8): while it is on, the PDF has no amounts at all. The notice says so; the user turns privacy mode off to include them.

## PDF (A4, one or more pages)

Layout: a purple header band, three summary tiles (Holdings, Platforms, Next maturity), a "What to do first" box (five general steps: certified copies, do not use the person's logins or cards, write to each institution, act on the dates below, "general guidance, not legal advice"), a "Dates to act on" list (all maturities, nearest first; past ones tagged "Date has passed", auto-renewing ones tagged "Renews by itself at maturity"), then one card per holding grouped by platform (each card adds Nominee, Account or folio "ending 9012", Papers and Contact when set), a "How to claim each type" box for INR users (one line per investment type held, ending with "General guidance for India as of 2026..."), a notes box and page numbers. The header says "Ask for a newer copy if this sheet is more than 6 months old." The text version below shows the content, not the styling.

```
Family handover sheet
What I hold and where
Made on 13 Dec 2026

HDFC Bank
----------------------------------------------
Tax saver FD  ·  Fixed Deposit
Matures: 1 Mar 2027
Invested: ₹1,50,000.00
Current value: ₹1,61,234.25, as of 1 Dec 2026

Zerodha
----------------------------------------------
Govt bond  ·  Bonds
Matures: 5 Aug 2030
Invested: ₹2,00,000.00
Current value: Awaiting current value

Platform not recorded
----------------------------------------------
...

2 closed investments are not listed.

Notes for the family
----------------------------------------------
(the text the user typed)

Made with InvTrack from your own records. It is not a statement from
any bank or platform, so check balances with the institution.
```

- Open, not archived investments only, grouped by platform, nearest maturity first. No total: holdings can be in different currencies and nothing is added across them (money rule 2).
- Each amount is in the investment's own currency. With no current value it says "Awaiting current value", never 0 (money rule 4). A calculated value is tagged "estimate".
- Not password protected in this version: the PDF library has no encryption. The screen warns instead. Real protection is a follow-up.
