# Laro’t Wika system blueprint

Status: proposed behavior and logical architecture. Updated 9 October 2026, Asia/Manila.
The production stack remains open. Supabase is the owner-designated development target in [the environment record](ENVIRONMENTS.md); no service described here is implemented or verified by this foundation.

## First classroom story

1. A teacher accesses an owned class and its teacher-managed Student ID roster.
2. The teacher prepares at least one reading page, optionally adds a three-question Pili-salita activity, previews it and publishes a revision to that class.
3. A learner signs in, opens the assigned lesson from Home and reads its pages.
4. For reading-only content, completion leads to reading progress. For content with an activity, the learner deliberately starts it.
5. A learner chooses and explicitly submits each answer, receives feedback appropriate to practice or assessment, and continues.
6. The result remains pending until the trusted service confirms it. The learner’s progress and authorized teacher report use the same confirmed record.

The HTML proposal will simulate this story using fictional fixtures. A labelled demo role switch is a review aid, not a production role/authorization design.

## Screen and state map

| Surface | Required proposed states |
| --- | --- |
| Entry and account help | Student ID sign-in, invalid input, expired session, teacher-managed recovery route. |
| Student Home / lessons | Assigned lesson, continue action, no published lesson, loading, connection failure. |
| Reader | Short and long text, page position, completion, reading-only next step, optional activity entry. |
| Pili-salita | Brief example, question 1–3, selected answer, explicit submit, answer receipt pending, mode-appropriate feedback. |
| Result / progress | Reading versus practice versus assessment, pending confirmation, confirmed outcome, retry status. |
| Exit / recovery | Unsaved selection warning where relevant, active attempt continuation, unresolved save lookup. |
| Teacher class / roster | Owned class, fictional Student ID account, empty roster, validation feedback. |
| Teacher author / preview / publish | Draft reading, optional game, required-content error, intended class, review, publishing, confirmed or uncertain publication. |
| Teacher report | No data, separate reading/practice/assessment summaries, confirmed outcome and access failure. |

Prioritize the complete student journey visually. The supporting teacher screens must explain the classroom loop without becoming a full administration build.

## Content and attempt rules

- Proposed content lifecycle: draft → reviewed draft → published immutable revision → later replacement or withdrawal.
- Publishing requires a reading page and an owned target class; an activity is optional.
- An attempt binds to a published content revision. Later edits cannot silently change its questions or scoring.
- Withdrawal prevents new starts; the exact policy for completing an already-started attempt remains an explicit design decision.
- Practice supports clues and retry without silently changing an official assessment result. Clearly label the activity mode before starting.
- Assessment feedback timing, retake policy and reporting aggregation need teacher/content review before implementation.
- Store reading completion, practice participation and official assessment outcomes separately; do not present reading as a quiz score.

## Logical architecture and trust boundaries

| Boundary | Responsibility |
| --- | --- |
| Student and teacher clients | Accessible presentation, navigation, temporary selections and honest loading/save status. Clients cannot authorize access or declare official scores. |
| Domain/application layer | Account lifecycle, membership, lesson revision, publication, reading completion, attempts and reporting rules independent of screen code. |
| Trusted service | Authenticate each request; authorize role, ownership and membership; validate content/attempt state; evaluate official answers and issue confirmed receipts. |
| Data store | Enforce integrity and access to versioned content, class assignments, answer receipts and separate progress/result records. |
| Optional asset storage | Serve approved content with ownership and access rules. Private uploads require explicit format, size and retention rules. |
| Operations | Separate environment configuration, privacy-conscious diagnostics, repeatable builds, backup/restore and release records. |

A single small system is sufficient as a starting architecture; independently deployed microservices are not a requirement.

## Identity, data and ownership

Teacher-managed Student IDs remain the learner account route. The trusted service establishes teacher ownership and learner class membership; request fields supplied by the client are never proof of either. Learners see their own assigned content and results; teachers see authorized classes and results. Public ranking is not part of this scope.

Conceptual records: Teacher, Class, StudentAccount, Membership, LessonRevision, ClassPublication, ActivityRevision, Attempt, AnswerReceipt, ReadingCompletion and ConfirmedResult. This is a domain map, not a database schema or a real-data migration plan.

New implementation must inspect the legacy base schema and ordered migrations together, then prove a canonical fresh installation in a disposable environment. It must not inherit production URLs or learner records through copied configuration.

## Stable recovery contract

The service supplies a stable attempt ID bound to the actor and content revision. A submitted answer or finalization request carries a stable operation ID; replay returns its recorded outcome instead of creating another result. Authorization and allowed transitions apply on every replay and status lookup.

After timeout or session expiry, show an unresolved state, reauthenticate if needed and reconcile the same operation before permitting a new official action. Preserve the distinction between an unsubmitted selection, an acknowledged answer and a finalized result. Durable resume across reload/device changes and retention limits need technical proof.

## Evidence and open decisions

Review the HTML proposal at 720 × 1280 and 480 × 854 with inspected captures of long text, visible focus, touch interactions, errors and recovery. Add a desktop teacher view if desktop authoring is selected. Browser simulations cannot prove authorization, service persistence, native performance or physical-device usability.

Later implementation acceptance must include authenticated reading-only and optional-game flows, owner isolation, score/report agreement, duplicate prevention and content-revision recovery in staging. Select platform, accessibility implementation, offline scope and service technology through a representative technical proof. Production deployment, data transition and public release are separate later decisions.
