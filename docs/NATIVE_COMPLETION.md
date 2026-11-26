# Native teacher and student flows — 11 November 2026

The native Godot app now creates individual student accounts, resets student passwords, edits student display names/passwords, and creates/publishes standalone games. Existing teacher signup/login/recovery, student login/onboarding, class lifecycle, linked lessons/games and reports remain in use. Student accounts are teacher-created; bulk CSV/DOCX provisioning remains available in the web companion.

## Using the native flows

- Teacher: **Klase → Magdagdag ng mag-aaral → review → create → private password handoff**. Roster username and first/last names use the same validation and provisioning service as imports.
- **Ipagpatuloy ang account request** loads server-side batch history after an interrupted session. Pending requests retain their operation ID. A consumed/lost credential response requires a new password reset, never a second disclosure.
- Teacher: **Klase → student password reset**, or deactivate/reactivate the student. Interrupted password operations remain visible for recovery; the server enforces its lease.
- Teacher: **Aralin → Mga laro → choose a mode → author → save → review → publish**. Each standalone publication has one game and no reading prerequisite. Lessons can still include up to eight linked modes.
- Student: sign in with teacher-issued credentials, change the temporary password, and confirm the class code. Published standalone games appear under **Laro**; linked games retain their reading prerequisite.
- Student: **Ako → display name / change password**. Roster names, username, class and account status remain teacher-controlled. The display name defaults to the roster full name for existing accounts.

Credentials/password controls clear when leaving their screen or signing out; temporary-credential and password screens also clear on application pause. Passwords are never written to profile receipts, test journals, reports or screenshots.

## Service and database compatibility

- Additive migration `20261111031357_native_accounts_standalone_games.sql` adds nullable `lw_students.display_name`, a service-only transactional `lw_update_student_profile` RPC, and standalone-aware learning/activity writers. Historical migrations, records and receipts are preserved.
- `account-api` accepts `update_student_profile` with `display_name` and `operation_id`; the authenticated student is authoritative. Names are trimmed, nonempty and at most 120 characters. The operation receipt stores only the normalized name; retries cannot change its payload.
- Learning content accepts optional `kind: "lesson" | "game"`; absence means `lesson`. Games require schema version 2, exactly one activity, and empty pages/glossary/legacy questions. Both service validation and SQL writers enforce the structural distinction.
- Existing publication IDs, private activity keys, immutable snapshots, attempt records, operation receipts and server scoring are reused. Standalone completion creates no reading record and does not advance historical reading/Pili-salita lesson badges. Report completion filters use activity completion for standalone games, including ungraded practice.
- The migration is applied to development project `wsyzvaukhyclkjtyjezr`. Source and hosted migration versions match. `account-api` and `learning-api` are ACTIVE version 2; `student-session` remains version 1. Each function authenticates callers explicitly.

## Fresh verification

| Check | Result |
| --- | --- |
| SQL-backed service tests | 62 passed |
| Native account screens and entry flows | 554 checks passed |
| Native linked learning | 290 checks passed |
| Native eight-game runtime | 179 checks passed |
| Native completion/recovery journey | 44 checks passed, including narrow/tablet layouts and lost provisioning/profile/reset replies |
| Native session restoration | 26 checks passed |
| Native lifecycle/state cleanup | 7 checks passed |
| Isolated portal browser regression | 21 assertions passed |
| TypeScript / production portal build | Passed |
| Deno checks, all three deployed entrypoints | Passed |
| Hosted native screen-controller journey | 27 checks passed |
| Hosted extended learning and lifecycle journey | 114 checks passed |

The hosted journey uses the existing server-confirmed controlled teacher and new fictional class/student/game records. It covers native provisioning, private handoff, first-password replacement, enrollment, display-name editing, voluntary password change, standalone publication/play and teacher reset. This is automated native screen-controller/HTTPS evidence, not manual interaction or physical Android evidence. The old hosted ledger and its completed 44-check report were inspected and preserved. The new journal lives under ignored `.local/native-completion-hosted/`; rerunning refuses to overwrite it.

The separate extended hosted journey continues only on that verified fictional class/student and uses its own exclusive `.local/native-completion-extended/` journal. It publishes and completes all eight modes both within a reading lesson and as standalone games, checks completed reports and genuine zero scores, verifies that standalone games create no reading records or lesson badge credit, and exercises rename, student deactivation/reactivation, archive/restore, revoked-token rejection and retained archived reports. All 114 checks passed; the fictional class name and active state were restored. Its report is `output/native-completion-hosted-extended.json`.

Local screenshots under ignored `output/native-completion/` were inspected at phone widths; forms were checked at 320×854, 390×844 and 1200×800. No temporary password screen is captured. Local/hosted reports remain separate under `output/native-completion-*.json`. The native desktop runner now includes this suite with a fresh fixture.

Reproduce the new local journey from `prototype/` with a fictional fixture running:

```powershell
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --script res://tests/native_completion.gd -- --fixture
```

## Acceptance boundaries

Fresh `pnpm auth:inspect` remains blocked by unavailable private Management API access. Fresh `pnpm test:hosted` preflight remains blocked by unavailable second-teacher acceptance configuration. Neither failure was bypassed. Actual signup-code and recovery-code delivery, fresh teacher signup/recovery against hosted Auth, and two-teacher hosted acceptance remain pending. These flows pass locally against the fictional Auth adapter.

The development APK is version **0.7.0-native-flows**, package `com.larowika.successor.dev`; signature and package checks are recorded under ignored `output/native-completion-verification.json`. Public project configuration and both Android plugins are included; private configuration and test harnesses are excluded. Physical Android acceptance, curriculum approval, and store distribution remain separate. No portal hosting change was made.

Final artifact: `build/Laro-Wika-Accounts-Debug.apk`, SHA256 `81BF57011AFB355B79BE2768F440DBDE5B9997EA73A3679393D2B13EEDAA2315`, verified APK v2 signature. `tools/inspect-native-apk.ts` checks the package metadata, compiled account/game screens, plugins, public configuration and excluded entries using fresh signature/metadata outputs.
