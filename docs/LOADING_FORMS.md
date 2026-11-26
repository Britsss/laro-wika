# Native loading forms

13 November 2026 · local Godot desktop verification.

The grey input blocks came from setting `LineEdit.editable` or `TextEdit.editable` to false without an authored `read_only` style. Godot fell back to its default grey surface. Busy buttons also used faded disabled styles, making a pending request look like an unavailable form.

`Presentation.busy_appearance` temporarily retains the control's normal surface and text/icon ink during a request. Controllers still disable buttons and lock edits; the existing status text, spinner and pending action label communicate progress. Original theme overrides are restored afterward, including controls that must remain disabled for validation, approval or workflow restrictions. Entered text is preserved.

The source audit found two shared request-lock handlers:

- `Main._set_busy`: student/teacher sign-in, signup, email verification/resend, recovery, class-code confirmation and password changes. Teacher entry fields already had an authored read-only surface; they now also receive consistent pending text/button treatment.
- `LearningWorkspace._set_busy`: teacher and student workspaces, class search/create/settings, lesson and game editors, publication selectors/approval, reports, profiles and native student-account forms. Header and tab buttons use the same temporary treatment. Newly built workspace fields/buttons also respect an existing busy state.

Other `disabled` assignments for answer validation, committed answers, publication approval and resend cooldown retain their existing unavailable-state behavior outside requests. No whole-form modulation or loading overlay was found; animation modulation is separate from the grey field issue.

When the teacher's class-dependent routes have no cached class or workspace data, `refresh` now renders the existing loading card and skeletons before fetching. It waits for the response before showing an empty account or class creation form. Cached screens remain visible during refresh.

Verification from `prototype/`:

```powershell
& ./.tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe --path apps/student-godot --log-file ../../output/loading-forms.log --script res://tests/loading_forms.gd -- --capture
```

The regression passed 281 checks covering repeated busy transitions, readable single/multiline fields, preserved drafts, locked actions, restored theme overrides, unavailable-action restrictions, and delayed empty-class responses on Classes/Lessons/Reports. Screenshots are written to `output/loading-forms/` and were visually inspected. The existing `tests/teacher_workspace.gd` suite also passed 1,859 checks across six viewport sizes, including navigation, publication approval and locked class selection. This uses fictional local state without hosted requests; it does not establish hosted or Android-device readiness.
