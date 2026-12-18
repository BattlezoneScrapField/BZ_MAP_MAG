# Night Shift 25 — Native Compatibility, UX, Performance & Architecture

- **Ticket:** T-275
- **Handoff:** `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-92.md` — SHA-256
  `0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838`
- **Previous certified implementation:** `f82a1696cb8d11b1a11d088b92cd56116365e644`
  (NS24; NS23 `7b6ee88` remains immutable history)
- **Base checkout:** `main` at `5e26a83` (docs-only after `f82a169`)
- **Status:** CERTIFIED / READY_FOR_RELEASE at `9bf6794` — clean artifact
  `9bf6794-a86032f8bf5c-clean-8b7f31920181`, canonical GPU RELEASE with
  mandatory GAME `PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`, run
  `bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0`, master godot.log SHA-256
  `398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2`.
  Independent final acceptance recorded below (PASS).
- **Work state:** `docs/WORK_REGISTER.json`

## Clause matrix

| Clause | Requirement | Disposition | Implementation / evidence |
|---|---|---|---|
| A1 | Allow real Battlezone launch for automated checks; run RELEASE with GPU and mandatory GAME stages | VERIFIED | `Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame` on clean `9bf6794` PASS=51 FAIL=0 SKIPPED=0; real Stock/VRV/custom launches plus game-playtest and tile-texture-playtest PASS |
| A2 | Create, save, reopen and launch maps in Stock, VRV and other available compatible mods | VERIFIED | `app/tests/ns25_native_fixture.gd` creates 512 m Stock Lua map, applies/bakes Graph v2, adds Shader Graph layer, saves/reopens `.bzmag`, exports native folder + Stock `LuaMission.dll`; `Test-Ns25NativeGame.ps1` launches same folder under `stock`, `vrv`, `custom:ws-1603658658`; VSR honestly skipped (installed VSR missing Workshop dep `3627212766`) |
| A3 | Verify map portability between mods without BZ_MAP_MAG dependency | VERIFIED | Self-contained exported folder launched in three profiles with no asset profile/linked roots; `ns25_export.gd` relocation + standalone asset resolution PASS |
| A4 | Implement/improve export of user assets next to map | VERIFIED | New `app/core/export_assets.gd`: transitive ODF inheritance, meshes, materials, textures, sounds, mission DLL/Lua, Vrvsnd assets; `Snapshots.export_native(..., export_dependencies)` copies/verifies assets, refuses collisions/packed user assets; `ns25_export.gd` covers custom ODF→parent→mesh→material→2 textures→WAV→DLL closure PASS; editor Export and Playtest pass context |
| A5 | No hidden local absolute path dependency | VERIFIED | `app/core/project_paths.gd` + portable `.bzmag` source/assetProfile relative paths; `MapDocument.open` resolves relative and still accepts legacy absolute projects; `ns25_export.gd` moves folder, reopens and exports PASS |
| A6 | Preserve unknown fields of original game formats | VERIFIED | Existing byte-preserving BZN/TER/WAT/SKY paths retained; fixed WAT invalid height dictionary refusal (`water_v5.gd`); TRN texture rewrite is line-surgical (CRLF/comments/unknown lines preserved); `snapshots.gd` now verifies weight lanes on export; `ns25_architecture.gd` covers weight edits, WAT refusal, TRN byte-line identity PASS |
| A7 | Verify real launch after Node Graph v2 and Shader Graph | VERIFIED | Graph v2 Bake + full-map Shader Graph outputs verified in exported TER in `ns25_native_fixture.gd`; full-map Shader bake fix in `shader_graph_studio.gd` verified by `ns25_export.gd`; real launches in `Test-Ns25NativeGame.ps1` |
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
| E1 | Parallel subagents and independent verification | VERIFIED | Four read-only Explore audits in parallel; pre-release code review findings repaired; independent final acceptance read-only audit returned `INDEPENDENT_FINAL_ACCEPTANCE: PASS` |
| E2 | Fix defects before passing checks, do not stop at plan, no administrative bloat | VERIFIED | Defects found and repaired: missing weight_edits dirty tracking, WAT mixed-drop, TRN rewrite, Shader regional bake muting layer, absolute .bzmag paths, missing asset closure, dock float focus/geometry, dialog overflow, PowerShell JSON DateTime game-slot bug (`Acceptance-Lock.ps1`), Shader cancellation granularity |
| E3 | Honest unavailable external environments; no fabricated results | VERIFIED | VSR missing dependency `3627212766` skipped and recorded; installed VRV DLL hashes do not match old maintained signatures/build manifest, so witness uses map-local verified Stock `LuaMission.dll` (VRV explicit inheritance) and claims only what ran; physical 125/150% OS DPI not available on host |
| E4 | Clean temporary test files without touching user data | VERIFIED | Scratch under `V:/_TEMP_/ns25/`; prune before final certificate; preserve `build/object-preview`, `terrain_oracle.exe`, releases, user profiles |
| DoD | Working build, verified maps, real Battlezone runs, comparative perf metrics, independent verification; no remote publication | VERIFIED | Clean artifact `9bf6794-a86032f8bf5c-clean-8b7f31920181`; GPU RELEASE with mandatory GAME PASS=51; Stock/VRV/custom real launches; comparative metrics artifact; independent final acceptance PASS; no remote push |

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

Raw baseline/after benchmark logs and the canonical `ns25-edit-cost` stage log
are committed under `docs/acceptance-evidence/ns25-quality/` (hashes in
`docs/ns25_quality_evidence.json` and `docs/ns25_performance_comparison.json`).
Host load varies, so values are evidence of measured behavior, not a hard budget
claim.

| Metric | Before (baseline) | After (NS25) | Note |
|---|---|---|---|
| Shader eval radius 64 total / admission | 30.7 / 16.1 ms | 32.3 / 16.6 ms | `shader_eval_cost.gd` median; same fixture; host variance |
| Shader eval radius 128 total / admission | 133.9 / 68.5 ms | 128.4 / 68.6 ms | same |
| Shader eval radius 256 total / admission | 509.6 / 341.7 ms | 504.6 / 305.7 ms | same |
| Shader eval radius 512 total / admission | 2440.5 / 1405.1 ms | 2183.0 / 1191.4 ms | fast-path diff replaces clear+reapply |
| Node v2 compile / digest median | 216 / 165 µs | 294 / 181 µs | host variance; no node evaluator optimization claimed |
| Node v2 evaluate 128 m median | 354.0 ms | 318.6 ms | host variance; no node evaluator optimization claimed |
| Shader async burst (12 requests, 512 m) | n/a (sync bench only) | burst 2.90 s; coalesced 11, cancelled 1, bounded 1, admission 0.86 s | `ns25_edit_cost.gd` GPU run |
| Node async burst (12 requests, 128 m) | n/a | wall 147.3 ms; coalesced 11, cancelled_jobs 1, bounded 1, accepted true | `ns25_edit_cost.gd` GPU run |
| 4096 m map create / open | n/a | 773.8 / 3498.6 ms | 2048² = 4.19M samples, 1024 chunks; host load |
| 4096 m brush edit (20) | n/a | med 2.54 ms, p95 3.57, max 10.06 | undo returns edits to 0 |
| Full-map Shader bake (Brave 1024²) | n/a | 6.02 s for 1,048,576 samples | explicit Bake button; 1 atomic Undo |
| 100-cycle edit/undo soak | n/a | med 1.76 ms; static Δ -1.2 MiB; RSS Δ +4.4 MB | bounded memory |
| Telemetry sample (GPU) | n/a | start RSS 210.3 MB → after 4096 m 408.9 MB → soak 611.1 MB (includes 4096 m map + full bake history); VRAM 13.2–34.5 MiB; CPU 2.94 → 33.48 s | `NS25_PERF` lines |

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

## Final verification receipts (`9bf6794`)

- **Clean build:** `tools/Build-Desktop.ps1 -Godot V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe -RequireClean -ToRoot` from clean `9bf6794573ca8c78e98ba5e29e326a812b2ae2bf` produced artifact `9bf6794-a86032f8bf5c-clean-8b7f31920181`: sourceDigest `a86032f8bf5c04bd30404b4f1b0d8144cc49267d37127078afdeb79b6c8fc256`, artifactDigest `8b7f31920181b76e09b90d061775d61079d5349c66211f571108d37ba76b429e`, PCK `945aa51f387107157525def0cd56845ea3703639522be8b37d31203c17dd7a78`, EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, helpersDigest `9aa2ffc70b9c695b51f1e043f4a7f02b9372f27f25fa00d825cf60a0c048fda6`, manifestSha256 `20962e0c16e49bc7d21f078218280c4184de4efdbe437ef901f4af06be7d8298`, gitDirty=false.
- **Canonical RELEASE (GPU + mandatory GAME):** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000` on clean `9bf6794` -> `VERDICT=READY_FOR_RELEASE, PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`, run `bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0`, master godot.log SHA-256 `398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2`, summed PASS 2094.4 s, `nativeVerification.status=PASS`, `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`, `failures=[]`.
- **GAME witnesses in canonical run:** `game-playtest` PASS (`colorLayerRgb=FF8080`, sample 102600, reachedRun/normalExit true, log `3f6fc377...e268`); `tile-texture-playtest` PASS (control 1.69%, painted 0.18% within 3.00%; tile change 47.56% >= 6.00%; stage log `4fd37a0f...1ca8e`); `ns25-native-game` PASS (Stock log `0713c386...efa3a`, VRV log `1a08e684...6f482d`, custom ws-1603658658 log `3b34a3e6...5dce5`; stage log `bd7ada73...95a1`; VSR skipped reason missing dependency 3627212766). Evidence artifact: `docs/ns25_native_game_evidence.json`.
- **Acceptance summary:** `docs/acceptance-summary.json` regenerated from the report (wave NS25, counts 51/0/0/0/0, native PASS, artifact pointer binding).
- **Inventory:** FAST 24, INTEGRATION 13, PERFORMANCE 4, GUI 7, GAME 3 = 51 known identities; `Test-AcceptanceVerdict.ps1` PASS 157 assertions; `Test-RunHygiene.ps1` PASS (17 handoff sidecars).
- **Focused/regression evidence:** `ns25-architecture`, `ns25-export`, `ns25-desktop-ux`, `ns25-edit-cost` all PASS in RELEASE; pre-release focused reruns and draft/shader/composition/NS24 oracles all `FAILURES: 0`; real windowed `t82_focus_desktop` PASS (0 skipped).
- **Independent pre-release review:** read-only reviewer found one critical (PowerShell 7 DateTime UTC-kind game-slot liveness) and major findings (water tool-switch lock, closure silent missing mesh/parent, stale shader layers on reused document, offline export fail, Shader close cancellation, path separator equality); all confirmed findings repaired and re-tested before this certificate. Final independent acceptance review is recorded after the certificate docs commit.
- **Commits:** `0bac582` feat implementation, `c95381d` docs intake/ledger, `15c33b3`/`5792c31` uid sidecars + working Python, `628b4f4` path/profile fix, `9bf6794` tile witness .NET references.

## Exact next action

NS25 is certified and closed in synthetic + GPU + real-native scope at `9bf6794`.
Independent final acceptance and temporary cleanup are recorded in the final docs
commit after the certificate. VSR native launch remains honestly unavailable
until the installed Workshop profile supplies dependency 3627212766. Remote
publication remains `PUBLICATION_PENDING` (no remote push/tag).

## Independent final acceptance (`9bf6794` / `8c1fde7`)

A fresh read-only Explore reviewer audited the clean tree at docs HEAD `8c1fde7`
(certified implementation `9bf6794`) and returned
`INDEPENDENT_FINAL_ACCEPTANCE: PASS` with no concrete defects/blockers:

- Clean `git status`; `9bf6794` ancestor; docs-only delta from `9bf6794`;
  recomputed root/release PCK `945aa51f...dd7a78`, EXE `ae29b51b...db57b549b`,
  manifest `20962e0c...7d8298`, helper hashes.
- Pointer, manifest, checkpoint certificate, acceptance summary and EVIDENCE
  T-275 agree on source revision `9bf6794573ca8c78e98ba5e29e326a812b2ae2bf`,
  artifact `9bf6794-a86032f8bf5c-clean-8b7f31920181`, counts `51/0/0/0/0`,
  run `bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0`, master SHA-256
  `398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2`.
- Recomputed master/GAME stage logs and Battlezone logs: 51/51 PASS,
  nativeVerification.status=PASS; Stock `0713c386...efa3a`, VRV
  `1a08e684...6f482d`, custom ws-1603658658 `3b34a3e6...5dce5` all reached
  MISSION/RUN, normal shutdown, zero SAVEGAME CORRUPT; VSR reason-coded missing
  dependency `3627212766`; tile witness PASS (1.69%/0.18%/47.56%);
  ns25-architecture/export/desktop-ux/edit-cost end FAILURES: 0.
- Handoff #92 SHA-256, ledger A/B/C/D/E/DoD dispositions and boundaries
  (VSR, VRV updated DLL signatures, 96-DPI host, no remote push) verified;
  Test-ReleaseIdentity PASS 749 assertions (CERTIFICATE_IDENTITY_VALID,
  IMPLEMENTATION_EQUIVALENT, NATIVE_VERIFIED, PUBLICATION_PENDING),
  Test-AcceptanceVerdict PASS 157, Test-RunHygiene PASS (17 sidecars).
  Spot-check of certified diff found no critical breakage.

Residual non-blocking wording and stale pre-release native log references in
the performance JSON were corrected in the final docs record.
verify_final_state.mjs now checks INDEPENDENT_FINAL_ACCEPTANCE: PASS here and
in EVIDENCE.

INDEPENDENT_FINAL_ACCEPTANCE: PASS

## Quality evidence obligations (`docs/ns25_quality_evidence.json`)

Post-certificate docs-only record for QUALITY_MAX obligations; no implementation
or artifact change, certificate remains `9bf6794`.

- **Root-cause research + narrow reproduction:** temporary script
  `docs/acceptance-evidence/ns25-quality/narrow_repro.gd` run against base
  `5e26a83` exited 1 with 3 failures (`weight-only edit marks editor dirty`,
  `bake edits every map sample (4096/1048576)`, far-corner missing) and against
  fixed `9bf6794` tree exited 0 with `FAILURES: 0` (`1048576/1048576`). Raw logs:
  `narrow-prefix.log` SHA-256 `b1ec1f81f3ee1d1a1f523426cded16a1b9f8eaa6fa88e78c294953498aa6c629`,
  `narrow-fixed.log` SHA-256 `2f1ab40ba22002fc5a8310c4baa4385afc23304cb7501e7f726b371dc570a8c6`.
- **Alternative evaluation:** documented options and measured trade-offs for
  Shader bake scope, preview admission (clear/restore vs native/Rust bridge vs
  owned-preview diff), async stale-job control, DocumentCheckpoint vs mirror,
  HistoryClassifier vs branches, export closure/portability, dock layout and
  PowerShell DateTime handling.
- **Behavioral verification:** canonical RELEASE remains 51/51 PASS; direct
  `ns25-architecture`, `ns25-export`, `ns25-desktop-ux` reruns PASS with log
  hashes byte-equal to canonical stage logs; real Stock/VRV/custom Battlezone
  runs PASS; VSR reason-coded skip; performance comparison recorded.
- **Refinement:** independent pre-release review findings (critical DateTime
  game-slot bug plus major findings) repaired before certification; failed
  first/second RELEASE attempts fixed (`628b4f4`, `9bf6794` and tooling), third
  RELEASE 51/51; final independent audit at `8c1fde7` PASS with stale wording
  corrected and revalidated.
- Readable report: `docs/NS25_QUALITY_EVIDENCE.md`; machine-readable:
  `docs/ns25_quality_evidence.json`; `docs/verify_final_state.mjs` now checks
  the artifact fields and evidence log hashes.
