# Recently Deleted

Where a deleted investment waits for 30 days before it is gone for good. Reached from Settings > Data and Account > Recently Deleted. Built from the shared `GlassCard`, `EmptyState` and `Button` components.

## Delete (changed)

Deleting an investment, from the list swipe, the bulk bar or the detail page, no longer erases it. The dialog says so:

- Title: `Delete Investment?`
- Message: `This moves "Bank FD" and its transactions to Recently Deleted. You can restore it for 30 days; after that it is deleted for good.`
- Buttons: `Cancel`, `Delete` (destructive)
- Bulk: `They stay in Recently Deleted for 30 days, then are deleted for good. You can restore them until then.`
- Snackbar: `Moved to Recently Deleted` / `3 investments moved to Recently Deleted`

## Data and Account entry

A section above the Danger Zone: icon `delete_sweep_outlined`, title `Recently Deleted`, subtitle `Restore within 30 days`.

## Screen

```
<  Recently Deleted
+---------------------------------------+
| Bank FD                               |
| 25 days left                          |
|              Delete Forever   [Restore]|
+---------------------------------------+
| Gold chit                             |
| 1 day left                            |
|              Delete Forever   [Restore]|
+---------------------------------------+
```

- Newest-created first. One card per investment: name, then the time left in `text-secondary` (`N days left`, `1 day left`, `Deleted for good today`).
- No amounts, so privacy mode has nothing to hide.
- `Restore` returns it to where it was: the active list, or the archive if it was archived when deleted. Snackbar: `Investment restored`. Failure: `Could not restore it. Try again.`
- `Delete Forever` asks first. Title `Delete Forever`, message `This will permanently delete "Bank FD" and all its transactions. This action cannot be undone.` Buttons `Cancel`, `Delete Forever`.
- Empty: icon `delete_outline`, title `Nothing recently deleted`, message `Investments you delete stay here for 30 days, then are deleted for good.`
- Items older than 30 days are deleted for good each time the app opens.

## Rules

Binned investments are left out of totals, goals, FIRE, the list, exports and reminders, like archived ones. Older app versions show a binned investment as archived.
