# Laro’t Wika product brief

Status: proposal for owner review. Updated 9 October 2026, Asia/Manila.
This document specifies intended behavior; it is not implementation or acceptance evidence.

## Product promise

A Grade 6 learner can understand what to do, enjoy practising Filipino, and recover from mistakes with growing independence.

The student experience is the product’s central design priority. An illustrated learning world should help learners understand the activity, find their next step and recognize progress. Teachers need a quieter workspace for preparing lessons, managing their own classes and understanding private results.

## People and needs

| Person | Need the first proposal must address |
| --- | --- |
| Grade 6 learner | Read an assigned lesson, understand a short activity, get useful feedback and continue without avoidable confusion. |
| Teacher | Prepare and publish suitable content, manage Student ID accounts for their classes and see trustworthy outcomes. |
| Project owner | Review a concrete student experience before selecting a production platform or expanding scope. |

Reading confidence, device familiarity, connectivity and classroom conditions need discovery. They are not assumed uniform across learners.

## Confirmed direction

- Preserve teacher-managed Student IDs, class ownership, private learner results and server-controlled official scores.
- A published lesson requires reading content; a game is optional. Reading-only lessons remain first-class experiences.
- Build from the approved legacy visual direction and C02–C06 decisions. A rewrite does not silently reopen accepted designs.
- Use generated artwork extensively where it helps the experience, with consistent references and recorded provenance.
- Keep text, answer choices, focus, controls and state labels in the interface, independently of artwork.
- Treat the beta as a reference for requirements and lessons learned; inherited test reports do not validate the successor.

## First prototype boundary

The proposed medium is interactive HTML with fictional data and simulated service behavior. The production platform, framework and hosting remain undecided. Supabase is the owner-designated development backend in [the environment record](ENVIRONMENTS.md); schema, access policies and production architecture remain to be designed and verified.

Student priority: Home → assigned reading → optional three-question Pili-salita activity → feedback → result → progress.

Supporting teacher story: select an owned class → prepare reading and optional activity → preview → publish to that class → inspect a private report.

Include a reading-only lesson, an incorrect answer with explanation, supported practice retry, no available lesson, long Filipino text, loading, an expired session and an uncertain result save. Simulated confirmation must be labelled as demonstration behavior.

The prototype is a review artifact. It must not provision accounts, connect to the inherited backend or claim real persistence, authorization or official scoring.

## Observable acceptance goals

| Promise | Proposed observation | Evidence required later |
| --- | --- | --- |
| Clear next step | Learner identifies the assigned lesson and starts reading. | Supervised usability notes, including assistance and hesitation. |
| Useful feedback | Learner can explain the relevant clue and choose the next action. | Observed response to an incorrect answer and hint. |
| Comfortable interaction | Text, answers and controls remain usable at both review sizes. | Inspected browser captures at 720 × 1280 and 480 × 854, including long text, focus, touch and errors. |
| Truthful progress | Reading completion, practice and confirmed assessment outcomes have distinct labels. | Prototype scenario review; authenticated service/report agreement later. |
| Safe recovery | An uncertain save can be reconciled without a duplicate official attempt. | Prototype walkthrough; later controlled interruption and replay tests. |
| Appropriate visual style | Learners can describe what feels appealing, confusing or too young. | Learner feedback and separate owner visual review. |

These are evaluation goals, not achieved results or claims of learning effectiveness. Set measurable thresholds after the first observation round and before production acceptance.

## Review approach

Arrange appropriate school/guardian permission and learner assent before supervised learner review. Use fictional accounts and collect only the observations needed to improve the design. Teacher review checks content suitability; small usability rounds do not establish educational efficacy or manuscript findings.

## Decisions still open

- Target devices and first-release platform, including installation and connectivity expectations.
- First-release activity modes, curriculum/content scope and assessment/retry policy.
- Monthly operating budget, support owner and release timeline after technical proof.
- Final successor artwork selection, reuse rights and any proposed changes to approved compositions.

Additional modes, speech scoring, broad offline synchronization, social features and a full animation/icon library stay deferred until the first experience is reviewed.

## Review handoff

Use [the system blueprint](SYSTEM_BLUEPRINT.md) and [asset direction](ASSET_DIRECTION.md) to review one coherent classroom story. Record owner decisions before expanding the HTML proposal. No implementation, learner test, backend check or device acceptance is claimed here.
