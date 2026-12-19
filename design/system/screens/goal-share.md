# Share a goal milestone (Goal details)

Mock of one button on Goal details and one bottom sheet. No new token or shared widget: a Material modal bottom sheet, a filled button and an outlined button, plus a fixed-colour card like `DigestShareCard`.

## Goal details

A "Share my progress" outlined button joins the actions at the bottom (above Archive). It shows only once the goal has reached the 25% milestone or more, and never on an archived goal.

## Sheet

```
Share your progress
┌ Preview (the picture that is sent) ──────────┐
│ [mark] InvTrack                              │
│ 🏆 Halfway there!                            │
│ 50%  of a goal reached                       │
│ Free on Google Play                          │
└──────────────────────────────────────────────┘
[ Share on WhatsApp ]      <- filled
[ More apps ]              <- outlined
```

## Rules

- The card holds the milestone name, its emoji and the percentage reached. Never the goal's name, its target, any amount or an investment.
- Because it holds no amount, the card is the same in privacy mode and out of it (like the monthly recap).
- The caption is "I reached {percent}% of a goal in InvTrack." plus the Play link tagged `utm_medium=goal_share`.
- WhatsApp opens directly with the picture; if it cannot, the system share sheet opens (same rule as Share InvTrack).
- Analytics: `goal_shared` with `channel` (`whatsapp` or `share_sheet`) and `milestone` (25, 50, 75, 90, 100). No goal id or name.
- 48dp targets, text labels, card has one semantics label with the milestone and percent.
