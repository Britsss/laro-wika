# Native modal notifications

Implemented 12 November 2026 following the user's decision to use modals for notifications in both native roles. This supersedes the initial inline-error/banner recommendation. The teacher web companion retains its existing presentation.

## Presentation policy

| Event | Native presentation |
| --- | --- |
| Missing or invalid values, password requirements/mismatch | One grouped validation modal; highlighted fields, no duplicate inline errors; acknowledgment focuses the first invalid field. |
| Incorrect credentials | Error modal, keeping username/email and password ambiguous. |
| Explicit duplicate-email rejection | Error modal with sign-in and recovery actions. Never infer account existence from a successful signup response. |
| Invalid/expired email code or class code | Error modal and affected-field highlighting. |
| Resend cooldown, request limits, connection/service failure | Information, warning or error modal; countdown/loading stay in the page. |
| Code request accepted | Information modal with neutral recovery wording; acceptance does not assert delivery. |
| Email/code verified, password changed, class joined | Confirmed success modal at the resulting screen. |
| Profile saved; class created, renamed, archived/restored; student access changed | Success modal after service confirmation. |
| Provisioning/reset completed | Success modal followed by private credentials; no passwords repeated in notifications. |
| Duplicate username or invalid student details | Grouped validation modal after native review. |
| Draft saved, content copied or publication confirmed | Success modal; existing versions and operation IDs remain authoritative. |
| Save, provisioning, reset or lifecycle outcome unknown | Required recovery modal with status check/continuation of the same request. Sign-out requires confirmation; cancelling sign-out restores recovery. |
| Session expired/revoked | Clear private state, return to sign-in and show one priority warning. |
| Leaving unsaved edits or unsubmitted answers | Confirmation with explicit leave/stay actions. |
| Leaving/signing out from one-time password handoff | Confirmation before clearing credentials. Background/expiration cleanup still clears them immediately. |
| All eight game modes and legacy Pili-salita answer feedback | Required feedback modal with explanation and next-question/results action. Results/review pages remain available. |
| New achievements | Deduplicated celebration modal after answer feedback. |
| Glossary/help | Information modal with Close. |
| First microphone use | Disclosure confirmation followed by device permission. |
| Speech-recognition error | Error modal once per recognition request. Listening/progress and reviewable transcript results stay in the panel. |
| Loading, empty lessons/games/progress, ordinary navigation/sign-in | Page content; no extra acknowledgment modal. |

## Shared presenter

`Notifications.gd` is an autoload used by entry screens and the signed-in workspace. `NotificationSurface.gd` uses four layouts on a warm Fredoka surface with purple student actions and green teacher actions. Notices pair a heading with a context icon, confirmations put the consequence before the actions, answer feedback highlights the explanation, and earned milestones use badge artwork when available.

The interface accepts owner, kind, title, message and optional action/cancel labels and callbacks, required-action flag, event ID, deduplication flag and intentional-navigation persistence flag. Callers can supply a context cue, timeout state, or earned badge ID for presentation.

One modal is visible at a time. Queue entries belong to the live originating screen. Repeated open events are suppressed; once-only feedback/award events are tracked until session reset. Stale screens and destroyed owners discard notifications without callbacks. Explicit success notifications can survive intentional destination navigation. Sign-out and expiration reset the presenter and private state.

Keyboard focus stays inside the modal and returns to the invoking control. Action labels wrap and have at least 48px physical touch height. Android Back/Escape cancels ordinary confirmations but cannot bypass required recovery/answer feedback. Backdrop clicks do not dismiss. Text is immediately readable, including with reduced motion.

Presentation does not pause/reset assessment timing. Existing server-authoritative pause/resume and immutable-operation recovery remain in control. Private passwords and student records are never copied to modal diagnostics or logs.

## Local verification

The dedicated `res://tests/notifications.gd` suite covers grouped validation, credential/duplicate-email errors, all seven variants, both roles, 320/390px and tablet layouts, long-message scrolling, two-action dialogs at 320x500, focus isolation/restoration, Tab, Back, backdrop clicks, repeated confirmation, queue deduplication, stale-screen cleanup, success navigation, private handoff, pending-recovery cancellation, all eight game feedback actions/timer preservation and priority session expiry.

Rendered evidence: ignored `output/notifications/`. Run from `prototype/`:

```powershell
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --path apps/student-godot --script res://tests/notifications.gd
node --import tsx tools/verify-native-desktop.ts
```

The native acceptance runner includes notifications and fresh fictional fixtures for account, learning, eight-game and native-completion journeys. Existing entry/achievement/read-aloud assertions inspect modals and explicitly acknowledge notices before subsequent interactions.

Recorded local results:

| Suite | Passed checks |
| --- | ---: |
| Complete native desktop acceptance (nine suites, including 185 notification checks) | 1,322 |
| Teacher entry and interaction matrix | 1,003 |
| Teacher workspace/confirmation viewport matrix | 688 |
| Achievements and recovery presentation | 129 |
| Read-aloud and microphone feedback | 54 |

Full regression report: `output/native-acceptance/2026-11-12T06-50-30-403Z/acceptance.json`. The final compact-height adjustment also passed the dedicated 185-check rendered notification suite and 688-check viewport matrix. Short acknowledgments fit their content; long text scrolls within the bounded dialog. Godot's editor import found no script parsing errors.

These are local native desktop/fictional-fixture checks. They do not establish physical Android accessibility/keyboard/device acceptance, hosted mail delivery or hosted readiness. No backend configuration, migration, web companion behavior or deployment changes are part of this feature.
