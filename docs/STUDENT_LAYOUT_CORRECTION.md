# Student layout and empty Home correction

13 November 2026 · Native Godot presentation correction.

The reported screenshot exposed two implementation mismatches: Home was limited to a centered 414 × 800 phone frame, while task screens used a separate size cap, and a class with no lessons still used the old bordered empty-state card. The correction applies the confirmed full-window sizing policy to the student workspace.

## Delivered changes

- Every student destination fills the available window, accounting for Android safe areas and keyboard overlap. The outer phone bezel, rounded outer frame and separate Home/task caps are removed.
- The courtyard, paper and bottom-bar backgrounds span the window. Header controls, content and navigation stay bounded and centered on larger displays, with a maximum 720-pixel content width. Reading and other body content use 20-pixel side gutters, reduced to 16 on narrow windows. Scrollbar space is included in those physical gutters.
- The header and navigation remain stationary as the paper scrolls. Long greetings wrap above the content without crossing Addie. Navigation labels remain on one line with at least 44-pixel targets.
- Empty Home uses the existing book illustration, “May darating na kuwento,” a short explanation and “Suriin muli.” The composition centers in the remaining area when it fits and scrolls on short displays. It has no artificial lesson trail, next lesson or assessment.
- Loading, connection errors, an unavailable class and a games-only class remain distinct. A failed read is not presented as a confirmed empty class.
- Container sizes derive from the actual window/safe area, rather than transient minimum sizes. Layout changes settle after resizing; refreshing Home restores its scroll position within the available content range.

No account, scoring, API, offline-storage, recovery, publication or hosted configuration contract changed. The correction does not investigate or alter the real student's class content. Existing proposals and all four UX/UI reference folders remain preserved.

## Verification and review

The student suite tests empty and populated Home at 320 × 500, 320 × 854, 390 × 844, **480 × 854 matching the reported window**, 720 × 1280 and 1200 × 800. It also covers the five destinations, reading/overview and activity/password/result details; same-view resizing from wide to narrow; bounded content; fixed chrome; one-line navigation labels; reachable retry; optional help; larger text; distinct operational states; record separation; name validation; and role switching.

The existing Home suite checks real taps, swipes, keyboard focus, long names, pending-operation guards and valid scroll restoration. The complete native runner also covers accounts, student/teacher switching, all eight modes, official result/report agreement, offline recovery, sessions and teacher regressions.

Screenshots are actual Godot renderer output using fictional local data. Visual review includes the reported 480 × 854 empty state, 320 × 500 scrolling, and populated/empty wide layouts, compared with the [remade proposal](../../design/student-remake-proposal/index.html) and [reference map](../../design/student-remake-proposal/references.html). Updated results and the gallery are kept under `prototype/output/student-layout-correction/`.

Final result: **6,512 checks passed across all 15 native suites**, including **1,119 student layout checks**, with **426 supplementary Home interaction checks** and a passing TypeScript check. Open the [corrected native gallery](../output/student-layout-correction/index.html) and [verification record](../output/student-layout-correction/verification.json).

The first native run passed navigation and student checks but timed out in the teacher viewport harness. That harness now waits for resize events and the presentation system's 120ms physical-font pass; its geometry assertions were retained. All remaining 13 suites then passed in a separate isolated fixture run on port 4187. The verification record links each suite to its original evidence; failed diagnostics are preserved rather than overwritten.

Restart an already-running Godot app to load the corrected scripts.

Run from `prototype/`:

```powershell
pnpm test:native-desktop
```

The runner can use an isolated loopback fixture port via `LW_FIXTURE_PORT`. It stops only its own processes. Hosted readiness, physical Android keyboard/safe-area behavior and learner usability remain separate acceptance gates.
