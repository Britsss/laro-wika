# Remade student workspace

13 November 2026 · Native Godot implementation of the [remade after-login proposal](../../design/student-remake-proposal/index.html).

The student workspace uses the proposal's compact illustrated header, cream reading surface, restrained purple actions, numbered lesson rows, five labelled tabs and consistent physical touch targets. The [full-window layout correction](STUDENT_LAYOUT_CORRECTION.md) removes the original centered phone frame and implements the illustrated empty Home state. The actual class and published lesson/activity records supply the content. No fictional lesson, class, teacher or score from the browser prototype is shipped into the native experience.

## Delivered behavior

- Home retains the existing state-based next action and local/server reading bookmark. Assigned lessons appear in numbered rows. Aralin uses the same visual language; lesson details explain reading length and whether activities exist.
- Reading puts the passage first, with page position and larger-text controls together. Glossary and optional reading-aloud practice expand on demand. The original permission disclosure, speech adapter, cancellation and privacy behavior remain in place.
- Laro separates assessment from ungraded practice, includes only assigned published activities, and preserves reading prerequisites, standalone games, all eight modes, real timing and protected submissions. Cards adapt to the available width and group size.
- Results show the authoritative score or explicit ungraded status and one next action. Full answer review expands separately. Existing pending-sync/recovery states retain precedence over completed-result presentation; practice replay uses the existing separate backend attempt flow.
- Progreso groups reading, first assessment and practice records. A confirmed zero stays zero; missing and pending results remain labelled. Existing achievements remain available below these sections.
- Ako keeps the real profile update and password-change operations, adds inline empty-name feedback, and groups larger text, reduced motion, mute and optional detailed audio settings. Existing sign-out and unresolved-operation guards remain active.
- All student detail screens keep the five tabs. Reading selects Aralin; assessments select Laro. Switching roles rebuilds the shell rather than applying teacher updates to student controls. Private disclosure identifiers clear with session presentation state.

## Implementation and compatibility

`StudentWorkspace.gd` owns student presentation. `LearningWorkspace.gd` and `ActivityWorkspace.gd` retain navigation, requests, attempt identity and authoritative records. `WorkspaceFrame.gd` provides the compact student shell alongside the existing teacher shell. No public API, database schema, account policy, scoring rule or hosted configuration changed for this implementation.

All student destinations fill the available native window within Android safe areas and keyboard bounds. The illustrated header and navigation backgrounds span the width; their controls and the paper content remain centered within a maximum 720-pixel content width. Body gutters are 20 pixels normally and 16 on narrow displays. Navigation uses smaller edge padding on phones so all five labels remain on one line. Body/metadata readability floors remain 16/14 physical pixels rather than copying the browser's smallest labels.

The [reference map](../../design/student-remake-proposal/references.html) explains application of all four supplied UX/UI sets. Existing logo, courtyard, Addie, Fredoka and navigation artwork are reused with existing provenance; no new raster asset was generated. The design previews and prior source references remain available.

## Verification

The rendered `tests/student_remake.gd` suite covers seven screens at 320 × 500, 320 × 854, 390 × 844, 480 × 854, 720 × 1280 and 1200 × 800. It checks containment, fixed header/navigation, touch targets, reachable reading controls, optional help, larger text, assignment-only game groups, prerequisite/card navigation, zero versus practice, inline validation, private-state cleanup and role switching. It is registered in `pnpm test:native-desktop`.

Additional coverage comes from the existing Home focus/tap/swipe suite, speech mock tests and complete desktop accounts/learning/eight-game/offline/session/teacher acceptance runner. Detailed final results and captures are recorded alongside the native evidence under `prototype/output/`.

Earlier remake milestone: **5,835 checks passed across all 15 native suites**, including **443 student-remake checks**. Supplementary Home tap/swipe/focus checks passed 426 assertions, speech tests passed 49, and TypeScript checking passed. The historical [verification record](../output/student-remake-native/verification.json) is retained. See the [layout correction](STUDENT_LAYOUT_CORRECTION.md) for the new full-window checks and captures.

The full run at `output/native-acceptance/2026-11-13T04-21-12-153Z/` passed through session HTTP checks before an outdated cleanup assertion failed. That assertion was updated to exercise the current class-creation action and the form it opens. The corrected cleanup suite and remaining motion suite then passed separately; `verification.json` records the aggregate without rewriting the original failed run. Earlier diagnostics also caught and resolved student/teacher shell reuse and explicit report navigation being rejected by a stale-route guard. Account, game and teacher-report integration passed after those production fixes.

Run from `prototype/`, with no separately owned fixture on port 4181:

```powershell
pnpm test:native-desktop
```

Source-only design checks can also run directly:

```powershell
$env:LW_QA_OUTPUT = Join-Path (Get-Location) 'output/student-remake-native/design'
& ./.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe --path apps/student-godot --log-file (Join-Path (Get-Location) 'output/student-remake-native/design.log') --script res://tests/student_remake.gd
```

These are desktop renderer and fictional-fixture results. Physical Android keyboard/safe areas, speech service behavior, screen-reader review, learner usability and hosted readiness require separate acceptance. No deployment or physical-device acceptance is claimed.
