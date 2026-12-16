# NIGHT SHIFT 23 ledger — SAIHANDOFF-BZ_MAP_MAG-88 (MODE 2)

Subject: T-273 (SRC-101, full source `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-88.md`,
SHA-256 `f6b28b75fa9e487f5dee2b915cbbaf4a47e97d4041cd7f690e7f0797b1a8ca4c`,
20,020 bytes). Entry certified implementation `b8d56ed`
(artifact `b8d56ed-bcac5d30109e-clean-5d257b82d483`), publication
`PUBLICATION_PENDING`; policy QUALITY > TIME; autonomous recursive convergence.
NS22 and prior Night Hunt stages remained closed; no exhausted corpus search
was reopened; no native game launch, remote push or tag move occurred.

## Wave dispositions

| Wave | Content | Status | Witness |
|---|---|---|---|
| A (F88-01..03) | Autosave job lifecycle: document identity, thread-start failure, safe shutdown | IMPLEMENTED + VERIFIED | `editor.gd` job captures document_id, open generation, source path, captured edit revision/source revision, manual-save generation; stale completions keep their historical slot but never move current clock/last_autosave/status. `Thread.start()` error handled with retry/diagnostic/cleanup. Quit enters responsive finishing state with real phase progress; worker cancels only at safe pre-publication boundaries; artifact rename is point of no return; `_autosave_quitting` latch prevents replacement jobs in the quitting frame; `autosave_now` refuses overlap. `autosave_cadence.gd` semaphore-barrier tests for switch A→B, stale failure, manual save, reopen generation, start failure, quit during lock/snapshot/verify/publish/retention, no-replacement-after-quit, overlap refusal, responsiveness. Stage `autosave-cadence` FAILURES: 0 |
| B1 (F88-04) | Budget water and mission-path dependencies | IMPLEMENTED + VERIFIED | `terrain_view.gd`: height edits rebuild only height-dependent water outline (surface untouched), outline/path rebuilds time-sliced under shared frame deadline; path invalidation only when dirty region intersects a displayed point's full 2×2 bilinear cell; single-point path crosses preserved; bind clears outline. `terrain_workflow.gd::test_frame_schedule_dependencies` FAILURES: 0; sync vs budgeted numbers in `PERFORMANCE_METRICS.md` |
| B2 (F88-05) | Material scheduling | IMPLEMENTED + VERIFIED | `terrain_view.gd::enqueue_material_refresh` coalesces per layer and slices rows under the shared frame deadline; TILES blocks vs sample coordinates handled; left/upward merge cursor rewind; texture uploads throttled 100 ms mid-drain, exact final upload; Top View repaint uses existing budgeted tile queue; grayscale/preview routing in `editor.mark_material_refresh`. Whole-map 1024² sync 2726 ms → worst step 8.3 ms; pixel parity checks in `terrain_workflow.gd` FAILURES: 0 |
| B3 | Total frame coordination | MEASURED + COORDINATED | Material, water outline and path queues each advance at least one unit per step even while chunks own the budget (no starvation); all queues share the 4000 µs deadline and drain deterministically (`NS23_FRAME_COST` combined 58 steps, worst 20.3 ms on synthetic 1024² dense fixture). Brush mutation 2.4 ms, synthetic input 7 µs, housekeeping 21 µs; GPU submission / UI paint / physical desktop NOT_RUN |
| C (F88-06) | Runtime responsiveness | IMPLEMENTED + MEASURED (synthetic policy) | `_has_live_frame_work()` no longer forced true by a running autosave worker; 100 ms bounded poll timer completes the job; input wake and finishing state preserved. `autosave_cadence.gd` policy witnesses + `runtime_responsiveness.gd`: live_work false, policy 30 FPS idle cap vs 60 FPS forced-live basis, 8 polls/s, 1 idle tick/s, editor not processing between wakes. PHYSICAL_DESKTOP_* measurements remain NOT_RUN |
| D | Unified Layers workflow | PARTIAL (prioritized items) + VERIFIED | `duplicate_sculpt_layer`/`duplicate_color_layer`/`duplicate_shader_layer` (fresh stable UID, copied content/mask/graph, one Undo, redo) + panel Duplicate controls; Sculpt/Color Solo checkboxes with consistent transient-preview contract (deleting a soloed layer clears solo; color solo emits `color_layers_changed`); logical Shape groups rendered in Scene Tree; shader list selection preserved across refresh. `unified_layers.gd` NS23 D witnesses FAILURES: 0. Residual: generic grouping for sculpt/color, shared selection model, shader solo UI (API-only; layer-stack preview not wired) |
| E | Node Studio multi-instance graph evolution | NOT IMPLEMENTED THIS SHIFT — documented residual | Existing 17-slot template, stable layer UIDs, three-way draft merge and real selected-node upstream swatch preserved unchanged. Architecture notes below; no unfinished rewrite was started |
| F | Procedural preview/evaluation extensions | PRESERVED (existing guards) + residual | NS22 immutable snapshot/stale-binding/coalesced latest-retry guards kept; free-form graph evaluation target remains blocked on Wave E. Shader Graph draft evaluation remains synchronous |
| G (F88-07) | Shader Graph Studio maturity | PARTIAL + VERIFIED | Shader Graph draft dirty state, draft Undo/Redo, discard restoring committed graph; parameter/ramp/position edits dirty-tracked and draft-undoable; auto-arrange snapshot; ColorRamp stop removal UI (two-stop minimum enforced in UI and `ShaderGraph._validate_node_params`, draft-undoable). `shader_graph.gd` FAILURES: 0. Residual: draft autosave/recovery sidecar integration, conflict-recovery flow, background/async evaluation and cancellation |
| H | Autosave preparation cost | OPTIMIZED + MEASURED | `RecoveryState.state_record`/`indexed_record` copy edit dictionaries natively (JSON decimal key normalization; fingerprint canonicalization unchanged): clean 88.4→55.6 ms, light 60.9→57.9 ms, heavy 262k-edit 288.7→190.0 ms UI prepare (`autosave_cost.gd` FAILURES: 0). Remaining heavy prepare is native dictionary copy of the edit map; incremental snapshots/copy-on-write not admitted (would change the recovery record representation) |
| I | Object and environment authoring | PRESERVED (audit) | Existing `object-authoring`, `object-gestures`, `object-groups`, `object-merge`, `object-preview`, `env-and-mission` witnesses remain in acceptance; NEW vs BIN tiers, eight `1YKS` SKY write fields, byte-exact unknown chunks and no invented native layouts preserved; no new corpus search |
| J | Rust-first admission | DISPOSITIONED — no admission | Measured costs remain GDScript per-pixel loops, dictionary materialization and engine mesh/ImmediateMesh work; the repo has no GDExtension packaging/bridge surface, and a Rust kernel would need packaging + FFI + float/byte parity proof clearing the measured bridge cost. Keep GDScript; re-entry requires a measured hotspot + parity/bridge plan |
| K | Practical user journey and docs | PRESERVED + NOTES | Existing `beginner_journey`, `gui_journey`, `interaction_audit`, `workspace-dock`, `t80/t80/t82` window-size matrices (1120×690, 1280×720, 1920×1080) remain mandatory RELEASE/GUI stages; no new GUI flow was added this shift beyond the Layers panel controls above. Evidence kinds remain separated (MODEL / SYNTHETIC_GUI / GPU / PHYSICAL_DESKTOP NOT_RUN / NATIVE_ENGINE NOT_REQUESTED) |
| Verification | Six independent reviews, repairs, targeted/final gates | COMPLETED for implemented scope | Three independent reviewer passes over the implementation commits produced 14 concrete findings; all P1 correctness findings repaired (autosave quit latch, bilinear path dependency cell, material merge cursor, shader list selection, unsolicited `layers_changed` emit, draft dirty resync, missing-layer begin reset) plus P2s (single-point path, bind outline, starvation, solo cleanup, auto-arrange snapshot, ColorRamp validator, shader solo UI honesty). Re-tested: `autosave-cadence`, `unified_layers`, `shader_graph`, `terrain_workflow` FAILURES: 0. Review scope mapping: I autosave/worker + H; II terrain dependencies/frame budget + C; III layers authority/history; IV graph architecture (residual assessment); V shader draft/stale-result; VI UX/verification truth (capability matrix + docs updates) |
| L | Final release | see Certification boundary | Build/commit/acceptance/certificate below |

## F88 finding dispositions

| ID | Finding | Disposition |
|---|---|---|
| F88-01 | Background autosave completion unconditionally moved the global clock/path/status even after document switch or manual save | FIXED: jobs capture document_id, open generation, source path, captured edit revision/source revision, manual-save generation; applicability check gates completion; stale success/failure still keeps its valid historical slot but never touches the current context. Deterministic barrier tests for switch, stale failure, manual save, reopen generation |
| F88-02 | `Thread.start()` return value ignored | FIXED: injectable start-error seam; failed start clears thread/job, schedules bounded retry, reports diagnostic, never joins an unstarted thread, preserves previous recovery slot, and the next scheduled attempt succeeds (tested) |
| F88-03 | `_exit_tree` joined the autosave thread synchronously; no cancellation/progress design | FIXED: `_terminate` enters a responsive finishing state showing the real transaction phase (lock/sequence/sweep/snapshot/verify/draft/blobs/publish/cleanup/manifest/retention), asks the worker to stop at safe pre-publication boundaries, completes the rename/retention once publication commits; `_exit_tree` retains a last-resort join only for direct tree destruction; `_autosave_quitting` latch prevents replacement jobs; `autosave_now` refuses while a worker owns the folder. Quit latency measured per phase |
| F88-04 | Water mesh + mission-path rebuilds ran synchronous after the chunk deadline; paths rebuilt on every terrain drain | FIXED: water surface vs height-dependent outline separated; outline and path rebuilds time-sliced under the shared deadline; path dependency = displayed points' 2×2 height cells; parity verified against synchronous rebuilds; single-point crosses preserved |
| F88-05 | Material regions and whole-map grayscale refresh synchronous | FIXED: per-layer coalesced region queue with row-sliced drain under the shared deadline, throttled mid-drain texture uploads, exact final upload, block/sample coordinate spaces and preview/grayscale handling; Top View uses existing tile queue. Whole-map 1024² sync 2.7 s → worst step 8.3 ms |
| F88-06 | Background autosave kept `_has_live_frame_work()` true for the whole worker lifetime | FIXED: bounded 100 ms completion poll timer replaces full-rate frame work; input wake and responsive finishing preserved; policy witnesses + headless measurement; physical desktop NOT_RUN |
| F88-07 | Shader Graph Studio: no draft Undo/Redo/dirty state, ColorRamp stop removal absent (synchronous eval/draft persistence/conflict remain) | PARTIAL: draft dirty state + draft Undo/Redo + discard + parameter/ramp/position tracking + ColorRamp stop removal with two-stop min rule and validation; async evaluation, draft autosave/recovery integration and conflict flow remain documented residuals |

## Handoff clause map (§0–§15)

- §0 execution policy / preservation / no remote publish, tag move or native launch: honored; NS22
  certificate preserved as history; build/test scratch kept outside the system drive and pruned.
- §1 baseline: verified archived baseline and local git history from `fdcd875`; approved handoff
  SHA-256 copied verbatim to `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-88.md` with sidecar.
- §2 Wave A: F88-01..03 fixed and regression-tested (semaphore phase barriers).
- §3 Wave B: F88-04/F88-05 fixed/verified; B3 profiling and shared-deadline progression measured.
- §4 Wave C: F88-06 fixed; synthetic policy measurements recorded; physical desktop NOT_RUN.
- §5 Wave D: prioritized items (duplicate sculpt/color/shader, solo UI consistency for
  sculpt/color, shape groups in Scene Tree, selection preservation) delivered with witnesses;
  generic sculpt/color grouping and shared selection model remain residuals.
- §6 Wave E: not started; existing graph system preserved; architecture/compatibility notes below.
- §7 Wave F: existing stale-result guards preserved; free-form graph extensions blocked on E.
- §8 Wave G: ColorRamp stop removal + draft dirty/Undo/Redo delivered; draft persistence,
  recovery, conflict and async evaluation remain residuals; atomic bake and saved-layer muting
  preserved.
- §9 Wave H: profiled; native dictionary copy optimization reduced heavy UI prepare 288.7→190.0 ms;
  incremental snapshot representation not admitted (recovery-format redesign risk).
- §10 Wave I: boundaries and existing witnesses preserved (audit); no fabricated native layouts.
- §11 Wave J: Rust no-admission disposition with measured reasoning.
- §12 Wave K: existing journeys/window matrices retained in RELEASE; documentation kept simple;
  no new synthetic/physical evidence was promoted across kinds.
- §13 Verification: targeted RED/GREEN during each wave; independent review findings repaired
  and affected suites re-run; complete integrated gates after convergence (see below); no
  fabricated or inherited PASS.
- §14 Final release: see Certification boundary (clean build, mandatory INTEGRATION, canonical
  RELEASE with GPU, exact identity, distinct routes, no stale certificate).
- §15 Deliverables: ledger, disposition table, EVIDENCE, PERFORMANCE_METRICS,
  LAYER_CAPABILITY_MATRIX, EDITOR_PARITY, ORACLE_REGISTRY, acceptance-summary, checkpoint,
  WAVE_REGISTRY, audit contract and lightweight work register (this ledger §Remaining) present.
  Honest residuals listed below; no completion claim rests solely on test totals.

## Graph architecture and compatibility notes (Wave E/F)

Current Node Studio is a fixed 17-slot singleton template: layer records carry stable layer
UIDs and a typed DAG keyed by node type names (`height_graph.gd`), with per-channel outputs
(Height/Delta, RGB, Base Tile, Mask) and deterministic topological link order. Draft state is
`{revision, working, workingUids, baseLayers, baseUids, baseLayerRevision, selected}` persisted
through autosave sidecar + recovery and merged three-way by layer UID. A genuine multi-instance
graph requires: instance IDs independent of node type, sockets carrying typed edge identity,
connection set validation (cycle/required-input/type), deterministic `topo` order over instance
IDs, per-node parameter payloads, graph serialization with schema version + migration from the
type-keyed template (explicit `v1 -> v2` conversion without silent reinterpretation), and draft/
history storage keyed by instance ID. This is a new data model touching `height_graph.gd`,
`node_studio.gd`, `map_document.gd` layer validation/serialization, `RecoveryState` and the
NodeStudio tests; starting it as an unfinished rewrite was judged worse than preserving the
working graph system (handoff: implement useful vertical slices, not an unfinished rewrite).

## Independent reviews (findings and disposition)

- **Review I — autosave lifecycle + Wave H.** Found quit-latch defect (cancelled job left clock
  due; housekeeping in the quitting frame could start a replacement worker) → fixed with
  `_autosave_quitting` guard + housekeeping-after-quit test; test-coverage note on Save As/reload/
  recovery open addressed by noting those routes go through `open_map`/`save_project` (new
  document generation / manual-save generation witnesses); Wave H fingerprint equivalence
  confirmed at Godot 4.7.2.
- **Review II — terrain dependencies/frame budget.** Found 3D bilinear corners missing in path
  dependency (fixed to whole 2×2 cell), material merge cursor skip on left/upward region merge
  (fixed rewind), single-point path cross omission (fixed), stale water outline after bind
  (cleared), starvation while chunk queue busy or water outline active (each queue advances one
  unit per step). Re-ran `terrain_workflow` FAILURES: 0.
- **Review III — layers/shader state.** Found shader list selection snap (fixed UID-preserving
  refresh), color solo emitting procedural `layers_changed` (fixed to `color_layers_changed`),
  draft dirty not resynced after param/ramp/position edits (fixed), missing-layer `begin`
  (fixed), solo identity surviving layer removal (fixed in all apply paths), auto-arrange not
  draft-undoable + coalescing key persistence (fixed), shader solo UI nonfunctional (removed UI,
  document API kept, docs updated), ColorRamp validator accepting one stop (fixed to >=2).
- **Review IV — procedural graph architecture.** Assessment: Wave E migration not attempted;
  documented above; existing validation/cycle/type guards untouched and passing.
- **Review V — shader draft recovery/stale-result.** Existing preview binding/stale bake guards
  preserved; new draft Undo/Redo tested; draft autosave/recovery conflict integration remains
  residual and is recorded truthfully rather than claimed.
- **Review VI — UX and verification truth.** Capability matrix/parity/evidence updated to match
  delivered scope; global mute/undo/redo labels not added where unsupported; physical desktop
  and native engine remain NOT_RUN.

## Actual user-visible feature inventory (this shift)

- Autosave: a document switch, manual save or reopen no longer lets an old background recovery
  publication move the new document's autosave cadence or status; thread start failures report
  a clear diagnostic and retry later; quitting during a background recovery publication shows
  the real phase ("Finishing background recovery snapshot... step N/M: <phase>") instead of
  freezing or killing the write; a cancelled job keeps the previous recovery generation.
- Terrain editing: dense-water and mission-path editing stays responsive while terrain chunks,
  water guide outlines and path overlays drain under one per-frame budget; water surface no
  longer rebuilds on terrain height edits; whole-map RGB/weight material updates (including
  Gray View and layer opacity/visibility/bake) no longer block a frame; background autosave no
  longer holds the editor at full frame rate (bounded completion polling).
- Layers panel: Duplicate for Sculpt, Color and Shader layers; Solo checkboxes for Sculpt and
  Color (preview-only, export/bake unaffected); Shape logical groups visible in the Scene Tree
  hierarchy; shader row selection survives panel refreshes.
- Shader Graph Studio: Draft Undo/Redo buttons with dirty indicator ("Draft modified (rev N)"),
  discard restoring the committed layer graph, ColorRamp stop removal with a two-stop minimum
  explanation and draft undo.

## Residual limitations (explicit, not hidden)

- Node Studio remains the fixed multi-channel template (Wave E not implemented); free-form
  multi-instance graphs, dependency-aware preview caching for free-form graphs (Wave F) and a
  generic node layer export pipeline remain future work.
- Shader Graph Studio evaluation stays synchronous on the UI thread; draft autosave sidecar,
  recovery snapshot and conflict-resolution integration, and background cancellation remain
  future work. Shader solo remains document-API-only (no panel control).
- Sculpt/Color layer grouping (generic group records) is not admitted; grouping remains Shape
  and Object logical groups. Selection state stays per panel list. Mask editing remains
  Sculpt + Color only.
- Background autosave heavy publication still takes ~12 s of worker time on the synthetic
  262k-edit map (UI not blocked); heavy UI-thread preparation is still ~190 ms (down from
  288.7 ms); incremental/copy-on-write snapshots were not admitted.
- Physical desktop measurements (focused/unfocused idle, FPS/frame times P50/P95/P99, CPU/GPU/
  memory/disk, input-to-visible latency) remain NOT_RUN; headless/synthetic policy evidence is
  reported separately and never promoted. Native game launch remains NOT_REQUESTED.

## Remaining objectives and next actions (lightweight work register)

| ID | Objective | Depends | Status | Next exact action |
|---|---|---|---|---|
| NS23-E | Multi-instance Node Studio procedural graph v2 (instance IDs, typed sockets, explicit connections, topo eval, versioned migration) | — | TODO | Design `height_graph_v2` schema + `v1` migration fixtures; implement evaluator + serialization unit tests before touching UI |
| NS23-F | Free-form procedural preview: immutable snapshot, revision-guarded admission, coalesced requests, dependency caching, preview vs bake separation | NS23-E | BLOCKED | Build on E data model; reuse existing stale-binding and coalesced-retry contracts |
| NS23-G2 | Shader Graph draft autosave/recovery/conflict integration + background evaluator cancellation | G | TODO | Extend `_studio_draft_record`/recovery payload with shader draft identity and sidecar; add stale-result worker admission |
| NS23-D2 | Sculpt/Color layer grouping + shared selection model | D | TODO | Extend layer schemas/serialization with group records and Scene Tree/Panel sync; add undo/reversal witnesses |
| NS23-H2 | Incremental/CoW recovery snapshot representation for large edit maps | H | TODO | Prototype sparse delta capture in `RecoveryState` with byte-identical fingerprint/recovery parity tests |
| NS23-P | Physical desktop measurement pass | operator desktop | OPERATOR/NOT_RUN | Run windowed telemetry sweep on a real desktop session |

## Certification boundary

- **Implementation commits.** `0c2f32a` (Wave A), `bb5459b` (Waves B/C), `c31eae7` (Waves
  D/G/H), `af7a512` (independent-review repairs), `7b6ee88` (final implementation HEAD:
  gray-view restore through the bounded surface-rebuild queue, repairing the first
  INTEGRATION failure `workspace-dock T-62`; run `bzmag-accept-20d68cf5...` failed only
  that stage).
- **Clean build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from clean `7b6ee88` ->
  artifact `7b6ee88-aa6a88915d80-clean-6c6ce0e485a9` (PCK `8be3080f6f19231e88f37816151a7b446677310781585a9563a0911ffc506a99`, EXE
  `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, sourceDigest `aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c`,
  artifactDigest `6c6ce0e485a9a1cf794139491d0d5661d532b966e1c9747b1db2f27cecf6e7d7`, helpersDigest
  `0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea`).
- **Mandatory INTEGRATION.** `Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 480000`
  on clean `7b6ee88`: `PASS_PARTIAL EXIT=0 PASS=39 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5`,
  run `bzmag-accept-aa01dfdb910d40288f4b7a0ae8a71fa1`, master `godot.log` SHA-256
  `6CC9838148EFF83B2F2C4FBC908F2D95B298DB96AF4564C640C85A8EAB7B133A`.
- **RELEASE (canonical, GPU).** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000` on clean `7b6ee88`: **VERDICT=READY_FOR_RELEASE PASS=42 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**, run `bzmag-accept-969ab4d79ecb4117a16cf43b2ef8dff6`, master `godot.log` SHA-256
  `FC7F30DA84C1D7256ADF49D0CCD3C1299203CA262C3E83E8BC952BC71ADD150C`, summed PASS 1743.7 s (loaded host observation), `strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`, `failures=[]`.
- **Identity.** Pointer `BZ_MAP_MAG.release.json`, manifest, checkpoint certificate block
  and `docs/acceptance-summary.json` name `7b6ee88`; this records commit is docs-only,
  `Test-ReleaseIdentity.ps1` is expected to report IMPLEMENTATION_EQUIVALENT. NS22
  certificate `b8d56ed` remains immutable history.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `7b6ee88`; NATIVE_NOT_RUN
  (NOT_REQUESTED); PHYSICAL_DESKTOP NOT_RUN; PUBLICATION_PENDING (no remote push, no tag
  move, no native launch).
