# Student downloads and offline learning

13 November 2026 · Android development feature, version 0.9.0.

Teacher publishes online → the signed-in student app automatically downloads class content on any connection → the student reads/plays offline → pending work syncs when the app reconnects. Downloads run while the app is open. A closed app does not receive new publications in the background.

## Student behavior

- Initial login, password setup and class confirmation require internet. Once a ready account has a saved workspace, Android can reopen it offline until explicit logout. Desktop retains its existing memory-only login behavior.
- Lessons display Downloading, Available offline, or Download failed. Only verified complete payloads are available offline. Undownloaded content asks the student to connect; an online student can still open it if saving the offline copy fails.
- Page changes, explicit reading completion and committed responses are saved before reporting success. Local reading completion unlocks linked games. Closing/reopening restores pending work.
- Offline answers lock after submission. Correctness, scores and new badges wait for server confirmation. Existing confirmed feedback and badges remain available. Flashcards retain public meanings and self-ratings.
- Offline Time Attack uses a local 20-second practice timer. Its results remain ungraded. Authoritative timed assessments require internet, including when connectivity fails mid-attempt.
- The foreground workspace checks again every 30 seconds when no unsaved response is being edited, on resume and on manual refresh. Account validation precedes reconnection sync. Teacher reports explain that offline work appears only after syncing.
- Logout offers **Stay signed in** or **Discard work and sign out** when unsynced work exists. Confirming removes the current account's downloads, pending work and session. Uninstalling or clearing application storage also loses unsynced work.

## Storage and synchronization

`OfflineLearning.gd` maintains a versioned workspace, verified publications, operation queue, attempt bindings and visible conflicts. Android's SecureSession plugin stores learning data separately from credentials using AES-GCM, Android Keystore, partition-specific authenticated data and AtomicFile under `noBackupFilesDir`. There is no plaintext fallback. Partitions use SHA-256 of project URL plus student identity. The current envelope limit is 32 MiB; insufficient storage preserves the last committed envelope and reports an error.

Each queued write has its original UUID and payload. Resolved server attempt IDs are frozen durably before sending dependent requests. Sync checks the original operation receipt first and removes a request only after its result and queue acknowledgement are persisted together. Losing a response or crashing before acknowledgement recovers that receipt. A rejected answer never replaces a server-confirmed answer; the local conflict and dependent work are retained for review while independent work can sync. Practice records remain separate from the original assessment.

Transient network failures preserve offline access. Confirmed authorization rejection locks access and requires online sign-in; the same student's pending work remains isolated. Class changes remove the prior workspace/downloads and retain its queue as conflicts. A refreshed publication list removes unavailable downloads. Late callbacks cannot recreate a signed-out partition.

## API and deployment

The existing authenticated `learning-api` adds student-only actions:

| Action | Request | Response |
| --- | --- | --- |
| `content_manifest` | `action` | `publications[{publication_id,schema_version,checksum,size_bytes}]` |
| `download_content` | `action, lesson_id` | The manifest fields plus `payload`, the exact UTF-8 serialized public lesson |

Checksums are SHA-256 over the exact payload bytes. The app checks identity, size, schema version and checksum before activation. Payloads contain immutable published student content, without private assessment keys. Existing reading/activity actions, private scoring, receipts and database policies remain unchanged. No migration is required.

Development project `wsyzvaukhyclkjtyjezr` was inspected as healthy with zero students, classes and publications before deployment. `learning-api` was deployed as ACTIVE version 3, preserving explicit handler authentication and its existing `verify_jwt=false` gateway setting. The previous deployed source is backed up privately under `.local/offline-learning-api-before.json`. Account and student-session functions were not redeployed.

## Verification and remaining gates

- **107 offline checks passed** against the real fictional loopback services with an injected memory-only vault. Covers all eight modes and their native play/result screens, legacy questions, pending progress screens, deliberate multi-item advance, local reading prerequisites, deferred grading, timer practice, restart, cold offline session restoration, lost replies, receipt recovery, duplicate starts, practice isolation, conflict retention, corrupted envelopes/payloads, storage failures, interrupted downloads, partition isolation, logout warning/cleanup and late callbacks. Evidence: `output/offline-native/report.json`, `output/offline-learning.log`.
- **66 service test groups**, the production portal build, Deno learning-function type-check and **26 isolated session checks** passed. Both debug/release Android plugins compile.
- The signed development APK is `build/Laro-Wika-Accounts-Debug.apk`, version `0.9.0-offline-learning` (code 9). Package inspection confirms compiled offline code, all four encrypted-learning store methods, v2 signature, and no private/test entries. SHA-256: `33206C6243411861A449D04DF0D425EBF88CEAC5DD04D4FD768451720748363C`. Evidence: `output/offline-verification.json`; consolidated checks: `output/offline/verification.json`.
- **11 public hosted boundary checks passed**, including unauthenticated rejection for both new actions. Evidence: `output/grade6/hosted-boundary.json`.
- The authenticated hosted journey stopped at Auth sign-in with HTTP 400 for the previously saved controlled teacher. It created no hosted class/student/publication. The private append-only request ledger remains under `.local/offline-hosted-acceptance/`; inspect it before any future retry. Do not clear an unresolved ledger merely to rerun.
- Broad rendered desktop acceptance did **not** pass: the teacher-workspace suite reported viewport-size failures and timed out. Evidence: `output/native-acceptance/2026-11-12T17-02-57-081Z/acceptance.json`. The separate existing state-cleanup check also fails its expectation of an inline class-name field on the archived-class screen. The new headless offline UI journey passes; this does not establish visual acceptance.
- No Android device was attached. Actual Keystore persistence, airplane-mode force-close/reopen, device lifecycle, low storage, accessibility and visual usability require physical-device acceptance. The memory vault tests do not establish those properties. Existing account/email/two-teacher acceptance gates remain open; classroom readiness is not claimed.

From `prototype/`, start a fresh `pnpm fixture`, then run `tools/run-godot.ps1 -VerifyOffline`. The journey changes only fictional fixture passwords, so restart that disposable fixture before each full run. `pnpm test:native-desktop` also includes this suite.

For a future reviewed hosted run with valid controlled teacher credentials in the ignored private configuration: `pnpm exec tsx tools/verify-offline-hosted.ts --hosted-reviewed`. This uses an exclusive, flushed operation ledger and deactivates/archives its fictional acceptance data on success. Never place credentials in command arguments, source, logs or chat.
