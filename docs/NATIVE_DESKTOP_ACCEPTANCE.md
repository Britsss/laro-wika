# Native desktop acceptance

8 November 2026 · desktop Godot 4.7.2 · fictional loopback fixtures only.

This milestone checks the implemented accounts and learning workflows before hosted and Android acceptance. Automated native checks and inspected rendered captures are distinct from hands-on mouse/keyboard acceptance. A successful local run does not establish email delivery, hosted readiness or classroom readiness.

## Recorded result

The run at `output/native-acceptance/2026-11-07T23-49-45-502Z/acceptance.json` passed all **1,085 assertions**: accounts 554, learning 290, eight games/report detail 179, isolated sessions 26, HTTP sessions 10, private-state cleanup seven and motion 19. TypeScript and the production portal build passed; Vite retained its existing large-chunk advisory. Native runs retained the Windows certificate-store warning, which is not evidence about hosted TLS. Initial sandbox attempts also encountered user-log-path and child-process restrictions; the complete successful run used normal process access and explicit evidence log paths.

Representative captures were visually reviewed at all five requested sizes, including narrow login, teacher verification, larger reading text, pending save recovery, activity completion, teacher Home and the generated student's report detail/scroll-to-return action. No blocking product defect was demonstrated. Changes are limited to the repeatable runner, additional report-detail acceptance checks, configurable game evidence output and documentation. The intermediate failed report-detail test selected the seeded student; the corrected test selects the generated student and passes. Keep that failed run as diagnostic history.

## Repeatable automated run

From `prototype/`, with dependencies and the bundled Godot 4.7.2 installed:

```powershell
pnpm test:native-desktop
```

Stop any existing fixture first. The runner refuses an occupied loopback port 4181, starts a new disposable fixture for each account/learning/game/HTTP-session journey, and terminates only processes it creates. It never reads hosted credentials or the hosted operation ledger. Do not run another fixture journey concurrently.

The occupied-port refusal was also exercised against an independently owned local listener: the runner exited with failure as expected and left that listener running. Evidence is `output/native-acceptance/occupied-port-guard.json`.

The runner generates the existing source-only eight-mode test content, then runs accounts, learning, eight games, isolated sessions, HTTP sessions, private-state cleanup and motion. Rendered suites use the real compatibility renderer; session/state-only suites run headless. Each command has a timeout. Missing assertion reports, failed assertions and nonzero exits fail the run.

Each run writes `output/native-acceptance/<UTC timestamp>/acceptance.json`, suite logs/captures and a compact `representative/` gallery. Timestamp folders preserve prior evidence and prevent stale reports from counting as a new pass. `automated_passed` covers only those suites; `manual_interaction` remains `not_verified_by_this_runner` even when every suite passes. All generated evidence is ignored by source control.

## Review and acceptance criteria

- Accounts: student login, required password replacement and class confirmation; teacher signup, wrong/correct fixture code, recovery, sign-out, user switching and stale-response cancellation. Check inline feedback, focus, password visibility, back navigation and duplicate-submit prevention.
- Learning: teacher class creation, authoring and publication; student reading/glossary/larger text, eight activity modes, confirmed progress and teacher reporting, including a genuine zero score and separate ungraded practice.
- Resilience: interrupted saves retain their operation IDs; status checks reconcile them without inventing a new write. Expired/reset sessions are rejected. Sign-out clears private workspace/editor/activity state.
- Presentation: inspect 320×500, 390×844, 480×854, 720×1280 and 1200×800. Required actions must be reachable by scrolling, text and error feedback readable, and long names/empty states usable. Reduced-motion checks cover presentation behavior only.

The visual review consults all three `design/ux-ui-reference/part-*` guideline sets and `clean-design-tips`, including original examples for inline validation, bounded fields, completion feedback and prominent actions. Preserve the established artwork, palette and account priorities.

## Hands-on pass still required

The Godot window launched on the interactive Windows desktop, but computer-use capture failed with `FrameArrived timed out: timed out waiting on channel`; activation and a fresh-window retry failed with `window capture timed out: timed out waiting on channel`. No mouse/keyboard journey is claimed from that attempt.

For a subsequent hands-on review, start a fresh `pnpm fixture`, then run `tools/run-godot.ps1 -Fixture` in a second terminal. Use only the fictional accounts documented in `ACCOUNTS.md`. The fixture teacher code is `12345678`; it does not send email.

1. Enter an incorrect student password, correct it, replace the initial password and confirm class code `BUKAS6`. Check keyboard traversal, password visibility, scrolling and returning between entry steps.
2. Sign out and exercise fictional teacher signup/code/recovery. Create a class, return to the seeded class and publish a short lesson. Verify the class selection before publishing.
3. Sign out, use the student account with its replacement password, read and complete available activities, then inspect progress. Review all eight-mode controls using the source-only generated content where needed; generated drafts remain unapproved curriculum material.
4. Return as teacher, select the lesson and scroll to the student report. Confirm scores and ungraded labels match the student result. Open student details and return.
5. Repeat representative screens at the five review sizes. Check long content, reduced motion, loss/restoration of the fixture connection and sign-out while recovery is pending. Close/reopen the desktop app and confirm it requires sign-in.

Save redacted captures and a per-scenario pass/fail record beside the automated run. Record blocked scenarios explicitly; do not turn them into passes based on harness coverage.

## Deferred gates

Controlled-inbox signup/recovery, hosted two-teacher isolation, deployed roster imports, physical Android networking/Keystore/soft keyboard/safe areas/speech and teacher curriculum approval remain separate pending gates. Desktop sessions intentionally remain memory-only. No new product API, database migration or hosted deployment is part of this milestone.
