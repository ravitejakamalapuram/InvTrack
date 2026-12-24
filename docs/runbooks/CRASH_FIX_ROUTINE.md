# Daily crash-fix routine

Two parts: a GitHub Action files crashes as issues, and the daily scheduled session fixes the open ones. The session never fetches from Crashlytics.

## Part 1: filing (shared GitHub Action)

`.github/workflows/crash-issues.yml` runs daily at 07:53 IST (and on demand, dry run by default) and calls release-platform's reusable `crash-issues.yml`, shared by every app. It reads the Crashlytics REST API with release-bot (keyless, no secret), takes fatal crashes and ANRs from the last 7 days that are not closed, and files up to 5 new issues per run, labelled `crash`, titled `[crash <id8>] <title>`, with counts, first/last seen versions, device/OS/app version of the latest sample, and the stack trace. App log lines are left out (they can hold personal data); the shared workflow's `include_logs` input opts in, and this caller does not set it. A hidden marker `crashlytics-issue:<full id>` in the body dedupes across runs, open or closed. User, installation, session and event ids and custom keys are never copied.

One-time setup (owner): grant `release-bot@rk-release-platform.iam.gserviceaccount.com` the Firebase Crashlytics Viewer role on `invtracker-b19d1`, and enable the Firebase Crashlytics API once in `rk-release-platform`. Before the first run, check that the caller's `@v2` ref resolves to a release-platform commit that contains `crash-issues.yml` (release-platform#21 merged and a `v2.X.Y` tag, `v2.8.0` or later, pushed); until then the workflow cannot load. Then run the workflow with dry run on, and again with it off.

## Part 2: fixing (daily scheduled session)

1. Read the owner's answers in the approval inbox app first. Then run the filing job and wait for it, because its scheduled run often starts after this session (owner approved 2026-12-24): `gh api -X POST repos/ravitejakamalapuram/InvTrack/actions/workflows/crash-issues.yml/dispatches -f ref=main -F 'inputs[dry_run]=false'`. If it fails, say so in the report and work the issues already open.
2. List open issues labelled `crash`, highest impacted users first. Skip any with an open PR.
3. Triage each against current `main` (standing rule): find the blamed code, check `git log` for a fix newer than the first/last seen version. Already fixed: comment with the commit and close. Cannot locate or reproduce: comment with what you checked and leave it open.
4. Otherwise fix it: failing test first, smallest change, `flutter analyze` and `flutter test --exclude-tags=golden`, branch `crash/<id8>-<slug>`, conventional title `fix(<area>): ...`, body starting `Closes #<issue>`.
5. PR size rule: small and obvious fix: self-review once, squash-merge on green CI with no conflict. Money, data, notifications, sign-in, security or larger: comment `@coderabbitai review` and merge only after approval and green CI. Never deploy or touch Play.
6. Cap at 3 fixes per run. Quote only the exception and top frames in PRs.
7. Send the owner a crash report on Telegram, every run, even with zero crashes (this beats any "stop if there are none" line in the routine prompt). Add one item to the inbox app (`$INBOX_URL`, `$INBOX_TOKEN`, both set in the FULL Access environment): build the JSON with `python3 json.dumps`, never print the token, and check the reply has `"ok":true`.
   `{"action":"add","token":"<token>","type":"crash-report","title":"Daily crash report: N open, N fixed, N skipped","summary":"<text>","data":{"app":"InvTrack","icon":"🛠️"}}`
   The summary is plain and short: the date, the counts, then per crash its title in plain words (not the stack frame), users hit, app version, status (fixed + PR link, already fixed + commit, or skipped + one-line reason) and the GitHub issue link. With none, write "No open crash issues." Never include user ids, names, amounts or stack traces. The bot sends it to the owner's private chat as a card to read and approve.
8. Finish with one line: open crash issues, fixed, already fixed, skipped.
