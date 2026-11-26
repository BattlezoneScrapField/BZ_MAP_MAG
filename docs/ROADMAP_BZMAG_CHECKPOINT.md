# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-26 (night shift, after the first validated slice). Long form:
`docs/ROADMAP_BZMAG_EXECUTION.md`; roadmap contract:
`audit/SAIHANDOFF_2_BZ_MAP_MAG_MULTIDAY_ROADMAP.md`.

## Live state

- Branch `main`, base commit `894fb8b` (T-76 DONE). The first W1/W2/W4 slice is
  validated and committed: R01 explicit terrain line pass, R08 alpha classification,
  R12 2D hot path (view→base cache, marker cache, cursor overlay), R11
  place-on-select, R04/R06 labels and bounded path selector.
- Untouched protected assets: `.recovery/`, `.saipen/`, `build/object-preview/`,
  `build/terrain_oracle.exe`, `map_references/`, installed game, VRV checkout.

## Slice evidence

- Focused oracle: `app/tests/top_view_perf.gd` `FAILURES: 0`
  (`V:/_TEMP_/bzmag-tvperf/godot.log`, SHA-256
  `4fc788806fe9b5fe66d1ba1bc95e6b8b143ab2214b743fbfd12ba7d51f7a802b`).
- Canonical: `tools/Test-Terrain.ps1` exit 0, three chained `FAILURES: 0`
  (terrain/layout/autosave logs hashed in `docs/EVIDENCE.md`).
- GPU: `app/tests/wire_render_probe.gd` exit 0 with five wire framebuffer PNGs and a
  solid reference; `STATS` 256/256 wire chunks, zero visible solid chunks; ink
  coverage 18.6% near / 45.0% far with line structure on every chunk.
- Full detail and exact hashes: `docs/EVIDENCE.md`, section "SAIHANDOFF-2 W1/W2/W4
  slice".

## Known open parts (not defects hidden by this checkpoint)

- R01/R08/R12/R11/R04/R06 are `GREEN_FOCUSED`, not `DONE`: no real-editor 1280×720
  screenshots, no real foliage asset comparison, no P50/P95/P99 CSV.
- The wire LOD-1 centre region resolves at ~3.7 px pitch against ~7.4 px elsewhere;
  continuous but visually denser. Reduce the density mismatch before claiming final
  wire quality.
- R07/R25/R26 stay `IMPLEMENTING`: transform gestures, floor snap and the capability
  matrix are not implemented.
- No INTEGRATION level run yet for this exact tree.

## NEXT EXACT SAFE ACTION

Run `tools/Test-Acceptance.ps1 -Level INTEGRATION` for the committed tree, then start
WP-015/WP-019: write the input-arbitration matrix, default viewport-focused WASD, the
RTS camera profile, and contextual Focus plus Insert reset / Back view history.
