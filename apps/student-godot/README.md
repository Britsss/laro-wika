# Native accounts and learning

The [teacher navigation improvements](../../docs/TEACHER_PERFORMANCE.md) keep the signed-in shell mounted, reuse session-only class/report data, and refresh stale content without locking navigation. Performance and delayed-response checks are included in native desktop acceptance.

The [remade student workspace](../../docs/STUDENT_REMAKE.md) implements the latest after-login proposal in native Godot: compact student chrome, optional reading help, grouped games/progress, completion before answer review, and profile settings. Existing account, scoring and recovery controllers remain authoritative. Its rendered regression suite is included in `pnpm test:native-desktop`.

The [student layout correction](../../docs/STUDENT_LAYOUT_CORRECTION.md) makes all student screens fill the native window, bounds wide-screen content, and replaces the old no-lessons card with the illustrated empty Home state. Its checks include the reported 480 × 854 window, short screens and live resizing.

Connected account acceptance: see [hosted signup/recovery, two-teacher isolation and private-ledger instructions](../../docs/CONNECTED_ACCOUNT_ACCEPTANCE.md). Inbox delivery, actual native interaction and hosted HTTP results are recorded separately; missing access remains a blocked gate.

Desktop regression/acceptance: run `pnpm test:native-desktop` from `prototype/` with no existing fixture on port 4181. It creates fresh fictional fixtures per journey and saves timestamped reports/captures under `output/native-acceptance/`. See `docs/NATIVE_DESKTOP_ACCEPTANCE.md` for results, the separate hands-on checklist and remaining hosted/device gates.

The Grade 6 extension now implements eight activity modes, mode-specific native editing, protected results/practice and class lifecycle/report filters locally. See `docs/GRADE6_COMPLETION.md` at the prototype root. Run `pnpm content:review`, start a fresh `pnpm fixture`, then `tools/run-godot.ps1 -VerifyEightGames`. The eight original starter drafts remain hidden from the approved library until teacher/curriculum review. Hosted and physical Android acceptance remain pending.

Motion polish adds gentle courtyard effects, tactile controls, navigation fades and acknowledged-result celebrations. **Bawasan ang galaw** is available on Welcome and both profiles; it stores only a device-local boolean. See [motion specification and recordings](../../../design/motion-proposal/README.md) and [verification limits](../../../design/motion-proposal/verification.md). The source-only `tests/motion_flow.gd` harness checks motion lifecycle and records review frames when `LW_QA_OUTPUT` is set.

Open `project.godot` in **Godot 4.7.2 stable**, using GDScript and the compatibility renderer. The target is Android phones/tablets. Alongside native account entry, the illustrated signed-in workspaces now support teacher lesson authoring/publication, student reading with glossary and larger text, optional Pili-salita, recorded progress and class reports. See [learning setup and contracts](../../docs/LEARNING.md).

From the prototype root:

```powershell
.\tools\run-godot.ps1
```

For the fictional loopback backend, start `pnpm fixture` first, then run `tools/run-godot.ps1 -Fixture`. Test-only student: `sample.learner` / `FictionalStudent!2026`; teacher: `teacher@example.test` / `FictionalTeacher!2026`. These are disposable test identities. The fixture flag is disabled in exported templates.

For hosted development, set the public URL/key in `config/public.cfg`, or use `LW_SUPABASE_URL` and `LW_SUPABASE_PUBLISHABLE_KEY` for a source run. The public config is explicitly included in Android exports. No server secret belongs in this project. The teacher portal URL must be reachable from the actual device; phone loopback does not point to the development PC.

Android sessions use the Keystore/AES-GCM plugin; Windows x64 sessions use a DPAPI GDExtension. Both restore only after server validation. Build the Windows DLLs once with `tools/build-windows-session.ps1 -DownloadCompiler` from `prototype/` before opening a fresh checkout. Fixtures, other desktop platforms and all password fields remain memory-only. See [Windows build and verification](../../docs/WINDOWS_SESSIONS.md) and `docs/CONNECTED_PILOT.md` for session behavior and remaining hosted/device limits.

`tests/account_flow.gd` is a source-only fixture harness. It exercises the account journey and captures 720×1280, 480×854 and 1200×800 runtime frames; it is excluded from the APK. Restart the fixture backend before each full native run because the test changes its fictional learner's password.

The illustrated entry screens use the saved design proposals. New fixture imports confirm class membership with code **BUKAS6** after changing their password. Fictional teacher email codes are **12345678** in the source-only fixture. See docs/ENTRY_FLOWS.md for the expanded contracts and hosted configuration requirements.

Run `tools/run-godot.ps1 -VerifyLearning` from the prototype root for the connected native learning journey and six-size screen matrix. Restart the disposable fixture before a full run. Signed-in navigation uses `LearningWorkspace.gd` and `WorkspaceFrame.gd`; artwork provenance is recorded in `assets/PROVENANCE.md`.

