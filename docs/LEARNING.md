# Native signed-in learning slice

13 November 2026 extension: [OFFLINE_LEARNING.md](OFFLINE_LEARNING.md) adds Android student downloads, offline reopening and durable progress synchronization. Its behavior supersedes the historical offline exclusions below; teacher authoring still requires internet.

13 November 2026: the logged-in teacher UI now follows the revised workspace proposal. See [NATIVE_TEACHER_WORKSPACE.md](NATIVE_TEACHER_WORKSPACE.md) for the new class/roster screens, searches, lesson filters, publication approval, report progress and native verification. Historical delivery notes below are preserved.

Milestone achievement extension · 28 October 2026: student Progreso now includes six automatic reading/Pili-salita completion badges, with cumulative earned badges in native teacher student reports. Learning responses add award/catalog/count fields and retain immutable receipt recovery. Apply the successor achievement migration after the three original migrations. See [ACHIEVEMENTS.md](ACHIEVEMENTS.md) for rules, contracts, verification, and hosted rollout requirements.

Optional Filipino read-aloud practice is available in the student reader. See [READ_ALOUD.md](READ_ALOUD.md) for behavior, Android builds, privacy boundaries and physical-device acceptance.

## Lesson order and learner rewards

The first reading lesson opens immediately. Completing a lesson’s reading opens the next reading lesson in publication order and makes the current lesson’s linked games available. Home, Aralin and the game gallery name the prerequisite when a lesson is locked. Reading lessons already started before this change remain available. Standalone games are available as soon as they are published.

Learners see their current class totals in **Progreso → Mga bituin at XP**, and the result screen shows stars earned on that assessment. Each confirmed first graded assessment earns 3 stars at 90% or above, 2 at 70% or above and below 90%, and 1 below 70%, including a score of zero. The calculation uses the exact share of available points. Each confirmed first reading completion and first graded assessment earns 10 XP. Historical completions count, and retries, rereads and ungraded practice add no rewards.

Downloaded lessons can open as soon as prerequisite reading is completed on the device. Rewards appear once the server confirms the work. Apply `20261127144852_lesson_sequence.sql` and deploy the updated `learning-api` to enforce the reading sequence for connected learners.

## Student Home visual polish · 24 October 2026

Student Home now follows the student-home proposal in a centered native frame up to 414 × 800 design pixels. Its fixed courtyard header and 86-pixel navigation surround an independently scrolling class badge, raised next-action panel, numbered lesson trail and Addie encouragement. Long greetings use the full header width and keep the mascot below the name. This presentation applies only to student Home; other routes retain their existing layouts and all service/account contracts remain unchanged.

Existing artwork is reused with Home-specific mipmapped rendering to avoid aliasing at small sizes. Proposal assets and files are preserved. The class badge uses the available class name; it does not invent teacher details. Reading bookmarks, assessment readiness, recorded results and pending-save guards continue to use the application's existing data.

The Home interaction pass also preserves scroll position after successful refreshes, returns to the top without a request when the selected Home tab is tapped, reveals off-screen controls when keyboard focus moves to them, and shows “Sandali lang…” on waiting primary actions. Busy locks survive rebuilding the loading screen. Touch drags bubble through Home buttons to the paper scroller so a swipe over a lesson row scrolls rather than opening it; normal taps still activate the selected lesson.

Run the standalone fictional-data Home checks from the prototype root:

```powershell
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --log-file output/student-home-polish.log --script res://tests/student_home_polish.gd
```

The Home suite passes 428 assertions with 33 captures at 320×854, 390×844, 480×854, 720×1280, 320×500 and 1200×800. Checks cover long names/titles, many lessons, physical touch dimensions, fixed chrome, reachable final content, pointer activation, touch swipes, focus visibility, navigation, scroll restoration, busy feedback/locking, first/resumed reading, game readiness, completion, empty/loading/error/unavailable states and pending-save guards. Header/navigation pixel comparisons detect missing rendering after route changes. Selected normal, resumed, narrow/long-name, game-ready, completed, busy and pending captures were visually inspected against the proposal.

Evidence is in `output/student-home-polish/`, `output/home-polish-account/` and `output/home-polish-learning/`. The existing native account suite passed 554 assertions, native learning checks passed 285 assertions, and all 27 account/entry/learning service test groups passed. Native learning checks also exercise Home's game CTA and scroll restoration against the local fixture. These are desktop/native and fictional loopback results; hosted Supabase and physical Android readiness remain unverified.

20 October 2026 · prototype workspace `C:\Laro't Wika\prototype`

The Godot app now implements the student and teacher after-login designs as native screens. Teachers author and publish reading lessons with optional Pili-salita; students read and answer; progress and class reports use the same service records. The saved HTML proposals remain unchanged references.

## Run locally

Start `pnpm fixture` from the prototype root, then `tools/run-godot.ps1 -Fixture`. Use the fictional teacher `teacher@example.test` / `FictionalTeacher!2026` and student `sample.learner` / `FictionalStudent!2026`. First-time students change their password and confirm class code `BUKAS6` before Home. The fixture includes two explicitly fictional published lessons and stores everything in disposable memory.

Teacher: Aralin → Gumawa ng aralin → add ordered reading pages, optional glossary and optional questions → save draft → preview → review → publish to the selected class. Each question needs three distinct choices, a correct choice and an explanation. Student: Home → read → confirm completion → optional Pili-salita → submit each answer → feedback → result → Progreso. Teacher: Ulat → select the same lesson → class and individual records.

The teacher's Klase tab shows account/enrollment states, class codes, class creation and the roster-upload portal link. Run the existing portal with `$env:VITE_FIXTURE_MODE='true'` and `pnpm dev` in another terminal to use CSV/DOCX uploads. Roster imports remain in the companion.

## Source and service contract

`LearningWorkspace.gd` owns feature screens and navigation; `WorkspaceFrame.gd` owns the fixed illustrated header, paper scroller and tabs. `Main.gd` retains account entry and routes ready accounts into the workspace. `Backend.gd` alone retains the memory-only session and sends authenticated account/learning requests.

The additive `202610200003_learning.sql` migration creates private drafts, immutable published snapshots, private answer keys, reading progress, assessment attempts and operation receipts. Existing account tables/data are retained. The authenticated `learning-api` endpoint uses the same explicit bearer authentication as the account API; its gateway JWT setting is disabled because the handler verifies the user itself.

POST actions:

| Action | Inputs beyond `action` | Result |
| --- | --- | --- |
| `workspace` | teacher: `class_id`; student class is authoritative | owned drafts/roster/published lessons, or student's published lessons/reading/attempts |
| `save_draft` | `class_id`, `lesson_id`, `version`, `content`, `operation_id` | saved draft and incremented version; new drafts use version 0 |
| `publish` | `class_id`, `lesson_id`, `version`, `operation_id` | immutable publication receipt |
| `reading` | `lesson_id`, `page` (zero-based), `complete`, `operation_id` | authoritative reading record |
| `start_attempt` | `lesson_id`, `operation_id` | existing or new unique attempt |
| `answer` | `lesson_id`, `index` (zero-based), `choice` (0–2), `operation_id` | locked answer feedback and updated attempt |
| `operation_status` | `operation_id` | `confirmed` and original `result`, scoped to the caller |
| `report` | `class_id`, optional `date_from`, `date_to`, `topic` | class topic options, matching publications, and topic assessment averages with attempt counts |
| `report` | `class_id`, `lesson_id`, optional `date_from`, `date_to`, `mode`, `student_id`, `completion` | student reading and game records for an owned publication, with cumulative achievements |

Ulat uses inclusive Philippine calendar dates in `YYYY-MM-DD` form. The period uses the server’s completion or last activity timestamp, including when offline work syncs. Older records with no recoverable date appear in all-time reports. A publication’s optional `topic` groups it with other publications in the same class. Ulat uses the title when the topic is blank and highlights averages below 75% across distinct completed graded attempts.

Lesson content contains `title`, `description`, ordered `pages[{text}]`, `glossary[{word,meaning}]`, and `questions[{prompt,choices,correct,explanation}]`. Public delivery removes `correct` and `explanation`; feedback discloses the correct answer and explanation only after that question has been committed. TypeScript content/receipt types are in `learning-contracts.ts`.

Limits: title 160 characters, description 1,000, up to 20 pages of 8,000 characters, 40 glossary entries, 20 questions and 58 KB of normalized lesson JSON. The HTTP request remains bounded at 64 KB. At least one nonempty page is required to publish. Incomplete reading pages can be saved in a draft; included glossary entries/questions must be valid before saving.

## Integrity and recovery

- Server checks active teacher/class ownership or active, enrolled, password-ready student membership and credential version. Table policies additionally scope readable public lessons and learner records. Clients have no draft/key grants, direct score writes, or access to the service-only write RPC.
- Writes run in one database transaction. Stable operation UUIDs retain immutable request/response receipts. Draft versions prevent silent overwrite; publication freezes content; committed answers cannot be changed. One resumable attempt exists per student/publication. Missing results are null, not zero; an actual zero score remains zero.
- Reading bookmarks are saved on page changes. Completion is explicit on the final page and never regresses during rereading. It records reported reading, not comprehension. A reading-only lesson requires no assessment.
- Unknown write outcomes retain the original request. Status lookup reconciles a committed write; an absent receipt retries that same request. A new sign-in reloads committed bookmarks and unfinished/completed attempts. Current selection and unsaved edits stay in memory, with exit/sign-out warnings; unsubmitted work cannot survive app closure. Authentication restoration and durable offline queues are outside this slice.
- Teacher preview writes no learner record. Published content is immutable; author another lesson for changes. Only Pili-salita is implemented. Other game modes, replay scoring, publication revision management, media uploads, class archiving and offline authoring remain later work.

## Verification and hosted setup

```powershell
pnpm test
pnpm build
# Start fixture and Vite before browser tests:
pnpm test:browser
# Restart the disposable fixture before each full native run:
.\tools\run-godot.ps1 -Verify
.\tools\run-godot.ps1 -VerifyLearning
pnpm dlx deno@2.9.6 check --config supabase/functions/deno.json supabase/functions/account-api/index.ts supabase/functions/student-session/index.ts supabase/functions/learning-api/index.ts
.\tools\export-android.ps1
```

Native learning evidence is under ignored `output/learning-native/`; account evidence is under `output/account-native/` and `output/account-browser/`. The APK retains its existing path `build/Laro-Wika-Accounts-Debug.apk`, now version `0.3.0-learning`; all native test scripts and fixture activation remain excluded from exported operation.

Local verification on 20 October: **27 service test groups, 184 native account assertions, 247 native learning assertions with 75 captures, and 21 portal browser assertions passed**. The teacher portal production build and Deno checks for all three function entry points passed. Native captures cover all ten tab destinations at 320×854, 390×844, 480×854, 720×1280, 320×500 and 1200×800, plus editing, publication, reader/text sizing, both feedback outcomes, pending saves and long names. Selected frames were visually inspected. Android debug export/signature verification succeeded using build-tools 35.0.0.

Hosted setup is **not performed**. Follow `ACCOUNTS.md` and `ENTRY_FLOWS.md` for the designated project `wsyzvaukhyclkjtyjezr`; review and apply all three ordered migrations and deploy `account-api`, `student-session`, and `learning-api`. Keep server keys in ignored server configuration. Verify the full journey against disposable hosted identities before claiming hosted readiness. The fixture cannot establish Supabase gateway/Auth behavior. Physical Android safe areas, keyboard/lifecycle/networking and learner usability still require device acceptance. The local debug export uses the existing build-tools 35 fallback and is not a store release.
