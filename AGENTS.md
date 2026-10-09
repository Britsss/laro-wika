# Working agreement for Laro’t Wika

## Authority and scope

- Read `README.md`, `docs/STATUS.md` and the relevant product/design document first.
- The user’s current instructions take priority. This is the successor project; legacy plans are evidence, not an active queue.
- Keep `C:\Dev\1.0BETA`, `C:\Dev\3.2` and `C:\Dev\LW_Upload` read-only while working on this successor unless the user explicitly requests a bounded change there.
- Work on one active delivery item at a time. Put new ideas into the deferred list rather than expanding the current item.
- Platform and production framework remain undecided until the recorded architecture/feasibility decision. Supabase is the owner-designated development target in `docs/ENVIRONMENTS.md`; do not treat recorded settings as verified or the link as authorization to change backend data.

## Student and teacher experience

- Grade 6 learners are the primary design audience; student usability and useful Filipino practice lead decisions.
- Preserve approved legacy design decisions as the starting reference. Clearly identify proposed changes and record owner visual review separately from implementation checks.
- Maximize useful generated artwork through a consistent art guide, reusable layers and provenance records. Finish representative Home, reading and gameplay states before producing full asset, icon or animation libraries.
- Keep dynamic text, answer choices, scores and interactive controls separate from decorative artwork.
- The teacher workspace should be clear and efficient while sharing the brand.
- Preserve teacher-managed Student IDs, class ownership, private results and server-controlled official scores. A reading lesson may be published without a game.

## Data and evidence

- Use fictional data for the HTML prototype. Do not connect it to production or silently inherit legacy service configuration.
- Use a designated disposable/staging environment for later integration checks. A separate source folder is not an isolated backend.
- Inspect base schema plus ordered migrations before making backend assumptions. Rehearse a canonical installation and unique migration ordering in the successor.
- Keep practice, reading completion and first-response assessment outcomes distinct. Retries must not create duplicate official operations; uncertain saves must remain visibly uncertain.
- Keep the manuscript as a research/parity reference. Do not rewrite it or invent evaluation results.
- Distinguish source inspection, local fixtures, authenticated staging tests, physical-device tests, owner acceptance and learner usability research.
- Visible interface changes need inspected runtime captures at 720 × 1280 and 480 × 854, including relevant long-text, error, focus and touch states. Record desktop teacher evidence if that surface is included.

## Delivery

- Update `docs/STATUS.md` with changed files, actual checks, limitations and exactly one next action.
- Match checks to the changed behavior. Add meaningful automated checks as implementation appears; do not imply tests exist because a template mentions them.
- Do not commit secrets, signing keys, temporary credentials, real learner records, local session files or private manuscript material.
- Keep public publishing, production data migration, deployment and recurring automations outside ordinary planning/local implementation unless the user authorizes them.
