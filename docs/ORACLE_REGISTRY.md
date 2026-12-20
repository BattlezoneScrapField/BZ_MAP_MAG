# Oracle registry — BZ_MAP_MAG (NS14 E2, T-201)

Every executable oracle in `app/tests/*.gd` (100) and `tools/Test-*.ps1` (37),
classified by execution contract. The canonical runner
`tools/Test-Acceptance.ps1` remains the only RELEASE authority; its stage
inventory lives in `tools/Acceptance-Verdict.ps1`
(`Get-BzmagAcceptanceStageGroups`) and is mirrored by the runner and by
`tools/Test-AcceptanceVerdict.ps1` assertions. Verdict counts must move
together — a stage added in one place only is a defect.

Classes:

- **Mandatory** — wired into FAST/INTEGRATION/PERFORMANCE/GUI; failure blocks
  the level verdict. Subject to the canonical predicate: exit 0 +
  `FAILURES: 0` sentinel + zero `SCRIPT ERROR` (and zero engine `ERROR:`
  unless the stage explicitly allows an expected engine error).
- **Extended** — real headless oracle with the canonical predicate, run
  standalone or through a dedicated PowerShell runner; not in the RELEASE
  stage inventory. Important extended oracles are candidates for wiring;
  nothing is wired without measuring its cost first.
- **GPU** — requires a real display/GPU context (no `--headless`).
- **Native game** — launches real BZCC; opt-in only (`-IncludeGame` /
  `-RequireGame` / `-Level GAME`), never part of routine RELEASE.
- **Manual interaction** — needs a human at a real desktop (focus, DPI,
  close button); headless stand-ins do not satisfy it.

NS16 B1 mode contract (T-220): the runner reports requested (`-WithGpu` as passed) vs effective (GPU enforced for GUI/PERFORMANCE/RELEASE) vs per-stage actual execution (`gpu-backed`, `headless-state-only`, `powershell-no-window`) with screenshot performed/skipped counts; FAST/INTEGRATION without `-WithGpu` is the explicit headless route and never claims GPU coverage. NS16 B2: canonical RELEASE target is `-StageTimeoutMs 480000`; per-stage explicit caps inside the runner are unchanged.
- **Helper/child** — spawned by a parent oracle; never run standalone.
- **Obsolete** — replaced with demonstrated equivalence; none currently.

## GDScript oracles (`app/tests/`)

### Mandatory — FAST (23 stages; NS24 adds `shader-draft-safety`)

| Script | Stage | Runner |
|---|---|---|
| (PowerShell) `Test-AcceptanceVerdict.ps1` | acceptance-verdict | canonical |
| (PowerShell) `Test-BznLayouts.ps1` → `bzn_layout_profiles.gd` | bzn-layouts | canonical |
| (PowerShell) `Test-AutosaveStore.ps1` → `autosave_store.gd` | autosave-store | canonical |
| `draft_safety.gd` | draft-safety | canonical |
| `ns24_shader_draft_safety.gd` | shader-draft-safety | canonical (NS24) |
| `mask_continuity.gd` | mask-continuity | canonical |
| `t80_texture_thumb_cache.gd` | t80-texture-thumb-cache | canonical |
| `t80_close_guard.gd` | t80-close-guard | canonical |
| `t81_focus_loss.gd` | t81-focus-loss | canonical |
| `t81_open_cancel.gd` | t81-open-cancel | canonical |
| `t81_asset_truth.gd` | t81-asset-truth | canonical |
| `external_change.gd` | external-change | canonical |
| `conflict_recovery.gd` | conflict-recovery | canonical |
| `semantic_merge.gd` | semantic-merge | canonical |
| `merge_ui.gd` | merge-ui | canonical |
| `object_merge.gd` | object-merge | canonical |
| `decoder_fuzz.gd` (via `Test-DecoderFuzz.ps1`) | decoder-fuzz | canonical (T-201) |
| (PowerShell) `Test-PlaytestAssets.ps1` | playtest-assets | canonical |
| (PowerShell) `Test-RunHygiene.ps1` | run-hygiene | canonical |

### Mandatory — INTEGRATION (12 stages; NS24 adds `node-graph-v2`)

`terrain_workflow.gd` (terrain-workflow; GUI level when GPU effective),
`ns24_node_graph_v2.gd` (node-graph-v2; Graph v2 correctness, migration parity, Node Studio GUI vertical slice),
`compatibility_truth.gd`, `object_authoring.gd`, `env_and_mission.gd`,
`t80_wire_static_geometry.gd`, `t81_wire_progressive.gd`,
`t82_view_mode_rebuild.gd`, `object_gestures.gd`, `t80_dock_persistence.gd`,
build-integrity (PowerShell publication oracle stage).

### Mandatory — PERFORMANCE / GUI (5 stages)

`perf_and_ui_battery.gd` (PERFORMANCE), `gpu_merge_metrics.gd`
(PERFORMANCE, GPU witness), `workspace_dock.gd` (GUI), `t80_ui_and_ux.gd`
(GUI), `t82_dock_matrix.gd` (GUI).

### Extended — headless, canonical predicate, standalone or via own runner

Run on demand for the surface they cover; not in the RELEASE inventory.
`Test-Terrain.ps1` chains terrain-workflow + bzn-layouts + autosave-store.

| Script | Entry point | Covers |
|---|---|---|
| `autosave_store.gd` | Test-AutosaveStore.ps1 | portable bundle, blobDir sweep, 3-way lock, owner/grace reclaim |
| `autosave_cadence.gd` | Test-AutosaveCadence.ps1 (also FAST) | real-time autosave cadence, gesture deferral, bounded retry |
| `autosave_publish_child.gd` | child of Test-AutosaveCrossProcess.ps1 | cross-process publish and held-lock helper |
| `bzn_layout_profiles.gd` | Test-BznLayouts.ps1 | BZN layout registry vs fixtures |
| `bzn_path_profiles.gd` | standalone | path-table layout profiles |
| `bzcc_fg_bg_paint.gd` | standalone | FG/BG LMB/RMB painting, orbit collision |
| `camera_views.gd` | Test-Acceptance.ps1 camera-views stage (INTEGRATION; standalone) | camera view/input contract, motion lifecycle across idle, activity frame policy |
| `decoder_fuzz.gd` | Test-DecoderFuzz.ps1 (also FAST) | decoder corruption fuzz |
| `dock_layout.gd` | standalone | flexible single-window docking |
| `favorites.gd` | standalone | favorites persistence contract |
| `fog_preview.gd` | standalone | fog preview contract |
| `layer_history.gd` | standalone | layer-local history filter |
| `layer_reversal.gd` | standalone | dependency-safe layer reversal |
| `merge_memory.gd` | standalone | merge memory/wall cost witness |
| `merge_native_preview.gd` | standalone | native transforms/paths in preview |
| `merge_recovery.gd` | standalone | merge → Autosave → Recovery (T-120) |
| `merge_scaling.gd` | standalone | 1024×1024 conflict scaling |
| `new_flat_map.gd` | standalone | new-map creation |
| `node_onboarding.gd` | standalone | Node Studio first flow |
| `node_studio_ux.gd` | standalone | Node Studio graph UX |
| `object_floor.gd` | standalone | place-to-floor inspector |
| `object_groups.gd` | standalone | logical object groups |
| `object_preview.gd` | Test-ObjectPreview.ps1 | VRV mesh adapter preview |
| `object_tiles.gd` | standalone | Object Browser tiles/thumbnails |
| `palette_manager.gd` | standalone | command registry, palette persistence |
| `playtest_cleanup_safety.gd` | standalone | playtest scratch cleanup ownership |
| `playtest_session.gd` | Test-Playtest.ps1 | playtest session lifecycle |
| `recovery_concurrency.gd` | standalone | concurrent recovery publication |
| `recovery_lock_race.gd` | standalone | target-lock ownership race |
| `recovery_validation.gd` | Test-RecoveryBundle.ps1 / Test-RecoveryStore.ps1 (template) | recovery classification |
| `shader_composition_audit.gd` | standalone | cross-domain shader composition audit |
| `shader_graph.gd` | standalone | procedural terrain shader graph |
| `shape_blend.gd` | standalone | shape-layer blend/ordering |
| `shape_layers.gd` | standalone | non-destructive shape layers |
| `shape_live.gd` | standalone | shape Live preview lifecycle |
| `shape_solo_groups.gd` | standalone | solo + shape groups |
| `slider_ladder.gd` | standalone | MMB value ladder gesture |
| `tool_shelf.gd` | standalone | primary tool shelf discovery |
| `top_view_perf.gd` | standalone | 2D/3D responsiveness |
| `unified_layers.gd` | standalone | unified procedural layers |
| `water_preview.gd` | standalone | water preview slice |

### Mandatory GUI stage with GPU-degrade

| Script | Notes |
|---|---|
| `interaction_audit.gd` | **Mandatory GUI stage `interaction-audit`** (T-203 promotion). GPU: 19 captures required on disk. Headless (T-207 degrade, NS15 A3/T-211 canonical-runner verified): full state assertions, captures skipped+reported (`scenarioRows=19`, `pngsSaved=0`, `capturesSkipped=19` in `audit-report.json` — never "19 PNGs"); routine non-GPU RELEASE PASSes on state evidence. BLOCKED row only on missing fixtures. Optional 4th arg `vrv_dir` (NS15 A2/T-210): consumed at 4 args, validated by the editor's `tools/bzn_compat.py` rule, invalid value fails the audit honestly. |

### GPU — real display required

| Script | Notes |
|---|---|
| `roadmap_gui_proof.gd` | no-`--headless` visual proof + benchmarks |
| `merge_c3_matrix.gd` | rendered heatmap matrix in a viewport |
| `merge_preview_pixels.gd` | rendered Top View pixel witness |
| `merge_rendered_witness.gd` | rendered merge preview witness |
| `t82_wire_bench.gd` | cold/warm static-Wire GPU activation benchmark |
| `wire_render_probe.gd` | real editor 3D viewport wire probe |
| `bzcc_fg_bg_paint.gd` | also GPU-shaped; classified Extended when run headless |

### Manual interaction

| Script | Why manual |
|---|---|
| `t82_focus_desktop.gd` | real desktop focus/close witnesses that headless Node calls cannot satisfy |
| `t82_tile_thumbnails.gd` | panel thumbnail rendering at real DPI (headless stand-in only) |

### Helper/child — spawned by parents, never standalone

| Script | Parent |
|---|---|
| `recovery_concurrency_child.gd` | `recovery_concurrency.gd` |
| `recovery_lock_child.gd` | `recovery_lock_race.gd` |

### Benchmark (not a pass/fail oracle)

| Script | Notes |
|---|---|
| `benchmark.gd` | measurement harness; output is data, not a verdict |

## PowerShell runners (`tools/Test-*.ps1`, 37)

| Runner | Class | Godot stage predicate |
|---|---|---|
| Test-Acceptance.ps1 | Mandatory (canonical) | exit 0 + sentinel + zero SCRIPT ERROR + zero engine ERROR |
| Test-AcceptanceVerdict.ps1 | Mandatory (FAST stage) | pure matrix asserts, no Godot |
| Test-AcceptanceLock.ps1 | Extended | concurrency/lock matrix, no Godot stage |
| Test-AutosaveStore.ps1 | Mandatory (FAST via canonical) + Extended standalone | canonical predicate |
| Test-AutosaveCadence.ps1 | Mandatory (FAST via canonical) + Extended standalone | canonical predicate |
| Test-AutosaveCrossProcess.ps1 | Mandatory (FAST via canonical) + Extended standalone | exit 0 + zero SCRIPT ERROR + PASS lines |
| Test-LaunchRoute.ps1 | Mandatory (FAST via canonical) + Extended standalone | pure fixture asserts, no Godot |
| Test-BuildPublication.ps1 | Extended (build-integrity stage consumes its oracle) | publication graph asserts |
| Test-BznLayouts.ps1 | Mandatory (FAST) + Extended | canonical predicate |
| Test-BznObjectMove.ps1 | Extended | object-move asserts |
| Test-BznTools.ps1 | Extended | BZNTools component asserts |
| Test-DecoderFuzz.ps1 | Mandatory (FAST, T-201) + Extended | exit 0 + FUZZ COMPLETE + FAILURES: 0 + zero SCRIPT ERROR/ERROR |
| Test-ObjectPreview.ps1 | Extended | canonical predicate |
| Test-Playtest.ps1 | Extended (native-adjacent; launches via Start-Playtest) | canonical predicate on validator |
| Test-PlaytestAssets.ps1 | Mandatory (FAST) | canonical predicate |
| Test-RecoveryBundle.ps1 | Extended | canonical predicate on template run (NS14 E3) |
| Test-RecoveryStorage.ps1 | Extended | storage asserts |
| Test-RecoveryStore.ps1 | Extended | canonical predicate on template run (NS14 E3) |
| Test-ReleaseStore.ps1 | Extended | storage asserts (dedupe, corrupt blob, junction, active executable, cleanup) |
| Test-ReleaseCheckpoint.ps1 | Extended (pure asserts, RED/GREEN fixtures) | checkpoint generator parsing, fail-closed markers, atomic write |
| Test-ReleaseIdentity.ps1 | Extended standalone | one identity chain across pointer/manifest/checkpoint/summary/EVIDENCE |
| Test-ReleaseIdentity-Fixtures.ps1 | Extended (fixtures) | identity validator RED/GREEN matrix |
| Test-ResourceAdmission.ps1 | Extended | dependency admission guards |
| Test-RunHygiene.ps1 | Mandatory (FAST `run-hygiene`) | cleanup, ownership, handoff hashes, reserved names, wave registry |
| Test-SourceDigest.ps1 | Extended (pure asserts, no Godot) | source digest V1/V2 and mutation sensitivity |
| Test-ArtifactLifecycle.ps1 | Extended (portable artifact road) | publication graph, install old bundle + real settings, upgrade hash identity, startup preserves settings bytes/mtime, packaged validator READY on Stock PLGR, uninstall keeps user data, operator profile untouched |
| Test-StageLifecycle.ps1 | Extended | bounded output drain and stage lifecycle fixtures |
| Test-Terrain.ps1 | Mandatory FAST chained runner | terrain-workflow + bzn-layouts + autosave-store |
| Test-TileTextureGame.ps1 | GAME (opt-in) | tile texture playtest witness |
| Test-ValidatorCacheConsistency.ps1 | Extended | validator cache identity |
| Test-BuildProvenance.ps1 | Extended (fake-Godot fixtures) | import-failure abort, dependency refusal, mid-build mutation |
| Test-MergeAB.ps1 | Benchmark driver (not a verdict stage) | cross-variant full-lane digest parity |
| Test-Ns24MutationWitness.ps1 | Extended (mutation witness, no verdict stage) | disposable app copies reintroduce F91-01 silent v1 fallback, F89-01 dirty omission, F89-02 draft-switch loss, F89-04 stale-base overwrite and F91-04 restore-before-apply; each oracle must fail |
## NS19 additions (2026-12-14)

| Runner / script | Class | Predicate |
|---|---|---|
| Test-SourceDigest.ps1 | Extended (pure asserts, no Godot) | V1 historical recompute on live tree; V2 png/ico/uid/new-type mutation sensitivity; tests/.godot non-inputs |
| Test-BuildProvenance.ps1 | Extended (fake-Godot fixtures, no real export) | import-failure abort + pointer preserved; missing-dependency explicit failure; mid-build mutation detection |
| Test-MergeAB.ps1 | Benchmark driver (not a verdict stage) | cross-variant full-lane digest parity; envelope-bound variance verdicts |
| `app/tests/stall_calibration.gd` | Mandatory (PERFORMANCE stage `stall-calibration`) | known injected stalls 16..2000 ms detected in containing gaps |
| `app/tests/merge_ab_bench.gd` | Benchmark (driven by Test-MergeAB) | lane digests + alias-mutation regressions |
| `app/tests/beginner_journey.gd` | Mandatory (GUI stage `beginner-journey`) | create→sculpt→layers→nodes→objects→paths→save/reopen→export/reimport FAILURES: 0 |

Stage inventory after NS19: 37 synthetic + 2 reason-coded GAME
skips = 39 known identities (was 35/37; 37 is the registered
inventory, measured PASS count lands at NS19 certification). PS
runner count 28.

## NS21 additions (2026-12-15)

| Runner / script | Class | Predicate |
|---|---|---|
| `app/tests/autosave_cadence.gd` + Test-AutosaveCadence.ps1 | Mandatory FAST stage `autosave-cadence` | clock/cadence witnesses at 30/60/100/144 fps + editor gesture deferral, bounded retry, manual-save reset |
| `app/tests/autosave_publish_child.gd` + Test-AutosaveCrossProcess.ps1 | Mandatory FAST stage `autosave-cross-process` | three independent processes get distinct sequences; a hard-killed lock owner is reclaimed |
| `app/tests/camera_views.gd` | Mandatory INTEGRATION stage `camera-views` | independent camera motions across an idle boundary in Orbit/RTS/Fly + activity-aware frame policy |
| `tools/Get-LaunchRoute.ps1` + `tools/Test-LaunchRoute.ps1` | Mandatory FAST stage `launch-route` | candidate vs certified routes across 8 fixture states (19 assertions) |

Stage and runner counts: `tools/Test-Acceptance.ps1` plus its
`acceptance-verdict` matrix is the authority; the NS19 tail above is
history (PS runner count is now 32).


## NS22 additions (2026-12-16)

| Runner / script | Class | Predicate |
|---|---|---|
| `tools/Get-LaunchRoute.ps1` + `tools/Test-LaunchRoute.ps1` | Mandatory FAST stage `launch-route` (extended) | `-Plan` single-call decision consumed by `BZ_MAP_MAG.cmd`; 12 fixtures / 57 assertions: mandatory fields, exact artifact equivalence, companion/helper files, malformed and historical schemas, CMD dry-run and isolated stub launches with no-start refusal proof |
| `app/tests/autosave_store.gd` §10g/10h | Mandatory FAST stage `autosave-store` | deterministic stale-reclaim barriers: delayed reclaimer vs contended reclaim + active successor generation; direct Windows open-handle delete-refusal probe |
| `app/tests/autosave_cost.gd` | Benchmark (not a verdict stage) | full autosave transaction phase profile on 256²/1024²/2048² synthetic terrains (clean/light/heavy), main-thread prepare vs background publication, save/recovery parity |
| `app/tests/terrain_dirty_cost.gd` | Benchmark (not a verdict stage) | 3D/2D dirty-queue vs synchronous updates, per-step max latency, chunk/tile/geometry/preview memory amplification on 256²/1024²/2048² terrains |
| `app/tests/terrain_workflow.gd` | Mandatory INTEGRATION stage `terrain-workflow` | new dirty-region parity (partial vs complete rebuild) and stroke-parity (hold cadences, motion event frequencies, frame processing) suites |
| `app/tests/shader_graph.gd` / `shader_composition_audit.gd` | Extended standalone | empty/no-output validation, ExistingTile scalar socket, bake-mute no-double-export, shader composition invariants |


## NS23 additions (2026-12-16)

| Runner / script | Class | Predicate |
|---|---|---|
| `app/tests/autosave_cadence.gd` | Mandatory FAST stage `autosave-cadence` (extended) | deterministic phase barriers: document switch identity, stale failure, manual save, reopen generation, `Thread.start()` failure, safe shutdown phases (previous generation preserved, no abandoned stage dir), `autosave_now` overlap refusal, idle policy/poll-timer responsiveness |
| `app/tests/terrain_workflow.gd::test_frame_schedule_dependencies` | Mandatory INTEGRATION stage `terrain-workflow` (extended) | dense-water outline vs surface separation, path dependency invalidation, budgeted parity (outline/path/material pixels), combined queue drain and bounds |
| `app/tests/unified_layers.gd` | Standalone layer suite (extended) | sculpt/color/shader duplicate + Undo/Redo + panel UI, solo UI parity, shape groups rendered in Scene Tree, save/reopen persistence, transient solo |
| `app/tests/shader_graph.gd` | Standalone shader suite (extended) | Shader Graph draft dirty state + draft Undo/Redo + discard, ColorRamp stop removal with 2-stop minimum rule |
| `app/tests/terrain_frame_budget.gd` | Benchmark (not a verdict stage) | sync vs budgeted water/path/material/top drains + combined frame, brush/input/housekeeping costs |
| `app/tests/runtime_responsiveness.gd` | Benchmark (not a verdict stage) | frame policy + bounded poll/idle tick cadence during a real background autosave job (headless; physical desktop NOT_RUN) |


## NS24 additions (2026-12-17)

| Runner / script | Class | Predicate |
|---|---|---|
| `app/tests/ns24_shader_draft_safety.gd` | Mandatory FAST stage `shader-draft-safety` | Shader Graph draft safety C1-C4 (dirty gates, per-layer/panel draft preservation, recovery completeness, conflict-aware commit/Save as New/Save & Exit), F91-04 transactional restore + partial recovery, F91-06 document-wide draft commit, F91-07 async Shader evaluation lifecycle/ownership |
| `app/tests/ns24_node_graph_v2.gd` | Mandatory INTEGRATION stage `node-graph-v2` | F91-01 malformed/unsupported v2 classification without silent v1 fallback, F91-02 explicit output authority, F91-03 canonical parameter schema + finite admission, D4 required inputs/active closure, D2 v1 migration quantized parity, D3 Node Studio v2 GUI vertical slice with preview/Keep Layers/save-reopen/bake/Undo-Redo and mixed v1/v2 stack, Wave E async identity/stale rejection |
| `app/tests/shader_eval_cost.gd` | Benchmark (not a verdict stage) | ShaderGraphStudio prepare/evaluate/materialize/upload/admission phase timing across 64/128/256/512 m radii on the reference fixture |
| `app/tests/node_graph_v2_cost.gd` | Benchmark (not a verdict stage) | controlled v1 vs migrated-v2 large-map evaluation, multi-Noise scaling, compile/digest/snapshot/material/preview admission/full bake timing |
| `tools/Test-Ns24MutationWitness.ps1` | Extended mutation witness | five rewrite mutants (node v2 fallback, Shader dirty state, draft switch, stale base, restore ordering); every mutant must kill its oracle |
| `app/tests/terrain_workflow.gd` (NS24 F block) | Mandatory INTEGRATION stage `terrain-workflow` (extended) | interactive `show_path(..., true)` bounded queue, empty/deleted path geometry clearing, rapid replacement, selection highlighting, terrain-dependent parity |
| `app/tests/terrain_frame_budget.gd` | Benchmark (extended) | adds interactive `show_path(..., true)` call/slice measurement; cooperative main-thread slice only, no hard 4 ms frame claim |

NS24 stage inventory: FAST 23 + INTEGRATION 12 + PERFORMANCE 3 + GUI 6 = 44
synthetic required stages + 2 reason-coded GAME skips = 46 known identities;
33 PowerShell `Test-*.ps1` runners.


## NS25/T-275 additions

- FAST 24 (adds `ns25-architecture` -> `app/tests/ns25_architecture.gd`);
  INTEGRATION 13 (adds `ns25-export` -> `app/tests/ns25_export.gd`);
  PERFORMANCE 4 (adds `ns25-edit-cost` -> `app/tests/ns25_edit_cost.gd`);
  GUI 7 (adds `ns25-desktop-ux` -> `app/tests/ns25_desktop_ux.gd`);
  GAME 3 (adds `ns25-native-game` -> `tools/Test-Ns25NativeGame.ps1` with
  `app/tests/ns25_native_fixture.gd`). Known identity inventory = 51.
- Focused helpers: `ns25_native_fixture.gd` (self-contained Lua map with Node
  Graph v2 Bake + Shader Graph + portable export), `Test-Ns25NativeGame.ps1`
  (real Stock/VRV/custom-mod launches; VSR reason-coded unavailable).
- NS24 counts above remain historical; canonical runner/verdict now carry the
  NS25 inventory and 157 verdict assertions.

## Night Hunt 7/10 additions (2026-12-20)

| Runner / script | Class | Predicate |
|---|---|---|
| `app/tests/stranger_eyes.gd` | Mandatory GUI stage `stranger-eyes` (headless by design) | first-run clarity, menu truth, stale tooltip recovery, disabled-control reasons across Attributes/Tools/Textures/Object Browser/studios/Layers, keyboard-focusable collapsible headers, palette shortcut dedup, and 1120x690 font-24 layout across default/Textures/Object Browser/Mission/Environment/Settings/New Map; 60 PASS checks after Stage 8 additions |
| `app/tests/interaction_audit.gd` | Mandatory GUI stage `interaction-audit` (regression fixed) | Layers panel no longer exceeds the left dock width at 1280x720 (148 <= 160 px) after HFlow rows + header ellipsis; 19 headless scenarios PASS |
| `app/tests/layer_history.gd` | Standalone layer oracle (regression fixed) | empty `materials: {}` on height transactions classifies as `terrain_height`, populated materials still `terrain_material` |

- GUI 8 (adds `stranger-eyes` -> `app/tests/stranger_eyes.gd`);
  GAME 3 unchanged; RELEASE synthetic required 49; known identity inventory = 52.
- `tools/Test-Acceptance.ps1` runs `stranger-eyes` headless (even in GPU runs,
  preserving operator desktop focus); `Test-AcceptanceVerdict.ps1` remains 157
  assertions with updated inventory counts.
- Quality evidence: `docs/nh7_quality_evidence.json` and
  `docs/NH7_QUALITY_EVIDENCE.md`; raw narrow/test logs under
  `docs/acceptance-evidence/nh7-quality/`. Narrow reproduction base `18feead`
  exited 1 with 6 failures; fixed `eb14f45` exited 0 with 0 failures; Node
  Studio NODES+Textures font-24 refinement included in `eb14f45`.

## Night Hunt 8–10 additions (2026-12-20/21)

| Runner / script | Class | Predicate |
|---|---|---|
| `app/tests/camera_views.gd` | Mandatory INTEGRATION/GUI stage `camera-views` (extended) | startup reads `editor.cfg` without creating or rewriting it; unknown sections and existing settings bytes are preserved until a persisted setting changes |
| `app/tests/stranger_eyes.gd` | Mandatory GUI stage `stranger-eyes` (extended) | 60 PASS checks after Stage 8 disabled-reason, full-title header tooltip and Shader Graph font-24 containment additions |
| `app/tests/locks_and_doors.gd` + `tools/Test-LocksAndDoors.ps1` | Extended lock/ownership oracle | foreign lock directories are refused, only validated single-owner lock records are reclaimed, and target-lock shape mutations kill the test |
| `app/tests/stage_hold_child.gd` | Helper/child — spawned by `ns25_architecture.gd` | holds a staged recovery owner marker for bounded-lifecycle checks |
| `tools/Test-BuildProvenance.ps1` | Extended (fake-Godot fixtures) | unchanged 10 assertions; now runs under a broken `py` launcher because Python candidate probing tolerates failed native stderr |
| `tools/Test-ArtifactLifecycle.ps1` | Extended (portable artifact road, 29 assertions) | installs older certified bundle with real settings in private `APPDATA`, upgrades to current clean artifact, verifies manifest/helper hashes, startup leaves settings bytes and mtime unchanged, rejects unexpected artifact log lines, packaged validator READY on Stock 1192 PLGR, uninstall keeps user data, live operator profile untouched |
| `tools/Test-ReleaseStore.ps1` | Extended (storage oracle, extended) | barrier child uses the current PowerShell host so pwsh 7 does not leak PSModulePath to a 5.1 child; passes under both hosts |

Night start had 97 app test scripts and 35 PowerShell `Test-*.ps1` runners;
tonight added `app/tests/locks_and_doors.gd`, `stage_hold_child.gd`,
`stranger_eyes.gd` and `tools/Test-LocksAndDoors.ps1`,
`Test-ArtifactLifecycle.ps1` → 100 app test scripts and 37 runners. Build and
Test-Acceptance headless smoke starts use a private `APPDATA` and bounded
30 s timeout with PID-scoped cleanup on timeout.
