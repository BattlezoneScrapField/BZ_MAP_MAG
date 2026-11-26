# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-26 (night shift, after the W1–W4 milestone). Long form:
`docs/ROADMAP_BZMAG_EXECUTION.md`; roadmap contract:
`audit/SAIHANDOFF_2_BZ_MAP_MAG_MULTIDAY_ROADMAP.md`.

## Live state

- Branch `main`. Validated and committed slices:
  - `860956c` W1 render/2D/browser: R01 wire line pass, R08 alpha, R12 2D hot path,
    R11 place-on-select, R04/R06 labels and path selector.
  - `6d7cd07` camera/input: R09/R10/R27/R28 (default WASD, RTS, Insert/Back, Focus).
  - `28026e4` object gestures: R07/R11/R26 (threshold, Alt+LMB rotate, group pivot,
    placement ghost).
  - `207a86c`+ clean desktop build and INTEGRATION PASS=12 on that tree.
  - `c86ad0a` W3: R18 fog validation/live preview, R23 Shape `Live [x]`, R17
    procedural water preview.
  - `9259618` R15 pagination, `7cff1a6` R20 tool shelf, `2e5a4cd` R03 ladder
    hysteresis, `4ef8ad0` R14 favorites, `acfb131` R16 human-first names, `580e00d`
    responsive wrapping of the new rows.
- Untouched protected assets: `.recovery/` (now in the machine-local
  `.git/info/exclude`), `.saipen/`, `build/object-preview/`,
  `build/terrain_oracle.exe`, `map_references/`, installed game, VRV checkout.

## Evidence

- `docs/EVIDENCE.md` carries the exact focused/canonical/GPU results and log
  SHA-256s for every slice, including the INTEGRATION `PASS=12 FAIL=0` run on
  `207a86c`.
- Focused oracles now include `top_view_perf`, `wire_render_probe`, `camera_views`,
  `object_gestures`, `fog_preview`, `shape_live`, `water_preview`, `tool_shelf`,
  `slider_ladder`, `favorites`.

## Known open parts (honest)

- Almost every touched R-ID is `GREEN_FOCUSED`, not `DONE`: no real GUI screenshot
  session (1280×720), no PERFORMANCE run, no P50/P95/P99 CSV, no real foliage asset,
  no same-camera fog/water comparison, no native SKY/WAT reimport after edited values.
- W4 remaining: R05 Object Browser Tiles/thumbnails (WP-030) and the R06 responsive
  DPI screenshot matrix (WP-032). R16 localization tables and R03 cross-domain GUI
  traces remain open.
- W5–W9 are not started: unified typed layers/groups (R02/R22), Node Studio UX (R24),
  arbitrary docking/palettes (R13/R19), Shader Graph (R21).
- No GAME/RELEASE run; no publication claim.

## NEXT EXACT SAFE ACTION

WP-042 and the R25 floor slice are delivered (`docs/LAYER_CAPABILITY_MATRIX.md`,
`0c18c02`). Continue W5 with WP-043: a BZMAG-side logical object-group model with a
stable group UID and parent UID, rename/expand/collapse/group selection/editor-only
visibility, one atomic transform per group, and explicitly **no** fabricated native
BZN parent pointers. Then WP-044: the first non-destructive Slope/Shape authoring
layer (stable UID, parameters, composition above the committed terrain, BZMAG
round-trip, staged native TER export with byte-identical originals). Keep R05 tiles
deferred with its concrete blocker (bounded NativeModels thumbnail queue and
hash/profile cache policy) recorded in `docs/EDITOR_PARITY.md`.
