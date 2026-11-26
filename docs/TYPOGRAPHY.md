# Native Fredoka typography

Updated 12 November 2026. The bundled variable font is named Fredoka Light and has an intrinsic weight of 300. Its name is font metadata; the effective weight must be checked on the FontVariation used by each control.

## Shared roles

The single role definition lives in `apps/student-godot/assets/EntryTheme.tres`:

| Role | Weight | Width | Emboldening |
| --- | ---: | ---: | ---: |
| Body, inputs, subtitles | 450 | 100 | 0.5 |
| Small labels and navigation | 500 | 100 | 0.5 |
| Buttons | 550 | 100 | 0.8 |
| Modal titles/headings | 600 | 100 | 1.2 |

The theme is also the project's custom GUI theme, so controls outside the main screen tree inherit Fredoka. Existing explicitly styled text keeps its established weights and rendering settings.

`apps/student-godot/scripts/Typography.gd` supplies shared role fonts through `font("body" | "label" | "button" | "heading")`. An optional oversampling argument preserves Home's existing 2x rendering. `base(font)` unwraps variations to the underlying font file before an existing custom variation is created. This prevents inherited weight/emboldening from stacking with an explicit variation.

Native modals apply the four roles to their message, status label, actions and heading. Entry Back controls and workspace navigation labels use the label role. Workspace Home retains its existing explicit text/button variations, with the inherited default corrected to body 450.

Modal sizing reconciles actual Label and Button minimum heights after wrapping, while retaining the bounded scroll area for long messages. This accounts for font leading and prevents short two-action messages from gaining a scrollbar or clipping their final line.

Checkmarks, stars and arrows missing from Fredoka continue to use the existing glyph fallback. Filipino diacritics remain supported directly by Fredoka. No font asset, icon system, backend or teacher web companion changes are included.

## Verification

Run from `prototype/`:

```powershell
& '.\.tools\godot-4.7.2\Godot_v4.7.2-stable_win64_console.exe' --headless --path apps/student-godot --script res://tests/typography.gd
node --import tsx tools/verify-native-desktop.ts
```

The font audit checks the effective family, explicit weight, non-stacked base, modal roles, navigation and project-level inheritance across 374 sampled text controls. All sampled controls use explicit Fredoka weights between 400 and 600; none inherit the raw Light 300 default. Existing deliberate weight-400 text is preserved.

The full ten-suite native regression run passed 2,841 checks, including 1,519 font assertions: `output/native-acceptance/2026-11-12T07-32-21-838Z/acceptance.json`. Separate teacher-entry and viewport matrices passed 1,003 and 688 checks. Updated renders at `output/typography/` cover student/teacher modals at phone and tablet sizes. The final font-height reconciliation passed the expanded 189-check notification suite, including long scrolling text and short two-action dialogs, and the 1,519-check font audit was rerun successfully.

These are local desktop/fictional-fixture results. Physical Android rendering, device accessibility and hosted acceptance remain separate.
