# Night Shift 9 execution ledger — T-96 / SRC-044

**Source receipt.** SRC-044 is the SAIPEN intake of
`SAIHANDOFF-BZ_MAP_MAG-72.md` (Night Shift 9). This file is the project-local
clause matrix for the increment that was actually executed; a one-line ticket
cannot express the handoff. Historical Night Shift 6/7/8 ledgers remain
authoritative for their waves and their unresolved rows are carried forward by
reference, never re-verified by inheritance.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **IMPLEMENTED** (code exists and parses, witness incomplete),
**PARTIAL**, **DEFERRED**, **NOT RUN**. Historical PASS results are never
transferred to a changed working tree.

Initial subject: `git HEAD e5b5ece`, clean tree, matching the Night Shift 9
audit baseline. The previous certified artifact `6a499d8-…` is a prior subject,
not proof for this tree.

## Wave A1 — native material authoring and semantic merge

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1.1 | Establish the native semantic units of tiles, weights, drawn metadata and point flags | VERIFIED | `docs/FORMAT_RESEARCH.md` "Native material units", grounded in VRV `TerrainFile.h`, `EditorBrushHost.cpp` and `EngineEditorBrush.h`: four independent tile nibbles (one per texture layer), three per-sample coverage lanes, a block-wide drawn word and a per-sample point-flag byte. |
| A1.2 | Author an additional native material channel with invalidation, refresh, Undo/Redo, persistence and export | VERIFIED | Brush `Blend` page (lanes 1–3, coverage 0–255) drives `MapDocument.dab_material()` on coverage layers 2–4. `app/formats/terrain_v5.gd` stores sparse `weight_edits`, uniform-compresses a block exactly like the native writer, composes the 3D weights image and Top View coverage preview; `materials_changed` names the lane. `semantic_merge.gd` case 33 proves stroke, one-Undo, redo and invalidation; case 32 proves uniform recompression; case 31 proves project save/reopen and native export/reimport; case 34 proves recovery without the source folder. |
| A1.3 | Exact original/local/external identity and stale-preview revalidation | VERIFIED | The plan carries `tileBaseline/tileLocal/tileExternal` words and three per-lane `weightBaseline/weightLocal/weightExternal` byte arrays; commit compares all of them before mutation, in addition to the existing height/colour arrays. Cases 29–31 and the existing cases 8/25/26. |
| A1.4 | Independent material changes merge; conflicts stay explicit | VERIFIED | Case 29: local lane 0 and external lane 1 of the same block merge. Case 14/15: coverage-only and mixed colour/coverage changes merge. Cases 30/31: same-unit conflicts require canonical `t<lane>:<block>` / `a<lane>:<sample>` decisions; undecided, foreign-unit and non-conflict decisions are refused. |
| A1.5 | Coupled native fields stay coherent; opaque channels stay protected | VERIFIED | Tile nibbles merge as whole authoring units, never through generic byte merging. Point flags (layer 5) and the drawn-layer word (layer 7) refuse any external change; case 12 covers both, case 29 proves the drawn word is byte-identical through merge, undo, redo and native reimport. |
| A1.6 | Merge dialog exposes the material category without discarding decisions | VERIFIED | `merge_ui.gd` 205 PASS: the "Material conflicts" category lists the exact coverage key, shows the coverage detail, requires a decision, applies it and keeps an independent external change. Stale-selection D1 rows below share the same run. |
| A1.7 | Material conflicts are spatially navigable, region-scoped and heat-mapped | DEFERRED | Material conflicts use flat navigation in this increment; viewport rectangle selection and the block heatmap remain height/colour only, and the Top View suppresses the heatmap while the material category is active instead of misdrawing. No claim of material region navigation is made. |
| A1.8 | Runtime visual verification of authored coverage | NOT RUN | No Battlezone process was launched. All evidence is offline codec/state/export/reimport plus headless editor UI; runtime appearance remains operator opt-in. |

## Wave A1b — native capability matrix

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A5.1 | Distinguish inspect/create/edit/delete/round-trip/merge and protected channels per native class | PARTIAL | `docs/COMPATIBILITY_MATRIX.md` TER row now separates authored RGB/tile/coverage, merged height/RGB/tile/coverage and protected point-flag/drawn channels. A single full per-class matrix covering every object/path class in one table is still outstanding; the existing matrix remains the authoritative inventory and is updated per verified feature. |

## Wave D1 — stale merge selection outline

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D1.1 | Invalid, empty and off-map rectangles clear the published overlay selection | VERIFIED | `select_regions_in_rect()` routes every no-selection outcome through one publication path. `merge_ui.gd` (log SHA-256 `2DC625…`) proves a published rectangle becomes zero active keys and an empty Top View selection for an empty and a fully off-map rectangle, while an earlier conflict decision survives. |
| D1.2 | Rendered pixel evidence for the outline | NOT RUN | The witness is the production dialog plus Top View state publication in the headless editor, not a desktop screenshot. |

## Changed production files

- `app/formats/terrain_v5.gd` — coverage edits, uniform encode, material maps, tile/drawn accessors.
- `app/core/map_document.gd` — coverage dabs, persistence, merge-state restore, validation.
- `app/core/semantic_merge.gd` — tile-nibble and coverage three-way merge, decisions, revalidation, history.
- `app/ui/merge_dialog.gd` — material category, flat navigation/detail, one empty-selection publication path.
- `app/render/top_view.gd` — coverage preview layer, material-category heatmap guard.
- `app/render/terrain_view.gd` — incremental 3D weights refresh.
- `app/tools/brush_panel.gd` — Blend surface, lane/coverage sliders.
- `app/editor.gd` — Blend brush command.
- `app/formats/recovery_state.gd` — `weightEdits` in the canonical state record.
- `app/tests/semantic_merge.gd`, `app/tests/merge_ui.gd`, `app/tests/terrain_workflow.gd` — witnesses.

## Independent witnesses

- `res://tests/semantic_merge.gd`: **398 PASS / FAILURES: 0**, log SHA-256
  `CC3D7C5CB6F230FBCFFE7CD438E36FF2A806802CEECA35086E4E3CA46F18C342`.
- `res://tests/merge_ui.gd`: **205 PASS / FAILURES: 0**, log SHA-256
  `2DC6252965F358124EB80028C4793E92F006E98FA28FB79399076AFF337E3941`.
- `tools/Test-Terrain.ps1`: exit 0, three chained `FAILURES: 0` verdicts;
  log SHA-256
  `AE28B3658B570FDA0FF1F671F13D736A03CAA2A85BF62A2E84880F72278529DE`.

## Honest limits

- Material merge requires an explicit decision per conflicting tile lane or
  coverage sample but has no region navigation or heatmap yet (A1.7 deferred).
- The drawn-layer word's exact bit meaning (including bit 8) remains
  unestablished; it is preserved and protected, never authored.
- No real BZCC run: native runtime appearance and playtest validation of
  coverage edits remain operator opt-in.
- The historical T-94/T-90 operator blockers and the accepted-history semantics
  are unchanged.
