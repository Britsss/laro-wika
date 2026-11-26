# Teacher viewport layout

29 October 2026 · Native Godot application

Teacher account screens and teacher Home fill the available viewport rather than
centering a physical 414 × 800 frame. Their existing 414-unit designs scale with
the application's 720-unit canvas, with a physical scale floor of 1 to preserve
44px touch targets. Artwork and paper span the viewport; wide layouts center the
form, Home content, header composition, and Home navigation in a readable rail.
Student Home retains its existing layout.

`TeacherLayout.gd` calculates the safe area and keyboard exclusion once for the
teacher entry frame, teacher Home, and embedded teacher confirmations. Other
teacher workspace routes already use the full canvas. Their keyboard layout now
reveals the focused field. Confirmation dialogs use canvas coordinates when
embedded and enforce a 44px physical button height.

## Local verification

Run the bundled Godot 4.7.2 console executable with
`--path apps/student-godot --script res://tests/<name>.gd`:

- `teacher_polish`: account screen matrix, errors, keyboard inset, password eyes,
  keyboard/pointer activation, and loading behavior.
- `teacher_home_polish`: Home geometry, fictional states, navigation, and loading.
- `teacher_viewport`: populated Home, classes, lessons, reports, profile, editor,
  preview, publication review, report detail, and confirmation dialog bounds.
  Also captures teacher and student sign-in at 480 × 854 for comparison.
- `student_home_polish` and `landing_flow`: student/shared layout regressions.

The teacher matrices cover 320 × 500, 320 × 854, 390 × 844, 480 × 854,
720 × 1280, and 1200 × 800. Reports and rendered captures are under the ignored
`output/teacher-polish`, `output/teacher-home-polish`, and
`output/teacher-viewport` directories. Captures use fictional local data only.

Desktop-rendered checks include simulated keyboard exclusion on teacher account
screens. Physical Android safe areas, actual soft keyboards, and device lifecycle
acceptance still require device validation. These checks make no hosted-backend
readiness claim.
