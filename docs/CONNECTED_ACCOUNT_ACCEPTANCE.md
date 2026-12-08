# Connected native account acceptance

8 November 2026 · designated development project `wsyzvaukhyclkjtyjezr` only.

## Current boundary

The project is ACTIVE_HEALTHY, the eight migration versions match source history, and all three Edge Functions remain ACTIVE version 1. No hosted configuration, migration or function was changed during this milestone. The existing confirmed teacher and earlier 44-check native HTTP journey do not establish fresh signup, email-code delivery, recovery or two-teacher hosted acceptance.

Management API inspection is blocked because the ignored deployment file has no `SUPABASE_ACCESS_TOKEN`. No second controlled teacher configuration is available. Native app launch succeeded, but the first capture returned `Computer Use app approval timed out`; after fresh window selection, recovery returned `FrameArrived timed out: timed out waiting on channel`. No hands-on account interaction is claimed. The launched process was stopped after this attempt.

## Prepare and inspect

Run commands from `prototype/`. Keep credentials in ignored `.local/` files and enter email codes directly into the native app. Never put passwords, OTPs, tokens, SMTP settings or student data in screenshots, reports or chat.

1. Inspect current project identity, migrations/functions and disposable-data boundaries. Inspect `.local/hosted-native-run.json` and its existing report without deleting or replaying that earlier journey. Use only fictional records in the new run.
2. Privately supply Management API access in `.local/deployment.env`, or inspect Auth settings in the dashboard. Run `pnpm auth:inspect`. Missing access writes a timestamped blocked report; it does not silently reuse a previous pass.
3. Review settings before `pnpm auth:configure`: confirmation required, eight-digit OTP, 600-second expiry, 60-second resend interval, password minimum 8 with uppercase and lowercase ASCII letters, a digit and a symbol, compromised-password screening on supported plans, and confirmation/recovery templates containing `{{ .Token }}`. Each apply flushes a new timestamped private settings backup before PATCH; a failed backup prevents the update. SMTP credentials are excluded from the patch. Verify SMTP sender/recipient restrictions and actual delivery rather than treating a configured hostname as success.
4. Use the existing confirmed teacher plus a new, separately controlled teacher inbox. The old signup helper's saved state belongs to the existing teacher; do not overwrite it or request another signup for that already-confirmed account as fresh-signup evidence.

## Native signup and recovery walkthrough

Launch `tools/run-godot.ps1` without `-Fixture`. Confirm the public configuration points to the designated project. Perform these scenarios through actual Godot controls once capture/input access works:

| Scenario | Required evidence |
| --- | --- |
| Fresh second-teacher signup | No Home access before confirmation; inbox receives an eight-digit code; valid code triggers password sign-in, which creates the correct teacher profile exactly once. |
| Invalid and expired code | Wrong code stays recoverable; a code allowed to expire beyond 600 seconds is rejected; no private workspace opens. |
| Resend and reuse | Resend is unavailable before 60 seconds; a later resend delivers mail; a consumed code cannot verify again. Respect provider limits; do not loop sends. |
| Recovery | Existing teacher receives a recovery code; wrong/expired/consumed codes fail; valid recovery opens password replacement without an ordinary application session. |
| Replacement password | Old password fails, new password signs in, successful reset returns to login, and recovery credentials clear. Record old access-token and refresh-token results separately. Teacher private data must reject a JWT whose Auth session has been revoked. |
| Cancellation and errors | Leaving verification/recovery clears codes, password fields and recovery credentials; late responses cannot reopen a signed-out session; interrupted requests produce recoverable feedback. |
| Desktop reopening | Closing and reopening requires sign-in. Android persistence is a separate gate. |

Use a timestamped scenario record with `passed`, `failed` or `blocked` per scenario and redacted captures. A fixture code, an Auth API response or a headless native harness is not evidence of inbox delivery or mouse/keyboard interaction.

## Two-teacher HTTP run and ledger

After both teachers have verified native onboarding, copy `tools/hosted.env.example` to ignored `.local/hosted.env` and privately fill both identities and the verified public URL/key. Set the existing review confirmations only after the development preflight. Run:

```powershell
pnpm test:hosted --inspect
pnpm test:hosted
```

Inspection is read-only. The runner acquires `.local/hosted-acceptance/active.json` exclusively and creates a unique private run directory. Each request appends and flushes its request ID, action and applicable operation/resource IDs before network I/O. Responses append confirmed/rejected status; transport, JSON and server failures remain uncertain. Request bodies, response bodies, passwords, tokens and credential handoffs never enter this ledger.

A failed/interrupted run retains the active marker, preventing concurrent or fresh runs. Do not delete it to retry. Inspect the request journal and server operation status, roster status/history and the fictional resources privately. Preserve the original IDs when reconciling. A consumed handoff requires a deliberate password reset, not another handoff request. Only after all effects are understood should a maintainer archive the active marker with a private reconciliation note. Automatic write resumption is intentionally unsupported. A completely successful run writes its report, checks for uncertain requests, then releases the marker while preserving its journal.

The suite checks both teachers' own roster access and cross-teacher denial, foreign roster processing/handoff/reset denial, private lesson draft/publication/report/workspace denial, student password setup/enrollment, reset one-time delivery, old-password/access/refresh rejection and replacement temporary-password login. The existing eight-mode and report journey remains included. Forbidden attempts must leave the owner's subsequent actions usable.

Each attempt writes `output/connected-accounts/<timestamp>/hosted.json`, including missing-configuration and ledger blockers. These reports explicitly keep inbox delivery, manual native UI and physical Android acceptance separate. No full connected-account pass is established until the native/email checklist and hosted HTTP run both pass.

## Validation

This milestone's validation passed all 1,085 native desktop assertions, nine public hosted HTTP boundaries and the production build/type check. All 59 local tests passed, including the new ledger, HTTP isolation and Auth backup cases. Native evidence is `output/native-acceptance/2026-11-08T03-07-40-353Z/acceptance.json`; timestamped connected-account blocker/evidence reports are under `output/connected-accounts/`. The build retains its existing large-chunk advisory. These automated results do not change the blocked email/native/second-teacher gates above.

Run `pnpm test`, `pnpm build` and native account regressions after changes. Ledger tests exercise exclusive acquisition, pre-send persistence, lost replies, server failures, duplicate operation IDs and secret exclusion. The connected-account HTTP fixture test exercises real migrations and handlers for the added isolation/handoff/reset scenarios; it does not establish hosted readiness.

Physical Android, deployed portal imports, curriculum approval and classroom readiness remain separate gates.
