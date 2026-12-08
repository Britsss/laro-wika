# Account milestone assets

## Dialog status icons

Built-in ImageGen generated the thirteen illustrations in `workspace/notification-icons/` individually. The selected outputs were cropped around the visible artwork, proportionally resized, and centered in 128 × 128 transparent PNGs.

Each generation used this shared prompt with the subject from the table.

> Use case: ui-mockup. Generate exactly one game UI icon for Laro’t Wika, an illustrated Filipino Grade 6 classroom game. Subject: [subject]. Cohesive stylized hand-painted 2D classroom sticker, chunky rounded silhouette, compact centered square composition, crisp deep plum or color-matched outline, warm cream accents, subtle enamel depth, restrained shading. This appears beside a dialog heading on warm ivory at 40 pixels, prioritize one instantly recognizable symbol and thick bold forms. Object should occupy about 82 percent of the square. Genuine transparent background around the object; no ground shadow, scenery, decorative specks, words, watermark, border frame, or other icons.

| File | ImageGen subject |
| --- | --- |
| `error.png` | rose-red alert button with a large cream exclamation mark |
| `warning.png` | amber advisory badge with a dark plum exclamation mark, circular silhouette |
| `success.png` | leaf-green enamel seal with a bold cream checkmark |
| `information.png` | violet speech bubble with a cream lowercase information pictogram |
| `session.png` | amber and muted-plum padlock with a small clock overlay at bottom right |
| `pending.png` | golden hourglass with a purple frame, sand visibly flowing |
| `timeout.png` | bold amber stopwatch with a dark hand and a single top button |
| `connection.png` | plum Wi-Fi arcs with one small amber alert marker at lower right |
| `confirmation.png` | violet circular enamel button with a broad cream forward arrow |
| `destructive.png` | coral-red caution triangle with a cream exclamation mark and deep burgundy edge |
| `review.png` | violet circular return arrow wrapping around an amber pencil tip, simple silhouette |
| `practice.png` | open cream schoolbook with deep purple cover and a restrained gold bookmark |
| `achievement.png` | gold classroom award rosette with deep purple ribbon tails and a star center |

## Application icon, 12 November 2026

- `app-icon.png`: byte-for-byte copy of the owner-supplied `C:/Dev/2.0/icon.png` (1254 x 1254, RGBA), used for the Godot project and legacy Android launcher icon. The existing `logo.png` and its in-app uses are preserved.
- `app-icon-adaptive-foreground.png`: the same complete artwork resized to 184 x 184 and centered at (124, 124) on a transparent 432 x 432 canvas using System.Drawing high-quality bicubic interpolation. The artwork fits inside Android's centered 264-pixel-diameter safe circle; no artwork was cropped or repainted.
- `app-icon-adaptive-background.png`: opaque 432 x 432 purple (`#6500B5`) padding background for Android launcher masking. The supplied artwork retains its original colors and transparency in the foreground layer.

Adaptive icon sizing follows the [Godot Android launcher icon guidance](https://docs.godotengine.org/en/latest/tutorials/export/exporting_for_android.html#providing-launcher-icons). These are mechanical icon derivatives, not newly generated artwork.

Reused locally on 20 October 2026; no new artwork was generated.

- `logo.png`: unchanged owner-supplied logo from `C:\Laro't Wika\logo\logo.png`. The native UI displays a rectangular AtlasTexture region around the visible lettering; the source bitmap is unchanged.
- `courtyard.webp`: unchanged current design-proposal asset from `C:\Laro't Wika\landing-proposal\assets\school-courtyard-v1.webp`. The existing proposal's provenance and ImageGen prompt records remain the source evidence.
- `Fredoka.ttf`: unchanged font from `C:\Dev\1.0BETA\assets\fonts\Fredoka.ttf`. The native UI uses explicit variable-font weights. Its license is copied alongside the font.

These assets establish implementation continuity with the supplied proposal. They do not establish new owner visual acceptance.

## Game audio, 11 November 2026

`audio/` contains unchanged WAV copies of eleven v5 proposal files from
`design/audio-proposal/samples/`: ui-tap, ui-back, page-turn, word-reveal,
answer-correct, answer-reflect, reading-complete, activity-complete,
bgm-courtyard, bgm-pili-salita and bgm-reading. These are the existing original
procedural compositions, not new recordings. The generators, audition pages,
historical versions and provenance remain under `design/audio-proposal/`.

Workspace organization, 20 October 2026: the original logo now lives at [design/logo/logo.png](../../../design/logo/logo.png) and the courtyard source at [design/landing-proposal/assets/school-courtyard-v1.webp](../../../design/landing-proposal/assets/school-courtyard-v1.webp). The paths above record their original source locations; the app's copied runtime assets are unchanged.

## Native entry-flow artwork, 20 October 2026

`entry/` contains unchanged WebP copies from `design/landing-proposal/assets/`, `design/student-auth-proposal/assets/`, and `design/teacher-auth-proposal/assets/`: courtyard, welcome group, backpack, book, purple/green role arrows, teacher Addie/classroom, back arrows, and eye controls. The original PNG masters, prompt records and asset manifests remain in those proposal folders. No new artwork was generated or existing artwork repainted. `EntryTheme.tres` uses the bundled Fredoka font and the proposals’ cream/purple/green palette.

## Signed-in artwork, 20 October 2026

`workspace/nav-*-v1.webp` are unchanged copies of the five student navigation derivatives in `design/student-home-proposal/assets/`. `workspace/teacher-nav-*-v1.webp` are unchanged copies of the five corresponding teacher derivatives in `design/teacher-home-proposal/assets/`, renamed with the teacher prefix to avoid collisions. Masters, ImageGen prompts and manifests remain in those design folders.

`workspace/addie.png` is an unchanged copy of `C:/Dev/1.0BETA/assets/characters/addie/v1/idle.png`, the transparent single-character idle artwork identified in the student-home proposal asset manifest. The app reuses this existing artwork; no artwork was generated, repainted, or edited for this implementation.

## Student achievement badges, 24 November 2026

`workspace/badges/` contains six original ImageGen illustrations for Progreso. The user’s Progreso screenshot and the existing purple-and-gold student icons guided the style. The reading illustrations depict an open book, a stack of books, and a book framed by laurels. The Pili-salita illustrations depict a checked tile, fanned tiles, and a checked tile framed by laurels.

Each earned image is fitted to a transparent 256 × 256 PNG. Each locked image uses the same alpha channel and a muted lavender palette derived from the earned image's luminance.

## Game achievement badges, 3 December 2026

The built-in ImageGen tool created `workspace/badges/game-medals.png`, a transparent 3 × 2 atlas of gold-rimmed, plum-enamel shields. The prompts specified a single flashcard, three fanned flashcards, an analog stopwatch, an open storybook, interlocking puzzle tiles, and sentence word tiles with a pencil. The follow-up removed the gold backdrop while preserving the layout and art. Godot uses the same cells for Ako, Progreso, and new-award notices, with reduced opacity for locked badges.

The built-in ImageGen tool used the game atlas as a reference for `workspace/badges/milestone-medals.png`. The edit prompt preserved the shield frames, transparent 3 × 2 grid, and gold-and-purple palette while replacing the center symbols. In order, the new symbols show an open book, three closed books, an open book with laurels, a checked answer tile, three fanned answer tiles, and a checked tile with laurels and a crown. Ako, Progreso, and award notices share the new atlas. Locked medals use reduced opacity.

The built-in ImageGen tool created `workspace/badges/collection-medals.png` from the game medal reference. The prompt kept the six gold and plum shields in their transparent grid and replaced the center symbols with a keyboard, microphone, three game shapes, a book and checked answer, crowned answer cards, and starred vocabulary cards. Godot draws the new tier thresholds on the collection medals.

The native account-entry, student-workspace and games music loops are original synthesized WAV files copied from design/scene-music. Their arrangement and playback plan are documented there.
