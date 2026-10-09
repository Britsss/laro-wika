# Laro’t Wika asset direction

Status: proposed successor asset plan. Updated 9 October 2026, Asia/Manila.
No new artwork has been generated, copied, approved or licensed by this document.

## Purpose and inherited direction

Generated artwork should give Grade 6 learners a recognizable learning world while helping them understand content, navigate, receive feedback and recognize progress. Decorative density must leave reading and answering comfortable.

Begin from the legacy’s owner-approved references and C02–C06 decisions: a friendly school setting, courtyard/world composition for Home and the lesson path, quieter reading/activity surfaces, purple learner identity, green teacher identity, warm surfaces and the existing logo/type direction. Review font and artwork reuse rights before bringing files into the successor.

Addie remains the primary guide. Christian, Jeremiah, Lein, Irah and Mariella have existing visual references; names do not establish biographies, voices or new gameplay mechanics. Preserve the approved character appearances and proportions. The beta’s references and render history require a reviewed selection; they are not automatic successor approval.

## One consistent visual specification

- Record reference images, palette/tokens, line weight, proportions, lighting, shading, camera perspective and clear-space rules.
- Maintain character identity across poses; do not regenerate each screen as an unrelated illustration.
- Use reusable environment, character and decorative layers with known anchor points and crop behavior.
- Reserve calm areas for reading and answer choices; adapt scenery crops without hiding meaningful content.
- Keep teacher views practical, with restrained artwork and clear form/report hierarchy.
- Review cultural and classroom details with the owner/content reviewer; visual plausibility is not factual or curriculum evidence.

## Interface and artwork boundary

Render instructional text, answers, buttons, focus outlines, progress values and saved/error labels as actual interface elements. Artwork may decorate a control, but must not contain its only label, state or touch target. Provide useful alternative text for meaningful illustrations and keep purely decorative assets out of the reading order.

Do not bake exact lesson text, scores, usernames or Student IDs into generated images. Audio/motion must be controllable, and reduced-motion behavior needs review before animation expands.

## Small pilot before the full library

First compose Home, one reading scene, one Pili-salita question, an incorrect-answer/help state and a result/progress state. Prove the assets and native controls work together before producing every location, pose, collectible or icon.

| Proposed asset ID | Purpose | Proposed format | Status |
| --- | --- | --- | --- |
| env-school-home-01 | Establish the school world with clear space for the next lesson action. | Layered source; optimized opaque runtime image. | Proposed; reference selection pending. |
| char-addie-guide-01 | Welcome and point toward the next step without covering controls. | Transparent PNG source; runtime derivative after platform choice. | Existing references to review; successor export pending. |
| char-addie-encourage-01 | Support an incorrect-answer explanation without shaming the learner. | Transparent still with consistent scale/anchor. | Existing references to review; successor export pending. |
| story-reading-01 | Clarify the situation in the fictional reading example. | Opaque illustration, separated from all text. | Proposed; content brief pending. |
| decor-activity-01 | Give the Pili-salita scene identity around a calm answer area. | Transparent decorative layer. | Proposed; representative layout pending. |
| reward-lesson-01 | Recognize a learning milestone without obscuring progress details. | Transparent still; short motion only if reviewed. | Proposed; reward meaning pending. |

These IDs describe candidates, not files that already exist in the new repository. A full icon family, character animation pack and collectible catalogue remain deferred.

## Asset register and provenance

Create one manifest entry per accepted asset and its derivatives:

| Field | Record |
| --- | --- |
| Identity | Stable asset ID, version, purpose, owner and intended screens/states. |
| Origin | Generated, original, licensed or reused; reference identifier and recorded reuse basis. |
| Generation | Tool/model if known, creation date, prompt/version, reference IDs and relevant generation settings. |
| Source / export | Reviewed source path, derivative path, dimensions, transparency, crop/anchor and file hash. |
| Delivery | Runtime format, measured byte size, fallback, loading priority and platform compatibility. |
| Accessibility | Meaningful/decorative classification, alternative text and motion alternative where relevant. |
| Review | Proposed / generated / reviewed / accepted / superseded, reviewer, date and decision. |

Keep private source references and personal data out of prompts and repository entries. A generated output does not automatically establish reuse rights for its reference material. Retain provenance needed for a deliberate review.

## Acceptance and delivery

Check visual consistency, anatomy, unwanted text, transparent edges, contrast against the actual UI, crop behavior and alignment. Inspect rendered scenes at 720 × 1280 and 480 × 854, including long Filipino text, focus and error states. Record owner visual review separately from those browser checks.

Measure asset weight and loading on the chosen target before setting production budgets. Use stills and appropriate resolution first; animation, high-resolution sources and runtime derivatives have different storage/delivery needs. Decide whether large masters belong in Git, Git LFS or separate managed storage before committing them.

This plan records no learner preference results, generated-asset acceptance, runtime captures or device performance evidence. The initial pilot should answer whether the illustrated world is coherent, age-appropriate and helpful while the lesson remains easy to use.
