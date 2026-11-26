# Account implementation record

13 November 2026 update: Temporary passwords for new accounts and teacher resets
are now exactly 12 characters with upper/lowercase letters, digits and symbols,
excluding ambiguous letters. The format-version migration preserves existing
39-character credentials and pending one-time operations. Shared deterministic
HMAC generation uses a separate format-2 domain and unbiased rejection sampling;
no plaintext passwords or public API shape changes were added. See
[account behavior and rollout order](ACCOUNTS.md).

Local verification: 68 automated tests passed, including migration over legacy
unclaimed handoffs, interrupted Auth creation, unprovisioned rows, and pending /
completed unclaimed resets. Coverage also verifies exact format, deterministic
retry, password rotation, first-password change, session invalidation and public
credential response fields. Portal build and both Edge Function Deno checks
passed. Browser acceptance passed 22 checks with no browser errors or external
requests; private-handoff screenshots mask passwords. Godot native completion
passed 47 checks, including exactly 12 characters for creation and reset.
Evidence: ignored `output/account-browser` and `output/shorter-passwords-native`.
Hosted readiness is not implied.

13 November 2026 update: Windows x64 session persistence is implemented with a
DPAPI GDExtension and the shared refresh/profile-validation startup flow. See
[build instructions, verification and limits](WINDOWS_SESSIONS.md). The original
delivery record below is historical.

20 October 2026 · Asia/Manila

Entry-flow extension: the illustrated landing and auth screens, teacher self-signup/email verification/recovery, and student class-code confirmation are now implemented locally. See [ENTRY_FLOWS.md](ENTRY_FLOWS.md) for current contracts and hosted setup; the original milestone evidence below is historical. Hosted setup remains pending.

The account-first phase is implemented locally. The user confirmed Android phones/tablets, student usernames and passwords, the same teacher identity in Godot and the web portal, CSV **and DOCX** student imports, generated temporary passwords, and phased delivery beginning with accounts. Broader lessons/game imports remain subsequent work.

## Delivered source

- `apps/student-godot`: a new Godot 4.7.2/GDScript project with native account scenes, an isolated HTTP/session gateway, role-specific entry, student first-password change, private Home/profile, teacher access/class creation and portal handoff. Reuses the current logo/courtyard and Fredoka with provenance/license.
- `apps/teacher-web`: React/TypeScript upload workspace with class ownership, CSV/DOCX templates, local parsing and row review, server validation, bounded resumable imports, one-time private password handoff and password reset. Reset uses a native browser dialog with focus isolation; mobile layouts have no page overflow at 320/390 pixels.
- `supabase`: uniquely ordered successor migration, row-level policies and service-only operations, public student login, authenticated account API and Deno-checked adapters. Privileged Auth uses the official pinned Supabase SDK; session authorization reads metadata from the authenticated bearer JWT rather than newer user metadata.
- `tests` / `tools`: real SQL installation/policy checks using disposable PGlite, production Auth adapter contract check, isolated browser journeys, native source-only capture harness, fictional loopback backend, template generation, explicit teacher bootstrap and launch/export helpers.
- `docs/ACCOUNTS.md`: runnable local instructions, hosted setup steps, service contracts, recovery behavior and remaining limits.

## Evidence and boundaries

Local checks cover clean migration installation; ownership/grant boundaries; duplicate and case-insensitive usernames; immutable operation IDs; bounded worker leases; recovery after Auth creation but before receipt; password changes; old-token versions; teacher resets; one-time handoff; login rate limits; request/origin/body handling; DOCX/CSV review and imports; browser private-state cleanup; and the native account path. **16 account-service test groups, 21 browser assertions and 38 native assertions (including capture checks) passed.** TypeScript, the production portal build, both Deno entry points and Git whitespace checks passed. The production dependency audit reported zero advisories. Exact artifact hashes are recorded in ignored `output/account-verification.json`.

The native harness renders real Godot/OpenGL frames at 720×1280 and 480×854, plus a 1200×800 tablet sample. Selected runtime captures were inspected. The browser harness uses a fresh headless Chrome process, not the user's browser profile; ordinary Work browser automation remains disabled. Password-handoff images mask generated credentials. The Deno check validates both deployable entry points and the pinned SDK dependency graph.

The Android debug export is signed and locally verified by Godot/apksigner. It includes public configuration and excludes the fixture harness. Its default configuration has no backend URL or key. The exported app cannot enable the source fixture switch. It is an account milestone package, not a connected classroom release.

**Hosted Supabase remains unconfigured and unverified.** No credentials were available in this chat, and no authenticated dashboard session was accessible. No remote schema, function, account, record or hosting change was performed. The recorded development project still needs identity/data-isolation verification, setup and a disposable authenticated integration run. A successful SQL fixture is not hosted Auth/gateway evidence.

No Android device was attached. The debug export used the existing JDK 17 and Android SDK, with a reported build-tools 35 fallback. Physical keyboard/safe-area/lifecycle/networking checks, release signing, store acceptance, native accessibility, educational content review and learner usability remain unverified. Secure durable session restoration, reading/Pili-salita, publication/results/reports and the remaining game modes are later delivery items.

The existing successor working tree contained uncommitted planning/prototype changes at the start. Those changes and all historical prototypes were preserved. No legacy source was edited, no Git commit/push or deployment occurred, and no automation was changed.

**Next action:** verify and connect the designated disposable Supabase development project, then run the complete fictional teacher-import → native student-sign-in/password-change → teacher-reset integration journey.

