# "Which platform should we support?" on the import screen

Mock of an addition to the existing import screen (`BulkImportScreen`), below step 3 (Upload CSV) and above the type legend. No new screen, token or shared widget: a `GlassCard` with a title, caption text, a text button and a standard modal bottom sheet of list tiles.

It is the demand check for the statement importer (#809, A48): we build one platform's importer only after we know which one people ask for.

## Card (before a choice)

```
Have a statement from a platform?
We're picking one platform to read statements from directly.
Tell us which one you use.
[ Choose your platform ]            <- text button, 48dp target
```

## Bottom sheet

```
Which platform's statement would you import?
  LenDenClub
  Faircent
  IndiaP2P
  Grip Invest
  Wint Wealth
  Jiraaf
  Altifi
  Golden Pi
  IndiaBonds
  Stable Money
  Bank FD statement
  Income-tax AIS
  Something else
```

One tap closes the sheet and sends `import_platform_requested` with `platform` set to the option's fixed id (`lendenclub`, `bank_fd`, `other`, ...). Dismissing the sheet sends nothing.

## Card (after a choice)

```
Have a statement from a platform?
Thanks. We'll build the most requested platform first.
```

The button is gone for the rest of the visit. Nothing is saved on the device; leaving and reopening the screen shows the button again, so the same person can answer twice. Read the result as unique users, not as an event count. The thanks line is a live region, so a screen reader announces it.

## Rules

- No free text: "Something else" sends `other`, so no names, amounts or file names can reach Analytics (CLAUDE.md money and data rule 7).
- Platform names are brand names and are not translated; the generic options and all other copy come from the strings file.
- Shows no amounts, so privacy mode changes nothing here.
- Accessibility: the card's title is a header, each option is a list tile (one tap target each), and the thanks text replaces the button in the same card so screen readers find it in place.
