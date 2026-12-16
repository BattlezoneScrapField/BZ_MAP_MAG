# SAIHANDOFF-BZ_MAP_MAG-88
## NIGHT SHIFT 23 — MODE 2
### PROCEDURAL AUTHORING, UNIFIED LAYERS, RESPONSIVE EDITOR

PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SNAPSHOT: _BZ_MAP_MAG_16.12.26-T11-25-32.zip
POLICY: QUALITY > TIME
EXECUTION: AUTONOMOUS RECURSIVE CONVERGENCE

BASELINE:
LOCAL_RELEASE_PASS
IMPLEMENTATION_DIGEST_MATCH
PUBLICATION_PENDING
NATIVE_NOT_RUN
PHYSICAL_DESKTOP_NOT_RUN

## 0. Execution policy

Continue from the actual live repository.

Use the current lightweight project-memory and task-continuity workflow available in ZAICODE.

Do not require legacy SAIPEN 8.x registration, broker repair, historical ledger reconstruction, protocol migration or other obsolete infrastructure as a prerequisite for product development.

Preserve useful existing project records and verification evidence.

Maintain a lightweight sequential work register containing:

- Stable task identifier.
- Objective.
- Dependencies.
- Current status.
- Implementation changes.
- Verification evidence.
- Remaining constraints.
- Exact next action.

No unnecessary approval bureaucracy.

Keep a coherent development sequence while executing genuinely independent work in parallel.

Use centrally configured DeepSeek workers for routine implementation, source inventory, test expansion, documentation and independent reviews.

No arbitrary fixed worker-count or task-count limit.

Use resource-adaptive scheduling.

Preserve Wintage Golden Default styling.

Prioritize actual product development over development-process infrastructure.

Keep temporary builds, test fixtures and scratch outputs outside the system drive wherever practical.

Remove agent-owned temporary artifacts after successful verification. Never remove live user data or required evidence.

## 1. Verified archived baseline

ZIP CRC: PASS.

Archive members: 1372.

AUDAPACK admitted inventory: 1370 files, zero failed or excluded within the admitted inventory.

GDScript test files: 86.

PowerShell Test-* scripts: 32.

Archived Git HEAD:

`fdcd87532510498b57f4136f985150ead29d7f95`

Git state: CLEAN.

Certified implementation:

`b8d56ed09490a79b7440ecd826a9db3211f70ac6`

Certified artifact:

`b8d56ed-bcac5d30109e-clean-5d257b82d483`

Source Digest V2:

`bcac5d30109ee02dc31ab5d0ce4686e710ac1b004815c35da0750e433b25beec`

The external auditor independently reconstructed this digest from 161 archived application files and obtained an exact match.

Artifact digest:

`5d257b82d4831cddaa71f1e6c5f03d846994fa953a3ba65cc0cf89d58d7e1871`

PCK:

`fdb027dc6f51b9c639b3843aa2c3d3fad82718e672dd9d08066c965ceb172a35`

Manifest SHA-256:

`de89ad017653a902553ed7625c88b9cbce5c4a5f449a9a0d30819a8cff1c288c`

Manifest SHA-256 and all seven available PowerShell helper hashes independently match the archived manifest.

Compiled application EXE, PCK and mesh-preview.exe are absent from this compact archive and were not independently verified.

Recorded NS22 RELEASE:

READY_FOR_RELEASE
PASS=42
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

Recorded mandatory INTEGRATION:

PASS=39
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=5

RELEASE summed PASS duration: 1522.7 seconds.

Previous NS21 summed PASS duration: 1448.1 seconds.

These are historical observations, not controlled causal performance comparisons.

Physical desktop measurement: NOT_RUN.

Native game verification: NOT_REQUESTED.

Remote publication: PENDING.

Preserve the previous certified release while new implementation changes remain uncertified.

## 2. WAVE A — autosave job lifecycle correctness

### A1. Document identity

Finding F88-01.

Priority P1.

Relevant source:

`app/editor.gd`

- open_map(), approximately lines 3726–3822.
- remember_saved_changes(), approximately lines 3599–3630.
- _start_autosave_job(), approximately lines 6324–6355.
- _poll_autosave_job(), approximately lines 6365–6384.

The background worker publishes an immutable snapshot, but its completion unconditionally changes the global autosave clock, last_autosave path and status message.

A document switch or successful manual save can occur while an older background job is running.

Separate publication success from completion applicability to the current editor context.

Each job must capture:

- Document identity.
- Document-open generation.
- Source path identity.
- Captured revision.
- Source baseline.
- Manual-save generation where applicable.

An older job may finish publishing a valid historical recovery snapshot for its original project, but it must not alter another document's autosave schedule or current recovery status.

Required deterministic tests:

1. Start background autosave for A.
2. Hold worker behind a test barrier.
3. Open B.
4. Edit B.
5. Release A's worker.
6. Verify A's snapshot is valid.
7. Verify B's clock and current recovery status remain correct.
8. Verify B receives its own autosave at the appropriate time.

Repeat with worker failure.

Repeat with successful manual save, Save As, reload, recovery open and reopening the same project as a new document generation.

Do not rely only on matching source path.

### A2. Thread-start failure

Finding F88-02.

Priority P1.

`app/editor.gd:6353–6355`.

Thread.start() return value is currently ignored.

Handle failed startup explicitly.

Requirements:

- No false successful-start result.
- No orphaned job state.
- No invalid thread join.
- Preserve previous recovery data.
- Bounded retry.
- Useful diagnostic.
- Subsequent successful autosave remains possible.

Use an injectable startup failure seam or equivalent deterministic test.

### A3. Safe shutdown

Finding F88-03.

Priority P1.

`app/editor.gd:7195–7200`.

_exit_tree waits synchronously for the autosave thread.

Measure actual quit latency during:

- Snapshot preparation.
- Lock acquisition.
- Baseline verification.
- Recovery write.
- Reopen verification.
- Publication.
- Retention.

Design safe worker completion and cancellation boundaries.

Do not forcefully terminate a thread during a recovery transaction.

Where completion cannot be safely interrupted, expose a responsive finishing state and actual progress.

Preserve the previous valid generation after interrupted shutdown.

Do not create a worker whose lifetime silently exceeds ownership of its state.

Audit manual save and synchronous autosave entrypoints for overlapping publication and stale completion ordering.

## 3. WAVE B — complete Terrain Engine frame scheduling

### B1. Budget water and mission-path dependencies

Finding F88-04.

Priority P1.

File:

`app/render/terrain_view.gd`

Approximately lines 403–419, 1795–1844 and 1963–2010.

The dirty chunk queue checks its deadline, but subsequent full water mesh reconstruction and mission-path rebuilding are not covered by that deadline.

Profile real supported maps with:

- Dense water coverage.
- Multiple water layers.
- Many mission paths.
- Long paths.
- Frequent overlapping brush edits.
- Large dirty regions.

Separate water surface changes from terrain-height-dependent water outline changes where possible.

Use dependency-aware invalidation.

Avoid rebuilding unchanged mission paths merely because unrelated terrain chunks were processed.

When terrain edits affect path heights, update the affected geometry coherently.

Preserve full reference parity.

Measure the complete frame update, including work after chunk processing.

### B2. Material scheduling

Finding F88-05.

Priority P2.

`app/editor.gd:5856–5871`.

Pending material regions and whole-map grayscale refresh remain synchronous.

Profile:

- Texture painting.
- Color painting.
- Large mask edits.
- Full-map grayscale toggles.
- Layer opacity changes.
- Layer visibility changes.
- Node and shader bake.

If measured costs justify it, extend existing bounded dirty-region scheduling.

Do not create unrelated competing scheduling systems for each terrain channel.

Preserve material identity, visual correctness and native export parity.

### B3. Total frame coordination

Current TerrainView and TopView budgets are approximately 4000 and 2500 microseconds respectively.

At 100 Hz, the entire frame period is 10 milliseconds.

Independent budgets do not automatically guarantee acceptable total frame duration.

Measure the combined cost of:

- Input processing.
- Brush mutation.
- Terrain geometry.
- 2D tiles.
- Materials.
- Water.
- Mission paths.
- Object updates.
- GPU submission.
- Editor UI.
- Background job coordination.

Prefer a shared adaptive frame workload policy where profiling establishes a need.

Avoid starvation of less-visible work.

Preserve deterministic final results and eventual queue drainage.

## 4. WAVE C — runtime responsiveness

Finding F88-06.

Priority P2.

Background autosave keeps _has_live_frame_work() true for the entire worker lifetime.

Measure idle CPU with and without a running heavy autosave.

Evaluate bounded polling or safe completion notification.

Do not keep unrelated full-rate frame work active unnecessarily.

Preserve immediate input wake.

Measure physical desktop where available:

- Focused idle.
- Unfocused idle.
- Floating palette focus.
- Multi-monitor transitions.
- 100 Hz active editing.
- Large terrain strokes.
- Water and material editing.
- Node graph editing.
- Autosave preparation.
- Background autosave.
- Quit while worker is active.

Capture:

- Actual FPS.
- P50/P95/P99 frame times.
- Maximum main-thread stall.
- Input-to-visible-update latency.
- Process CPU.
- GPU usage.
- Memory.
- Disk activity.

Previous measurements are synthetic/headless where documented.

Do not claim physical desktop results from synthetic events.

If no physical desktop session is available, retain NOT_RUN and continue independent development.

## 5. WAVE D — unified Layers workflow

Primary product development workstream.

NS22 established useful individual layer capabilities, but the user experience remains fragmented.

Inventory the existing implementations before modifying architecture.

Develop a coherent Layers interface covering:

- Sculpt Layers.
- Color Layers.
- Shape Layers.
- Node Layers.
- Shader Layers.

Unify common supported actions:

- Select.
- Rename.
- Duplicate.
- Delete.
- Reorder.
- Visibility.
- Solo.
- Opacity.
- Group membership.
- Expand/collapse.
- Context menu.
- Undo/redo.

Do not falsely expose an action for a layer type that cannot support it correctly.

Implement missing common operations incrementally.

Prioritize missing Sculpt/Color duplication, grouping and consistent solo behavior where compatible with existing document architecture.

Keep one authoritative document state.

Preserve stable layer IDs and existing serialization compatibility.

Make groups visible in the appropriate hierarchy or Scene Tree.

Synchronize Layers panel, Attributes, Top View, 3D View and Node Studio.

Distinguish:

- Editor-only composition.
- Preview.
- Committed layer state.
- Baked native-compatible result.

Do not silently remove unsupported effects during native export.

Preserve existing shader bake atomicity and shape-group history semantics.

Add save/reopen, Undo/Redo, recovery and export witnesses for every new capability.

## 6. WAVE E — Node Studio architecture evolution

Primary product development workstream.

NS22 Node Studio remains a fixed template of 17 singleton slots.

The selected-node mini preview now evaluates the actual upstream graph. Preserve this improvement.

Develop a migration path toward a genuine multi-instance procedural graph.

Do not discard the existing working graph system.

First establish an architecture supporting:

- Stable unique node IDs.
- Multiple instances of the same node type.
- Typed input/output sockets.
- Explicit connections.
- Deterministic topological evaluation.
- Cycle refusal.
- Required-input validation.
- Per-node parameters.
- Node selection and positioning.
- Graph serialization.
- Graph revision identity.
- Undo/Redo.
- Dependency-aware invalidation.

Design backward-compatible loading of existing fixed-template graphs.

Where migration is required, provide explicit versioning and deterministic conversion.

Do not silently reinterpret existing graphs.

Implement useful vertical slices rather than an unfinished comprehensive rewrite.

Suggested first practical graph:

Input Height → Noise → Blend → Mask → Output Height

Allow multiple noise and blend instances.

Add actual user-facing node creation, deletion and connection editing.

Preserve existing supported node functionality.

Test identical evaluation after save/reopen and Undo/Redo.

## 7. WAVE F — procedural preview and evaluation

Preserve NS22 stale-result guards.

Extend the architecture where necessary for free-form graphs.

Requirements:

- Immutable input snapshot.
- Graph revision and document revision identity.
- Complete dependency identity.
- Latest-request coalescing.
- No obsolete preview overwriting current output.
- Safe cancellation boundaries.
- Bounded queue growth.
- Useful incomplete-input diagnostics.
- Deterministic final output.

Separate interactive low-cost preview from final full-quality bake.

Do not represent a 48×48 selected-node swatch as proof of full-map composition.

Introduce dependency-aware caching only where correctness can be established.

Repeated unchanged upstream work should be reusable.

Changed downstream parameters must not invalidate unrelated upstream branches unnecessarily.

Baking must remain a coherent document transaction.

Preview work must not mutate committed document state.

## 8. WAVE G — Shader Graph Studio maturity

Finding F88-07.

Priority P2, major product workstream.

Current known limitations:

- Synchronous evaluation.
- No preview cancellation.
- No full draft Undo/Redo.
- No draft autosave.
- No conflict-recovery mechanism.
- ColorRamp stop removal UI absent.

Implement Shader Graph draft state as a real user-document concern.

Requirements:

- Stable draft identity.
- Explicit dirty state.
- Draft Undo/Redo.
- Save/reopen persistence where appropriate.
- Autosave integration.
- Recovery snapshot integration.
- Conflict handling.
- Safe discard confirmation.
- No duplicate committed document authority.

Move expensive evaluation away from the UI thread where measurable costs justify it.

Preserve deterministic filter output.

Use immutable snapshots and revision-checked result admission.

Rapid parameter changes must not accumulate obsolete evaluations.

Implement ColorRamp stop removal with correct minimum-stop rules and Undo/Redo.

Preserve typed-socket validation, cycle refusal and output-node requirements.

Preserve NS22 atomic shader baking and active saved-layer muting.

## 9. WAVE H — autosave preparation cost

NS22 measured UI-thread preparation on a 1024² map:

Clean: 82.0 ms.
Light: 83.6 ms.
Heavy: 339.5 ms.

Heavy background publication: 14825.4 ms.

The previous synchronous heavy transaction was approximately 19373.6 ms.

This is a major improvement, but a 340 ms UI preparation stall is still visible.

Profile the remaining preparation cost:

- Source identity verification.
- Snapshot construction.
- Dictionary duplication.
- Layer state capture.
- Draft state capture.
- Fingerprint calculation.
- Baseline dependency preparation.

Evaluate incremental revision snapshots, copy-on-write data or other safe immutable representations.

Do not move mutable Document access onto a worker.

Do not weaken source identity checks or recovery verification.

Measure both UI latency and total transaction cost.

Test source changes between preparation and publication, concurrent manual save, repeated edits during worker execution and stale-generation completion.

Preserve recovery parity.

## 10. WAVE I — object and environment authoring

Continue practical product features where independent work is available.

Object tools:

- Responsive browser search.
- Filters.
- Preview.
- Placement.
- Transform controls.
- Duplicate/delete.
- Group organization.
- Attributes.
- Undo/Redo.

Environment:

- Water.
- Fog.
- Lighting.
- Weather.
- Terrain materials.
- SKY settings.

Preserve established NEW versus BIN evidence boundaries.

Preserve eight supported SKY write fields and byte-exact unknown chunks.

Do not invent unsupported native layouts.

Do not rerun exhausted searches without new data or a new method.

Native game execution remains separately authorized.

## 11. WAVE J — Rust-first admission

Prefer Rust for justified native computational components.

Do not rewrite the editor merely to change implementation language.

Possible future admission candidates:

- Free-form graph evaluation.
- Large terrain-array transforms.
- Sparse region processing.
- Deterministic noise generation.
- Binary decoding.
- Parallel numerical kernels.

Admission requires:

- Measured hotspot.
- Bridge and serialization overhead.
- GDExtension packaging feasibility.
- Deterministic behavioral parity.
- Float precision parity.
- Native export compatibility.
- Deployment verification.
- Fallback.
- Rollback.
- Measured benefit beyond variance.

If no candidate qualifies, keep the current GDScript implementation and proceed.

## 12. WAVE K — practical user journey

Expand the complete authoring workflow:

New Map → Terrain → Sculpt Layer → Color Layer → Shape Layer → Node Graph → Shader Graph → Environment → Objects → Mission Paths → Save → Reopen → Validate → Export → Reimport.

Exercise actual controls where supported.

Keep documentation simple and useful for new users.

Validate window sizes:

1120×690
1280×720
1920×1080

Inspect floating panels, workspace layout, dock resizing, viewport maximization and Attributes behavior.

Maintain Wintage Golden Default visual consistency.

Separate model, synthetic GUI, GPU, physical desktop and native engine evidence.

## 13. Verification strategy

Use targeted RED/GREEN tests during implementation.

Do not run a full expensive RELEASE after every minor change.

Execute complete integrated gates after coherent implementation convergence.

Required independent reviews:

I. Autosave and worker lifecycle.
II. Terrain dependencies and complete frame budget.
III. Layers document authority and history.
IV. Procedural graph architecture and deterministic evaluation.
V. Shader draft recovery and stale-result handling.
VI. User experience and verification truth.

Repair confirmed defects.

Re-test affected dependencies.

Keep all existing mandatory witnesses.

No false PASS.

No fabricated evidence.

## 14. Final release

Preserve NS22 as an immutable historical certificate.

Build the final intended clean implementation.

Run mandatory INTEGRATION.

Run canonical RELEASE:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000
```

Require exact current implementation and artifact identity.

Keep candidate and certified launch routes distinct.

No stale certificate inheritance.

No unauthorized remote publication, tag move or native game launch.

Do not create new infrastructure blockers unrelated to actual product readiness.

## 15. Final deliverables

- docs/NIGHT_SHIFT_23_LEDGER.md
- F88-01 through F88-07 disposition table.
- Updated docs/EVIDENCE.md.
- Updated docs/PERFORMANCE_METRICS.md.
- Updated docs/LAYER_CAPABILITY_MATRIX.md.
- Updated docs/EDITOR_PARITY.md.
- Updated docs/ORACLE_REGISTRY.md.
- Updated docs/acceptance-summary.json.
- Updated current release checkpoint.
- Updated Wave Registry and audit evidence contract.
- Lightweight work register with remaining objectives and next actions.
- Before/after runtime measurements.
- Actual user-visible feature inventory.
- Graph architecture and compatibility notes.
- Explicit residual limitations.

Do not report completion solely because tests passed.

Deliver usable new authoring capabilities and a more responsive editor.

QUALITY > TIME.
RUST FIRST WHERE JUSTIFIED.
AUTONOMOUS RECURSIVE CONVERGENCE.
PRODUCT DEVELOPMENT FIRST.
NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-88.