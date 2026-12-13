# SAIHANDOFF-BZ_MAP_MAG-81

## NIGHT SHIFT 16 — PERFORMANCE, PRODUCT MATURITY AND EVIDENCE INTEGRITY

DATE: 2026-12-13
PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
MODE: 2
EXECUTION: AUTONOMOUS RECURSIVE CONVERGENCE
QUALITY > TIME
TICKET LIMIT: OFF
POLICY: RUST FIRST, MEASURE FIRST

## 0. BASELINE

Audit archive:

`_BZ_MAP_MAG_13.12.26-T03-35-11.zip`

Archive HEAD reported by AUDAPACK:

`a9882c6fe472244975f13185c18c9bb53107720b`

Latest certified implementation:

`e0312452fe885c05c1238139504b25fba3f5c167`

Certified artifact:

`e031245-24ee12639694-clean-6c4c1b7d219f`

Recorded synthetic RELEASE:

- PASS=34
- FAIL=0
- TIMEOUT=0
- BLOCKED=0
- SKIPPED=2
- NATIVE_NOT_RUN
- PUBLICATION_PENDING

Independent archive inspection confirmed:

- ZIP integrity.
- Release pointer and root manifest agreement.
- Actual manifest SHA-256 matches the pointer.
- Seven included PowerShell helper hashes match the manifest.
- Previous handoff SHA-256 matches its recorded identity.
- 78 GDScript oracles.
- 22 PowerShell test runners.
- Latest native authoring coverage: 10/68 classes, 16 verified ODFs.
- Turret admission is restricted to verified 1192 records.

The archive does not contain the executable, PCK, original final RELEASE logs or generated interaction screenshots. Do not claim independent execution verification from archive inspection alone.

Preserve all verified functionality.

## 1. EXECUTION DIRECTIVE

Do not treat the empty TODO queue as an exhausted product roadmap.

The previous shift completed several research and scoping activities without finishing their corresponding engineering objectives.

Convert actionable residual work into executable tickets.

Do not close implementation objectives merely because:

- An inventory was written.
- A limitation was documented.
- A decision was deferred.
- An existing certificate was referenced.
- A parent ticket received a terminal disposition.
- A defect was disclosed.

Use recursive engineering waves:

1. Independent audit and reproduction.
2. Consolidation, prioritization and ticket creation.
3. Implementation, verification and independent review.
4. Repeat while actionable confirmed findings remain.

Do not wait for an operator on independently executable work.

Use available authorized DeepSeek worker capacity for mechanical analysis, inventory, test generation, documentation and repetitive work. The primary agent retains architecture, binary-format decisions, integration and final verification.

Do not fabricate provider availability or worker execution.

## WAVE A — RELEASE AND EVIDENCE INTEGRITY

### A1. Reconcile actual HEAD

Inspect the actual checkout and compare the certified revision against HEAD.

Execute equivalent Git checks:

- git status --porcelain
- git rev-parse HEAD
- git merge-base --is-ancestor CERTIFIED_REVISION HEAD
- git diff --name-status CERTIFIED_REVISION..HEAD

Distinguish:

- Product implementation.
- Test implementation.
- Build and publication tooling.
- Runtime configuration.
- Documentation.
- SAIPEN metadata.

Verify whether the archive HEAD a9882c6 contains implementation changes beyond e031245.

Do not inherit certification for changed implementation.

Do not require unnecessary product rebuilding for metadata-only changes unless the existing release contract requires it.

### A2. Repair checkpoint generation

Fix:

`tools/Update-ReleaseCheckpoint.ps1`

Known defect: PowerShell 5.1 parsing failure related to source encoding and backtick escaping.

Required:

- Windows PowerShell 5.1 parser acceptance.
- PowerShell 7 compatibility where available.
- Unicode-safe read/write behavior.
- Correct Markdown escaping.
- Accurate actual HEAD.
- Accurate certified revision.
- Correctly classified implementation delta.
- Idempotent regeneration.
- Atomic writes.
- No partial output when validation fails.

Do not hardcode the stage timeout, PASS count, GPU mode or verification mode into generated prose.

Derive these fields from the actual acceptance record.

Add RED/GREEN tests for:

- Existing parsing defect.
- Invalid certificate.
- Missing Git revision.
- Missing evidence.
- Mismatched release identity.
- Dirty implementation tree.
- Metadata-only HEAD advancement.
- Uncertified implementation changes.
- Repeated regeneration.

Run `Test-ReleaseIdentity.ps1` against the generated result.

A manually synchronized checkpoint is not acceptance for the repaired generator.

### A3. Strengthen release identity validator

Inspect the current validator for false-green opportunities.

Require:

- Exact equality of calculated and declared implementation deltas.
- Current HEAD truth.
- Certified revision ancestry.
- Working-tree state awareness.
- Run ID, log hash and PASS count belonging to the same certificate.
- Correct effective GPU mode.
- Exact artifact identity.
- Actual command and timeout used.
- Missing Git data handled fail-closed.

Do not accept unrelated historical certificate fields as evidence for the current certificate.

### A4. Update AUDAPACK contract

Update `.audapack/audit.json` to require the current execution ledger, including NS15 and NS16 as appropriate.

Avoid manually maintaining a stale current-wave description.

Include compact machine-readable acceptance summaries for final RELEASE runs, sufficient to verify:

- Subject revision.
- Artifact identity.
- Actual invocation.
- Effective graphics mode.
- Stage durations.
- Individual stage verdicts.
- Native verification status.
- Screenshot counts and hashes.
- Master log hash.

Where practical, retain compressed original acceptance reports and relevant logs in a durable evidence surface.

Do not add large generated scratch trees or game assets.

Verify archive contract completeness independently of SAIPEN historical completeness.

## WAVE B — ACCEPTANCE MODE AND HOST STABILITY

### B1. Honest graphics modes

Current behavior:

`$useGpuEffective = [bool]$WithGpu -or ($Level -in 'GUI','PERFORMANCE','RELEASE')`

Therefore RELEASE without WithGpu is not a GPU-disabled RELEASE.

Preserve mandatory GPU evidence for strict release readiness.

Provide an explicit, independently testable headless/synthetic verification route.

Report separately:

- Requested graphics mode.
- Effective graphics mode.
- Actual GPU-backed execution.
- Headless state-only execution.
- Screenshot captures performed.
- Screenshot captures skipped.

Do not claim GPU/no-GPU coverage merely from switch presence or absence.

If changing runner modes, update the canonical declaration, verdict rules, oracle registry and documentation together.

### B2. Investigate stage timeout expansion

Prior requested RELEASE timeout: 480000 ms.

Actual latest RELEASE timeout: 600000 ms.

Investigate the cause of the increased execution budget.

Measure actual duration distributions.

Do not silently expand thresholds to conceal regressions.

Restore the 480000 ms target where supported by reproducible measurements.

Any retained timeout adjustment requires an explicit technical justification, recorded comparison and stage-level evidence.

### B3. Eliminate Playtest Assets instability

Known recorded incidents:

- Playtest Assets timeout.
- Locked JSON read / IOException.
- Concurrent-validation failure.
- Host process failure 0xC0000135.
- Interrupted shell execution.

Investigate actual ownership, process lifecycle, file access and concurrent staging behavior.

Do not dismiss repeatable failures as host-bound without a causal investigation.

Implement where justified:

- Atomic report publication.
- Per-run temporary paths.
- Immutable fixture identity.
- Ownership-aware cleanup.
- Bounded retry only for genuinely transient errors.
- Diagnostic preservation.
- Crash-safe lock release.
- Adaptive resource admission.

Prove concurrent validators cannot corrupt or consume one another's intermediate state.

Do not terminate unrelated processes.

Repeat focused contention tests under realistic local load.

## WAVE C — REAL PERFORMANCE ENGINEERING

Previous NS15 performance work performed static copy-site classification but not the requested dynamic profiling.

Recorded summed stage durations:

- T-206: 1500.6 s.
- T-214 GPU: 1853.8 s.
- T-214 without explicit GPU switch: 1654.4 s.
- T-208 GPU: 1922.3 s.
- T-208 without explicit GPU switch: 1591.1 s.

These are not equivalent wall-clock measurements.

Investigate rather than assuming a directly attributable regression.

### C1. Dynamic profiling

Profile actual execution of:

- MapDocument.
- Semantic Merge.
- Mod Registry.
- Asset Index.
- Terrain rendering and composition.
- Top View.
- Playtest asset staging.
- Decoder fuzz.
- Recovery validation.
- Startup and map opening.

Record:

- Wall time.
- CPU time.
- Main-thread blocking.
- Peak process memory.
- Allocation behavior.
- Copied bytes where measurable.
- Disk operations.
- Child-process startup overhead.
- Cold versus warm execution.
- Host load and measurement conditions.

Use comparable fixtures, builds and hardware conditions.

Prioritize measured bottlenecks.

### C2. MapDocument

There are 119 recorded duplicate() call sites.

Preserve immutable safety snapshots.

Investigate:

- Redundant full-document copies.
- Chunk-local mutation.
- Structural sharing.
- Immutable baseline references.
- Sparse editing.
- Copy-on-write behavior.
- Unnecessary serialization and deserialization.
- Undo/Redo history amplification.

Never weaken recovery or native precision to improve benchmarks.

Implement measurable improvements with parity witnesses.

### C3. Semantic Merge

There are 67 recorded duplicate() sites.

Profile:

- Large terrain comparison.
- Full-document reconstruction.
- Merge preview.
- Conflict detection.
- Memory amplification.
- Repeated comparison of unchanged chunks.

Evaluate chunk hashing, sparse differences, incremental reconstruction and cancellation.

Retain exact native-byte and semantic parity.

### C4. Acceptance infrastructure

Reduce avoidable fixture preparation and repeated environment scanning.

Investigate reusable immutable fixtures and content-addressed staging.

Parallelize isolated stages only after proving resource ownership.

Use adaptive concurrency according to CPU, memory, disk and GPU pressure.

No arbitrary fixed worker ceiling.

Preserve all existing mandatory witnesses.

Report actual improvement in comparable measurements.

Do not finish Wave C with inventory-only documentation while executable profiling or optimization work remains.

## WAVE D — NATIVE AUTHORING EXPANSION

Preserve the newly verified turret writer:

- ibgtow.
- ibgtoww1.
- Version 1192 only.
- Byte-identical reconstruction.
- Native runtime status NOT_RUN.

Current coverage:

- 68 known class labels.
- 10 verified native writer labels.
- 16 verified ODFs.
- 58 uncovered labels.

### D1. Factory

A genuine native record exists.

Investigate the existing record and locate further genuine examples within the authorized local corpus.

Reconstruct:

- Record boundaries.
- Class-specific fields.
- Native references.
- Companion records.
- Version-specific semantics.

A single reference is not sufficient to generalize an entire class without an adequate independent specification or other corroborating evidence.

Admit a writer only when reconstruction and lifecycle parity are proven.

### D2. Wingman

Investigate the five discovered stem variants.

Determine whether their native representations share an existing unit writer or require a distinct class-specific serializer.

Avoid duplicating writers where an evidence-backed shared implementation suffices.

### D3. Remaining classes

Continue read-only research within the authorized reference corpus for terrain, objectspawn and wpnpower.

Prioritize practical map-authoring value.

Do not invent records from ODF names.

Do not access unauthorized external sources.

If one class lacks reference evidence, continue other classes without stopping the wave.

### D4. Acceptance per admitted writer

Require:

- Genuine reference records.
- Version admission.
- Byte-identical reconstruction where applicable.
- Create.
- Edit.
- Duplicate.
- Delete.
- Undo/Redo.
- Save/reopen.
- Export/reimport.
- Preservation of unrelated bytes.
- Correct compatibility matrix.
- Correct Object Browser admission.
- Honest native runtime status.

Do not launch Battlezone without explicit authorization.

## WAVE E — BEGINNER EXPERIENCE

Move beyond audit groundwork.

Implement progressive disclosure using the existing command registry, palettes and workspace configuration.

Provide:

- Discoverable first-run workspace.
- Clear New/Open Map workflow.
- Terrain tools grouped logically.
- Object placement and deletion.
- Accessible Layers.
- Brush presets.
- Path authoring.
- Undo/Redo.
- Recovery entry points.
- Water editing.
- Export and playtest preparation.

Keep Node Studio, advanced layer controls and expert features accessible without cluttering the initial workspace.

Preserve user customization and dock persistence.

Do not introduce a second command registry, duplicate settings store or competing palette framework.

Use Wintage theme conventions.

Verify:

- 1120×690.
- 1280×720.
- 1920×1080.
- DPI 100/125/150%, where available.
- Focus loss during gestures.
- Resize during active operations.
- Dock restoration after restart.
- Multiple monitors where available.

Use synthetic witnesses where valid.

Mark unavailable physical desktop scenarios NOT_RUN.

A documentation-only status map is not sufficient for an implementation ticket.

## WAVE F — NODE STUDIO AND LAYERS

Continue existing procedural authoring architecture.

Audit and repair consistency across supported layer types.

Cover:

- Selection.
- Visibility.
- Solo.
- Grouping.
- Opacity.
- Masks.
- Reordering.
- Preview.
- Bake.
- Undo/Redo.
- Save/reopen.
- Merge.
- Recovery.

Improve graph discoverability, diagnostics and typed connection feedback.

Keep editor-only shader previews separate from native-exportable functionality.

Do not claim unsupported native shader capabilities.

Preserve deterministic terrain composition.

## WAVE G — ISOLATED RECOVERY STORE DEVELOPMENT

Separate T-120's live migration authority from disposable engineering work.

Do not modify, migrate or delete real user recovery data.

Implement and verify an isolated content-addressed baseline-store prototype.

Use disposable fixtures for:

- Interrupted migration.
- Concurrent writers.
- Missing dependencies.
- Corrupt dependencies.
- Shared immutable baselines.
- Dependency-aware garbage collection.
- Manual retention.
- Merge followed by autosave and recovery.
- Recovery after source deletion.
- Rollback.
- Disk exhaustion.

Never report COMPLETE when required dependencies are absent.

Measure disk savings and recovery time against equivalent fixtures.

Do not perform destructive live migration.

An operator gate for live data must not prevent disposable-fixture engineering.

## WAVE H — RUST FIRST

Use the established Rust First policy.

Consult the centrally maintained rust-anything dependency where available and applicable.

Do not rewrite the editor.

Potential incremental migration candidates:

- Binary decode and serialization.
- Terrain comparison.
- Chunk hashing.
- Semantic Merge primitives.
- Asset indexing.

Only migrate measured computational hotspots.

For every migration require:

- Existing behavior parity.
- Malformed-input parity.
- Native floating-point precision.
- Deterministic output.
- Memory benchmarks.
- Wall-time benchmarks.
- Packaging verification.
- Existing implementation fallback.
- Clear rollback route.

Do not migrate merely to increase the percentage of Rust code.

If no suitable hotspot exists, retain the current implementation and record the actual profiling evidence.

## WAVE I — SAIPEN AUTONOMY AND DOCUMENTATION

Inspect residual scope in:

T-90, T-94, T-109, T-120, T-121, T-125, T-128, T-131.

Keep genuine operator-only decisions separately parked.

Create independent child tickets for remaining safe, actionable engineering work.

Do not forge historical provenance.

LOG-002.md is already known missing historical data.

Do not repeatedly reopen the same investigation.

Do not reconstruct nonexistent events.

Reconcile stale SAIPEN Home documentation against the actual installed runtime and current project state.

Do not perform global runtime rebinding without authority.

Keep independent:

- Operational state.
- Historical completeness.
- Protocol conformance.
- Product audit completeness.
- Synthetic verification.
- GPU verification.
- Native verification.
- Remote publication.

## WAVE J — RECURSIVE FINAL AUDIT

Perform independent review waves:

1. Audit implementation, workflows, performance and evidence integrity.
2. Reproduce findings and consolidate repair tickets.
3. Implement repairs.
4. Rerun affected witnesses.
5. Independently review.
6. Repeat while confirmed actionable findings remain.

Do not close parent implementation objectives using documentation-only dispositions.

Final boundary:

- Clean implementation tree.
- Correct actual HEAD.
- Verified certified revision.
- Valid release pointer.
- Manifest SHA-256 agreement.
- Working checkpoint generator.
- Accurate verification modes.
- Canonical strict RELEASE with GPU.
- Separate honest headless verification.
- Zero unexpected FAIL.
- Zero unexpected TIMEOUT.
- Zero unexpected BLOCKED.
- Zero unexpected SCRIPT ERROR.
- Correctly reason-coded native opt-in skips.
- Actual screenshot evidence for GPU claims.
- Updated capability matrices.
- Updated NS16 ledger.
- Current AUDAPACK project evidence contract.
- Compact durable acceptance reports.
- Safe scratch cleanup.
- Honest remote publication status.

Preferred canonical release invocation:

`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Include required local environment arguments.

If the canonical mode contract changes, synchronize all related acceptance definitions and document the reason.

Do not publish remotely without the applicable authorization.

## FINAL REPORT

Report:

1. Confirmed and repaired defects.
2. Actual product improvements.
3. Current source revision and certified implementation revision.
4. Artifact identity and hashes.
5. Requested and effective graphics modes.
6. Exact acceptance results.
7. Actual performance measurements before and after.
8. Remaining performance bottlenecks.
9. Newly verified native writers.
10. Native class coverage.
11. Rust migration results, if attempted.
12. Recovery fixture results.
13. Physical desktop verification status.
14. Remaining genuine operator decisions.
15. Publication status.
16. Every independently actionable residual ticket.

Use honest statuses:

VERIFIED
IMPLEMENTED
PARTIAL
NOT_RUN
DEFERRED
BLOCKED_OPERATOR

Do not confuse terminal administrative disposition with completed engineering.

QUALITY > TIME.

CONTINUE AUTONOMOUSLY.
