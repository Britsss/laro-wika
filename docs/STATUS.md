# Current status

Prototype workspace: `C:\Laro't Wika\prototype`.

13 November 2026: **Windows x64 login persistence fixed locally**. A DPAPI
GDExtension now securely saves the token pair and restores teacher/student
accounts through refresh and authoritative profile validation. Debug/release
DLLs were built; 80 checks across fresh Godot processes, 26 isolated session
checks, 10 native HTTP-session checks, five service-session tests and 561
rendered account assertions passed. The release DLL passed a separate DPAPI
smoke test; TypeScript and the portal production build passed. The rendered
account harness also emitted three `get_tree()` teardown diagnostics in the
unchanged teacher workspace code. Fixtures remain memory-only; no hosted
configuration or database change was made. See [Windows sessions](WINDOWS_SESSIONS.md).

13 November 2026: **student offline downloads and sync implemented**. Android now has an encrypted, account-partitioned content/progress store, verified automatic downloads, offline workspace restoration, durable learning requests and receipt recovery, deferred grading and offline Time Attack practice. The new offline journey passes 107 checks; 66 service groups, the portal build, Deno and 26 session checks pass. Development `learning-api` is ACTIVE version 3; 11 public hosted boundaries pass. Authenticated hosted acceptance is blocked by rejected saved teacher credentials; rendered desktop regression acceptance failed/timed out and no Android device is attached. Account acceptance remains the priority and classroom readiness is not claimed. See [offline implementation, verification and remaining gates](OFFLINE_LEARNING.md).

11 November 2026: **panelist presentation improvements implemented locally**:
shared semantic scoring feedback and Filipino result wording, screen-scaled
readable typography in both clients, clearer game selections/progress, and v5
effects plus optional music with persistent device controls. Capture, mute,
background, sign-out and receipt-replay behavior are covered by native checks.
The two legacy whitespace/account-process items remain on hold. No backend,
score contract, hosted deployment or APK change was made.

8 November 2026: **connected-account acceptance tooling added**: the two-teacher HTTP runner now uses an exclusive, durable private request ledger, retains uncertain runs without replay, expands cross-teacher isolation and student-reset checks, and writes timestamped pass/fail/blocked reports. Auth updates now preserve a fresh private settings backup before each PATCH and audit reports expose the resend interval. Current hosted inspection confirms ACTIVE_HEALTHY, eight matching migrations and three ACTIVE version-1 functions; no hosted settings/deployment changed. Management API Auth inspection, fresh-inbox signup/recovery and the two-teacher hosted journey remain blocked by missing private access/configuration. Native capture again failed (app-approval timeout, then frame timeout), so no hands-on result is claimed. See [connected account acceptance and prerequisites](CONNECTED_ACCOUNT_ACCEPTANCE.md).

8 November 2026: **desktop automated native acceptance passed 1,085 checks**: 554 accounts, 290 learning, 179 eight-game/report-detail, 26 isolated sessions, 10 HTTP sessions, seven private-state cleanup and 19 motion checks. `pnpm test:native-desktop` now runs these with fresh fictional fixtures and timestamped evidence. TypeScript and the production portal build passed. Representative native captures were inspected at 320×500, 390×844, 480×854, 720×1280 and 1200×800; no blocking product defect was demonstrated. No product behavior, API, migration or hosted configuration changed. The earlier intermediate report-detail assertion failure selected the seeded student rather than the generated student; the corrected check passes.

**Hands-on desktop acceptance remains blocked by capture tooling:** the launched Godot window was discovered, but initial capture and fresh-window/activation recovery timed out. No mouse/keyboard journey is claimed. See [desktop acceptance results and manual walkthrough](NATIVE_DESKTOP_ACCEPTANCE.md). The successful run is `output/native-acceptance/2026-11-07T23-49-45-502Z/acceptance.json`; the redacted review record and manual blockers are `output/native-acceptance/review-2026-11-08.json`. Hosted email/two-teacher, deployed portal, physical Android and curriculum gates remain pending.

7 November 2026: the inactive designated development project was resumed and is healthy. All eight migrations match source history; all three deployed functions remain ACTIVE version 1, so no redeployment was needed. The existing controlled teacher is already server-confirmed and can sign in; native onboarding and a **single-teacher hosted native HTTP journey passed 44 checks**, including fictional student provisioning, password replacement, enrollment, publication, all eight modes and the teacher report. This does **not** verify eight-digit email codes, recovery, a second teacher, manual native UI or physical Android. No email confirmation was bypassed and no fresh email was requested.

Fresh local results: 54 service groups, 554 native account checks, 290 learning checks, 172 eight-game checks, 26 isolated session checks, seven lifecycle/state-cleanup checks and 21 portal browser assertions passed. Nine public hosted HTTP and five native HTTPS boundary checks passed. The configured APK was rebuilt and its v2 signature verified; inspection found both plugins, matching public configuration, two compiled activity scripts and zero fixture/test entries. The configured portal ZIP was rebuilt and inspected, but not uploaded. See [current pilot evidence and limits](CONNECTED_PILOT.md#7-november-2026-acceptance-pass); redacted aggregate evidence is `output/pilot/connected-acceptance-2026-11-07.json`.

30 October 2026: all eight games, native editors, protected assessment/practice, lifecycle tools and report filters are implemented locally. **Eight migrations and all three Edge Functions are now deployed** after an authenticated empty-project preflight. Verification passes 54 service groups, 172 native game checks, 554/290 native account/learning checks, nine hosted HTTP boundary checks and five native HTTPS checks. A controlled Gmail signup email arrived as a link; the user is updating the dashboard templates/settings to the required eight-digit OTP flow. Full authenticated hosted journeys, InfinityFree publication, teacher review of the eight curriculum drafts and physical Android acceptance remain pending. See [HOSTED_DEPLOYMENT.md](HOSTED_DEPLOYMENT.md), [GRADE6_COMPLETION.md](GRADE6_COMPLETION.md) and [ONLINE_SETUP.md](ONLINE_SETUP.md).

29 October 2026: connected-pilot source work adds Android Keystore session persistence/refresh, student session/password-version bindings, a redesigned teacher roster portal, guarded exports and an opt-in hosted acceptance runner. See [CONNECTED_PILOT.md](CONNECTED_PILOT.md) for deployment and acceptance. **Hosted Supabase, InfinityFree publication, SMTP and physical Android acceptance remain pending: authorized access and a device are not available.** An explicitly unconfigured diagnostic APK does not establish a connected release.

Pilot local verification passed 37 service groups, 554 account checks, 290 learning checks, 26 isolated session checks, 10 HTTP session checks and 21 portal browser assertions, plus production build and Deno checks. Both Android plugins compiled; the diagnostic APK passed signature/package verification. Hashes and evidence are recorded in CONNECTED_PILOT.md and ignored `output/pilot/verification.json`.

28 October 2026: the milestone badge extension is implemented locally. Students see six completion badges in Progreso; teachers view cumulative awards in student report details. Verification passed 32 service groups, 123 badge assertions, 290 learning assertions, 554 account assertions, 428 Home assertions, the production build, and all three Deno checks. See [ACHIEVEMENTS.md](ACHIEVEMENTS.md) for the additive migration, API fields, evidence, and boundaries. Hosted setup and physical Android acceptance remain pending.

The account implementation, teacher roster companion, Supabase sources, launch tools, Godot runtime, and Android debug build are now available in this workspace. Existing designs were preserved.

The signed-in Godot redesign and first connected learning slice are also implemented locally: teacher native draft editing/preview/publication, student paginated reading/glossary/Pili-salita, progress, and owned-class reports. Both roles have illustrated fixed-header navigation. See [LEARNING.md](LEARNING.md) for current service contracts, local journeys and boundaries. The existing teacher portal remains the roster-upload companion.

Local checks passed: 27 service groups, 184 native account assertions, 247 native learning assertions/75 captures, 21 portal browser assertions, production portal build, all three Deno function checks and Android debug export/signature verification. Evidence is under ignored `output/`; these are local results, not hosted or physical-device acceptance.

The original implementation passed local verification before it was copied. The original report is retained at `output/account-verification-original.json`; paths and results in that report describe the earlier location and run.

## Workspace organization

20 October 2026: original artwork, the six proposal folders and the connected preview were grouped under `design/`. Their internal folder structure was preserved. Start with [the design guide](../../design/README.md) or [connected previews](../../design/app-flow.html).

30 October 2026: the working application stack moved into `prototype/`; commands and paths below are relative to that folder. The app paths are `apps/student-godot/project.godot` and `apps/teacher-web/`. `Open Godot.cmd` at the parent workspace root opens the native project in the bundled editor. Generated Android packages remain in `build/`; verification evidence remains in `output/`. The organization inventory is saved locally under `output/workspace-organization/`.

## Next action

Current selected milestone: complete [connected native account acceptance](CONNECTED_ACCOUNT_ACCEPTANCE.md) once authorized Auth-settings access and a second controlled inbox are available. The new two-teacher runner must pass alongside real native signup/recovery; neither existing fixture results nor the earlier confirmed-teacher journey replaces those gates.

For the native app, complete the hands-on desktop walkthrough once Windows capture works; automated local acceptance and visual capture review are recorded separately. Desktop reopening must still require sign-in. The next connected-pilot gates below remain unchanged.

Obtain dashboard/Management API and controlled-inbox access to inspect OTP/provider settings and verify native signup/recovery; the existing teacher is already server-confirmed, so do not treat the earlier pending-signup state as current. Preserve mail-provider credentials. Add a second controlled teacher and complete the two-teacher hosted HTTP suite. Hosting backup/publication and deployed CSV/DOCX imports need hosting access; manual hosted native UI and physical Android acceptance remain pending. Teacher curriculum approval is also required. The single-teacher hosted native HTTP journey now passes; full online classroom readiness is not yet established.
