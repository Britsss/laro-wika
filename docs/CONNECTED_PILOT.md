# Connected Android pilot

## 7 November 2026 acceptance pass

This section supersedes the historical 29 October delivery boundaries below. Work targets only `wsyzvaukhyclkjtyjezr`. The inactive project was resumed to ACTIVE_HEALTHY; all eight migration versions match source and the three existing Edge Functions are ACTIVE version 1. No migration or function was redeployed.

The previously created controlled Auth account is server-confirmed and its saved credentials work. `Backend.login_teacher` completes the existing server-enforced confirmed-email onboarding. The native hosted HTTP journey passed **44 checks**, exercising one fictional class/student/lesson, first-password change, class confirmation, immutable publication, reading, all eight modes, ungraded practice and the teacher report, including a genuine zero score. It is headless native transport evidence, not manual screen interaction. No confirmation was bypassed, OTP was consumed or email was requested. Two-teacher isolation and recovery remain unverified on the hosted environment.

`tests/hosted_learning.gd` now accepts `--existing-confirmed-teacher` alongside `--hosted-reviewed`, allowing an existing confirmed account without fabricating the local OTP-verification timestamp. The server still enforces confirmation. Its report explicitly keeps OTP, manual UI, second-teacher and device acceptance false. The private operation ledger now includes account operations and remains in `.local/hosted-native-run.json`; repeating the command was verified to refuse execution with that ledger unchanged. Inspect a prior run before any deliberate future journey; never remove the ledger simply to retry uncertain writes.

From the prototype root, for a reviewed development run with private credentials, generated eight-mode content and no unresolved earlier run:

```powershell
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --headless --path apps/student-godot --script res://tests/hosted_learning.gd -- --hosted-reviewed --existing-confirmed-teacher
```

Fresh checks passed: 54 service groups; 554 native accounts; 290 native learning; 172 native eight-game checks; 26 isolated sessions; seven lifecycle/state-cleanup checks; 21 local portal browser assertions; nine public hosted HTTP boundaries; five native HTTPS boundaries; TypeScript/production portal build. Fixtures were restarted between password-mutating native journeys. The 44-check hosted native report is `output/grade6/native-hosted-journey.json`; aggregate evidence is `output/pilot/connected-acceptance-2026-11-07.json`.

Rebuilt artifacts:

- `build/Laro-Wika-Accounts-Debug.apk`: SHA256 `6CD87E6C1B537663CAA723B84E2B2A4FB79A9F73E80C0889D1E934D671F24DDF`, verified v2 signature. Package inspection confirms both Android plugins, public config matching source, two compiled activity scripts and zero fixture/test/private-env entries. This remains a development candidate.
- `build/Teacher-Portal-Pilot.zip`: SHA256 `8C415D808998365CD95B7EE9DCDDA428F68002D0FEF3DDE71B6126993608DB56`, containing both roster templates, `.htaccess` and font licensing, with no private/source entries found. It was not published and the existing site was not changed.

**Pending gates:** Auth settings/SMTP inspection and eight-digit signup/recovery require dashboard or private Management API access plus controlled inboxes. A second controlled teacher is unavailable, so `pnpm test:hosted` has not run. Hosting access is unavailable, so backup/publication and deployed CSV/DOCX imports remain pending. Chrome inspection timed out waiting for app approval; manual hosted native UI was not performed. Physical Android acceptance is deferred at the user's direction. Curriculum approval remains pending. The immediate connected-pilot completion criteria are therefore only partially met; classroom readiness is not claimed.

29 October 2026 · prototype workspace `C:\Laro't Wika\prototype`

30 October extension: [GRADE6_COMPLETION.md](GRADE6_COMPLETION.md) adds eight game types, lifecycle tools and hosted Vault bootstrap. All eight migrations and three functions are deployed; see [HOSTED_DEPLOYMENT.md](HOSTED_DEPLOYMENT.md) for authoritative current evidence. The user is correcting link-only email templates to the required OTP flow. The 29 October delivery boundaries and setup procedure below are historical; full account/browser/device acceptance is still pending.

## Current delivery boundary

The source implements hosted-compatible sessions and a rebuilt teacher roster portal. **Hosted Supabase, InfinityFree publication, SMTP delivery and physical Android acceptance remain pending.** The user confirmed deployment access and a USB device are not available yet. No remote migration, deployment, website replacement, email configuration or real learner import was performed.

The designated target is `wsyzvaukhyclkjtyjezr`; the teacher portal target is `https://larotwika.freedev.app/`. The public native URL is configured, but its publishable key is deliberately empty. An APK named `Laro-Wika-Pilot-Unconfigured-Debug.apk` is diagnostic only. Neither that artifact nor an unconfigured portal package is a connected release.

Scope: existing accounts, enrollment, CSV/DOCX roster imports, native teacher authoring/publication, reading, Pili-salita, badges and reports. Website signup/recovery directs teachers to the native app. Other games, offline learning/sync, media uploads, real classroom operations and store distribution are excluded.

## Session implementation

Android stores a single versioned session envelope through the separate `SecureSession` Godot v2 plugin. Android Keystore protects an AES-GCM key; each write uses a fresh IV, authenticates the package name, and atomically saves ciphertext under `noBackupFilesDir`. Device backups exclude this location. The envelope contains only project URL, account ID, expiry and token pair. Passwords, roster credentials, profiles, lessons and recovery sessions never enter it. As of 13 November, Windows x64 uses an equivalent session-only DPAPI GDExtension; see [Windows build and verification](WINDOWS_SESSIONS.md). Other desktop platforms and fixtures remain memory-only. Failed encryption/save has no plaintext fallback; sign-in remains memory-only for that run.

The gateway refreshes before expiry, on resume when necessary, and once after an authenticated request is rejected as expired. Concurrent refresh callers share one request. The rotated pair is saved together. Temporary failures retain the prior encrypted credentials for retry; invalid sessions clear credentials. Startup requires server profile validation before routing to password change, class confirmation or the workspace. Late callbacks cannot restore a signed-out account. Uncertain application writes retain existing receipt/operation-ID recovery rather than being replayed automatically.

`202610290001_session_security.sql` adds service-only `lw_student_sessions(session_id,student_id,password_version,created_at)`. Password-verified login/password change registers a binding through a locked RPC. Actor authorization, private student-profile reads and `lw_student_ready()` require the binding and current credential version. Password-version changes, non-active status and student logout invalidate bindings. Existing student sessions intentionally require a fresh sign-in after migration; bindings are never backfilled from old JWTs. An old refresh session cannot regain application access by receiving current JWT metadata.

Deploy the migration and updated functions together during a pilot maintenance window. There are no intended live pilot users yet. For an unexpected existing user population, stop and review the environment instead of applying this assumption. Do not roll back by relaxing session checks; repair forward while keeping the unavailable environment closed to acceptance users.

## Hosted setup procedure

1. Authenticate using authorized Supabase access. Verify project ref, availability, ownership, existing records, grants and migration history. If production/real learner data or conflicting `lw_*` objects exist, stop and resolve the environment. Record the non-secret preflight result privately.
2. Use the official Supabase CLI from this checkout. Run `supabase link --project-ref wsyzvaukhyclkjtyjezr`, `supabase migration list`, and `supabase db push --dry-run`. Review the complete diff. Apply with `supabase db push` only after that review.
3. The ordered migrations are account foundation (`202610200001`), entry flows (`202610200002`), learning (`202610200003`), achievements (`202610280001`) and session security (`202610290001`). Do not edit recorded historical migrations or copy legacy Auth identities/data.
4. Copy `supabase/functions/.env.example` to ignored `.local/functions.env`; configure the public key, server secret, stable randomly generated roster secret (at least 32 characters), and `ALLOWED_ORIGINS=https://larotwika.freedev.app`. Store secrets with `supabase secrets set --env-file .local/functions.env`. Never rotate the roster secret while credential handoffs/reset operations are pending.
5. Deploy `account-api`, `student-session` and `learning-api`. Keep `verify_jwt=false` as declared: public student login and publishable-key compatibility require the handlers' explicit authentication. Verify unauthorized calls are rejected and function startup succeeds.
6. In hosted Auth settings, enable teacher email/password signup with confirmation; set minimum password length 12, email OTP length 8, expiry 600 seconds and resend interval 60 seconds. Set the site URL to the HTTPS portal. Apply the confirmation/recovery templates from `supabase/templates/` and configure authenticated SMTP using authorized sender credentials. Never place SMTP credentials in frontend variables. Verify actual inbox delivery and incorrect/expired/resend/reused-code behavior.
7. Register and verify two fictional acceptance teachers through the native app using mailboxes the tester controls. Keep their credentials in ignored local configuration. These teachers must be distinct identities and contain no real student data.
8. Set the verified publishable key in `apps/student-godot/config/public.cfg`. Copy `.env.example` to ignored `.env.local` and set the same public Vite URL/key. Server secrets belong only in private server configuration.

## InfinityFree website replacement

Build locally; InfinityFree serves only static assets while Supabase hosts APIs and Auth. The rebuilt root portal reuses licensed native logo/courtyard/Fredoka assets; font license is bundled under `brand/`. The portal restores the Supabase session in the same browser profile and checks teacher access before loading the roster. Signing out ends the browser session.

Before uploading, privately download the current document root, including hidden files, and record its backup location. Do not place that backup or any hosting credentials in a public folder or source control. Preserve unrelated files until reviewed. Enable valid HTTPS for `larotwika.freedev.app`.

Run `tools/package-pilot-portal.ps1`. It rejects missing/mismatched native/browser configuration and creates `build/Teacher-Portal-Pilot.zip`. Upload its **contents**, including `.htaccess`, into the site's document root. Replace only the reviewed portal files. Do not upload repository source, `.env` files, fixtures, tests, node_modules or server tools. Check the included HTTPS redirect against InfinityFree's actual proxy/SSL configuration and remove any redirect loop before acceptance.

Verify the root page, JavaScript, styles, images, local font, and all three roster templates. The browser bundle contains the CSV and Word templates and generates the fillable PDF on demand. With a controlled teacher, sign in and complete a fictional CSV, fillable PDF, and Word import. Check one-time password retrieval and reset. Test desktop and 320/390-pixel phone layouts. Check the exact origin and Supabase CORS from the deployed website. If publication fails, restore the saved website files and retain the failed build and non-secret diagnostics for investigation.

`tools/package-pilot-portal.ps1 -AllowUnconfigured` creates an explicitly unconfigured review ZIP and does not authorize treating it as a deployed/working portal.

## Acceptance and APK

Local verification on 29 October passed **37 service groups, 554 native account checks, 290 native learning checks, 26 isolated session checks, 10 native HTTP session checks and 21 portal browser assertions**. TypeScript/production portal build and all three Deno entry-point checks passed. Desktop and phone portal captures were inspected. Both secure-session AAR variants compiled; the final diagnostic APK passed signature verification, contains both plugin classes and manifest registrations, and has zero test/fixture ZIP entries. The portal ZIP includes `.htaccess`, brand/font-license assets and both templates. The connected-export guard and hosted runner correctly refuse missing configuration. Headless Godot still reports this Windows host's certificate-store warning; loopback success does not verify hosted TLS or Android networking.

Diagnostic APK SHA256: `8BAA947236056A19328D277C06FC5358C65A50ED286BD3CE749FBDD605542AF7`.

Unconfigured portal ZIP SHA256: `B394BCC4A70F7D4B70E3F32FFF870A718604080EDA5F4993FED06794F4AC52C6`.

Evidence: ignored `output/account-browser/`, `output/account-native/`, `output/learning-native/`, `output/pilot-session-tests.log`, `output/pilot-session-http.log` and `output/pilot/verification.json`. These are local results only.

Local commands:

```powershell
pnpm test
pnpm build
pnpm dlx deno@2.9.6 check --config supabase/functions/deno.json supabase/functions/account-api/index.ts supabase/functions/student-session/index.ts supabase/functions/learning-api/index.ts
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --headless --path apps/student-godot --script res://tests/session_flow.gd
# Start a fresh pnpm fixture for each password-mutating native journey:
.\tools\run-godot.ps1 -Verify
.\tools\run-godot.ps1 -VerifyLearning
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --headless --path apps/student-godot --script res://tests/session_http.gd -- --fixture
# With a fixture plus VITE_FIXTURE_MODE=true pnpm dev running:
pnpm test:browser
```

For hosted HTTP acceptance, copy `tools/hosted.env.example` to ignored `.local/hosted.env`. Fill the public key and two fictional teacher credentials only after completing the preflight; set its explicit confirmation fields. Run `pnpm test:hosted`. It creates uniquely tagged fictional records, tests publication/completion/awards/reporting, concurrent duplicate receipts, isolation, CORS and old-session rejection, and writes a redacted report under `output/pilot/hosted.json`. Failure does not delete records or replay writes automatically; inspect that tagged run before retrying. It does not establish native networking, email or deployed-browser acceptance. The existing browser suite independently covers both CSV and DOCX parsing/imports; repeat both imports through the hosted portal manually.

Connected export uses `tools/export-android.ps1`. It checks public configuration before building. Modern publishable keys require project verification during preflight because their project identity cannot be decoded locally. The export includes local Whisper and the secure-session plugin. `-AllowUnconfigured` produces a separately named diagnostic APK.

On an attached Android device, record the model and OS version. Install the APK and complete the two-client teacher → student → teacher-report journey. Verify force-close/reopen, expiry, background/resume, network loss/restoration, sign-out, different-user login, reset while another session is active, keyboard/safe areas, and local speech with airplane mode enabled. Verify microphone grant, denial, cancellation, and ordinary reading after a speech error. Confirm that private workspace data appears only after restored-account validation. Inspect the package for the secure-session plugin, the Whisper runtime and model, and the exclusion of test scripts and server secrets. Record signature verification and SHA256.

Keep hosted and device results separate from local evidence. A pilot is accepted only after actual email, deployed-browser, hosted-native and physical-device checks pass. Update `docs/STATUS.md` with those results; leave failed or unavailable checks explicitly pending.
