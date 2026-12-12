# SAIHANDOFF 2 — BZ_MAP_MAG
## NIGHT SHIFT 14 — PRODUCT DEVELOPMENT & ENGINEERING CONVERGENCE
Date: 2026-12-12
Input: _BZ_MAP_MAG_12.12.26-T09-03-22.zip
Baseline: main / 5c9471e / clean
Mode: AUTONOMOUS CONVERGENCE
Policy: QUALITY > TIME
Engineering: RUST FIRST, verified behavioral parity

---

## 0. PRIMARY MISSION

Continue developing BZ_MAP_MAG into a practical, professional, native-compatible Battlezone Combat Commander map editor.

The project must not converge exclusively toward infrastructure hardening, test maintenance, documentation and repeated release certification.

The next development cycle must deliver measurable improvements to actual editor functionality, usability, native authoring coverage, rendering efficiency and operational reliability.

Existing working functionality must not regress.

Do not consider an empty TODO queue evidence of product completion.

Operate recursively:

SCOUT → PLAN → IMPLEMENT → VERIFY → INDEPENDENT REVIEW → REPAIR → REVERIFY → SHIP → NEXT WAVE.

Do not impose artificial ticket-count limits.

Continue all actionable work until genuine technical convergence. An operator-owned blocker affecting one ticket must not stop unrelated work.

## 1. BASELINE

Reported current state:

- Project version: 0.0.1.
- Clean source HEAD: 5c9471e.
- Latest certified implementation revision: b9ee7f3.
- Publication: b9ee7f3-3ef7b815c6ee-clean-08f4c927796d.
- RELEASE: READY_FOR_RELEASE.
- PASS=32, FAIL=0, TIMEOUT=0, BLOCKED=0, SKIPPED=2.
- Native GAME stages not requested.
- SAIPEN state DONE, last event E-2546.
- Current board: 99 DONE, 8 BLOCKED, no TODO or DOING.
- AUDAPACK: INCOMPLETE.
- Remote publication must not be inferred from local completion.

Preserve all existing valid evidence.

Import this entire handoff verbatim using the established full-source intake procedure. Preserve SHA-256 and create a clause-to-ticket execution ledger.

Do not reduce this handoff to a one-line source projection.

---

# WAVE A — AUTONOMY AND AUDIT INTEGRITY

## A1. Eliminate planning dead ends

Review T-90, T-94, T-109, T-120, T-125, T-128, T-121 and T-131.

Separate genuinely operator-owned decisions from engineering work that remains independently actionable.

- Decompose mixed-scope blocked tickets.
- Continue all safe, non-destructive implementation and research.
- Prevent umbrella tickets from suppressing independent development.
- Create actionable product backlog entries from the remaining parity and capability gaps.
- Do not duplicate existing completed tickets.
- Do not fabricate operator approval.

An empty queue is unacceptable while independently actionable roadmap work exists.

## A2. Historical ledger handling

The AUDAPACK manifest reports:

- PROTOCOL_INCOMPLETE.
- Missing sealed segment .saipen/logs/LOG-002.md.
- sealed_segment_missing.
- authoritative_state=false.

Determine whether the segment is absent locally or only omitted by the archive producer.

If omitted, correct the export contract.

If genuinely missing, use the sanctioned SAIPEN history-loss recovery procedure where applicable and already authorized.

Never reconstruct missing historical events.

Never modify sealed historical bytes to manufacture provenance.

Keep operational continuity separate from historical completeness.

Do not treat T-90 provenance acceptance as implicitly granted by this handoff.

## A3. Complete the project audit contract

Inspect the AUDAPACK project audit schema supported by the installed version.

Create and validate .audapack/audit.json if supported.

Include appropriate references to:

- Current acceptance report.
- Artifact and source identity.
- Capability matrices.
- Native compatibility evidence.
- Latest handoff and execution ledger.
- Test inventory.
- Runtime verification status.

Determine why source_review reports zero test-oracle files despite app/tests containing numerous test scripts.

Correct classification at the appropriate project or AUDAPACK layer.

Do not introduce a competing audit infrastructure.

## A4. Current-state documentation

Update ROADMAP_BZMAG_CHECKPOINT.md, CHANGELOG.md, compatibility documentation and current release metadata.

The roadmap checkpoint still describes 0d4275a from November 29 as current.

Establish one authoritative current-state source.

Distinguish:

- Latest source revision.
- Latest certified implementation revision.
- Artifact identity.
- Synthetic verification.
- GPU verification.
- Historical native verification.
- Current native verification.
- Local and remote publication.

Do not delete historical evidence.

---

# WAVE B — EDITOR UX AND PRODUCT DEVELOPMENT

## B1. Full editor interaction audit

Inspect the real desktop application, not only isolated test helpers.

Review every major workflow:

- New map.
- Open existing map.
- Terrain sculpting.
- Texture painting.
- Color layers.
- Shape layers.
- Shader layers.
- Water editing.
- Object placement.
- Path editing.
- Environment settings.
- Mission configuration.
- Native export.
- Playtest preparation.
- Recovery.

Capture actual application screenshots and interaction evidence.

Identify misleading, redundant, inaccessible, hidden or unfinished controls.

Preserve the Golden Default Wintage design language.

## B2. Simplify the default workspace

Provide a practical beginner-friendly workspace without removing advanced functionality.

Use progressive disclosure:

- Common tools immediately available.
- Advanced tools in expandable groups, context menus or optional panels.
- Editable dock placement.
- Clear restoration of default layout.
- Persistent user customization.
- Consistent tooltips, naming and shortcuts.

Preserve the existing command registry and configurable palette architecture.

Do not create a second UI configuration system.

Verify at different window sizes and DPI settings.

Ensure that docking a panel makes it immediately visible and usable.

## B3. Layer workflow maturity

Audit unified layer behavior across supported layer types.

Improve consistency of:

- Selection.
- Visibility.
- Solo.
- Locking.
- Grouping.
- Duplication.
- Ordering.
- Renaming.
- Opacity and blending.
- Context menus.
- Undo/Redo.
- Save/reopen persistence.

Unsupported operations must be explicitly unavailable rather than silently pretending to work.

Verify complex cross-layer operations and dependency-safe history.

## B4. Terrain and brush usability

Evaluate brush interaction on large terrains.

Improve:

- Brush preview accuracy.
- Brush response.
- Continuous strokes.
- Strength and falloff controls.
- Smooth and Blend behavior.
- 2D and 3D synchronization.
- Gesture cancellation.
- Numerical editing.
- Houdini-style value ladder consistency.

Maintain one logical undo transaction per completed gesture.

Measure actual first changed rendered frame, not merely completion of a CPU method.

## B5. Node Studio and procedural editing

Continue development of the existing node systems.

Audit:

- Node creation and search.
- Connection compatibility.
- Graph navigation.
- Parameter editing.
- Preview refresh.
- Presets.
- Graph persistence.
- Invalid graph recovery.
- Cycle handling.
- Undo/Redo.

Add practical procedural terrain and material workflows wherever supported by the current architecture.

Do not invent native engine shader capabilities.

Clearly separate editor-only procedural operations from native-compatible baked export.

---

# WAVE C — NATIVE AUTHORING EXPANSION

## C1. Resolve remaining class coverage

Continue T-109 and T-125 through read-only investigation of available project references.

Search existing authorized Stock, VSR, VRV and PAK reference corpora.

T-141 already establishes DOCP v2 directory parsing and stored/zlib-compressed entry reads.

Build upon that implementation rather than recreating the PAK reader.

Develop a reference inventory of unsupported practical native object classes.

Prioritize:

- Static props.
- Buildings.
- Vegetation.
- Defensive structures.
- Mission-related objects.
- Other commonly placed editor objects.

Do not implement speculative serializers based on filenames or ODF class names alone.

## C2. Native class acceptance

For every newly supported class require:

1. Genuine reference record.
2. Verified record boundaries.
3. Pointer and reference semantics.
4. Supported-version admission.
5. Native reconstruction.
6. Placement and editing.
7. Removal and Undo/Redo.
8. Save/reopen.
9. Export/reimport.
10. Byte-level integrity of unrelated records.
11. Updated capability matrix.

Where sufficient evidence is unavailable, preserve read-only support and continue another class.

## C3. Object Browser

Improve the actual object-placement workflow.

Audit search responsiveness, category consistency, thumbnails, mod origin, dependency information and placement feedback.

Clearly distinguish:

- Verified native authoring.
- Read-only inspection.
- Missing assets.
- Unsupported layouts.

Cache expensive asset work using content-aware identities.

Avoid repeated full-library rescans during ordinary viewport interaction.

## C4. Environment Studio

Extend native environment editing only where binary semantics are verified.

Preserve the existing supported sky-v1-7068 and WAT v5 implementations.

Investigate currently read-only SKY chunks and VRV environment controls.

Prioritize practical lighting, fog, sky and weather workflows.

Preserve unknown chunks byte-for-byte.

Never label Approximate Editor Preview as exact engine rendering.

## C5. Native map compatibility

Maintain explicit version admission and separate native versus converted launch routes.

Preserve Stock 1192 native behavior.

Preserve verified supported 1196 conversion behavior.

Do not broaden version support without actual format evidence.

Unknown or ambiguous layouts must fail closed.

Native game launch remains opt-in.

---

# WAVE D — PERFORMANCE ENGINEERING

## D1. Correct performance metrics

Separate:

- Full FAST suite wall time.
- Playtest Assets stage wall time.
- Summed stage duration.
- Cold and warm cache timing.
- CPU time.
- Peak process-tree memory.
- Main-thread frame stalls.
- Actual changed-frame latency.
- GPU resource residency.

T-146 recorded:

- Full FAST before: 1084.8 seconds.
- Full FAST after: 1004.2 seconds.
- Merge UI: 200.5 → 161.8 seconds.
- Semantic Merge: 165.6 → 129.3 seconds.

Do not describe the 216-second historical Playtest Assets floor as the duration of the entire FAST suite.

## D2. Continue T-128 safely

Pursue deeper oracle and runtime redesign where it can reduce avoidable work without weakening verification.

Do not remove mandatory witnesses.

Do not increase thresholds merely to hide regressions.

Investigate:

- Repeated initialization.
- Duplicate parsing.
- Redundant content hashing.
- Repeated asset indexing.
- Process startup overhead.
- Fixture construction cost.
- Excessive disk writes.
- Full-terrain rebuilds.
- Unnecessary repeated builds.

Record before/after measurements on comparable subjects and host conditions.

The historical 180-second objective remains an objective, not permission to stop other work.

## D3. Large-module profiling

Inspect hotspots in:

- app/core/map_document.gd.
- app/core/semantic_merge.gd.
- app/core/mod_registry.gd.
- app/core/asset_index.gd.

These are audit targets, not automatic rewrite targets.

Profile before refactoring.

Reduce unnecessary data copying, allocations and duplicate computations.

Separate pure computation from UI and scene ownership where beneficial.

Maintain exact native float precision and semantic merge behavior.

## D4. Adaptive resource admission

Continue T-143 resource-aware orchestration.

Use measured machine capacity, available RAM, CPU load and GPU contention.

Avoid fixed arbitrary concurrency limits.

Avoid uncontrolled process multiplication.

Serialize only operations that genuinely require exclusive resources.

Distinguish host contention from deterministic product failure.

Record failed attempts honestly, even if an isolated rerun succeeds.

## D5. Rust First migration

Follow the SAIPEN ecosystem RUST FIRST policy.

Use the centrally maintained rust-anything dependency where available and applicable.

Evaluate measured candidates such as:

- Binary format decoding.
- Asset indexing.
- File hashing.
- Content-addressed storage.
- Large terrain array operations.
- Native validation.
- CPU-intensive geometry processing.

Use a gradual integration strategy, including GDExtension or isolated native libraries where appropriate.

Keep existing GDScript implementations until behavioral parity is demonstrated.

Require:

- Deterministic output.
- Format compatibility.
- Error-path parity.
- Memory benchmarks.
- Performance benchmarks.
- Packaging compatibility.
- Safe fallback.
- No regression in existing acceptance suites.

Do not perform a full application rewrite.

---

# WAVE E — TEST AND EVIDENCE MATURITY

## E1. Durable decoder fuzzing

T-189 reports more than 2700 decoder mutations with zero SCRIPT ERROR lines.

The temporary harness was deleted afterward.

Create a maintained, reproducible fuzz harness for the production decoders.

Include deterministic seeds, configurable mutation counts and bounded execution.

Preserve failing seeds and minimal reproduction instructions.

Cover truncation, corrupt lengths, invalid offsets, malformed strings, unexpected tags and boundary conditions.

Do not add large generated fixture collections to the repository.

## E2. Oracle registry

Inventory every app/tests script and every tools/Test-* script.

Classify each as:

- Mandatory.
- Extended.
- GPU.
- Native game.
- Manual interaction.
- Helper/child.
- Obsolete with demonstrated replacement.

Integrate important previously unwired oracles into suitable execution profiles.

Do not indiscriminately run every expensive test after every small patch.

Preserve complete RELEASE verification.

## E3. False-green prevention

T-193 demonstrated nine SCRIPT ERROR lines while the focused test still printed FAILURES: 0.

The canonical runner already checks SCRIPT ERROR.

Ensure independently invoked oracles and secondary test entrypoints enforce equivalent failure semantics.

Acceptance must require all applicable conditions:

- Correct exit code.
- Required completion sentinel.
- Zero unexpected SCRIPT ERROR.
- Zero unexpected engine errors.
- Correct test subject.
- Required assertion coverage.
- No timeout.
- Valid evidence identity.

Add RED/GREEN tests for misleading success summaries.

## E4. Evidence retention

Maintain compact evidence receipts binding:

- Source identity.
- Artifact identity.
- Test command.
- Environment.
- Verdict.
- Log SHA-256.
- Relevant measurements.

Keep sufficient evidence to reproduce and verify important findings.

Do not retain gigabytes of disposable test sandboxes.

Do not substitute a hash for missing evidence when independent verification requires the original content.

---

# WAVE F — RECOVERY AND STORAGE

## F1. Continue shared recovery-store integration

Review T-120 and T-142.

Continue isolated implementation and testing of:

- Immutable shared baseline storage.
- Content-addressed deduplication.
- Active dependency protection.
- Portable recovery bundles.
- Dry-run migration planning.
- Rollback.
- Interrupted migration recovery.
- Garbage-collection safety.

Do not migrate or delete existing live user recovery data without appropriate authorization.

Do not block isolated engineering work because live migration is restricted.

## F2. Recovery lifecycle

Verify combinations of:

- Native object/path merge.
- Autosave.
- Application restart.
- Missing original map package.
- Recovery restoration.
- Undo/Redo.
- Native export/reimport.

Missing or corrupt dependencies must never produce a false COMPLETE result.

## F3. Disk hygiene

Follow existing project ownership and cleanup rules.

Measure actual storage before and after each development wave.

Use established tools:

- Clean-Build.ps1.
- Clean-Releases.ps1.
- Optimize-ReleaseStore.ps1.
- Clean-TempEvidence.ps1.
- Get-ArtifactInventory.ps1.
- Stop-OwnedProcesses.ps1.

Keep only necessary active or protected release artifacts.

Delete only verified owned generated outputs under existing cleanup contracts.

Never remove user inputs, source assets, active processes or required recovery evidence.

Prevent renewed multi-gigabyte accumulation of asset-test sandboxes.

---

# WAVE G — INDEPENDENT REVIEW AND FINAL CONVERGENCE

After each substantial wave:

1. Independently audit the implementation.
2. Reproduce every confirmed finding.
3. Create durable repair tasks.
4. Implement repairs.
5. Run targeted RED/GREEN verification.
6. Re-run affected acceptance stages.
7. Repeat until no unresolved actionable findings remain.

At the final synthetic release boundary:

- Build the current implementation.
- Verify source and artifact identity.
- Run canonical RELEASE.
- Run required GPU witnesses.
- Require zero unexpected script errors.
- Require zero native-format integrity regressions.
- Preserve explicit game-stage NOT_REQUESTED or NOT_RUN status.
- Update the current-state roadmap.
- Update audit-package configuration.
- Clean generated outputs safely.
- Continue remaining independently actionable work.

Do not launch real Battlezone automatically.

Do not falsely claim remote publication or native runtime verification.

Do not close unfinished feature obligations with generic VERIFIED statements.

---

# FINAL REPORT CONTRACT

Report:

- Implemented product improvements.
- New native authoring capabilities.
- Improved user workflows.
- Before/after performance.
- Rust migration results.
- Reproducible test evidence.
- Source and artifact identities.
- Remaining genuine blockers.
- Disk space recovered.
- Current acceptance verdict.
- Native verification status.
- Next independently actionable development wave.

Required distinction:

SYNTHETIC_VERIFIED
GPU_VERIFIED
NATIVE_VERIFIED or NATIVE_NOT_RUN
PUBLICATION_PENDING or PUBLICATION_VERIFIED
AUDIT_COMPLETE or AUDIT_INCOMPLETE

The agent must continue productive development instead of repeatedly certifying an unchanged product.

QUALITY > TIME.
EVIDENCE > CLAIMS.
PRODUCT PROGRESS > ADMINISTRATIVE ACTIVITY.

END OF SAIHANDOFF.