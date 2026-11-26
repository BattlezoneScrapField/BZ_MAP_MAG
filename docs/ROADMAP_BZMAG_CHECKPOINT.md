# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-26 (T-79 forensic audit & fixes complete, clean `1f78b0c` 14/14 `RELEASE + GAME` acceptance passed).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV: `docs/ROADMAP_BZMAG_METRICS.csv`.

## Live state

- Branch `main`, product HEAD `1f78b0c` (all Waves A–I + T-78 + T-79 implemented, verified, and committed cleanly with `Mistral Vibe` trailers):
  - `95bd47e`..`79b5c14` — T-77 Waves A–I (R01–R28 complete).
  - `7f6673e` — T-78 single reusable `BZMAG_Playtest` profile + safe cleanup.
  - `f11648e` — T-79 P0/P1 forensic fixes: idempotent Shader Preview height baseline (no cumulative Height Delta), strict `_preview_binding` stale-bake refusal, post-Color-Layer Shader RGB blending + discrete OutputTile `opacity >= 0.5` policy, ownership-verified Playtest scratch cleanup & single-session profile lock, 240-frame GPU benchmark with hover-LOD stall fix (82×–139× hover P95 reduction).
  - `de2eb1a` — T-79 capability matrix contract (`docs/LAYER_CAPABILITY_MATRIX.md`) & 53-row RTX 3060 GPU metrics CSV (`docs/ROADMAP_BZMAG_METRICS.csv`).
  - `1f78b0c` — T-79 test-isolation fix (`settings_path` assigned before `add_child(editor)` in acceptance suites).
- Protected assets untouched: `.recovery/`, `.saipen/` (mutated only via `saipen` CLI), `build/object-preview/`, `build/terrain_oracle.exe`, `map_references/`, installed BZ2R game, VRV checkout.

## Final verification snapshot

- **Clean Desktop Build (`1f78b0c-7c80c1ddd296-clean`)**: `BZ_MAP_MAG.exe` (SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`), `BZ_MAP_MAG.pck` (SHA-256 `f5e040dc37750da548ef103771d3f7365a24fffb4de1f14746937f2b948487a0`), `sourceDigest=7c80c1ddd2963abb951f4aba45551fa79c07c6fb6e037c38ce4e85c9b3ecce3b`, `gitDirty=false`.
- **Canonical `Test-Terrain.ps1` on `f11648e`/`1f78b0c`**: 3× chained `FAILURES: 0` (`terrain` SHA-256 `AAE360A3...`, `layout` SHA-256 `A6EE4FDF...`, `autosave` SHA-256 `843D2694...`).
- **Canonical `Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame` on clean `1f78b0c`**:
  - **`VERDICT=READY_FOR_RELEASE PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`**
  - Run `bzmag-accept-d263517db25c43d6b4acdc2794726175`, master `godot.log` SHA-256 `3BB12BC7D02EEE9634A771B21A624B6731D1A33CDF8F2D757619E27342C5392E`.
  - **Live BZCC 2.0.185 `game-playtest` PASS**: `Battlezone 2026-11-26 15.30.00.3546.log` (SHA-256 `a14c694666785374040a4f5a4833e5cec472be9b11f60c0c5edbb14b7620c857`), `reachedRun=True`, `normalExit=True`, `colorLayerRgb=FF8080` at sample `102600`.
- **T-79 Focused & GPU Suites**:
  - `shader_composition_audit.gd`: RED `FAILURES: 37` -> GREEN `FAILURES: 0` (SHA-256 `48783305...`).
  - `playtest_cleanup_safety.gd`: RED `FAILURES: 8` -> GREEN `FAILURES: 0` (SHA-256 `6A2DACD4...`).
  - `roadmap_gui_proof.gd` (240 measured + 24 warmup frames, 15 GPU PNGs): `FAILURES: 0` (SHA-256 `D7C14380...`), hover P95 dropped `228.82ms -> 2.77ms` (82×) and `345.67ms -> 2.48ms` (139×).
  - `tools/Test-RunHygiene.ps1` PASS, `tools/Test-PlaytestAssets.ps1` PASS, `Clean-PlaytestProfiles.ps1` dry-run inventory (`total=85, safe=76, unsafe=9` protected).
- **Publication state**: local clean release committed & verified; remote publication `pending` (awaiting explicit publish authorization).
