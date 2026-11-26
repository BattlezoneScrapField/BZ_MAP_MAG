# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-26 (night shift, after the W2 camera/object slice). Long form:
`docs/ROADMAP_BZMAG_EXECUTION.md`; roadmap contract:
`audit/SAIHANDOFF_2_BZ_MAP_MAG_MULTIDAY_ROADMAP.md`.

## Live state

- Branch `main`. Validated and committed slices:
  - `860956c` W1/W2/W4 render+2D+browser slice (R01/R08/R12/R11/R04/R06).
  - `6d7cd07` camera/input slice (R09/R10/R27/R28).
  - `28026e4` object gestures (R07/R11/R26) with the placement ghost.
- Untouched protected assets: `.recovery/`, `.saipen/`, `build/object-preview/`,
  `build/terrain_oracle.exe`, `map_references/`, installed game, VRV checkout.

## Slice evidence

- Focused oracles on the committed tree: `app/tests/camera_views.gd`,
  `app/tests/object_gestures.gd`, `app/tests/top_view_perf.gd` — all `FAILURES: 0`;
  log hashes in `docs/EVIDENCE.md`.
- Canonical: `tools/Test-Terrain.ps1` exit 0, three chained `FAILURES: 0` on the W2
  tree (terrain/layout/autosave hashes in `docs/EVIDENCE.md`).
- GPU: `app/tests/wire_render_probe.gd` frames for R01 (256/256 wire chunks, no
  missing chunk, 18.6%/45.0% ink) in `V:/_TEMP_/bzmag-wire-probe/`.

## Known open parts (not defects hidden by this checkpoint)

- R01/R08/R12/R10/R11/R26/R27/R28 are `GREEN_FOCUSED`, not `DONE`: real-editor
  screenshots (1280×720), a real foliage asset comparison and a P50/P95/P99 CSV are
  still missing.
- R07/R09/R25 stay `IMPLEMENTING`: the full browse→place→drag→rotate→duplicate→
  delete→Undo→BZN journey and BZCC Foreground/Background paint parity are not GUI
  verified. The wire LOD-1 density mismatch (~3.7 vs 7.4 px pitch) is a quality item.
- No PERFORMANCE, GUI, GAME or RELEASE level run for this tree.

## NEXT EXACT SAFE ACTION

Finish W3 in this order: WP-023/024 fog validation and live preview, WP-025/026/027
Shape `Live [x]`, WP-020/021 water visibility and textured preview; each with a
focused oracle, a canonical suite pass and a GUI/evidence note. Then W4 browser and
toolbar slices.
