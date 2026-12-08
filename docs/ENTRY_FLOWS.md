# Native entry designs and account flows

## Account-entry security

Teacher signup gives the same inbox guidance for fresh and registered addresses. Signup confirmation uses a signup code and then makes one password sign-in attempt. The submitted password stays in memory only while the verification step is active. Recovery codes use a separate verification type and their sessions cannot read teacher data or onboard a teacher. Teacher workspace requests and direct database reads require a verified password sign-in with a live Auth session.

New passwords in Godot and through the student service need at least 8 Unicode code points and can use up to 72 UTF-8 bytes. Include an uppercase letter (A–Z), a lowercase letter (a–z), a digit (0–9), and an ASCII punctuation mark. Spaces, ñ, and emoji may also appear. Local and hosted teacher Auth configuration use the matching Supabase preset. Existing passwords and issued temporary credentials still work at sign-in. Student password screening checks a padded hash prefix against Pwned Passwords before changing the credential. An unavailable screening service leaves the current password in place.

Deploy the teacher-session migration and updated account and learning functions with the updated native client. Older clients may need to return to password sign-in after confirming their email. Use the development Auth inspection before changing settings. On a plan that supports compromised-password checks, apply with `pnpm auth:configure --compromised-passwords` and verify the flag. Record unsupported or unverified provider coverage separately. Keep confirmations enabled with eight-digit codes, a ten-minute expiry and a 60-second resend delay. Verify real delivery, recovery and the behavior of old access and refresh tokens with controlled inboxes.

Student login retains the per-username limit. Enable `LW_TRUST_CLOUDFLARE_CLIENT_IP=true` only after confirming the deployed gateway supplies and controls `CF-Connecting-IP`. The optional IP limit has no trust in caller-supplied forwarding headers.

The entries below document earlier releases and their validation.

## Account-entry scene gallery

On a fresh checkout, open `apps/student-godot` in the Godot editor to import its assets. Run `pnpm gallery:account-entry` from the repository root and open [the generated gallery](../output/scene-gallery/index.html). You can also use the [gallery opener](../tools/scene-gallery/viewer/index.html) to find the generated files. The gallery opens directly from disk and includes a [coverage manifest](../output/scene-gallery/coverage.json). The runner uses bundled Godot 4.7.2 by default. Set `LW_GALLERY_GODOT` to use another compatible executable. Run it in a desktop session so Godot can render the screenshots.

The case catalog in `tools/scene-gallery/account-entry.mjs` records the action sequence, expected native screen, and any extra captures for each entry. Every scene is rendered at 390 × 844, 720 × 1280, and 1200 × 800. The Godot harness renders the original scene against a disposable loopback fixture and checks the saved WebP dimensions before the gallery is updated. Its simulated service responses and keyboard insets are labeled in the gallery. Hosted email delivery and physical keyboard behavior require separate verification.

## Reject registered-email signup — 12 November 2026

The earlier neutral-message fix did not reject an existing-email signup. The native Auth adapter now maps a raw or wrapped signup user with an explicitly empty `identities` array to `user_already_exists`, and preserves explicit provider errors. Supabase's signup implementation uses that shape for an obfuscated existing user; absent identity information is not treated as proof of registration. No privileged lookup endpoint or secret client key was added.

When signup returns `user_already_exists` or `email_exists`, the controller clears password fields, returns to the email step, focuses an inline **May account na sa email na ito** error, and offers sign-in/recovery shortcuts. The same rejected email cannot advance again within that signup attempt, including case/whitespace changes; entering another email allows a new attempt. A new signup flow rechecks with Auth. Existing unconfirmed email identities can still complete verification. Password recovery opens without sending automatically, preserving the address.

Validation passed: 63 service tests, 1,003 teacher UI checks including registered-email errors at all six sizes, and 561 native account checks. The native journey covers duplicate rejection, no OTP/session, repeated attempts with case/whitespace changes, sign-in/recovery navigation, original-password preservation, and fresh signup verification. Evidence is under ignored `output/registered-email-regression/` and `output/teacher-polish/`. The old workspace debug process was stopped and the current bundled Godot 4.7.2 app relaunched outside the sandbox; the new process starts without the sandbox's certificate-store/log-access errors. No server configuration changed, and actual inbox delivery is not established by these tests.

## Accepted signup without email — 12 November 2026

Signup verification no longer states that a code was sent. Its conditional guidance explains when confirmation is needed, and the screen offers **Mag-sign in** and **Nakalimutan ang password?** for existing accounts. Both shortcuts preserve the email and clear entered credentials/codes. The recovery shortcut opens the email form without sending automatically and does not inherit the signup retry timer; server mail limits remain authoritative. The countdown now says when another request can be attempted, rather than implying successful delivery.

No account-existence lookup or confirmation bypass was added. Hosted Auth intentionally returns success without sending signup confirmation for an already confirmed account; this response cannot establish inbox delivery. The fictional Auth adapter now reproduces that no-op for confirmed signup/resend and unknown-address resend. Regression checks cover no generated signup code, unchanged original password, failed code verification, and continued recovery availability.

Validation passed: 63 service tests, 903 rendered teacher UI checks, and 558 fictional native account checks. The native journey verifies duplicate signup cannot authenticate with a code and that the original password still signs in through the new shortcut. Updated captures are under ignored `output/teacher-polish/`; account evidence is under `output/existing-account-regression/`. No hosted account or mail-provider configuration changed in this fix, and inbox delivery remains a separate acceptance check.

## OTP layout and delivery diagnosis — 12 November 2026

Hosted follow-up: after the user configured Gmail SMTP, authenticated dashboard inspection confirmed custom SMTP enabled with `smtp.gmail.com:587`. Signup and recovery templates were still link-only defaults; both were replaced with the repository's Filipino `{{ .Token }}` templates and saved successfully. Email confirmation is enabled and OTP length is eight digits. Expiration was changed from 3600 to 600 seconds, saved, and verified by reopening the provider panel. This supersedes the earlier settings-access blocker for these dashboard-inspected fields; Management API access remains unavailable. SMTP authentication and actual inbox delivery still require a fresh app resend and receipt/verification test. No test mail was sent by this follow-up.

The dashboard also showed a six-character hosted minimum password length. The initial attempt to save twelve was rejected by automatic approval review as outside OTP-delivery scope and cancelled. After the user explicitly approved this change, the hosted minimum was saved as twelve characters and verified by reopening the provider panel. Evidence is in ignored `output/hosted-password-minimum-12.jpg`.

The verification email actions now use a wrapping flow container. The email-change link opts out of the shared readability helper's button wrapping so its text retains a usable minimum width; narrow screens place it below the prompt. The code field follows a fixed 16-unit group gap. Link underlines measure the actual readable font size. Existing artwork, readable font floors, eight-digit paste/keyboard behavior and resend timing remain intact.

Teacher OTP screens now translate recipient restrictions, rate limits, mail-service errors, uncertain connections and invalid/expired codes into actionable Filipino messages without changing the underlying error codes. Failed signup/recovery/resend requests retain the current step; failed resends retain the entered code and do not start a new cooldown.

Validation: 62 service regression tests passed; the rendered teacher matrix passed 872 checks across all six existing sizes, including 480×854, long-email verification screens, repeated readability updates, narrow stacking, failed-send states and a verification keyboard inset. The fictional native account journey passed 554 checks, including signup, wrong-code rejection, verification and password recovery. Captures and reports are under ignored `output/teacher-polish/` and `output/otp-account-regression/`.

Hosted delivery remains **blocked, not verified**. Fresh `pnpm auth:inspect` could not inspect settings because private Management API access is unavailable. Connector Auth-log aggregates did not identify a signup/resend/recovery failure or establish delivery. Dashboard fallback was stopped by Computer Use because it could not determine the browser URL reliably. The local Godot runtime also reports failure reading the Windows root certificate store; this does not establish the cause of the reported missing email, but HTTPS must be checked during hosted acceptance. No remote Auth/SMTP configuration was changed and no hosted test email was requested.

To resume, privately configure Management API access in ignored `.local/deployment.env`, then run `pnpm auth:inspect`. Inspect confirmation, OTP templates/length/expiry, SMTP provider and sender verification before changing settings. If SMTP is absent, choose a provider and verified sender before configuration. Record API acceptance, provider delivery, controlled inbox receipt and successful signup/recovery verification separately; all four remain unverified for this incident. Preserve the earlier confirmed teacher's saved verification state.

Implemented locally on 20 October 2026. Open `apps/student-godot/project.godot` with Godot 4.7.2, or run `tools/run-godot.ps1` from this workspace. The entry screens reuse the landing, student-auth and teacher-auth artwork under the parent workspace’s `design/`, with native controls, a shared theme and illustrated headers above scrolling forms. Home/dashboard content remains the existing account milestone.

## Run and review locally

Start `pnpm fixture`, then `tools/run-godot.ps1 -Fixture`. Student: `sample.learner` / `FictionalStudent!2026`; teacher: `teacher@example.test` / `FictionalTeacher!2026`. The student changes their temporary password, looks up **BUKAS6**, confirms the class, and reaches Home. Existing confirmed students skip code entry. Restart the fixture before repeating the complete journey.

Teacher signup accepts name/email, password/confirmation, then an eight-digit email code. Password recovery accepts email, a reset code, and a new password. In the **source-only fictional fixture**, both email flows use **12345678**; nothing is emailed. Codes expire after ten minutes, are consumed once, and have a 60-second resend interval. These fixed codes do not exist in the hosted adapter or exported APK.

Run `tools/run-godot.ps1 -Verify` against a fresh fixture for native assertions and captures. The harness includes teacher signup/recovery, returning and first-time student routes, cancellation, masked fields, and a screen matrix at 320×854, 390×844, 480×854, 720×1280, 320×500 and 1200×800. Captures and `report.json` go to the configured `LW_QA_OUTPUT` directory (the helper defaults to `output/account-native`).

## Account contracts

- `onboard_teacher {display_name}`: requires a verified Supabase user with a nonsynthetic email, rejects student identities, and idempotently creates the teacher profile. Signup metadata never authorizes a role. Login also reconciles interrupted onboarding. An inactive existing teacher remains inactive.
- `me`: student profile includes `enrollment_confirmed`; `class` is null until enrollment is confirmed. Pending students can change passwords and complete enrollment, but fail `lw_student_ready()`.
- `lookup_class {code}` and `join_class {code}`: authenticated student actions after password setup, limited to 30 attempts per 15-minute window. Codes normalize whitespace/case and contain six ASCII letters/numbers. Lookup reveals only an active class owned by the immutable issuing teacher. Join locks the student row, confirms the class/teacher are active, and atomically confirms enrollment. Repeating the same join succeeds; switching after enrollment fails.
- `classes`: owned active classes include `code`. Teacher Home and the upload companion show this code. Student lists include enrollment status.

The successor migration backfills existing students as confirmed and assigns their issuing teacher. New imports are pending; the selected upload class is their intended class, and students may explicitly join another active class belonging to the same issuing teacher. There is no student self-signup or cross-teacher transfer. Original import, credential-handoff, password-version and reset contracts remain in force.

Both new teacher passwords and student replacement passwords use 12–128 characters. Passwords are never trimmed. Sessions, recovery tokens, entered credentials and drafts remain in memory. Submitted/abandoned password edits and codes clear; nonsecret drafts survive back navigation within a flow and clear on sign-out. Pending callbacks cannot restore a session after exit. Recovery tokens are isolated from ordinary application tokens until reset, then discarded after a global logout request.

## Hosted setup still required

No hosted migration, deployment, account creation or email delivery was performed. Before changing the designated development project **wsyzvaukhyclkjtyjezr**, verify its identity/data isolation as described in `ACCOUNTS.md`, inspect migration history, and review a dry run. Apply both migrations in order and redeploy the two account Edge Functions.

Teacher self-signup replaces the previous invite-only policy. Configure email signup with confirmation required, eight-digit OTPs, ten-minute expiry, 60-second mail frequency, and minimum password length 12. Local settings are in `supabase/config.toml`; confirmation/recovery templates are under `supabase/templates/`. Configure authorized SMTP delivery and provider rate limits for the intended teacher addresses. Hosted defaults alone do not establish deliverability. Never enable email auto-confirm for this flow.

Use only public URL/key configuration in Godot and the web companion. Keep server secrets on the server. Verify actual signup, wrong/expired/resend codes, recovery, old-session behavior, idempotent onboarding, import → password setup → code lookup/confirmation, two-teacher isolation, and uncertain join reconciliation against disposable hosted accounts. Record those results separately from the fictional adapter tests.

The signed Android debug package remains `build/Laro-Wika-Accounts-Debug.apk` (version 0.2.0-entry-flows). It excludes native tests and cannot enable source fixtures. Physical Android keyboard, safe-area, lifecycle, network and accessibility checks remain required; no device acceptance or hosted readiness is implied.

## Verification recorded for this extension

- 20 service test groups passed, including migration backfill, code-collision retries, ownership, atomic/repeated joins and email-flow fixture contracts.
- 184 native assertions passed with 93 captures. Selected landing, teacher login, student code/password, tablet and short-screen captures were visually inspected. Fixed-header scrolling, final-action reachability, 44px targets and pending-login cancellation are asserted.
- 21 teacher-companion browser assertions passed with zero page errors or external requests. TypeScript and the Vite production build passed.
- Deno **2.9.6** checked both deployable Edge Functions successfully. The older milestone's documented 2.9.7 was unavailable from the package registry during this pass.
- Godot exported, signed and verified the updated Android debug APK. Its archive excludes native tests and fixture-server files. Godot again used the existing build-tools 35 fallback. No physical device was used.

Machine-readable local evidence is in ignored `output/entry-verification.json`; native evidence is in `output/entry-native/`, browser evidence in `output/account-browser/`. The full native verification changes the fictional student's password and joins its class; restart the fixture before repeating it. The repository has no Git metadata at this workspace root, so no commit, push or Git diff check was performed.

## Student UI polish · 24 October 2026

Student login, contextual help, password setup, class-code entry and class confirmation now follow the student-auth proposal's composition, copy, cream paper, purple controls and existing artwork. The native temporary-password field and 12–128 character policy remain authoritative. Password eyes sit inside the fields; login help precedes Pumasok; help topics expand independently; class confirmation uses a wrapping lavender summary card. Field errors appear beside their inputs, while connection/loading messages use a separate banner. The illustrated header stays fixed above scrolling forms.

Student styling is scoped to entry screens in `Main.gd` and `EntryFrame.gd`. Landing, teacher entry, Home, backend contracts and proposal sources are preserved. Source-only fixture notices remain visible when fixture mode is explicitly enabled.

Verification: **532 native account assertions passed**, including the fictional sign-in → password change → lookup → explicit join → returning sign-in journey, session expiry, cancellation and the expanded student layout matrix. A separate backend-free visual run passed **480 assertions**. All five student screens were visually inspected at 320×500, 320×854, 390×844, 480×854, 720×1280 and 1200×800; scrolling captures confirm final-action reachability. Selected landing and teacher captures were inspected for regressions. Reports and captures are in ignored `output/student-polish/` and `output/student-polish-clean/`.

To regenerate clean visual evidence without connecting to a backend:

```powershell
$env:LW_QA_OUTPUT = Join-Path (Get-Location) 'output/student-polish-clean'
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --script res://tests/account_flow.gd -- --student-visuals
```

For the full regression journey, start a fresh `pnpm fixture` and run the same command with `--fixture` instead of `--student-visuals`, selecting a separate output directory. The fixture journey changes its fictional student's password and enrollment. Physical Android keyboard/safe-area checks and hosted verification remain outstanding. No APK was rebuilt or deployment performed in this polish pass.

### Interaction follow-up · 24 October 2026

Student entry now submits on Enter from every login/password input, trims usernames on blur/submission without changing case, validates all required fields together and focuses the first invalid field. Errors and service banners scroll into view after layout. Class codes normalize whitespace/case and validate six ASCII letters/numbers before lookup, following the current service alphabet rather than the older prototype's narrower alphabet. Editing a code clears its previous class preview.

Primary actions show `Sandali lang…` during requests and restore their labels on retry; fields, eyes and in-form actions lock while the header exit remains available. Setup headers say `Lumabas`. Actions depress with flattened shadows, Back has downward press feedback with stationary hover, and help panels show expandable disclosure indicators. Existing password-clearing, session cancellation, explicit joining and authoritative profile reconciliation remain in force.

Latest verification supersedes the preceding polish counts: **554 native account checks** and **502 backend-free visual/behavior checks passed**. Added checks cover actual Enter/Space events, help expansion/collapse, first-invalid focus, normalization, local code rejection, loading-label restoration and held/released action feedback. Evidence is in ignored `output/student-behavior/` and `output/student-behavior-clean/`. Physical Android and hosted verification remain outstanding.


## Teacher UI polish — 24 October 2026

The native teacher login, signup details, password creation and verification screens now follow the teacher-auth proposal's artwork, cream/green palette, Fredoka typography, control hierarchy, field guidance and progress indicators. The centered teacher surface is at most 414 × 800 design pixels, with a 220-pixel illustrated header. Narrow screens use available width; short screens and the keyboard reduce the scrolling form pane. Teacher dimensions cancel the existing Godot canvas scale so controls remain at least 44 physical pixels. Student and landing layouts retain their existing canvas behavior.

Account contracts remain unchanged: passwords use 12–128 characters, email codes use eight digits, resend uses 60 seconds, and existing navigation/credential clearing remains in force. Password recovery uses the shared teacher controls. Backend adapters and hosted configuration are unchanged.

Run the backend-independent visual/interaction matrix with:

```powershell
& ./.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe --path apps/student-godot --script res://tests/teacher_polish.gd
```

The matrix passed 720 assertions/capture checks across 320×854, 390×844, 480×854, 720×1280, 320×500 and 1200×800. It covers frame bounds/centering, fixed header, 44px controls, horizontal containment, navigation scroll reset, reachable actions, long names/emails, independent password eyes/selection, inline errors, pending feedback, resend timing and a simulated keyboard inset. Native captures were visually inspected for all four screens at all six sizes, with additional short-screen/error/keyboard samples. Evidence is in ignored `output/teacher-polish/`.

The full fictional account regression also passed 554 assertions/capture checks, including student/landing regressions, teacher signup/verification, recovery and stale-login cancellation. Its captures are in ignored `output/teacher-account-regression/`. These are desktop Godot/fixture checks, not physical Android keyboard/safe-area acceptance or hosted Supabase readiness. The test host reports existing certificate-store and user-log-path warnings; the local checks still complete successfully.


### Teacher interaction follow-up — 24 October 2026

Teacher entry now submits with Enter from every form field and remains editable after validation errors. Login/details/password validation marks all relevant fields, focuses the first error and clears each field's feedback as it is corrected. Email checks reject malformed addresses locally and trim only outer whitespace; passwords retain their characters. Verification entry normalizes pasted spaces, hyphens, tabs and line breaks.

Signup and back controls lift for keyboard focus and depress while held, with stationary hover. Primary actions depress with a flatter shadow. The optional Godot project setting `accessibility/reduced_motion` disables those offsets while keeping shadow feedback. Mouse-operated password eyes preserve the value, selection and editing focus; Tab/Space activation retains normal keyboard focus behavior. Existing account routing, resend timing, request cancellation and credential clearing remain unchanged.

Latest verification: **741 teacher UI/interaction checks** and **554 native account regression checks** passed. The teacher suite now sends actual Enter, Tab, Space and pointer events to verify submission/retry, focus, held/released states, password selection and reduced-motion feedback. Evidence remains under `output/teacher-polish/` and `output/teacher-account-regression/`. Physical Android behavior is still unverified.
