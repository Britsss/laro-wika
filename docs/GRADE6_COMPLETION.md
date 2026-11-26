# Grade 6 completion work

30 October 2026 · `C:\Laro't Wika\prototype`

## Delivered locally

The Godot app and learning service now support eight versioned activity types: Pili-salita, Tambalang Salita, Salita-sort, Balik-salita, Kuwento-quest, Oras-salita, Buo-pangungusap and Isulat ang Salita. A lesson can have zero to eight activities, one of each type. Existing questions-only lessons and historical attempts remain supported. Adding activities to an old private draft converts its questions into a Pili-salita activity; published lessons are copied into new drafts rather than edited.

Native teachers have mode-specific editors, student-shaped previews, publication review and an approved starter-library entry. Students have introductions, reversible choices/boards before commitment, touch/keyboard controls, feedback, results and progress. Sentence building and card self-ratings are practice. Typed answers normalize NFC, case and repeated/outer whitespace while preserving letters, accents and punctuation. Matching/sorting feedback identifies every submitted relationship and its explanation.

First assessments are immutable. Replays are separate practice attempts and cannot replace marks or inflate badges. The original six badges retain their meaning: reading milestones and distinct completed Pili-salita lessons. Other modes have completion records but do not acquire assessment/mastery badges by implication.

Oras-salita uses 20-second per-question server deadlines. Explicit advance starts the next question; feedback has no running clock. Pause/resume stores server remaining time. Expiry records a null response and zero correctness. Network failure cannot pause a remote clock retroactively: recovery reloads the same attempt, and elapsed deadlines remain elapsed. Untimed practice is separate. Closing the app can lose unsubmitted selections; confirmed responses reload from the server. Offline queues are excluded.

Class rename, archive/reactivation and student deactivation/reactivation use owner-authorized transactional receipts. Archiving stops learner access and new class writes, retains historical teacher reports and revokes student bindings. Deactivation revokes bindings immediately. Reactivation preserves password/enrollment requirements and requires a fresh sign-in. Teacher reports filter lesson, mode, student and completion and distinguish missing records, zero results and ungraded practice.

## Backend interfaces and migration order

The five original migrations, `202610300001_eight_activities.sql`, `202610300002_class_lifecycle.sql` and `20261030100708_hosted_runtime_bootstrap.sql` are applied to the designated development project. No historical source migration was edited. New private activity-key/attempt tables use RLS and service-only writes. Public snapshots remove solutions, accepted variants, rationales, examples and explanations before becoming visible. The eighth migration supplies a service-only encrypted-Vault roster secret reader; hosted functions use built-in server/public key dictionaries without copying privileged keys into local/client configuration.

V2 lesson content adds `schema_version: 2` and `activities[{id,mode,title,instructions,items}]`, with stable activity/item IDs. Legacy `questions` must be empty in v2. Existing page, glossary, 58 KB normalized content and 64 KB HTTP limits remain in force.

`learning-api` adds `starter_library`, `copy_starter`, `start_activity`, `submit_activity`, `advance_activity`, `pause_activity`, `resume_activity`. Activity writes carry `lesson_id`, `activity_id`, `operation_id`; ongoing writes also carry `attempt_id`. Submission carries the sequential `index` and mode-specific `response`. The server produces feedback and commits it with completion/badges/receipt in a transaction; client scores are never accepted. Responses include `activity_attempt`, `new_achievements`, `server_time`. Existing `operation_status` reconciles unknown outcomes. Workspaces/reports add `activity_attempts`.

`account-api` adds `rename_class`, `archive_class`, `reactivate_class`, `deactivate_student`, `reactivate_student`. These use class/operation IDs and, where applicable, student ID/name. `classes` accepts `include_archived: true` for owner access. Archived reports remain reachable through the authenticated service; direct table policies remain restrictive.

## Curriculum status

The native teacher workspace includes four editable Filipino 6 Quarter 4 presets adapted from LAS 1 and LAS 2. Each opens as a private draft with its own games. The native picker and server review catalog share the content in `apps/student-godot/content/filipino6.json`. The separate eight-mode examples are test fixtures.

Run `pnpm content:review` to generate `output/grade6/teacher-review.md` and `lesson-drafts.json`. A qualified reviewer must check alignment, language, difficulty, answers, explanations and provenance. After written signoff and corrections, record the real reviewer/date plus exact guide edition/page/competency and verified quarter in each source entry, and change its status to `approved`. The API hides entries without that complete metadata. Review is not simulated or self-approved. The starter library presently has zero available approved entries.

Approved lessons copy into independent private teacher drafts. Library updates cannot replace existing class publications. Production starter copying is covered with a fictional approval only inside the isolated test suite; no real review approval was written.

## Verification and acceptance

- Final local service run: **54 groups, zero failures** (`output/grade6-service-tests.log`). Covers all eight modes, concurrent/duplicate submissions, lost replies, multi-item advance/pause/resume, timed expiry, practice separation, legacy replay, grants, lifecycle, library approval/copy isolation, Vault runtime and the prepared OTP settings patch.
- Native legacy learning: **290 checks**, zero failures; native accounts: **554**, zero failures. An old harness assumed HomeGreeting was a direct header child; its lookup now follows the existing responsive rail recursively without weakening the geometry assertion.
- Native badges: **123** checks, zero failures; read-aloud: **52**, zero failures; session checks: **26**, zero failures.
- Teacher portal: production build/TypeScript passed; browser suite **21 assertions**, zero errors/external requests. All three Edge Functions pass Deno checking.
- Eight-game native runtime: **172 checks**, zero failures, including native answer controls, pause retention and historical Pili-salita replay. Captures are under `output/grade6/native/`. Seven headless checks verify config parsing, lifecycle recovery/sign-out and private-state cleanup. Five native desktop HTTPS checks and nine hosted HTTP boundary checks also pass; none establishes full account/device acceptance.
- Version 0.6.0 now has a configured development APK (`build/Laro-Wika-Accounts-Debug.apk`) and configured portal ZIP (`build/Teacher-Portal-Pilot.zip`). The APK passes v2 signature verification; inspection confirms readable public backend settings, both plugins, compiled activity scripts and zero test/fixture entries. Godot's parser is now checked before packaging. The portal ZIP contains `.htaccess`, both templates and font licensing. Older explicitly unconfigured diagnostic files remain separate. Hashes/checks are in `output/grade6/verification.json`; configured builds do not establish full account or physical-device acceptance.

Start a fresh `pnpm fixture` before each account/learning/eight-game journey. Do not run two authenticated native journeys against the same fixture: global sign-out intentionally invalidates the other client's sessions. Run `pnpm content:review`, then `tools/run-godot.ps1 -VerifyEightGames` for the new source-only journey. Tests and generated review data are excluded from exports.

## Remaining external acceptance

Authenticated project/schema inspection, eight migrations and all three functions are now complete. Public/native HTTPS boundaries pass and the controlled Gmail inbox received a signup email. Its current link-only template does not satisfy the native eight-digit-code flow; the user chose to update dashboard settings manually. A connected development APK and configured portal ZIP are built. Full authenticated hosted acceptance, recovery, delivery to a second teacher, InfinityFree publication and Android acceptance remain pending. See [HOSTED_DEPLOYMENT.md](HOSTED_DEPLOYMENT.md) for exact evidence, history alignment and advisor review.

Use [ONLINE_SETUP.md](ONLINE_SETUP.md) and ignored `.local/deployment.env`; `pnpm setup:check` prints missing field names only. User confirmed access to InfinityFree and an existing SMTP provider. Do not paste credentials into chat. Keep real student data out of these acceptance journeys.

A physical Android device and designated teacher reviewer are still unavailable in this session. Keep hosted, content and device acceptance separate and pending until completed. Offline learning, PDF/media imports, additional rewards and store distribution remain deferred.
