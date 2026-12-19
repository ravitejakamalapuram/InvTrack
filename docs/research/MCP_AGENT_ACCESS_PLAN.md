# Connect InvTrack to the user's own AI agents (MCP) — design

Status: **parked, 2026-12-19.** Nothing is built or deployed. The owner will build this only if it can be done without running a server. Every design below needs one (OAuth service plus tool server), so it stays on hold. A serverless version would need a different design, for example the app's own "copy summary for AI" export (section 9), and has not been designed.

## 1. What it is and why

MCP (Model Context Protocol) is the plug that lets an AI app (Claude, ChatGPT, others) call tools on a service. If InvTrack runs an MCP server, a user can connect their own AI account to their own InvTrack data and ask in plain words.

Top use cases, in order of how often we expect them:

1. "How is my portfolio doing?" (invested, returned, XIRR, MOIC, what is awaiting a value).
2. "What matures or pays out in the next 90 days?"
3. "Am I on track for my goals?" (goal progress, FIRE number).
4. "Which investments are my weakest, and how concentrated am I by type or platform?"
5. "Summarise this financial year for my tax filing" (cash flows by type and date range).

Why it may matter: InvTrack is India-first, tracks things no other app tracks (chit funds, P2P, gold in grams), and an agent can read that data where a generic assistant cannot. The risk is that demand is unproven (we are below 250 live users). See section 9.

## 2. Version 1: read-only, six tools

No write tools in v1. An agent that can add or edit cash flows can corrupt XIRR with one bad guess, and "read-only" is also the easiest thing to explain to a user and to Play.

| Tool | Returns |
|---|---|
| `get_portfolio_summary` | Counts, per-currency totals (invested, returned, current value), allocation by type. No cross-currency sums (see section 6). |
| `list_investments` | Name, type, status, platform, currency, dates, rate, current value. Filters: status, type. |
| `get_investment` | One investment plus its cash flows (paged) and returns (XIRR, MOIC, return %). |
| `list_cash_flows` | Cash flows in a date range, optional type and investment filter, paged. |
| `list_goals` | Goals with progress and linked investments. |
| `get_upcoming_events` | Maturities and expected payouts in the next N days. |

Every tool is marked read-only in its MCP annotations. Open investments with no current value return "awaiting current value", never 0% (money rule 4).

Never returned, even with all scopes: the handover fields (nominee, account last 4, papers, contact), free-text notes, attached document names, and anything from `documents`. Notes can hold secrets and also hold text that tries to instruct the agent (prompt injection), so they stay out until the owner decides otherwise.

## 3. Auth: per-user, scoped, revocable

Shared keys are out. Firebase Auth proves who a user is but is not an OAuth server, so we run a small one. This is the largest part of the work.

Flow (the standard MCP remote flow: OAuth 2.1, PKCE, dynamic client registration):

1. The AI app finds us through `/.well-known/oauth-protected-resource` and `/.well-known/oauth-authorization-server`.
2. It registers itself at `/register`. We only accept redirect URLs from an allowlist of known connector callbacks (checked again at build time, they change). This blocks a look-alike app phishing consent.
3. The user lands on our `/authorize` page on our own domain and signs in with Google (same Firebase account as the app). The page shows the client name and asks for consent: scopes (`read:investments`, `read:goals`) and one switch, **Share amounts: on / off** (off returns percentages, dates and allocation only).
4. We verify the Firebase ID token, take the `uid` from it, and issue a one-time code. PKCE S256 is required.
5. `/token` swaps the code for a 15-minute access token (signed JWT: uid, grant id, scopes, audience = our server) and a rotating refresh token.
6. A grant record `users/{uid}/mcpGrants/{grantId}` stores client name, scopes, the amounts switch, created and last-used times, and the hashed refresh token. Because it sits under the user, account deletion and export cover it (money rule 6; add it to `AccountDataDeletionService.userCollections` and the test that enforces it).
7. Every tool call reads the grant record (one read). If the user deleted it, the call fails at once. So revocation is immediate, not "after the token expires".

In the app: Settings > "Connected AI apps" lists grants with last-used time and a Revoke button. Needs a mock first (CLAUDE.md UX rule).

Limits in v1: guest (anonymous) accounts cannot connect, because they have no web sign-in. The screen tells them to link an account first.

## 4. Hosting and cost

Fits on the existing Firebase/GCP project `invtracker-b19d1`. There is no `functions/` folder today, and none is needed.

- **Cloud Run, scale to zero**, one service in `asia-south1`, behind Firebase Hosting (or a Cloud Run domain mapping) on a subdomain such as `mcp.invtracker.app`. Cloud Run needs the project on the Blaze plan (open question).
- **Two services, not one, to make read-only real.** The tool server runs as a service account with only `roles/datastore.viewer`, so even a bug cannot write user data. The small auth service (`/register`, `/authorize`, `/token`) is the only one that can write `mcpGrants`.
- JWT signing key in Secret Manager. No other secrets.
- Admin SDK bypasses Firestore rules, so every query is built from the token's `uid` only (`users/{uid}/...`). A test must prove user A's token cannot read user B's path.
- Rate limit per grant (for example 60 calls a minute) and `max-instances` set low, so a runaway agent cannot run up a bill.

Expected cost at 250 users, all connected: near zero. Cloud Run's free tier covers 2 million requests a month. A full portfolio read is roughly one Firestore read per cash flow, and a heavy user has about 1,000, so 50 such calls a day is well inside the free 50,000 reads a day. Artifact Registry and Secret Manager are a few cents. The real cost is build and security-review time, not hosting.

## 5. Language and where the numbers come from

Tools need XIRR, MOIC and return %. Money rule 3 says one implementation per metric. The Dart code in `lib/core/calculations` cannot simply be reused on a server: the solver is nearly pure, but currency conversion pulls in Flutter, Riverpod and Firestore.

Recommendation: write the server in TypeScript (the official MCP SDK is mature), and compute per-investment metrics in one small module that is ported from the Dart code. The two copies are tied together by one shared file of **golden test vectors** (inputs and exact expected outputs, rates to 1e-6, money to the paisa) that both the Dart tests and the TypeScript tests must pass. Change a formula in one place and the other suite goes red.

To keep the port small, v1 only ports what is single-currency: XIRR, MOIC, return %, the "awaiting current value" rules and the "so far" exception from #954.

Rejected alternative: the app computes the numbers and uploads a snapshot document that the server reads. It has one implementation and no port, but numbers go stale until the user opens the app, old app versions have no snapshot, and it adds a new collection to deletion and export. Revisit if keeping the port in step turns out to be painful.

## 6. Currency

Money rule 2 forbids summing unconverted amounts. v1 therefore groups totals per currency and does not sum across currencies. A single base-currency "net worth" total waits until the FX work (ticket 759) gives the server a safe conversion. Every amount in a response carries its currency code. Missing currency is an error, never `USD` (rule 1).

## 7. Privacy

- **Privacy mode.** It is a device display setting, so the server cannot read it, and an agent reading amounts would otherwise defeat it. The consent screen's "Share amounts" switch is the equivalent: off means no amounts anywhere in any response, and the filter that enforces it is one function every tool passes through.
- **Consent is the legal basis.** The user chooses to send data to the AI provider they picked, under their own account there. We do not control what that provider does with it; the consent screen says so in one plain sentence.
- **Privacy policy** (`ravitejakamalapuram.github.io/privacy/invtrack.html`) needs a new section: what the connector can read, what it never reads, that it is optional and revocable, and that the AI provider is a separate party. Update it in the same release as the server.
- **Play Data safety form** probably needs a review because data now leaves our systems at the user's request. Needs the owner's call (open question).
- **Logs and analytics.** Server logs hold grant id (hashed), tool name, status and latency only. No names, amounts or arguments (money rule 7). Analytics gets counts of connect and revoke events, nothing else.

## 8. Risks

| Risk | Handling |
|---|---|
| One user reads another's data (Admin SDK skips rules) | `uid` only from the verified token; cross-user test; read-only service account. |
| Phishing through dynamic client registration | Redirect allowlist; consent shows client name and domain. |
| Stolen refresh token | Rotation, hashed storage, instant revoke, visible last-used time. |
| Prompt injection from names or notes | Notes excluded; tools read-only, so the damage an injection can do is limited to reading. |
| Wrong numbers read as financial advice | Port tested against Dart golden vectors; tool descriptions say "records, not advice". |
| Port drifts from the app | Shared vectors in CI; snapshot alternative as fallback. |
| Cost runaway | Per-grant rate limit, low max instances, budget alert. |
| Second runtime to maintain (TypeScript in a Flutter repo) | Keep it in its own folder (`scripts/`-style, like `scripts/account-deletion`) with its own CI job. |
| Connector rules change (redirect URLs, registration) | Verify against current Claude and ChatGPT docs at build time, not from this document. |

## 9. Is it worth building? An honest note

The server is a week or more of careful work, mostly the OAuth part, and the audience is the slice of users who use an AI assistant and want it on their finances. There is no demand signal yet. A cheaper test exists: a "Copy my portfolio summary for AI" button in the app that uses the existing calculations and respects privacy mode. No server, no standing access, about two days. It would show whether people ask AI about their portfolio at all.

Recommendation: build the MCP v1 as described (it is what the owner asked for, and read-only plus read-only IAM keeps the risk small), in this order: spike and golden vectors, auth service with deploy to a staging project, tool server, app screen, policy update, then production on the owner's OK. If the owner prefers to test demand first, do the copy button first.

## 10. Open questions for the owner

1. Build the MCP first, or the two-day "copy summary for AI" button first to test demand?
2. Is `invtracker-b19d1` on the Blaze plan? Cloud Run needs it. If not, is turning it on acceptable (with a budget alert)?
3. Subdomain: is `mcp.invtracker.app` fine, and do we control DNS for `invtracker.app`?
4. Guests cannot connect in v1. Acceptable?
5. Share amounts: default on or off in the consent screen? Suggested: off, so the safe choice is the default.
6. Play Data safety form: should we update it for this feature, or has it been checked before? The owner submits any listing change.
7. Should free-text notes ever be readable (opt-in)? Suggested: no.
