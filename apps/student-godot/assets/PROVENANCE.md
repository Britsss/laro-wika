# Account milestone assets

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

The native account-entry, student-workspace and games music loops are original synthesized WAV files copied from design/scene-music. Their arrangement and playback plan are documented there.
