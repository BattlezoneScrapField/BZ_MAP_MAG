# SAIHANDOFF-BZ_MAP_MAG-80

## NIGHT SHIFT 15 — Native Authoring, Product Maturity and Engineering Convergence

MODE: 2 — Autonomous Night Shift  
QUALITY > TIME  
RUST FIRST — incremental, measured, parity-proven  
BASELINE: _BZ_MAP_MAG_12.12.26-T19-07-42.zip  
PRODUCT: BZ_MAP_MAG 0.0.1

## 0. EXECUTION CONTRACT

Continue development inside the existing BZ_MAP_MAG project.

This is an engineering and product-development handoff, not a documentation-only audit.

Use SAIPEN as the authoritative task execution system.

Do not stop after producing a plan, inventory, audit report or list of recommendations. Convert actionable findings into implementation tickets, execute them, verify them, independently review the changes and recursively repair confirmed regressions.

Do not impose artificial ticket-count limits.

Continue all independently actionable engineering when an unrelated ticket requires operator authority.

Preserve:

- Existing native map compatibility.
- Existing user projects and recovery material.
- Wintage design language.
- Command registry and customizable palettes.
- Native precision and binary preservation.
- Existing verified functionality.
- Portable application architecture.
- All mandatory acceptance witnesses.

Never manufacture operator approval.

No destructive changes to real recovery data, installed game assets or user reference maps.

No Battlezone process launch, machine restart or remote publication without the required operator authorization.

## WAVE A — CRITICAL AUDIT CORRECTIONS

### A1. Reconcile release identity

Archive evidence contains conflicting current-state claims:

- Archive Git HEAD: d1d2922.
- Release pointer sourceRevision: be9d389.
- Release artifact: be9d389-f308033af859-clean-f0938d71180a.
- ROADMAP_BZMAG_CHECKPOINT.md still contains 4ceedfa artifact identity and PASS=32 claims.
- The checkpoint and EVIDENCE.md contain different T-206 run IDs and master-log hashes.
- T-207 follows the latest recorded full RELEASE.

Independently inspect live git history, source differences, exact build identity, release pointer, manifest and original acceptance reports.

Determine which changes affect product identity, acceptance definitions and documentation identity.

Do not assume the latest commit is certified.

Do not transfer PASS between incompatible subjects.

Establish one mechanically validated current-state contract.

Generate consistent checkpoint fields wherever possible instead of maintaining duplicated manually edited identities.

### A2. Fix VRV argument regression

Confirmed static finding:

app/tests/interaction_audit.gd:109

Current:

`var vrv_dir := args[3] if args.size() > 4 else ""`

tools/Test-Acceptance.ps1 supplies three required arguments plus one optional VRV directory.

Correct the argument-count condition.

Required acceptance:

- Three arguments: optional VRV directory is empty.
- Four arguments: supplied VRV directory is consumed.
- Invalid VRV directory is reported honestly.
- Explicit valid VRV directory reaches installed-mod discovery.
- RED against the old implementation.
- GREEN against the repair.
- No implicit fallback disguising ignored arguments.

Audit other test entrypoints for equivalent positional-argument boundary errors.

### A3. Complete T-207 integration

Verify the headless-degradation behavior through the canonical runner, not only direct script execution.

Exercise:

- GUI without GPU.
- GUI with GPU.
- RELEASE without GPU.
- Final RELEASE with GPU.
- Correct screenshot-count semantics.

Distinguish scenario rows, saved screenshots and skipped screenshots.

A headless run with 19 skipped captures must never be reported as 19 actual PNG files.

Update obsolete runner comments and oracle registry entries.

### A4. Reconcile current execution ledger

Update NIGHT_SHIFT_14_LEDGER.md with actual subsequent ticket dispositions.

Keep historical evidence intact.

Ensure completed T-198 through T-207 work is not represented as unexecuted solely because an earlier ledger row was never updated.

Add a consistency witness between the current roadmap, execution ledger and release identity.

## WAVE B — BEGINNER-FRIENDLY EDITOR EXPERIENCE

Continue product development, not merely screenshot production.

Use the current interaction audit as baseline.

Improve default workspace for first-time users while preserving advanced functionality and customizable palettes.

Implement progressive disclosure of advanced controls.

Audit:

- New Map and Open Map.
- Default terrain-editing workflow.
- Object placement and deletion.
- Layer creation, ordering, visibility and opacity.
- Brush presets and favorites.
- Path creation and editing.
- Node Studio entry and exit.
- Environment and Mission Studio.
- Water editing.
- Export and Playtest preparation.
- Undo/Redo and recovery.

Common workflows should be discoverable without navigating numerous unrelated panels.

Do not introduce a second command registry, palette system or independent configuration architecture.

Preserve advanced controls through expandable sections, workspace presets and configurable command surfaces.

Run available desktop GUI witnesses for:

- 1120×690.
- 1280×720.
- 1920×1080.
- DPI 100%, 125%, 150% where available.
- Multiple monitors where available.
- Focus loss during gestures.
- Resize during active tool operations.
- Dock restoration after restart.

Report unavailable physical desktop scenarios as NOT_RUN, never inherited PASS.

## WAVE C — NATIVE OBJECT AUTHORING EXPANSION

Current research baseline:

- 68 known engine class labels.
- 9 labels with verified native writers.
- 14 verified ODFs.
- 59 uncovered labels.
- Approximately 3,600 ODFs inventoried.

Use this inventory to prioritize practical gameplay and map-editing objects.

Investigate plant, terrain, objectspawn, factory, turret, wingman and wpnpower as candidates, subject to genuine reference evidence.

Perform read-only research using already authorized project fixtures and reference sources.

Use the existing DOCP v2 reader and established native parsing architecture.

For each candidate class:

1. Locate genuine native records.
2. Establish record boundaries.
3. Identify reference semantics and required companion data.
4. Verify native version admission.
5. Establish deterministic serialization.
6. Demonstrate create/edit/delete/Undo/Redo.
7. Demonstrate save/reopen.
8. Demonstrate export/reimport.
9. Verify unrelated bytes remain preserved.
10. Update capability matrices.

Do not admit a class merely because its ODF name exists.

Do not invent binary layouts.

Unsupported classes must retain honest read-only or clone-only status.

Continue independent research when one class lacks a suitable reference.

Native runtime testing remains NOT_RUN unless explicitly authorized.

## WAVE D — PERFORMANCE ENGINEERING

The 216-second historical Playtest Assets floor is not the FAST suite duration.

Preserve that metric distinction.

Latest recorded T-206 summed stage duration: 1500.6 seconds.

Investigate implementation-level acceleration without removing witnesses.

Do not raise acceptance thresholds to conceal regressions.

### D1. Dynamic profiling

Profile actual execution before refactoring:

- app/core/map_document.gd
- app/core/semantic_merge.gd
- app/core/mod_registry.gd
- app/core/asset_index.gd
- Terrain rendering and composition.
- Playtest asset staging.
- Decoder fuzz execution.
- Recovery validation.

Static hotspot inventory is not a dynamic profile.

Record CPU time, wall time, allocations, peak memory, copied bytes, disk operations and main-thread stalls.

### D2. MapDocument

Inspect the documented 119 full duplicate() calls.

Identify redundant copies versus required immutable safety snapshots.

Evaluate structural sharing, immutable baselines, copy-on-write and chunk-local mutation where suitable.

Preserve semantic merge, recovery correctness and native float precision.

No indiscriminate removal of defensive copies.

### D3. Semantic Merge

Profile large-map comparison and reconstruction.

Investigate:

- Chunk hashes.
- Changed-region detection.
- Sparse edit representation.
- Avoidable allocations.
- Incremental recomputation.
- Cancellation and progress reporting.

Prove exact semantic and output parity.

### D4. Asset and catalog performance

Eliminate unnecessary repeated scans and hashing.

Verify that ordinary viewport activity does not trigger a full asset-library scan.

Measure cold and warm startup separately.

Preserve cache invalidation when real asset content changes.

### D5. Acceptance infrastructure

Investigate deterministic fixture staging, immutable fixture reuse and content-addressed intermediate results.

Parallel execution is allowed only for isolated stages with proven resource ownership and unchanged acceptance semantics.

Use adaptive resource admission rather than a fixed arbitrary concurrency ceiling.

Retain every mandatory lifecycle and production-entrypoint witness.

The T-128 operator decision remains reserved to the operator. Independent profiling, safe incremental optimization and isolated redesign experiments may proceed without choosing a destructive or witness-reducing disposition.

## WAVE E — RUST FIRST

Evaluate Rust for measured computational hotspots, not UI rewriting.

Potential candidates:

- Native binary decoding.
- Binary serialization.
- Hashing.
- Large terrain-array comparisons.
- Semantic merge primitives.
- Asset indexing.

Use incremental migration within the existing project.

Consult the established centrally maintained rust-anything dependency where available and applicable.

For every migration require:

- Deterministic output parity.
- Malformed-input and error-path parity.
- Native precision preservation.
- Memory benchmarks.
- Wall-time benchmarks.
- Packaging verification.
- Existing implementation fallback.
- Clear rollback route.

Do not replace a working GDScript implementation solely to increase Rust code percentage.

Do not rewrite the entire editor.

## WAVE F — NODE STUDIO AND LAYERS

Continue existing procedural authoring architecture.

Audit layer behavior across terrain, sculpt, color, shader, shape, object and other supported layers.

Improve consistency of:

- Selection.
- Visibility.
- Solo.
- Grouping.
- Opacity where meaningful.
- Masks.
- Reordering.
- Preview.
- Bake.
- Undo/Redo.
- Save/reopen.
- Merge and recovery.

Make unsupported operations explicit.

Keep editor-only shader previews separate from native-exportable functionality.

Improve Node Studio discoverability, graph diagnostics, typed connections and onboarding.

No speculative native shader capability claims.

## WAVE G — RECOVERY AND STORAGE

Continue isolated engineering toward shared immutable content-addressed baseline storage.

Do not migrate or delete real recovery data under this handoff.

Test the migration architecture against disposable fixtures.

Required cases:

- Interrupted migration.
- Concurrent recovery writers.
- Missing dependencies.
- Corrupt dependencies.
- Shared baseline references.
- Active-dependency-aware garbage collection.
- Manual retention.
- Merge followed by autosave and recovery.
- Recovery after original source deletion.
- Rollback.
- Disk-space exhaustion.

Never report COMPLETE when required recovery dependencies are missing.

Keep T-120 live migration authority separate from test implementation.

## WAVE H — FUZZING AND FALSE-GREEN PREVENTION

Retain deterministic decoder fuzz stages in canonical acceptance.

Extend boundary and malformed-input coverage according to observed parser risk.

Every failing mutation must remain reproducible from its seed and target.

Audit secondary runners for:

- Exit-code handling.
- Missing success sentinel.
- SCRIPT ERROR handling.
- Truncated output.
- Unexpected process exit.
- Timeout.
- Stale output files.
- Reused scratch directories.
- Missing artifacts.
- Incorrect argument forwarding.

A successful process exit does not prove a successful test.

Do not allow skipped evidence to masquerade as executed evidence.

Preserve native binary safety throughout fuzz testing.

## WAVE I — SAIPEN AUTONOMY

Separate actual implementation blockers from operator-only gates.

Do not reopen historical provenance findings repeatedly without new evidence.

The missing LOG-002.md is already documented as genuine historical loss.

Do not reconstruct nonexistent history.

Use only sanctioned history-loss recovery routes when the required operator authority is available.

Keep these independent:

- Operational state.
- Historical completeness.
- Protocol conformance.
- Project audit completeness.
- Synthetic verification.
- GPU verification.
- Native verification.
- Remote publication.

An incomplete historical ledger must not suppress unrelated product development.

Inspect all remaining independently actionable scope in blocked umbrella tickets.

Do not interpret an empty TODO queue as proof that the product roadmap is exhausted.

Use available authorized DeepSeek worker capacity for mechanical inventory, repetitive analysis, bulk documentation and test-generation tasks. Keep difficult architecture, critical binary-format decisions, integration and final verification under the primary engineering agent.

Do not invent provider availability or bypass real resource limits.

## WAVE J — RECURSIVE FINAL AUDIT

Perform independent review waves:

1. Audit implementation, user workflows, safety and evidence consistency.
2. Consolidate findings, reproduce defects and create repair tickets.
3. Implement repairs, rerun affected witnesses and independently review results.

Repeat while confirmed actionable findings remain.

Do not stop at an attractive report.

Final release boundary:

- Clean implementation tree.
- Fresh artifact identity.
- Valid release pointer.
- Verified manifest digest.
- Canonical RELEASE without GPU where supported.
- Canonical RELEASE with GPU.
- Zero unexpected FAIL, TIMEOUT or BLOCKED.
- Zero unexpected SCRIPT ERROR.
- Correctly reason-coded native opt-in skips.
- Actual screenshot evidence for GPU claims.
- Updated roadmap checkpoint.
- Reconciled execution ledger.
- Updated capability matrices.
- Project audit contract validated.
- Generated scratch cleaned safely.
- Remote publication state reported honestly.

Use:

`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Include required local environment arguments.

The current suite inventory is 34 non-GAME stages plus two opt-in GAME stages. Any inventory change must be justified and reflected consistently in runner, verdict rules and registry.

## FINAL REPORT

Report:

- Implemented product improvements.
- Confirmed and repaired defects.
- Remaining native authoring gaps.
- Newly verified native classes.
- Actual performance gains with comparable measurements.
- Rust migration results, if attempted.
- Current source revision.
- Certified implementation revision.
- Artifact identity and hashes.
- Exact acceptance run identity.
- PASS/FAIL/TIMEOUT/BLOCKED/SKIPPED counts.
- Native verification status.
- Project audit status.
- SAIPEN protocol status.
- Publication status.
- Remaining genuine operator decisions.

No inherited green status for changed implementation.

No artificial completion percentage for the entire product.

Continue development until all independently actionable work in this handoff has converged.