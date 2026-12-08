# Milestone achievements and badges

## Hosted rollout on 4 December 2026

The hosted learning project serves **36 badges in 11 categories**. The rollout added 40 historical awards across four learners and preserved the original award records, including their dates. The `learning-api` version 7 deployment extended the existing hosted workspace response with the game and combination counts.

The hosted migration history records `20261203230855_rollout_achievement_collection` as one transaction. It contains these local migrations, applied after the lesson archive migration already on the hosted database:

- `202612030001_published_lesson_revisions`
- `20261203020420_expanded_achievement_badges`
- `20261203113203_recorded_game_attempts`
- `20261203120000_achievement_collection`

Reconcile these four local versions against the combined hosted record before running a bulk migration push. The rollout SQL and local rehearsal are in the `badge-rollout-20261204` output folder.

## Original six-badge rollout

28 October 2026 · prototype workspace `C:\Laro't Wika\prototype`

The native student Progreso screen includes **Mga Nakamit**, with six automatic completion badges. Teachers see earned badges in each student's native report detail. The teacher web companion remains focused on roster uploads. These awards recognize completed activities, not measured comprehension, mastery, or academic grades.

The capstone's Specific Objectives and Scope and Limitation include points, badges, certificates, and progress unlocking. This delivery implements milestone badges only. Names and thresholds below are application defaults; points, levels, streaks, leaderboards, score-based awards, certificates, and additional lesson locks remain outside this delivery.

## Rules and presentation

| ID | Name | Distinct confirmed completions |
| --- | --- | --- |
| `reading_1` | Unang Pagbasa | 1 reading lesson |
| `reading_3` | Masugid na Mambabasa | 3 reading lessons |
| `reading_5` | Tuloy-tuloy na Pagbasa | 5 reading lessons |
| `activity_1` | Unang Gawain | 1 Pili-salita assessment |
| `activity_3` | Masiglang Mag-aaral | 3 Pili-salita assessments |
| `activity_5` | Tuloy-tuloy na Pagsasanay | 5 Pili-salita assessments |

Counts join completed reading/assessment records to published lessons belonging to the student's assigned class. Reading-only lessons qualify for reading awards. Every finished assessment qualifies, including a zero score. Incomplete work, rereading, starting/resuming an attempt, and repeated requests do not increase counts. Earned awards are retained, with one award per student and badge. Class transfers and historical award revocation are not introduced.

The collection shows reading/activity groups, earned/locked text, descriptions, confirmed progress, and server award dates explicitly labeled UTC. Six bundled illustrations distinguish reading and Pili-salita milestones. Locked badges use muted lavender versions of the same illustrations. Historical awards explain that they recognize earlier completed work.

Confirmed write receipts can produce a dismissible inline notice on the reading overview, assessment, results, or progress screen. Multiple awards share one notice. Session-level achievement IDs deduplicate retries and recovered responses. Existing awards loaded from the workspace are treated as already seen; signing in again does not replay old celebrations. A session notice can reappear after navigation until dismissed. Sign-out/account changes clear private achievement presentation state. Existing loading, failure, and pending-save guards take priority over the collection.

## Database and API contract

Apply the additive `202610280001_achievements.sql` migration after the existing account, entry-flow, and learning migrations. It adds:

- `lw_achievement_catalog`: the six fixed definitions, with `id`, `name`, `category`, `threshold`, `description`, and `sort_order`.
- `lw_student_achievements`: `student_id`, `achievement_id`, `awarded_at`, and `backfilled`, unique by student and achievement.
- A service-only award evaluator and an updated `lw_learning_write` retaining the existing authentication, ownership, credential-version checks, and per-account transaction lock.

Eligible completion writes persist learning records, newly inserted awards, and the immutable operation receipt in one transaction. A failure rolls back all three. Duplicate requests return the original response, including its original new-award list. No client or teacher endpoint grants, edits, or revokes badges. Table RLS restricts reads to ready students' own records and active owned-class teachers; clients have no award/catalog write grants or award-function execution grants.

The existing `learning-api` actions gain additive fields:

| Action | Additional response |
| --- | --- |
| Student `workspace` | `achievement_catalog`, `achievements`, `achievement_counts: { reading, activity }` |
| Successful student learning write | `new_achievements: AchievementAward[]` (empty when nothing new qualifies) |
| `operation_status` | Original stored result, including new awards for post-migration writes |
| Teacher `report` | `achievement_catalog`; each student includes cumulative `achievements` |

Teacher awards represent cumulative class participation, independently of the report's selected lesson. Shared TypeScript definition, award, count, and receipt types are in `learning-contracts.ts`. Existing historical receipts are left unchanged and may omit `new_achievements`; the native client defaults this field to an empty array.

Migration backfill evaluates existing confirmed records using the same idempotent evaluator. It records migration time with `backfilled=true`, because original completion dates cannot be established reliably. It does not replay notifications or alter existing learning receipts. Re-running the evaluator inserts no duplicate awards; the schema migration itself is applied once through migration tooling.

## Local verification and hosted rollout

Verification on 28 October 2026 passed: **32 service test groups, 123 standalone badge assertions with 14 captures, 290 native learning assertions with 75 captures, 554 native account assertions, and 428 Home regression assertions**. The production portal build/TypeScript check and Deno checks for all three Edge Function entry points passed. Selected phone, short-screen, tablet, multi-award, final-answer feedback, and teacher-report captures were visually inspected. Full-journey evidence is in `output/achievements-learning/` and `output/achievements-account/`; Home evidence is in `output/student-home-polish/`. Godot reported the local environment's certificate-store warning; the fictional loopback journeys completed without failures. No hosted or physical-device acceptance is inferred.

Run from the prototype root:

```powershell
pnpm test
pnpm build
pnpm dlx deno@2.9.6 check --config supabase/functions/deno.json supabase/functions/account-api/index.ts supabase/functions/student-session/index.ts supabase/functions/learning-api/index.ts
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --log-file 'C:\Laro''t Wika\prototype\output\achievements-native.log' --script res://tests/achievements.gd
# Restart the fictional fixture before each complete journey:
pnpm fixture
# In another terminal, one journey per freshly started fixture:
.\tools\run-godot.ps1 -VerifyLearning
.\tools\run-godot.ps1 -Verify
```

The service tests cover all six thresholds, zero scores, partial work, reading-only lessons, duplicate/competing requests, immutable receipt recovery, transactional rollback, current-class counting, retained awards, historical backfill, readiness, ownership, RLS, and rejected direct writes. PGlite serializes fixture queries; true hosted concurrency remains an integration acceptance check.

The standalone native checks cover all six badges, progress/award dates, backfill explanation, phone/short-screen/tablet layouts, fixed navigation, touch targets, reachable final content, loading/errors, pending-save priority, multiple awards, dismissal, recovery/retry deduplication, teacher report details, reduced motion, and sign-out cleanup. Captures and reports are under ignored `output/achievements-native/`. No test helpers are included in Android exports (`tests/*` remains excluded).

Hosted setup remains pending for Supabase project `wsyzvaukhyclkjtyjezr`. Follow the account prerequisites before applying all ordered migrations and redeploying `learning-api`. Run a disposable hosted teacher-publication → student-completion → award-recovery → teacher-report journey, verify isolation and concurrency, and perform physical Android acceptance. Local fixture results do not establish hosted Auth, gateway, networking, or device readiness. No remote deployment is part of this delivery.
