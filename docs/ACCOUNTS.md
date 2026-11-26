# Account milestone: run and connect

13 November 2026: New student accounts and teacher resets now issue exactly
12-character temporary passwords (uppercase/lowercase letters, digits 2–9 and
`!@#$`, with at least one of each category). Look-alike letters `I`, `L`, `O`,
`i`, `l`, `o` are excluded. Personal-password rules remain 12–128 characters.
The shared backend serves Godot individual creation and portal CSV/DOCX imports;
neither client generates passwords. Private one-time handoff and mandatory
first-password change remain required.

The new `20261113035138_shorter_temporary_passwords.sql` migration records a
`temporary_password_format` independently of the session credential version.
Existing students and reset operations retain format 1 and their exact original
39-character HMAC passwords, including interrupted provisioning and unclaimed
handoffs. New accounts and newly initiated resets use format 2. A reset retry
uses the format saved with its original operation. Passwords are never stored
in plaintext; keep `ROSTER_PASSWORD_SECRET` stable.

For a future hosted rollout, pause account provisioning/reset/handoff requests,
apply the migration and deploy the matching account-api function together, then
resume traffic after verification. Do not run old account-api code against new
format-2 records. No hosted migration or deployment is part of this local change.

13 November 2026: [Windows session persistence](WINDOWS_SESSIONS.md) adds
user-scoped DPAPI storage and validated startup restoration for Windows x64
source/editor runs. Fixtures remain memory-only. Build the Windows extension
before running from a fresh checkout; historical milestone boundaries follow.

11 November 2026: [NATIVE_COMPLETION.md](NATIVE_COMPLETION.md) records native individual student creation/reset, student display-name/password editing, standalone games, the ninth hosted migration, updated functions and fresh verification. Historical milestone boundaries below are retained for context.

29 October 2026: [CONNECTED_PILOT.md](CONNECTED_PILOT.md) supersedes the original memory-only Android session behavior and adds the fifth session-security migration. Hosted deployment and device acceptance remain pending; the instructions below also preserve historical milestone context.

Current learning extension: both signed-in Godot designs, lesson authoring/publication, reading/Pili-salita, progress and reports are now implemented locally. See [LEARNING.md](LEARNING.md). Statements below describing learning as a later phase record the original account milestone.

Implemented 20 October 2026 · Android learner app, shared teacher identity, student-account web upload and Supabase account services.

## What this delivery contains

The native Godot app handles role selection, student **username + password** sign-in, mandatory first-password change, private Home/profile, teacher sign-in/signup/email verification/password recovery, student class-code confirmation, class creation, portal handoff and sign-out. The React portal handles owned classes, CSV/DOCX roster review, duplicate checks, resumable account creation, private temporary-password handoff and teacher password reset.

Both clients use one Supabase project and the same teacher Auth identity. The portal is for account uploads first; teacher lessons, game imports, publication, student reading/Pili-salita, confirmed progress and reports are the following phases. The learner Home says which milestone is implemented. The legacy folders and previous HTML proposals are retained as references.

## Local run with fictional accounts

Prerequisites: Node 24+, pnpm 11.25+, Godot **4.7.2 stable**. From the prototype root:

```powershell
pnpm install --frozen-lockfile
pnpm fixture
```

In a second terminal:

```powershell
$env:VITE_FIXTURE_MODE = 'true'
pnpm dev
```

Open `http://127.0.0.1:4180`. In a third terminal run `tools/run-godot.ps1 -Fixture`. The fixture listens only on `127.0.0.1:4181` and uses a disposable in-memory PostgreSQL engine with a test Auth adapter. It runs the real migration and account business logic, but does **not** validate hosted Supabase Auth, gateway settings or physical Android networking. It never loads real learner records or legacy credentials. Stop/restart it to clear all fictional records.

| Fictional role | Account | Password |
| --- | --- | --- |
| Teacher | `teacher@example.test` | `FictionalTeacher!2026` |
| Student | `sample.learner` | `FictionalStudent!2026` |

The source-only fixture flag cannot enable itself in an Android export or production portal build. Never deploy the fixture server. Sessions remain in client memory; closing/reloading requires a fresh sign-in. Durable session restoration is later work.

## Verify and connect the designated Supabase development project

The recorded target is **`wsyzvaukhyclkjtyjezr`**, not the legacy service. Its authenticated identity, contents, grants, quotas and settings still need verification. No remote migration, Edge Function deployment, teacher provisioning or real learner import was performed in this delivery.

1. Authenticate to that project with an authorized Supabase account. Confirm it is disposable development, inspect existing schema/data and record its actual settings in `ENVIRONMENTS.md`. Stop if there is production/learner data or conflicting `lw_*` objects.
2. Install/use the Supabase CLI, link this checkout to that exact project, inspect `supabase migration list` and a dry run before applying the ordered account and entry-flow migrations. The entry-flow extension enables teacher self-signup with email confirmation. Apply both ordered migrations and follow `docs/ENTRY_FLOWS.md` for mail templates, OTP settings and verification before enabling hosted signup.
3. Set server secrets from an **ignored** local environment file using `supabase/functions/.env.example`. `LW_SECRET_KEY` is the server-only Supabase secret key; `LW_PUBLISHABLE_KEY` is public. Generate a cryptographically random `ROSTER_PASSWORD_SECRET` of at least 32 characters. Keep that secret stable while provisioning, resets or any unclaimed password handoff remains pending. `ALLOWED_ORIGINS` is the exact comma-separated portal-origin list.
4. Deploy `account-api` and `student-session`. Their gateway JWT check is disabled because each function explicitly authenticates callers, and student login has to accept unauthenticated credentials. Every administrative action verifies the teacher and class owner; only login is public and rate limited. Do not remove the checks in the handlers.
5. Use the ignored server environment with `CONFIRM_DEVELOPMENT_PROJECT=wsyzvaukhyclkjtyjezr` and run `pnpm bootstrap:teacher` once for a fictional invited teacher. The tool reuses an existing matching Auth identity without resetting its password. It does not migrate an identity from a different Supabase project.
6. Set `.env.local` public values for the portal, and `apps/student-godot/config/public.cfg` public values for Godot. Configure an HTTPS teacher portal URL reachable from an Android device. Server secrets do not belong in Vite variables, Godot configuration, Android packages or Git.
7. Run a designated disposable integration journey: teacher in both clients → owned class → CSV and DOCX accounts → private credentials → native student login → first-password change → teacher reset → old-session/old-password rejection → new-password sign-in. Also test two-teacher isolation and interrupted import retries. Record hosted results separately from local fixture evidence.

The CLI command sequence is `supabase link --project-ref wsyzvaukhyclkjtyjezr`, `supabase migration list`, `supabase db push --dry-run`, then the reviewed migration application and `supabase functions deploy account-api` / `supabase functions deploy student-session`. These are setup instructions, not actions already executed.

## Roster and recovery contract

- Both templates contain exactly `username`, `first_name`, `last_name`. Teachers choose the destination class in the portal. DOCX accepts one table with unmerged cells; free-form lists are rejected. Downloads include fictional examples to replace.
- Up to 100 students / 2 MB per file. DOCX central-directory expansion is capped at 8 MB, and document XML is streamed with a 1 MB limit. Files stay in the browser; only validated rows are posted. No raw upload is stored.
- Display usernames preserve case and trim outer whitespace. Sign-in and global uniqueness ignore case. Use 3–32 ASCII letters, numbers, dots, underscores or hyphens, starting with a letter or number. Names allow Unicode and at most 80 characters per field. Passwords preserve all characters, including whitespace; new passwords must have 12–128 characters.
- Each import carries a client-generated UUID and an immutable roster fingerprint. All usernames reserve in one database transaction before Auth provisioning. A leased worker processes a bounded chunk. Retries resume the same identity if Auth created it before a lost response. Recent imports allow reauthentication recovery. Abandoned reservations remain visible for support rather than being silently reused.
- Temporary passwords are distinct pseudorandom HMAC-derived values tied to account UUID and password version. They are not stored in plaintext. An atomic one-time handoff consumes retrieval even if the network response is lost. In that case, the teacher resets the password; the original plaintext is not returned again.
- Reset retries use a stable UUID. Password changes increment the authoritative credential version; old JWT metadata fails the service and database readiness checks. Updating a password and the Auth session behavior still require hosted integration verification. A failed credential operation locks the account; after its 120-second lease, the teacher can recover with a reset. The reset response is also one-time.
- The server uses Supabase Auth for password hashing/session issuance. Student usernames map privately to synthetic non-deliverable email identities; students do not need email addresses. Server secret keys are restricted to Edge Functions and explicit administration tools.
- Student gameplay added later must require `lw_student_ready()` in its row policies and corresponding server checks. Profile access alone does not authorize learning content before the mandatory password change.

## Android build

`tools/export-android.ps1` exports `build/Laro-Wika-Accounts-Debug.apk` using matching 4.7.2 Android templates, the configured JDK and Android SDK. It is a debug package, not a Play Store release. It explicitly includes only public backend configuration and excludes the native fixture harness. Signing credentials and tool binaries are ignored.

The local debug export succeeded with Android SDK build-tools 35.0.0 and the existing JDK 17 configuration. Godot reported a build-tools fallback for its default target; confirm the final target-SDK/store requirements before release. No device was attached. Soft keyboard, safe areas, HTTPS connection, suspend/resume, phone/tablet performance and device acceptance are outstanding.

## Verification commands

```powershell
pnpm test
pnpm build
# With the fictional fixture and Vite server running:
pnpm test:browser
# Restart the fixture first; this changes its sample learner password:
.\tools\run-godot.ps1 -Verify
# Deno 2.9.6 or compatible:
deno check --config supabase/functions/deno.json supabase/functions/account-api/index.ts supabase/functions/student-session/index.ts
```

Evidence is stored under ignored `output/account-browser`, `output/account-native` and the implementation record. Browser password-handoff captures mask generated passwords. The generated APK is under ignored `build/`. The repository has not been committed, pushed, published or deployed by this delivery.


