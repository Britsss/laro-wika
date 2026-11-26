# Teacher Home polish

24 October 2026 · native Godot Home only.

Teacher Home now uses the proposal's centered 414 × 800 maximum frame, 176 px greeting header, 78 px navigation, green class selector, next-action card and compact classroom shortcuts. Long names grow the header; the paper area scrolls independently. First-class setup opens the existing class form. Grade and school year appear only when supplied by the existing class data. Roster creation still uses the web companion.

The proposal files, student Home, other teacher screens and backend contracts remain intact. This is a local UI delivery; it does not establish hosted Supabase or physical Android readiness.

Run the focused fictional-data check from the prototype root:

```powershell
& '.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --script res://tests/teacher_home_polish.gd --log-file "C:/Laro't Wika/prototype/output/teacher-home-polish/runtime.log"
```

The harness supplies fictional workspace data and overrides refresh to avoid backend requests. It covers six viewport sizes, Home states, frame geometry, stationary navigation, touch targets, scrolling, route actions and pending/busy behavior. Results and native captures are written to ignored `output/teacher-home-polish/`. Existing student Home and teacher entry harnesses provide regression checks.

Review `before-480.png` (archived pre-change capture), `home-480x854.png`, `no-class-480x854.png`, and the long-name/short-screen captures. The fixture badge is intentionally retained in fixture runs; `fixture-390x844.png` shows that variant.

Verification: teacher Home 1,410 assertions, student Home 428 assertions, and teacher entry 741 assertions passed with zero failures. Native captures were visually reviewed. No physical Android device or hosted backend was used for these UI checks.
