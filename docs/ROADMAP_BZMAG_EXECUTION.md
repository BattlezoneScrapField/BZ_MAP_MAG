# BZ_MAP_MAG roadmap execution ledger

Source of truth: `audit/SAIHANDOFF_2_BZ_MAP_MAG_MULTIDAY_ROADMAP.md` (SAIHANDOFF 2).
This file is the live backlog the executing agent maintains; the audit document is the
contract, not a second board. Requirement IDs R01–R28 and work packages WP-001–WP-060
are copied from the handoff and keep their meaning.

Status vocabulary (from the handoff §0): `NOT_STARTED`, `INVESTIGATING`,
`RED_REPRODUCED`, `IMPLEMENTING`, `GREEN_FOCUSED`, `INTEGRATED`, `GUI_PROVEN`,
`NATIVE_PROVEN`, `RELEASE_VERIFIED`, `BLOCKED_EXTERNAL`, `DONE`. A ticket is only
`DONE` when every applicable acceptance criterion of its R-ID has evidence. A headless
suite alone never yields `GUI_PROVEN` or `NATIVE_PROVEN`.

Baseline: HEAD `894fb8b` (T-76 DONE). Working tree already carries the first W1/W2/W4
slices (see below) which this ledger was created to own.

## Requirement board

| R-ID | Short requirement | State | Work package | Evidence / open part |
|---|---|---|---|---|
| R01 | Continuous readable terrain wire across camera angles | GREEN_FOCUSED | WP-002/004 | explicit `PRIMITIVE_LINES` chunk pass in `render/terrain_view.gd`; assertions in `tests/terrain_workflow.gd`; GPU probe `tests/wire_render_probe.gd` (256/256 chunks, 18.6% near / 45.0% far ink, no gap); open: LOD-1 density mismatch (~3.7 vs 7.4 px pitch), real-editor 1280x720 screenshot |
| R02 | Independent typed layer domains, groups, Solo/Mute | IMPLEMENTING | WP-042/043/044 | capability matrix; editor-only object groups with stable UID/parent UID (native-token membership, BZMAG persistence, byte-identical native export); non-destructive Slope/Shape layer stack with stable UID, Live delta composition over committed heights, one-Undo mutations/bake, BZMAG round-trip and staged native TER composition; oracles `tests/object_groups.gd` + `tests/shape_layers.gd`; open: Scene-Tree group tree, expanded/selected persistence, clamped inter-layer ordering |
| R03 | MMB value ladder keeps its rung on diagonal drags | GREEN_FOCUSED | WP-033 | 13 px deliberate-rung hysteresis with a sticky dead band, end clamping, value+step in the overlay, one commit on release and exact cancel; focused oracle `tests/slider_ladder.gd`; open: real GUI gesture across Sculpt/Color/Fog/Water/Object fields |
| R04 | No implementation words like `(Docked)` in labels | GREEN_FOCUSED | WP-032 | labels cleaned in `editor.gd`; label/popup regression scan in `tests/terrain_workflow.gd`; open: full user-string audit |
| R05 | Object Browser Tiles with model thumbnails | NOT_STARTED | WP-030 | list-only today |
| R06 | Bounded responsive toolbar, path combo not stretched | GREEN_FOCUSED | WP-032 | `path_list` 140 px, clipped, `fit_to_longest_item=false`; assertion in `tests/terrain_workflow.gd`; open: responsive/DPI screenshot matrix |
| R07 | Obvious Object Select/Move/Edit/Delete workflow | IMPLEMENTING | WP-009/010 | one-click place, ghost, thresholded move and Alt+LMB rotate are implemented and pinned in `tests/object_authoring.gd` + `tests/object_gestures.gd`; open: full browse→place→drag→rotate→duplicate→delete→Undo→BZN journey in a real GUI |
| R08 | Foliage alpha cutouts, no black rectangles | GREEN_FOCUSED | WP-002/005 | `native_models.gd` opaque/cutout/blended classification + 0.5 scissor; assertions and material states in `tests/top_view_perf.gd`; open: real foliage asset screenshot and BZCC comparison |
| R09 | RTS camera + BZCC fg/bg paint parity, no RMB collision | IMPLEMENTING | WP-015/017/018 | RTS camera profile with ground-plane pan and map clamp; help dialog is the readable binding table; RMB orbit/MMB pan/LMB paint ownership is separated; open: verified BZCC Foreground/Background paint parity |
| R10 | WASD camera without needing Fly mode | GREEN_FOCUSED | WP-016 | WASD moves the camera in Orbit/RTS/Fly, diagonal normalized, text/graph focus wins; `tests/camera_views.gd` pins movement, clamp, ownership; open: real GUI key trace |
| R11 | Object click must not leave Terrain Brush active | GREEN_FOCUSED | WP-009/010 | `place_on_select` default on + persisted, one-click arms OBJECT_PLACE, and a translucent placement ghost follows the hovered sample (hidden on cancel/out-of-map); pinned in `tests/object_authoring.gd` and `tests/object_gestures.gd`; open: real GUI placement |
| R12 | 2D view FPS collapse with many objects | GREEN_FOCUSED | WP-003/006/007/008 | cached view->base table (O(N^2) removed), marker cache, `TopCursor` overlay; focused numbers in `tests/top_view_perf.gd` (5.71 ms per 2000 lookups, 14.63 ms marker pass); open: P50/P95/P99 CSV and 3D-only comparison |
| R13 | Docking anywhere; 2D under Attributes first | NOT_STARTED | WP-038/039 | fixed columns today |
| R14 | Remove path from FileDialog Favorites | GREEN_FOCUSED | WP-034 | app-owned favorite folders persisted in user settings with Open/Remove; Remove edits the list only (never the filesystem), missing folders stay removable with a report, entries dedupe/bound at 12; OS-native pickers stay separate; focused oracle `tests/favorites.gd`; open: real dialog screenshot |
| R15 | Pages instead of Show More | GREEN_FOCUSED | WP-028 | bounded 50/100/200 page model with first/prev/next/last, page indicator, keyboard paging, stable odf+mod selection across pages and off-page resolution; oracle in `tests/object_authoring.gd`; open: synthetic 0/1/boundary catalogs and 1000-entry latency |
| R16 | Human game names with ODF as secondary id | GREEN_FOCUSED | WP-029 | rows/detail lead with a verified ODF unitName, keep the exact ODF secondary, append source mod on duplicate names and mark `no unitName` when only the stem exists; oracle in `tests/object_authoring.gd`; open: localization tables and GUI screenshot |
| R17 | Visible textured 3D water + controls | IMPLEMENTING | WP-020/021/022 | world-anchored procedural water shader with drifting waves/normal, shared across blocks; panel labels it Approximate editor-only; height changes rebuild live; focused oracle `tests/water_preview.gd`; open: real WAT fixture screenshots, 2D/3D visual comparison, native WAT reimport after coverage edits |
| R18 | Fog controls visibly affect the viewport | GREEN_FOCUSED | WP-023/024 | invalid Start>=End keeps the last valid depth fog and reports the exact rule; panel inline validation and explicit Swap repair; live preview debounced from control values; focused oracle `tests/fog_preview.gd`; open: same-camera GUI screenshots and native SKY reimport on changed fields |
| R19 | Palette Manager with user palettes | NOT_STARTED | WP-040/041 | |
| R20 | Primary tools promoted to the top shelf | GREEN_FOCUSED | WP-031 | `PrimaryToolShelf` with Brush/Shape/Sel-Move/Place/Path/Water/Nodes, single WorkspaceState truth, disabled reasons and arming feedback; focused oracle `tests/tool_shelf.gd`; open: theme/narrow-width screenshots and layout restore |
| R21 | Terrain shader graph (typed DAG, bake) | NOT_STARTED | WP-048..053 | |
| R22 | Deep non-destructive procedural layers | IMPLEMENTING | WP-042/043/044+ | capability matrix, object group UID model and the first complete non-destructive shape-layer vertical slice (params, Live, opacity/enable/reorder/duplicate, one-Undo bake, persistence, staged export); Solo preview + terrain-layer groups with banner/Exit Solo/export warnings are delivered; layer-local history index/filter and dependency-safe local reversal delivered (compensating transaction, conservative dependency refusal, per-row Revert; `tests/layer_history.gd` + `tests/layer_reversal.gd`); ordered add/max/min/replace layer blend math delivered (`tests/shape_blend.gd`); open: reversal for other domains, mask-aware region semantics, expanded/selected persistence |
| R23 | Shape preview survives edits; `Live [x]` | GREEN_FOCUSED | WP-025/026/027 | single Live toggle with 0.12 s debounce, recompute from committed heights, last-valid kept on invalid edit, owned-only clearing, one-Undo Apply, deterministic A→B→A; focused oracle `tests/shape_live.gd`; open: real GUI slider/mask test and Native TER after Apply |
| R24 | Node Studio understandable first flow | IMPLEMENTING | WP-035..037 | visible Examples builds a complete Height/RGB/Tile chain, Problems names unconnected outputs and invalid parameters, Reset restores defaults, Preview/Bake work; focused oracle `tests/node_onboarding.gd`; open: searchable add-node menu, per-node inline diagnostics, GUI tester run |
| R25 | Capability-aware full object attributes | IMPLEMENTING | WP-013 | X/Y/Z/Yaw plus Place to Floor with canonical bilinear sampling, explicit floor offset, Free Y refusal and one-Undo group placement; Pitch/Roll/Scale are stated read-only; focused oracle `tests/object_floor.gd`; open: real GUI screenshot and native BZN reimport of a floor-placed object |
| R26 | Reliable move gestures, rotate-to-cursor, 90° snap | GREEN_FOCUSED | WP-011/012 | DPI-scaled drag threshold, one-Undo commit, Alt+LMB rotate-to-cursor with seam wrap, Shift+Alt 90° snap, centroid group rotation via `rotate_objects_batch`, cancel on Esc/RMB/focus loss/document switch; `tests/object_gestures.gd`; open: real GUI drag and pitch/roll/scale refusal text |
| R27 | Contextual `Focus` with visible target | GREEN_FOCUSED | WP-019 | dynamic `Focus Sel`/`Focus Pt`/`Focus` label, identity tooltip and status report with world position; object → path point → last cursor → map centre order; `tests/camera_views.gd`; open: GUI screenshot |
| R28 | Insert resets view, `Back` restores it | GREEN_FOCUSED | WP-019 | Insert is a canonical map-centred orthographic top reset; Back restores exact bounded (16) deduplicated camera snapshots including projection/size/fly; zero document Undo; `tests/camera_views.gd`; open: GUI screenshot |

## Rules used here

- One writer per file; slices commit separately (`feat` and `docs` apart) with the
  project trailer, per `AGENTS.md`.
- Every claim in the `Evidence` column must name a real path, log or hash. Do not
  upgrade a state without new evidence.
- `GREEN_FOCUSED` = same-source focused oracle GREEN. It is not `DONE`.
- Native claims need an independent decode (TER/BZN/WAT/SKY) and the matching game run
  where the handoff demands it.

## Milestone note

W1–W4 are committed and gated: clean desktop build on `409a608` and INTEGRATION `PASS=12 FAIL=0` (report in `V:/_TEMP_/bzmag-accept-676f0f601f4a4d099acf0cd976c6f005`). WP-042 is delivered as `docs/LAYER_CAPABILITY_MATRIX.md`.

## Next queue (dependency-ready)

1. WP-054 gate slice (remaining): real-editor wire/alpha/perf GUI evidence, P50/P95/P99 CSV, INTEGRATION run.
2. WP-015/016/017/019 (done, GUI proof open): input matrix, default WASD, RTS profile, Focus/Insert/Back; WP-011/012 move/rotate gestures.
3. WP-023/024: fog validation and live preview.
4. WP-025/026/027: Shape `Live [x]` lifecycle.
5. WP-020/021/022: real WAT fixture water visibility, screenshots and native reimport.
6. WP-028/029/031/033/034 done (GREEN_FOCUSED); remaining W4: WP-030 tiles, WP-032 responsive/DPI matrix.
7. WP-043/044/045/046 delivered; ordered blend math and the W6.1 Node Studio onboarding slice delivered. Next: W6.2 graph interaction (searchable add-node, per-node diagnostics), expanded/selected group persistence, W7 docking/palettes, W9 shader graph.
