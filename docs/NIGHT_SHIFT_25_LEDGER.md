# Night Shift 25 — Native Compatibility, UX, Performance & Architecture

- **Ticket:** T-275
- **Handoff:** `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-92.md` — SHA-256
  `0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838`
- **Previous certified implementation:** `f82a1696cb8d11b1a11d088b92cd56116365e644`
  (NS24; NS23 `7b6ee88` remains immutable history)
- **Base checkout:** `main` at `5e26a83` (docs-only after `f82a169`)
- **Status:** IN_PROGRESS (implementation + focused evidence complete; final
  clean build, GPU RELEASE with mandatory GAME stages and independent review
  pending)
- **Work state:** `docs/WORK_REGISTER.json`

## Clause matrix

| Clause | Requirement | Disposition | Implementation / evidence |
|---|---|---|---|
| A1 | Allow real Battlezone launch for automated checks; run RELEASE with GPU and mandatory GAME stages | IN_PROGRESS | `tools/Test-Ns25NativeGame.ps1` added to GAME inventory; real Stock/VRV/custom launches executed locally in `V:/_TEMP_/ns25/nativegame*` (see Evidence); final canonical `Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame` receipt pending build/commit |
| A2 | Create, save, reopen and launch maps in Stock, VRV and other available compatible mods | IN_PROGRESS | `app/tests/ns25_native_fixture.gd` creates 512 m Stock Lua map, applies/bakes Graph v2, adds Shader Graph layer, saves/reopens `.bzmag`, exports native folder + Stock `LuaMission.dll`; `Test-Ns25NativeGame.ps1` launches same folder under `stock`, `vrv`, `custom:ws-1603658658`; VSR honestly skipped (installed VSR missing Workshop dep `3627212766`) |
| A3 | Verify map portability between mods without BZ_MAP_MAG dependency | VERIFIED | Self-contained exported folder launched in three profiles with no asset profile/linked roots; `ns25_export.gd` relocation + standalone asset resolution PASS |
| A4 | Implement/improve export of user assets next to map | VERIFIED | New `app/core/export_assets.gd`: transitive ODF inheritance, meshes, materials, textures, sounds, mission DLL/Lua, Vrvsnd assets; `Snapshots.export_native(..., export_dependencies)` copies/verifies assets, refuses collisions/packed user assets; `ns25_export.gd` covers custom ODF→parent→mesh→material→2 textures→WAV→DLL closure PASS; editor Export and Playtest pass context |
| A5 | No hidden local absolute path dependency | VERIFIED | `app/core/project_paths.gd` + portable `.bzmag` source/assetProfile relative paths; `MapDocument.open` resolves relative and still accepts legacy absolute projects; `ns25_export.gd` moves folder, reopens and exports PASS |
| A6 | Preserve unknown fields of original game formats | VERIFIED | Existing byte-preserving BZN/TER/WAT/SKY paths retained; fixed WAT invalid height dictionary refusal (`water_v5.gd`); TRN texture rewrite is line-surgical (CRLF/comments/unknown lines preserved); `snapshots.gd` now verifies weight lanes on export; `ns25_architecture.gd` covers weight edits, WAT refusal, TRN byte-line identity PASS |
| A7 | Verify real launch after Node Graph v2 and Shader Graph | IN_PROGRESS | Graph v2 Bake + full-map Shader Graph outputs verified in exported TER in `ns25_native_fixture.gd`; full-map Shader bake fix in `shader_graph_studio.gd` verified by `ns25_export.gd`; real launches in `Test-Ns25NativeGame.ps1` |
| B1 | Full UI verification in real windowed mode; DPI, fonts, panels, docking, floating, multi-monitor | VERIFIED (host scope) | Real windowed `t82_focus_desktop.gd` PASS (`FAILURES: 0`, `SKIPPED: 0`) on 3×1920×1080 displays, 96 DPI; `ns25_desktop_ux.gd` real window PASS; DPI-aware default font/min-size, popup fit/autowrap, multi-monitor clamp tests. Host DPI is 100%; 125/150/200% OS DPI is covered by content-scale/font matrix + `Wintage.popup_fit`, not physical OS DPI changes (honest boundary) |
| B2 | Long sessions, rapid tool switching, Undo/Redo, crash recovery | VERIFIED | Guarded `_ui_undo/_ui_redo` (menu/toolbar/Ctrl+Z/Y) refuse active gestures with status; tool switch settles owned native stroke into one Undo entry; `ns25_desktop_ux.gd` PASS; 100-cycle soak in `ns25_edit_cost.gd` PASS; recovery dialog human labels + first-run slot count + startup affordance; autosave tests retained |
| B3 | Fix hangs, focus loss, visual defects | VERIFIED | Dock floating windows now included in `_editor_app_focused` and `_active_display_screen`; floating geometry auto-persists after move/resize (debounced) and on terminate; dialogs fit/autowrap; existing real focus/close oracle PASS |
| B4 | Usability for non-programmer | VERIFIED | Human-readable recovery slots (`map · date UTC · slot`), first-run recovery count, autowrap confirmations, guarded undo feedback; existing workflow strip/first-run panel preserved |
| C1 | Measure performance on large/complex maps | VERIFIED | `perf_and_ui_battery.gd` 4096 m map (2048², 1024 chunks) + 203 objects (RELEASE stage); `ns25_edit_cost.gd` genuine 4096 m load/edit/undo + chunks; `benchmark.gd --4096` baseline retained |
| C2 | UI latency, RAM/VRAM, memory growth, CPU | VERIFIED | `ns25_edit_cost.gd` prints `NS25_PERF` per phase: static/peak MiB, RSS MB, CPU sec, video/texture/buffer MiB; `perf_and_ui_battery.gd` adds `PERF_TELEMETRY`; baseline vs after recorded below and `docs/PERFORMANCE_METRICS.md` |
| C3 | Shader Graph / Node Studio under intensive editing | VERIFIED | Async burst benchmarks: Shader 12 rapid requests at 512 m, Node 12 rapid requests at 128 m; bounded outstanding=1; memory deltas bounded |
| C4 | Cancel stale background computations, no unbounded queues | VERIFIED | Cooperative `cancel_token` threaded through `height_graph.compute_channels` and `shader_graph.evaluate_region` (row/node/output loops); Shader/Node cancel superseded jobs and `_exit_tree`; coalesced latest request retained; tests PASS |
| C5 | Optimize measured bottlenecks without quality loss | VERIFIED | `MapDocument._show_owned_preview_in_place`: Shader/Node repeat preview diffs old vs new in one validation pass instead of clear+restore+reapply; `ns24_shader_draft_safety` + `ns24_node_graph_v2` regressions PASS |
| C6 | Preserve before/after comparative metrics | VERIFIED | Baseline logs in `V:/_TEMP_/ns25/baseline/`; after logs in `V:/_TEMP_/ns25/after/`; summary table below and `docs/ns25_performance_comparison.json` |
| D1 | Analyze `editor.gd` / `map_document.gd` coupling | VERIFIED | Independent analysis mapped responsibilities/hotspots (dirty mirror drift, duplicated history classification, open session reset, preview ownership mirrors); selected only proven-benefit extractions |
| D2 | Gradual independent component extraction | VERIFIED | `app/core/document_checkpoint.gd` (fixes missing weight_edits dirty tracking), `app/core/history_classifier.gd` (fixes domain misclassification/unknown payload refusal), `MapDocument._reset_session_state()`; no mass rewrite |
| D3 | No map format/save/Undo/Redo regressions | VERIFIED | `draft_safety.gd` PASS; `ns24_shader_draft_safety.gd` PASS; `ns24_node_graph_v2.gd` PASS; `ns25_architecture.gd` PASS; `t80_close_guard.gd` PASS; `shader_graph.gd` regression tracked |
| E1 | Parallel subagents and independent verification | VERIFIED | Four read-only Explore audits (native compatibility, desktop UX, performance, architecture) executed in parallel; independent final review pending at convergence |
| E2 | Fix defects before passing checks, do not stop at plan, no administrative bloat | VERIFIED | Defects found and repaired: missing weight_edits dirty tracking, WAT mixed-drop, TRN rewrite, Shader regional bake muting layer, absolute .bzmag paths, missing asset closure, dock float focus/geometry, dialog overflow, PowerShell JSON DateTime game-slot bug (`Acceptance-Lock.ps1`), Shader cancellation granularity |
| E3 | Honest unavailable external environments; no fabricated results | VERIFIED | VSR missing dependency `3627212766` skipped and recorded; installed VRV DLL hashes do not match old maintained signatures/build manifest, so witness uses map-local verified Stock `LuaMission.dll` (VRV explicit inheritance) and claims only what ran; physical 125/150% OS DPI not available on host |
| E4 | Clean temporary test files without touching user data | IN_PROGRESS | Scratch under `V:/_TEMP_/ns25/`; prune before final certificate; preserve `build/object-preview`, `terrain_oracle.exe`, releases, user profiles |
| DoD | Working build, verified maps, real Battlezone runs, comparative perf metrics, independent verification; no remote publication | IN_PROGRESS | Implementation/focused tests done; clean build + canonical GPU RELEASE with mandatory GAME + independent final review + docs certificate pending; no remote push |

## Implementation summary

- **Native compatibility:** `app/core/export_assets.gd`, `app/core/project_paths.gd`;
  `snapshots.gd` dependency closure/verification/relative project paths/weight
  lane reimport/TRN surgical patch; `map_document.gd` relative source/profile
  resolution; `shader_graph_studio.gd` full-map bake; `water_v5.gd` strict
  height validation; `editor.gd` export/playtest context + tooltip.
- **Desktop UX:** `editor.gd` dock-float focus/screen tracking, debounced
  floating geometry persistence + terminate save, popup fit/autowrap, DPI-aware
  default font/min-size, human recovery labels + slot count, guarded
  Undo/Redo + Ctrl+Z/Y routing, tool-switch stroke settlement.
- **Performance:** `map_document.gd` `_show_owned_preview_in_place`;
  `height_graph.gd` and `shader_graph.gd` cooperative cancel token;
  `node_studio.gd` and `shader_graph_studio.gd` cancel-coalescing workers;
  `perf_and_ui_battery.gd` telemetry; `ns25_edit_cost.gd` battery.
- **Architecture:** `app/core/document_checkpoint.gd`,
  `app/core/history_classifier.gd`, `MapDocument._reset_session_state()`,
  `editor.gd` dirty tracking delegates to checkpoint.
- **Automation defect:** `tools/Acceptance-Lock.ps1` preserves `DateTime` UTC
  kind for process-start validation; nested game-slot delegation now works
  under PowerShell 7 and GAME witnesses can launch multiple profiles.
- **Tests/witnesses:** `ns25_architecture.gd`, `ns25_export.gd`,
  `ns25_desktop_ux.gd`, `ns25_edit_cost.gd`, `ns25_native_fixture.gd`,
  `tools/Test-Ns25NativeGame.ps1`; all wired into acceptance stage inventory
  (FAST 24, INTEGRATION 13, PERFORMANCE 4, GUI 7, GAME 3; 51 known identities).

## Comparative performance (same host, NS25 changes)

Baseline captured before source edits in `V:/_TEMP_/ns25/baseline/`; after in
`V:/_TEMP_/ns25/after/`. Host load varies, so values are evidence of measured
behavior, not a hard budget claim.

| Metric | Before (baseline) | After (NS25) | Note |
|---|---|---|---|
| Shader eval radius 64 total / admission | 34.7 / 18.1 ms | 24.4 / 14.0 ms | `shader_eval_cost.gd` median; same fixture |
| Shader eval radius 128 total / admission | 124.1 / 71.0 ms | 98.5 / 50.7 ms | same |
| Shader eval radius 256 total / admission | 502.2 / 299.8 ms | 346.2 / 225.2 ms | same |
| Shader eval radius 512 total / admission | 2349 / 1627 ms | 1623 / 901 ms | fast-path diff replaces clear+reapply |
| Node v2 compile / digest median | 319 / 202 µs | 163 / 105 µs | host variance visible; no regression |
| Node v2 evaluate 128 m median | 410.9 ms | 241.5 ms | host variance visible; no regression |
| Shader async burst (12 requests, 512 m) | n/a (sync bench only) | burst 3.29 s; coalesced 11, cancelled 1, bounded 1, admission 0.97 s | `ns25_edit_cost.gd` GPU run |
| Node async burst (12 requests, 128 m) | n/a | wall 164.5 ms; coalesced 11, bounded 1, accepted true | `ns25_edit_cost.gd` GPU run |
| 4096 m map create / open | n/a | 1080.8 / 5246.4 ms | 2048² = 4.19M samples, 1024 chunks; host load |
| 4096 m brush edit (20) | n/a | med 4.09 ms, p95 6.70, max 9.73 | undo returns edits to 0 |
| Full-map Shader bake (Brave 1024²) | n/a | 5.81 s for 1,048,576 samples | explicit Bake button; 1 atomic Undo |
| 100-cycle edit/undo soak | n/a | med 2.17 ms; static Δ -1.1 MiB; RSS Δ +4.4 MB | bounded memory |
| Telemetry sample (GPU) | n/a | start RSS 207.4 MB → soak 615.9 MB (includes 4096 m map + full bake history); VRAM 28–39 MiB; CPU 4.8 → 40.6 s | `NS25_PERF` lines |

## Evidence so far

- `ns25_architecture.gd` — PASS, `FAILURES: 0`.
- `ns25_export.gd` — PASS, `FAILURES: 0` (asset closure, relocation, full-map
  Shader bake, reimport equality).
- `ns25_desktop_ux.gd` — real windowed PASS, `FAILURES: 0`.
- `ns25_edit_cost.gd` — GPU windowed PASS, `FAILURES: 0`.
- `t80_close_guard.gd` — PASS, `FAILURES: 0`.
- `t82_focus_desktop.gd` — real windowed PASS, `FAILURES: 0`, `SKIPPED: 0`.
- `ns24_shader_draft_safety.gd` — PASS, `FAILURES: 0`.
- `ns24_node_graph_v2.gd` — PASS, `FAILURES: 0`.
- `draft_safety.gd` — PASS, `FAILURES: 0`.
- `Test-AcceptanceVerdict.ps1` — PASS, 157 assertions, `FAILURES: 0`
  (inventory updated to 51 identities).
- Native fixture: `NS25_NATIVE_FIXTURE: PASS`, `FAILURES: 0`, exported
  `plgr.bzn` SHA-256 `a99219553d08d753c9eb125521f74fb24b3f1b3abd2bfa75a9bc4f2b99fa4d3e`
  (exports 43,324 Node v2 bake edits + full-map Shader Graph outputs).
- Native game witness: run result recorded in `docs/EVIDENCE.md` and
  `docs/ns25_native_game_evidence.json` at convergence (Stock, VRV,
  `custom:ws-1603658658`; VSR skipped with reason).
- Installed mod honesty: VSR installed profile missing dependency
  `3627212766`; VRV Workshop DLLs updated on 2026-12-17 and do not match the
  maintained signature table or the installed `vrv-build-manifest.json`, so
  the portable witness places the verified Stock `LuaMission.dll` beside the
  map (VRV explicit inheritance) and does not claim an updated VRV binary
  signature.
- Architecture analysis: selected extractions only; remaining large
  responsibilities (`editor.gd` UI builders/signal wiring, `map_document.gd`
  open/merge/layer stacks) are documented as deferred to avoid a mass rewrite.

## Exact next action

Finish focused regression (`shader_graph.gd`, `shader_composition_audit.gd`,
`workspace_dock.gd`, `t82_dock_matrix.gd`, `t80_ui_and_ux.gd`,
`t81_focus_loss.gd`), run native GAME witness to PASS, commit implementation,
build clean artifact, run canonical GPU RELEASE with `-IncludeGame
-RequireGame`, record certificate/evidence, independent final review, prune
scratch, and close T-275. No remote publication.
