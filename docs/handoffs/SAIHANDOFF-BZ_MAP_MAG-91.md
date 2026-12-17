# SAIHANDOFF-BZ_MAP_MAG-91
## NS24 CONTINUATION — GRAPH CORRECTNESS AND IMPLEMENTATION CONVERGENCE

PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SNAPSHOT: _BZ_MAP_MAG_17.12.26-T21-41-19.zip
ACTIVE WAVE: NS24
ACTIVE TICKET: T-274
POLICY: QUALITY > TIME
EXECUTION: AUTONOMOUS CONTINUATION

BASELINE:

- PRODUCT_DEVELOPMENT_RESUMED
- AUDIT_CONTRACT_COMPLETE
- NODE_GRAPH_V2_IMPLEMENTED_UNVERIFIED
- SHADER_DRAFT_PROTECTION_IMPLEMENTED_UNVERIFIED
- CURRENT_WORKTREE_DIRTY
- HISTORICAL_NS23_RELEASE_PASS
- CURRENT_IMPLEMENTATION_UNCERTIFIED

## 0. Continue existing work

Do not restart NS24.

Do not discard the current uncommitted implementation.

Do not create a replacement project or orchestration framework.

Continue using the current ZAICODE workflow and existing project work register.

Use the configured free DeepSeek worker for independent investigation, focused implementation, regression tests, documentation and reviews.

No arbitrary task-count or worker-count cap.

Allocate work according to actual dependencies and host resources.

Preserve Wintage Golden Default styling.

Prioritize user-authored data safety and functional procedural authoring.

The following findings supplement SAIHANDOFF #90 rather than replacing completed or still-valid objectives.

## 1. Independently verified archive comparison

Previous archive:

_BZ_MAP_MAG_17.12.26-T13-35-00.zip

Current archive:

_BZ_MAP_MAG_17.12.26-T21-41-19.zip

ZIP CRC: PASS.

Previous ZIP members: 499.
Current ZIP members: 506.

Added files: 7.
Removed files: 0.
Changed common files: 12.

Added application files:

- app/nodes/node_graph_v2.gd
- app/tests/ns24_shader_draft_safety.gd

Changed application files:

- app/editor.gd
- app/nodes/height_graph.gd
- app/nodes/node_studio.gd
- app/nodes/shader_graph_studio.gd
- app/render/terrain_view.gd

GDScript test files: 89.
PowerShell Test-* scripts: 32.

Archived HEAD:

5097712e228c97bb89c1bbecbe0d6f23cba41f56

Working tree: DIRTY.

Staged: 0.
Unstaged: 9.
Untracked: 9.

Current independently reconstructed Source Digest V2:

6fe859f0ee1de9205c64570732f6211d7d6fcb0abba5152416fa5ac411cf1753

Calculated from 162 archived application files.

Previous certified Source Digest V2:

aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c

Previous certified implementation:

7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e

Historical NS23 RELEASE:

PASS=42
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

The current implementation must not inherit the previous certificate.

## 2. Completed workflow and packaging improvements

Preserve the following completed changes:

- Updated AGENTS.md.
- Handoff #90 recorded with SHA-256 sidecar.
- Lightweight WORK_REGISTER.json.
- Current NS24 Wave Registry entry.
- Project-owned acceptance evidence contract.
- Removal of obsolete active registration requirements.
- Historical records preserved.

Current AUDAPACK statuses:

ARCHIVE_CREATED=true
SOURCE_REVIEW_READY=true
CONTRACT_COMPLETE=true
EVIDENCE_COMPLETE=true
PROJECT_EVIDENCE_COMPLETE=true
PROJECT_AUDIT_READY=true
BUDGET_FEASIBLE=true
SECURITY_CHECK_PASSED=true
ACCOUNTING_RECONCILED=true

Missing required evidence paths: 0.

Both current git_dirty and git.dirty report true.

F90-02 and F90-03 do not require another implementation cycle.

F90-04 is resolved in this archive; broader producer regression coverage belongs to AUDAPACK.

Archive completeness is not equivalent to current application acceptance.

## 3. WAVE C — finish Shader Graph draft safety

Preserve the existing implementation of:

- Global unsaved-state integration.
- Per-layer draft slots.
- Document-open generation binding.
- Shader recovery records.
- Conflict-aware commit.
- Save as New.
- Explicit conflict refusal.
- Save & Exit residual-draft guard.

Run the new focused oracle before declaring these capabilities complete.

### C1. F91-04 — transactional draft restoration

Priority P1.

File:

app/nodes/shader_graph_studio.gd

_open_layer_draft_or_committed(), approximately lines 403–409.

Current code erases the stored draft before _apply_slot_to_active() succeeds.

Repair the ordering.

Required:

- Preserve original stored draft until successful restoration.
- Preserve graph bytes on restoration failure.
- Preserve Undo/Redo history.
- Preserve diagnostics.
- Never replace a failed draft with a clean committed graph while silently discarding authored work.

Separate structural draft validity from evaluator readiness.

A temporarily incomplete graph may be legitimate user-authored work.

Audit:

- _open_layer_draft_or_committed
- _restore_draft_slot
- _apply_slot_to_active
- restore_recovered_draft
- _parse_recovery_snapshot

The recovery loader currently skips snapshots that fail parsing while admitting remaining valid snapshots.

Do not silently treat partial recovery as complete recovery.

If some records cannot be restored, preserve their original payload and report exactly which drafts were unavailable.

Required witnesses:

1. Dirty valid draft restores normally.
2. Incomplete draft survives panel switch.
3. Invalid-for-evaluation draft survives recovery.
4. Failed slot restoration preserves original record.
5. Multiple-draft recovery with one rejected record.
6. No silent loss of undo history.
7. No stale slot replacing newer active state.
8. No duplicate identity overwriting another draft.

### C2. F91-06 — document-wide draft commit semantics

Priority P2.

File:

app/editor.gd:1837–1848

The Commit Drafts & Save action commits the active Shader Graph only.

Other stashed dirty shader drafts remain pending.

Preserve the existing final Save & Exit guard at approximately lines 4745–4751.

Implement an explicit document-wide draft save decision.

Recommended behavior:

- Enumerate all dirty Node and Shader drafts.
- Identify each target layer and conflict state.
- Commit selected eligible drafts.
- Resolve conflicts individually.
- Preserve unresolved drafts.
- Report exactly what was saved.
- Cancel automatic exit while unresolved drafts remain.

Do not silently overwrite conflicted layers.

If a batch commit is not atomic, report partial completion honestly.

Provide appropriate Undo semantics.

Test two modified Shader Layers plus a modified Node Graph.

Test active clean layer with another stashed dirty layer.

Test Save & Exit with one conflicted and one non-conflicted draft.

### C3. Draft identity

Review the current policy of one unsaved-new-graph slot per document.

begin_new_graph currently reopens an existing uncommitted-new slot instead of creating another independent unsaved-new graph.

This may be an intentional initial restriction.

Make the policy explicit in the UI.

Do not claim multiple independent unsaved-new graph identities unless supported.

If multiple unsaved-new drafts are introduced, assign durable unique IDs that survive recovery.

Do not derive unique identity solely from layer UID -1, document ID or a shared default-graph digest.

### C4. Previous findings

Complete targeted verification of F89-01 through F89-04.

Use deterministic RED/GREEN and mutation witnesses.

The existence of implementation code does not close these findings until relevant execution evidence exists.

## 4. WAVE D — Node Graph v2 correctness

Preserve the existing 17-node-type registry and multi-instance architecture.

Do not rewrite the entire implementation.

### D1. F91-01 — prevent silent fallback from malformed v2

Priority P1.

File:

app/nodes/height_graph.gd:54–84

normalize_layer can replace malformed graph data with an empty Dictionary.

is_v2_layer then returns false and the layer follows the v1 route.

Distinguish:

- Valid historical v1 layer.
- Valid v2 layer.
- Unsupported v2 version.
- Malformed v2 graph.
- Incomplete editable v2 draft.

The presence of malformed v2 data must never silently select the v1 evaluator.

Preserve original bytes for diagnostics and recovery.

Reject unsupported committed records safely.

Permit structurally safe incomplete drafts where appropriate.

Audit all normalize_layer and validate_stack consumers.

Test malformed graph types, empty graph records, invalid schemas and corrupt node/edge arrays.

Mutation witness:

Reintroduce silent malformed-v2-to-v1 fallback.

The oracle must fail.

### D2. F91-02 — explicit output authority

Priority P1.

File:

app/nodes/node_graph_v2.gd:575–607

compile_graph selects the first connected output for each channel.

Multiple connected OutputHeight, OutputColor or OutputTile instances currently produce ambiguous semantics.

Choose an explicit policy:

A. Exactly one active output per channel.

Or:

B. Stable explicitly selected output identity per channel.

Do not silently select by storage order.

Update graph validation, serialization and UI accordingly.

Distinguish incomplete editable graphs from graphs eligible for evaluation and bake.

Test:

- No output.
- Disconnected output.
- Two connected height outputs.
- Multiple output types.
- Reordered serialized node arrays.
- Output deletion.
- Undo/Redo of output selection.
- Save/reopen.
- Migration from v1.

### D3. F91-03 — numerical correctness and finite-value admission

Priority P1.

File:

app/nodes/node_graph_v2.gd:650–688

Blend Multiply raises potentially negative height/noise values to fractional powers.

The existing UI allows weight values in fractional increments.

This creates a reachable non-finite arithmetic case.

Establish the intended mathematical behavior for weighted multiplication.

Do not silently introduce arbitrary clamping or sign changes without documenting their semantics.

Options include weighted interpolation toward a multiplicative factor, explicitly defined signed powers, or refusing unsupported mathematical domains.

Implement the selected consistent semantics.

Required invariants:

- No NaN or Infinity admitted into committed terrain.
- No non-finite colors or masks.
- No invalid tile indices.
- No non-finite native export data.
- Invalid evaluation leaves committed document unchanged.
- Failed bake preserves draft and previous valid preview.

Test:

- Negative Noise inputs.
- Negative terrain heights.
- Fractional weights.
- Zero bases.
- Zero weights.
- Extreme valid parameters.
- Overflow.
- Multiple chained Blend nodes.
- Rapid parameter changes.

Audit validation of parameter types and ranges.

Current validation checks selected constraints and non-finite floating values but does not uniformly enforce every supported parameter type and range.

Define a canonical parameter schema.

Ensure UI, serialized data, migration and evaluator consume consistent parameter contracts.

### D4. Required inputs and inactive branches

validate_graph_error checks node identity, port compatibility, duplicate incoming edges and cycles.

It does not establish a complete required-input policy.

Define which inputs are:

- Required.
- Optional.
- Defaulted.
- Inactive.

Do not reject ordinary incomplete drafts unnecessarily.

Require a separate evaluation-ready check.

Disconnected branches must not accidentally modify committed output.

Evaluate only the dependency closure needed for selected outputs where correctness and performance justify it.

Preserve deterministic topological evaluation.

## 5. WAVE D2 — prove v1 compatibility

The new migrate_v1_layer implementation maps existing v1 nodes to stable instance identities.

This is useful but numerical parity is not established by the current archive.

Create dedicated migration fixtures.

Compare v1 and converted v2 across:

- Default height graph.
- Noise and Blend.
- Clamp boundaries.
- Color Ramp.
- Color blending.
- Existing Color.
- Existing Tile.
- Slope.
- Height masks.
- Tile selection.
- Multiple enabled outputs.
- Layer opacity.
- Disabled layers.
- Multi-layer composition.
- Map and region origins.
- Native quantization.

Require equivalent output within the established numerical contract.

If exact native quantized results are expected, compare final native values or bytes.

Do not label migration safe based solely on schema validation.

Unsupported conversions must retain their working v1 representation.

Do not migrate existing projects automatically before compatibility witnesses pass.

## 6. WAVE D3 — functional Node Studio v2 oracle

Finding F91-05.

Add a dedicated Node Graph v2 verification suite.

Test actual production paths, not only helper functions.

Required vertical slice:

Input Height + Noise A + Noise B → Blend → Mask → Output Height.

Exercise:

- Create graph through UI.
- Add repeated Noise instances.
- Edit independent seeds.
- Connect typed sockets.
- Disconnect.
- Delete.
- Move nodes.
- Undo and Redo.
- Preview.
- Keep Layers.
- Save project.
- Close and reopen.
- Restore equivalent graph identity.
- Bake.
- Undo bake.
- Redo bake.
- Native output comparison where supported.

Also exercise:

- Cycle refusal.
- Wrong socket type.
- Duplicate node IDs.
- Missing referenced nodes.
- Malformed graph version.
- Ambiguous outputs.
- Required-input policy.
- Non-finite arithmetic.
- Legacy v1 route.
- Mixed v1/v2 layer stack.

Verify the user can actually access the new controls through the normal editor interface.

No function-call-only substitute for required GUI integration witnesses.

## 7. WAVE E — asynchronous graph evaluation

Preserve the newly added Node Studio job identity checks:

- Document identity.
- Document generation.
- Edit revision.
- Layer revision.
- Draft revision.
- Current v2 graph digests.
- Color and tile identity.
- Active gesture refusal.

Preserve bounded outstanding work and preview metrics.

Review:

- Worker startup failure.
- Cancellation.
- Latest-request coalescing.
- Stale result rejection.
- Undo while evaluating.
- Graph replacement.
- Document switching.
- Shutdown.

### F91-07 — Shader Graph Studio

ShaderGraphStudio.evaluate_and_preview remains synchronous.

Profile its actual costs before modifying architecture.

Measure:

- Immutable input preparation.
- Evaluation.
- Result materialization.
- Preview upload.
- Admission.

Move expensive computation to an appropriate worker where justified.

Use revision-checked immutable snapshots.

Preserve previous valid preview on failure.

Do not access mutable Document state concurrently.

Do not permit stale Shader Graph results to overwrite newer Node or Shader preview ownership.

## 8. WAVE F — interactive Mission Paths

The current implementation adds:

PATH_DIRECT_BUDGET_USEC = 4000

show_path(path, interactive_budget=false)

Interactive editor routes opt into budgeted processing.

Retain the deterministic synchronous route for one-shot tooling and existing reference witnesses.

Verify:

- Path selection.
- Dragging points.
- Multiple long paths.
- Rapid path replacement.
- Terrain-dependent updates.
- Empty path.
- Path deletion.
- Selection highlighting.
- No stale geometry.
- Eventual queue drainage.
- Final parity.

This is time-sliced main-thread scheduling, not proof of background-thread execution.

Measure complete frame duration.

Do not claim a hard 4 ms frame bound merely because a cooperative deadline is present.

Preserve previous Terrain Engine improvements.

## 9. WAVE V — integrate new verification into mandatory gates

Finding F91-05.

The archive contains:

app/tests/ns24_shader_draft_safety.gd

However, tools/Test-Acceptance.ps1 is unchanged from the previous archive.

The new test has no invocation in the mandatory acceptance pipeline.

Required:

1. Execute the new Shader Graph draft oracle independently.
2. Add the Node Graph v2 oracle.
3. Integrate both into appropriate acceptance levels.
4. Update required-stage inventory.
5. Update authoritative verdict recognition.
6. Update blocked and skipped-stage handling.
7. Update ORACLE_REGISTRY.
8. Update evidence contract and acceptance metadata.
9. Add mutation witnesses.
10. Execute complete final verification.

A test file being present in AUDAPACK is not proof of execution.

Do not report new stages as PASS without real receipts.

Do not preserve a fixed historical PASS count if new mandatory stages are added.

## 10. Update work register

docs/WORK_REGISTER.json still describes implementation tasks C1–C4, D, E and F as PENDING.

The actual source tree now contains substantial implementations.

Reconcile status with reality.

Use states such as:

IMPLEMENTING
IMPLEMENTED_UNVERIFIED
VERIFYING
VERIFIED
PARTIAL
BLOCKED
DONE

Do not mark unexecuted tests as verified.

Do not duplicate existing work because an outdated register says PENDING.

Update the NS24 ledger and exact next action after each coherent workstream.

## 11. Performance priorities

After graph correctness is established, profile:

- Large-map v2 evaluation.
- Multiple Noise nodes.
- Per-sample dictionary operations.
- Graph compilation.
- Graph digest generation.
- Snapshot preparation.
- Material composition.
- Preview admission.
- Full-quality bake.
- Shader evaluation.
- Interactive path scheduling.

Determine whether v2 introduces significant allocation or CPU amplification compared with v1.

Use controlled equivalent graph fixtures.

Prefer reuse of verified numerical kernels.

Rust-first admission remains appropriate only for measured computational hotspots.

Do not make a Rust migration a prerequisite for stabilizing the existing graph implementation.

Measure bridge overhead before admitting a native evaluator.

Preserve deterministic output and native compatibility.

## 12. Independent reviews

Review I:

Shader draft preservation, restoration failure and conflict behavior.

Review II:

Graph schema, typed sockets, output authority and malformed-data refusal.

Review III:

Numerical correctness, non-finite arithmetic and native output safety.

Review IV:

v1-to-v2 migration and mixed layer compatibility.

Review V:

Async lifecycle, preview ownership and stale-result handling.

Review VI:

Actual GUI workflow and mandatory acceptance integration.

Use independent workers where available.

Repair confirmed defects.

Repeat targeted tests after meaningful repairs.

Continue unrelated work if a physical desktop or native game witness is unavailable.

Do not create new infrastructure prerequisites.

## 13. Final NS24 convergence

Preserve NS23 as the last historically certified implementation until NS24 passes.

Required before closing NS24:

- F91-01 through F91-07 disposition.
- Completed F89 draft-safety dispositions.
- Stable Shader Graph recovery.
- Verified conflict-aware commits.
- Verified Node Graph v2 vertical slice.
- Proven v1 compatibility or explicit unsupported migration boundaries.
- Finite-value enforcement.
- Explicit output semantics.
- Mandatory new regression stages.
- Updated work register.
- Updated NS24 ledger.
- Updated graph schema documentation.
- Updated capability matrix.
- Updated performance evidence.
- Clean coherent implementation commit.

Run final mandatory INTEGRATION and RELEASE.

Canonical RELEASE:

powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000

Require exact current implementation and artifact identity.

Keep old certificates immutable.

Keep physical desktop, synthetic, GPU and native-engine evidence distinct.

Do not launch native Battlezone or publish remotely without applicable authorization.

Clean agent-owned temporary files.

Keep user data and required evidence.

Do not begin NS25 merely because NS24 now has implementation files.

Finish the current work correctly.

QUALITY > TIME.
PRESERVE USER WORK.
FREE-FORM PROCEDURAL AUTHORING.
NUMERICAL CORRECTNESS.
NO SILENT FALLBACK.
NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-91.