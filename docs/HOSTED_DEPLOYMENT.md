# Hosted development deployment — 30 October 2026

11 November 2026: [Native flow delivery](NATIVE_COMPLETION.md) supersedes the migration/function counts below: nine matching migrations, account/learning functions version 2, student-session version 1, a fresh 27-check hosted native screen-controller journey and a 114-check hosted eight-mode/lifecycle continuation. Signup/recovery email delivery and two-teacher hosted acceptance remain pending.

## Current update — 7 November 2026

The designated project was inactive and has now been resumed to ACTIVE_HEALTHY. All eight migration versions match source; all three functions remain ACTIVE version 1. No migration or function redeployment was necessary. Nine public HTTP and five native HTTPS boundary checks pass again.

The original controlled teacher is already email-confirmed on the server and can sign in. Native teacher onboarding and a single-teacher hosted native HTTP journey passed 44 checks through fictional class/student creation, password replacement, enrollment, publication, eight modes and the teacher report. No confirmation bypass, fresh code request or OTP acceptance claim was made. The historical pending-signup description below is no longer the current account state.

Dashboard/Management API access, controlled inbox access for code/recovery checks, a second controlled teacher and hosting credentials are unavailable. Therefore OTP/provider settings, recovery, two-teacher hosted acceptance, hosting backup/publication, deployed imports, manual native UI and Android-device acceptance remain pending. See [current pilot evidence](CONNECTED_PILOT.md#7-november-2026-acceptance-pass) for artifacts, hashes and exact boundaries. The remaining-acceptance list below still applies except that the single-teacher native HTTP eight-mode journey has now passed.

## Completed

- Authenticated Supabase access verified project `wsyzvaukhyclkjtyjezr`, **laro-wika-dev**, active/healthy in Singapore, PostgreSQL 17. Initial preflight found zero Auth users, stored objects, application tables, functions or migration history. No real learner data was imported.
- All eight source migrations are applied and history versions match the source filenames. The migration connector accepted the foundation, then returned `Invalid or expired requestState` repeatedly. The remaining reviewed migrations were applied through transactional SQL with their matching history insert in the same transaction. The newly generated foundation history version was aligned with its source version; no pre-existing history was changed.
- The original seven migrations add accounts, entry flows, learning, badges, session security, eight games and lifecycle tools. CLI 2.122.0 created the eighth migration, `20261030100708_hosted_runtime_bootstrap.sql`.
- Seventeen application tables have RLS enabled. The roster secret is generated once on the database server and stored in managed encrypted Vault. The runtime reader has no anonymous/authenticated execute grant; only `service_role` can use it. Secret values were never returned to chat or written into client configuration.
- `account-api`, `student-session` and `learning-api` are deployed and ACTIVE, version 1. They keep explicit handler authorization and `verify_jwt=false`. The runtime reads built-in modern key dictionaries, with the existing explicit environment overrides and legacy defaults retained for compatibility. It reads the stable roster secret from Vault when no explicit secret is configured. Failed initialization is redacted and retryable.
- The verified modern publishable key is configured in Godot and the portal's ignored environment file. Native ConfigFile comments were changed to semicolons: hash comments had caused Godot to ignore the backend section. Export/package guards now run Godot's actual parser before building.
- Nine hosted HTTP boundary checks passed: missing sessions, nonexistent fictional login, exact portal CORS, rejected origins, preflight, blocked Vault RPC and private drafts/keys. Five Godot desktop HTTPS checks passed against the live functions. These do not establish an authenticated teacher/student journey or Android-device acceptance.
- A connected development APK and configured teacher-portal ZIP are built. Final signatures, hashes and ZIP inspection are recorded under `output/grade6/verification.json` and the hosted evidence files.

## Email test and required dashboard change

One signup request to the user's controlled Gmail inbox returned HTTP 200 with confirmation required. The user confirmed receipt of a **confirmation link without a code**. The Auth identity is pending verification; no application teacher profile or student account has been provisioned yet. The recipient and generated password stay only in ignored local verification files, never in this document.

This confirms delivery to that inbox. It does not establish the SMTP host/provider, delivery to other teachers, the required eight-digit flow or password recovery.

The user chose to update dashboard settings manually. In Authentication → Email Templates, use the existing `supabase/templates/confirmation.html` for Confirm signup and `recovery.html` for Reset password. Both display `{{ .Token }}`. Under the Email provider, require confirmation, use an eight-digit OTP, 600-second expiry, 12-character minimum passwords and a 60-second resend interval. Set Authentication → URL Configuration → Site URL to `https://larotwika.freedev.app/`. Preserve existing Google/SMTP credentials. Request one fresh signup code only after saving those settings.

The connector does not expose Auth configuration changes. `pnpm auth:inspect` and `pnpm auth:configure` provide an optional Management API route using a private access token; the reviewed patch is restricted to the required Auth fields and preserves SMTP credentials. They write only redacted reports and keep any full configuration backup under ignored `.local/`.

Browser automation could inspect Chrome, but stopped at the new-tab navigation because it could not confidently determine the browser URL. No further browser input was issued. No dashboard Auth setting, SMTP credential or website file was changed through the browser.

## Remaining acceptance

1. Save and verify the code-email settings; receive/verify a fresh eight-digit code, then test sign-in and recovery. Do not bypass confirmation to mark the pending teacher verified.
2. Verify custom SMTP/provider configuration and inbox delivery for a second controlled acceptance teacher. Default Supabase mail delivery to project-team addresses alone does not establish classroom signup readiness.
3. Back up the InfinityFree root privately, publish the configured ZIP, verify HTTPS/assets/templates and run both CSV/DOCX imports in the deployed browser. No hosting publication has occurred.
4. Complete `pnpm test:hosted` with two controlled verified teachers, publication, all eight modes, reports, concurrency, isolation, lifecycle and reset/refresh checks. The runner deliberately requires an explicit reviewed-development confirmation.
5. Obtain real teacher approval and exact current curriculum mapping for the eight original Grade 6 drafts. The approved starter library remains empty.
6. Install and accept the APK on a physical Android device, including lifecycle/network/keyboard/speech behavior. No device is available yet.

## Advisor review

The platform's initially exposed `rls_auto_enable()` event-trigger function now has public/anonymous/authenticated execution revoked; the event trigger itself remains intact.

The remaining security-advisor warnings are the three intentional authenticated, read-only RLS predicates (`lw_owns_class`, `lw_student_ready`, `lw_student_session_valid`). They scope decisions to the caller's authenticated identity/session and disclose only booleans. Administrative writers and the Vault reader are service-only. Eight private service tables intentionally have RLS with no client policies and no client grants. [Advisor reference](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).

Performance advisors report eight RLS init-plan warnings, sixteen unindexed foreign-key notices and three unused-index notices. Classroom-load performance has not been accepted. Profile before optimizing; do not relax ownership/session policies to silence notices.

Official deployment references: [function environment variables](https://supabase.com/docs/guides/functions/secrets), [encrypted Vault](https://supabase.com/docs/guides/database/vault), [email templates](https://supabase.com/docs/guides/auth/auth-email-templates).
