# Teacher navigation and read performance

13 November 2026 · Godot teacher workspace, desktop and Android source paths.

The signed-in teacher shell now survives route changes. Header, background,
navigation, and refresh status remain mounted; only the paper content changes.
Teacher content transitions take 100 ms and do not delay input handling.
Search and class/lesson filters update existing rows. Scroll, searches, lesson
filters, and report selections are retained per class and route. Layout responds
to viewport, keyboard, safe-area, and minimum-size changes instead of scanning
all teacher controls every frame.

## Read behavior

- `TeacherData.gd` caches only class lists, class workspace snapshots, and report
  queries in memory. Successful reads are fresh for 30 seconds. The cache retains
  at most five class workspaces and ten report queries, with least-recently-used
  eviction. Report keys include class, lesson, and filter selections.
- Navigation displays existing data immediately. Stale data refreshes in the
  background on a visit or application resume. Profile and guide navigation do
  not fetch class workspaces. **I-refresh** forces a new read and retries a failed
  report selection even when its first request did not succeed.
- Identical concurrent reads share a request. Read activity updates the compact
  refresh status without setting the global write lock. Uncached content uses
  skeletons. A refresh error retains the previous snapshot and offers retry;
  an initial failure does not imply that the teacher has no classes.
- Background responses do not rebuild open forms, private handoffs, dialogs, or
  focused controls. Changed list data waits until focus leaves its content area.
  Explicit navigation and existing unsaved-change guards still apply.
- Mutation start and confirmation invalidate affected snapshots and fence older
  in-flight reads. Complete class and draft responses patch cached records;
  other affected data is fetched again. Existing immutable operation IDs,
  uncertain-operation recovery, publication approval, and account guards remain
  authoritative. A late response cannot switch the visible class or destination.
- Explicit report selection opens Reports from Home or a lesson. Background
  report refreshes retain their original class, query, and destination checks.
- Cache and view state clear on sign-out, session invalidation, and workspace
  disposal. Password and credential responses never enter the read cache.

## Verification

Run commands from `prototype/`:

```powershell
pnpm test
pnpm build
pnpm test:native-desktop
```

The native runner includes `teacher_performance.gd`, which exercises real
navigation and cache/controller code with fictional data and a controllable
transport. It tests persistent chrome, zero-request warm navigation, concurrent
read deduplication, 30-second expiry, bounded cache size, class/report selection,
reversed class replies, mutation/session invalidation, refresh failures, private
handoff cleanup, scroll restoration, and focused form/button preservation.
Input-to-drawn-frame timing targets p95 below 100 ms both for warm navigation and
while a two-second stale-data refresh is in flight. Timing uses normal motion
and waits for drawn content to reach at least 15% opacity; it does not count an
invisible first frame as visible content.

If another local task owns the default fixture port, use an isolated port:

```powershell
$env:LW_FIXTURE_PORT = '4194'
pnpm test:native-desktop
Remove-Item Env:LW_FIXTURE_PORT
```

This changes only the fictional fixture listener and generated test entry scripts.
The default remains 4181; production clients and authentication are unchanged.
The runner never stops an unrelated fixture process.
`LW_NATIVE_SUITES` can select comma-separated suite names for a focused rerun;
the resulting report explicitly records the selection and whether it was full.

Timing evidence is generated in `output/teacher-performance/report.json` and
native suite reports/captures in `output/native-acceptance/`. Six-size teacher
layout captures are under `output/teacher-workspace/`. Before the change, source
inspection showed two serial reads per data-tab visit; warm navigation now makes
zero reads. No pre-change runtime latency measurement is claimed.

A rendered development-desktop run passed all 80 performance/regression checks:
warm navigation p95 **53.8 ms**, navigation during a two-second refresh p95
**56.8 ms**, and **zero network requests** for 40 warm tab switches. This used
Godot 4.7.2's Compatibility renderer with normal motion enabled. The service
suite passed 68 tests; the production build and TypeScript checks passed.
All 15 native suites passed across completed runs, totaling **5,836 assertions**.
The offline/session harnesses were adjusted to retain the selected fixture URL
when replacing or creating backend instances, then rerun independently. The
[combined acceptance record](../output/teacher-performance/acceptance.json)
links each successful suite's evidence and the final normal-motion timing run.

These are local fictional-data measurements. Hosted service latency and physical
Android responsiveness require separate acceptance; no Android device was
attached during this work. No hosted deployment or database change is needed
for this client improvement.
