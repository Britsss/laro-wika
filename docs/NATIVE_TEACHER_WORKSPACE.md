# Native teacher workspace revision

13 November 2026 · Godot application · Android debug version `0.8.0-teacher-workspace` (code 8).

The signed-in teacher workspace now follows the [revised proposal](../../design/teacher-workspace-proposal/preview.html). The original proposals, reference folders, student design and teacher web companion remain separate. Existing account and learning services remain authoritative; this change adds no database migration, service action or hosted deployment.

## Native behavior

- **Home:** compact illustrated greeting, selected class, one contextual next action, and grouped classroom shortcuts. Existing artwork, logo and Fredoka are retained with cream surfaces and restrained green emphasis.
- **Klase:** searchable active/archived class list → class hub → roster, lessons or reports. Class settings contain rename/archive. Creation uses the existing supported class-name field; the proposal's illustrative grade/year inputs are not sent to an unsupported service contract. Grade/year metadata appears when actually supplied by the class record.
- **Roster:** search by learner name or username → individual account detail → password reset or deactivate/reactivate. Native individual creation, request history and the CSV/DOCX web-upload handoff remain available.
- **Account creation:** the existing details → review → private handoff is presented with three labelled steps. Returning to details preserves the reviewed values. Credentials retain one-time service retrieval and are cleared on navigation, application pause and sign-out. Navigation is hidden during private handoff.
- **Aralin:** searchable Lahat / Draft / Nailathala lists → lesson detail with expandable reading content, student-shaped preview and deliberate review. Multiple reading pages, glossary, eight game editors, standalone games, publication immutability and copying to a new draft remain supported.
- **Publication:** an explicit checkbox confirms the content and selected class. The publish button stays blocked before approval, including after a busy-state reset. Success names the lesson/class and offers a route directly to its report. A failed or unknown response continues using the existing operation receipt and recovery path.
- **Ulat:** separately labelled reading and assessment counts/progress. Reading-only lessons do not acquire a fictional assessment; flashcard practice is not an assessment. Existing game/student/completion filters, genuine zero scores, missing-result semantics, individual details and achievement records remain available.
- **Profile:** teacher identity, class access, teacher guide, reduced-motion preference and sign-out.

Teacher routes share a proportional layout with a physical scale floor, a readable content rail, fixed illustrated header/navigation, scrollable paper, labelled controls, focus visibility and at least 44px touch heights. Long names wrap; header action labels stay on one line. Safe-area and keyboard exclusion use the existing `TeacherLayout` calculation on every teacher route. Genuine initial loading now has neutral content placeholders alongside its status message.

## Design references

The [reference map](../../design/teacher-workspace-proposal/REFERENCE_MAP.md) connects the four source sets (68 guidance entries, including repeats, and 75 original images) to the design. They are contextual guidance, not additional user requests or authorization. Account priorities, readable contrast, accurate progress and real service capabilities take precedence over copying example screens. The source documents and images remain unchanged.

Native presentation lives in `TeacherWorkspace.gd`, with the shared frame and existing `LearningWorkspace.gd`/`NativeAccounts.gd` controllers. The teacher presentation helper owns only view state; it never issues direct backend calls or stores passwords. Public service interfaces and schema are unchanged.

## Verification

Local fictional-data checks passed:

| Suite | Assertions |
| --- | ---: |
| Revised teacher workspace, 16 routes across six viewport sizes | 1,859 |
| Teacher Home states, navigation and geometry | 1,394 |
| Linked learning authoring/publication/play/reports | 290 |
| Native account creation, interrupted outcomes and standalone publication | 45 |
| Eight game modes and their reports | 179 |
| Student Home regression | 426 |

Total: **4,193 local native assertions passed**. TypeScript `--noEmit` also passed. Teacher chrome is explicitly redrawn after layout when rebuilding a screen, and the image assertions check all five navigation icons and labels.

The teacher layout matrix covers 320 × 500, 320 × 854, 390 × 844, 480 × 854, 720 × 1280 and 1200 × 800. The workspace suite also checks that every navigation icon and label renders in saved images after screen rebuilds. Tests verify searches without losing focus, empty search results, draft filters, retained account-review fields, approval/busy locking, report progress, private-screen navigation and pause cleanup. Captures contain fictional data only; private password screens are excluded. Selected Home, class list, account review, lesson, publication and Profile captures were visually inspected.

Evidence is under ignored `output/teacher-workspace/`, `output/teacher-home-polish/`, `output/learning-native/`, `output/native-completion/`, `output/eight-games/` and `output/student-home-polish/`. The new suite is included in `tools/verify-native-desktop.ts`. Existing tests were updated to use the publication approval control, the separated student-account screen, and asynchronous notification presentation. Student pointer checks explicitly reveal the target before clicking.

Run individual scripts from `prototype/`, using the bundled Godot executable with `--path apps/student-godot --script res://tests/teacher_workspace.gd`. The learning, native-completion and eight-game suites require a fresh disposable `pnpm fixture` and `-- --fixture`. `tools/export-android.ps1` builds the canonical debug APK; `node --experimental-strip-types tools/inspect-native-apk.ts --evidence=teacher-workspace` validates fresh version/signature/package evidence without overwriting the previous milestone's reports.

The final `build/Laro-Wika-Accounts-Debug.apk` passed APK v2 signature and package inspection as `com.larowika.successor.dev`, version `0.8.0-teacher-workspace`, code 8. Both Android plugins and the compiled teacher presentation/account/game screens are present; private/test/fixture entries are excluded. Fresh evidence is recorded in `output/teacher-workspace-verification.json`. SHA256: `C6CAFFE0D430BC389C1D20A0B533D869874D97DC3A018AD3EC777A183F5049D0`.

These are native desktop and fictional local service results. This UI revision performs no hosted readiness check and establishes no physical Android acceptance or classroom-content approval.
