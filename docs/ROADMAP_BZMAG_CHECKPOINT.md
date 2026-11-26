# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-26 (Waves A–I complete, clean `79b5c14` `RELEASE` acceptance passed).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV: `docs/ROADMAP_BZMAG_METRICS.csv`.

## Live state

- Branch `main`, product HEAD `79b5c14` (all Waves A–I implemented, verified, and committed cleanly with `Mistral Vibe` trailers):
  - `95bd47e` — Wave A: R01 uniform wireframe pitch, R09 BZCC FG/BG LMB/RMB paint, R16 `.inf` human names, R17 water textures/presets/outline, R23 Shape Terrain `Live [x]`, R25 Object Attributes polish, R26 3D ray-AABB pick + Shift+LMB 90° snap.
  - `6865bf5` — Waves B & C: R05 Object Browser Tiles + lazy budgeted SubViewport 3D thumbnails (`object_thumbnail_cache.gd`); R24 Node Studio W6.2/6.3 UX (`+ Nodes` drawer, per-node badges, upstream/downstream highlight, Auto-Arrange, Zoom Fit, Focus, Dup/Copy/Paste, Live toggle, Selected-Node Mini Preview).
  - `82b62f0` — Waves D & E: R13 flexible single-window dock tree (`dock_layout.gd`, 2D Right/Below/Under Attributes/Left Bottom, zero SubViewport duplication, `[dock_tree]` persistence); R19 Cinema 4D-style `CommandRegistry` + `PaletteManager` with custom palettes across 4 dock zones and safe `bzmag.palettes/1` JSON persistence.
  - `3f35529` — Waves F & G: R02/R22 VRV Smooth/Rough/Relief non-destructive Shape Layers (`Keep as Layer`), unified Scene Tree with nested Object Logical Groups + Terrain Sculpt/Color/Shape/Shader branches, cross-domain dependency-safe local reversal, honest `export_effects_report()`; R21 full Procedural Terrain Shader Graph (`shader_graph.gd` 26+ nodes, exact spatial halo, deterministic CPU evaluator, Tier A Preview vs Tier B Native TER outputs, `shader_graph_studio.gd`, independent `build/terrain_oracle.exe` decode).
  - `1315853` — Wave H: real-GPU visual proof & benchmark suite (`roadmap_gui_proof.gd`), hardened `_shader_compose_cache` key, pinned all 14 new `.gd.uid` sidecar files.
  - `89e853b` — Real NVIDIA RTX 3060 GPU P50/P95/P99 benchmark matrix saved to `docs/ROADMAP_BZMAG_METRICS.csv`.
  - `550b366` — Wrapped `LayersPanel` in `ScrollContainer` so left dock fits cleanly at `1120×690`.
  - `79b5c14` — Clipped long `ChoiceGroup` Workshop mod labels (>22 chars) with ellipsis so `TargetProfileDialog` and `NewMapWizard` fit `1120×690`/`1280×720` cleanly, and resolved Python 3 (`BZMAG_PYTHON`, PATH, `py -3`, Windows registry) in `tools/Start-Playtest.ps1`.
- Protected assets untouched: `.recovery/`, `.saipen/` (mutated only via `saipen` CLI), `build/object-preview/`, `build/terrain_oracle.exe`, `map_references/`, installed BZ2R game, VRV checkout.

## Final verification snapshot

- **Clean Desktop Build (`79b5c14-ab6726bd86f8-clean`)**: `BZ_MAP_MAG.exe`, `BZ_MAP_MAG.pck` (SHA-256 `f6ea506fec0c677f3db2de7332fc6a7892d910a9afba9c0e6679dd4a136afaac`), `sourceDigest=ab6726bd86f87c2374b8ddbdeaf54764aed6a77bb62854716859d97dbeac1120`, `gitDirty=false`.
- **Canonical `Test-Terrain.ps1` on `79b5c14`**: 3× chained `FAILURES: 0` (`terrain` SHA-256 `1be70153...`, `layout` SHA-256 `a6ee4fdf...`, `autosave` SHA-256 `4bd096a7...`).
- **Canonical `Test-Acceptance.ps1 -Level RELEASE -WithGpu` on `79b5c14`**: `VERDICT=READY_FOR_RELEASE PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=1`, master log SHA-256 `97AEDF4A13844AA7D8CF40A0AC7527032F2C9A5CFBCEC708068CEE53225BF380`.
- **Real GPU visual proof (`roadmap_gui_proof.gd` on `79b5c14`)**: `FAILURES: 0`, 13 screenshots (`r01`, `r02`, `r05`, `r08`, `r13`, `r17`, `r18`, `r19`, `r21`, `r24`), `godot.log` SHA-256 `0e422a01f867527b4ecbdf2a870b88a011db9bfbf8dca539e83d8fd62c4a6da5`.
- **Focused suites**: all 25 focused suites (`top_view_perf`, `slider_ladder`, `favorites`, `fog_preview`, `camera_views`, `bzcc_fg_bg_paint`, `water_preview`, `shape_live`, `object_gestures`, `object_floor`, `object_tiles`, `node_onboarding`, `node_studio_ux`, `palette_manager`, `dock_layout`, `unified_layers`, `shader_graph`, `workspace_dock`, `layer_history`, `layer_reversal`, `object_groups`, `shape_layers`, `shape_solo_groups`, `shape_blend`, `tool_shelf`) `FAILURES: 0`.

## Honest environmental boundary

- Live `battlezone2.exe` launch (`game-playtest`) under `-IncludeGame` cannot cross the Windows user/Steam session boundary from the isolated `SAIAG_9fabb0d5` agent account while Steam and the user's active `battlezone2.exe` session run under `vac34` (empirically confirmed via `Battlezone-Crashed 2026-11-26 10.41.06.9203.log`). Native TER/BZN/WAT/SKY serializer formats are unchanged from the verified live BZCC 2.0.185 `MISSION_RUN_VERIFIED` + `NORMAL_EXIT_VERIFIED` runs on `4f5121c`/`b4b7b73`/`73930e9`, and independent `build/terrain_oracle.exe` + native reimport + packaged `Start-Playtest.ps1 -ValidateOnly` all passed on `79b5c14`.
