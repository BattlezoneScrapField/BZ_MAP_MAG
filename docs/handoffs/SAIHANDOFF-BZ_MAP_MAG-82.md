# SAIHANDOFF-BZ_MAP_MAG-82
## NIGHT SHIFT 17 — CERTIFICATION INTEGRITY, PRODUCT MATURITY AND PERFORMANCE

DATE: 2026-12-13
MODE: 2 — AUTONOMOUS RECURSIVE ENGINEERING
PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SOURCE ARCHIVE: _BZ_MAP_MAG_13.12.26-T09-15-44.zip

## 0. EXECUTION DIRECTIVE

QUALITY > TIME.

Do not treat this handoff as a request for another report. Implement, measure, test, independently review, repair and converge.

Continue autonomously through all actionable waves. Recursively discover defects and create follow-up tickets. Do not stop because the initially enumerated tickets are exhausted.

Use parallel workers for independent engineering and independent reviewers where ownership, memory, CPU, fixture isolation and shared-resource constraints permit.

Delegate bulk analysis, inventories, documentation reconciliation, translation, repetitive test preparation and other low-risk work to available economical subagents. Keep architectural decisions and final verification under the primary engineering agent.

Do not terminate unrelated processes, modify original game assets, publish remotely, launch BZCC without existing explicit authorization, or migrate/delete live recovery material without the required authority.

Operator-only decisions must not suppress independent engineering work.

Preserve compatibility, deterministic behavior, recovery safety and the existing Wintage design language.

## 1. CURRENT BASELINE

Archive HEAD: 7d4f689.
Archive git state: clean.

Latest recorded certified implementation:

c08c87ddd523899d0fef380ba70634d2e3292a9a

Certified artifact:

c08c87d-b0c214f593b2-clean-7fee66db83f0

Canonical recorded acceptance:

Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000

PASS=34
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

Native verification: NOT_REQUESTED.
Remote publication: PENDING.

The current machine-readable checkpoint declares three implementation files changed after certification:

- app/tests/env_and_mission.gd
- tools/RecoveryStore.ps1
- tools/Test-RecoveryStore.ps1

Recompute the actual delta from live git. Do not assume the archive is still HEAD at intake.

Current certified artifact evidence is historical evidence for that exact subject, not a certificate for every later revision.

## 2. WAVE A — P0 CERTIFICATION GENERATOR REPAIR

A1. Reopen the residual obligations of T-217, T-218 and T-216.

External archive audit identified a confirmed false-green condition.

The machine certificate identifies c08c87d, but the human-readable checkpoint still identifies e031245 as the latest source, certified revision and current certificate.

The generator's livePattern and certPattern both produce zero matches against the actual checkpoint shipped in the archive.

The live section begins with a Branch prefix before Latest source revision.

The current certificate heading includes a descriptive suffix after the revision.

The generator silently skips both replacements and reports PASS.

Reproduce this defect before changing implementation.

A2. Replace fragile prose matching with explicit generated-section boundaries or an equivalent deterministic structured rendering approach.

Requirements:

- Exactly one generated current-state section.
- Exactly one generated current-certificate section.
- Exactly one machine-readable certificate.
- Missing, malformed or duplicate boundaries must fail closed.
- Preserve all historical evidence outside generated sections.
- Generate HEAD, certified revision, artifact identity, actual invocation, native status and uncertified delta from authoritative structured inputs.
- Do not hardcode previous certificate facts.
- Avoid incorrect PowerShell backtick escaping of interpolated variables.
- Support Windows PowerShell 5.1 and PowerShell 7.
- Explicit UTF-8 encoding.
- Repeated regeneration must be byte-stable when inputs are unchanged.

A3. Correct publication atomicity.

The present generator writes a temporary file and uses File.Copy with overwrite. This does not establish atomic replacement.

Implement a verified same-volume atomic replacement strategy appropriate for Windows. Preserve the previous complete destination on failure.

Test interruption, sharing violations, concurrent generation, malformed inputs, existing destination and cleanup ownership.

No unrelated temporary-file deletion.

## 3. WAVE B — RELEASE IDENTITY VALIDATION

Eliminate document-wide substring assertions as evidence of current-state correctness.

Parse and validate the designated current-state section separately from historical prose and the machine-readable certificate.

Bind exact values for:

- Current git HEAD.
- Certified implementation revision.
- Certified artifact.
- Source digest.
- Artifact digest.
- PCK and EXE hashes.
- Helper digest.
- Manifest SHA-256.
- Certificate run identity.
- Master log digest.
- Actual acceptance invocation.
- Requested and effective graphics mode.
- Native verification status.
- PASS, FAIL, TIMEOUT, BLOCKED and SKIPPED counts.
- Exact uncertified implementation delta.

Require agreement between release pointer, artifact manifest, structured acceptance summary, machine-readable checkpoint and rendered current-state section.

Review whether the existing app/ and tools/ delta scope covers every build-affecting input. Extend the scope where evidence establishes omitted inputs.

Distinguish:

CERTIFICATE_IDENTITY_VALID
CURRENT_HEAD_CERTIFIED
SYNTHETIC_VERIFIED
GPU_VERIFIED
NATIVE_VERIFIED
NATIVE_NOT_RUN
PUBLICATION_PENDING
AUDIT_INCOMPLETE

A valid historical certificate must not imply that current HEAD is certified.

Mandatory RED fixtures:

1. Current machine certificate with stale human-readable revision.
2. Current revision mentioned only in historical prose.
3. Current timeout mentioned only in historical prose.
4. Missing generated boundaries.
5. Duplicate generated boundaries.
6. Mixed run IDs and master log hashes.
7. Correct artifact with incorrect current HEAD.
8. Nonempty actual delta with empty declared delta.
9. Valid declared delta but incorrect current-head certification status.
10. Dirty implementation tree.
11. Untracked implementation files.
12. Deleted, moved and renamed implementation files.
13. Missing git or failed git command.
14. Mismatched acceptance summary.
15. Corrupted manifest bytes.
16. Literal unexpanded PowerShell variables in generated prose.
17. Interrupted generation.

Validate the actual NS16 checkpoint as a regression fixture, not merely an artificially simplified document.

A successful validator must not pass the known archived contradiction.

## 4. WAVE C — ACCEPTANCE EVIDENCE TRUTH

Repair graphics statistics and screenshot aggregation.

Separate:

- GPU requested.
- GPU effective.
- GPU-capable scheduled stages.
- GPU stages actually executed.
- GPU stages successfully completed.
- GPU stages skipped.
- Headless stages actually executed.
- Screenshot scenarios.
- PNG captures saved.
- Captures skipped with reasons.

The NS16 summary lists ten GPU-backed entries, including two skipped native stages. Eight synthetic GPU-backed stages actually passed.

The summary also contains a global screenshotsPerformed=0 while interactionAudit reports 19 saved PNGs.

Establish unambiguous schema semantics and enforce reconciliation.

A skipped GPU-capable stage is not GPU execution evidence.

Retain compact durable evidence for the final certificate:

- Stage names, statuses and durations.
- Actual execution modes.
- Exit codes and terminal predicates.
- Screenshot manifest and hashes.
- Host and toolchain identity.
- Artifact identity.
- Native skip reasons.
- Master log hash.

Where practical, retain compact normalized witness excerpts rather than entire scratch trees.

Extend the AUDAPACK evidence contract to validate these relationships, not merely file presence.

## 5. WAVE D — PERFORMANCE ENGINEERING

NS16 measured baseline:

FAST early summed stage duration: 1151.3 seconds.
FAST final summed stage duration: 1020.8 seconds.
RELEASE final summed duration: 1599.6 seconds.

The observed FAST improvement is approximately 11.3%, but host-load variance prevents causal attribution without controlled A/B evidence.

Largest FAST costs:

playtest-assets: 211.8 s
merge-ui: 190.8 s
semantic-merge: 142.2 s
draft-safety: 132.5 s
object-merge: 73.5 s
decoder-fuzz: 57.8 s
t81-open-cancel: 57.0 s
autosave-store: 53.8 s

D1. Implement deeper profiling of:

- MapDocument.
- Semantic Merge.
- Mod Registry.
- Asset Index.
- Terrain rendering and composition.
- Top View.
- Playtest staging.
- Decoder fuzz.
- Recovery validation.
- Startup and map opening.

Measure wall time, process-tree CPU, main-thread stalls, allocations where supported, peak memory, copied bytes, disk traffic, child-process startup and host load.

PowerShell wrapper CPU must not be presented as complete process-tree CPU.

Separate cold and warm runs.

D2. Complete classification of MapDocument and Semantic Merge duplicate() call sites.

Refresh actual counts before analysis.

Prioritize full-array copying, high-frequency preview paths, repeated composition, undo amplification and unnecessary copies of immutable structures.

Preserve aliasing safety, deterministic arithmetic, undo/redo behavior, cancellation, recovery and binary export parity.

No speculative COW conversion without measured benefit.

D3. Optimize acceptance infrastructure without deleting witnesses.

Investigate:

- Reusable immutable fixtures.
- Content-addressed staging.
- Cached deterministic fixture generation.
- Safe engine-service reuse.
- Independent headless workers.
- Process ownership.
- Adaptive resource admission.
- Isolation of shared game slots.
- Incremental validation.
- Duplicate computation elimination.

Parallel execution must preserve deterministic evidence and must not introduce shared-fixture races.

D4. Reconcile T-128.

The historical approximately 216-second Playtest Assets floor is not the duration of the entire FAST suite.

Do not conflate stage duration, suite wall time and summed duration.

The 180-second target remains an engineering objective, not permission to weaken coverage.

Keep pursuing architectural redesign and verified optimization while the operator-only witness-reduction decision remains parked.

## 6. WAVE E — NATIVE AUTHORING EXPANSION

Preserve existing native writers.

Current documented coverage:

10 of 68 class labels.
16 verified ODF stems.

E1. Factory.

Continue from the NS16 genuine Stock plgr.bzn record.

Investigate:

- Factory record structure.
- Companion Drop Off sequence reference.
- ipdrop lifecycle.
- Ownership relationships.
- Sequence allocation.
- Placement and deletion semantics.
- Reference remapping during duplication and merge.
- Undo/redo consistency.
- Export and reimport.
- Version-specific admission.

Search only authorized reference corpora.

Do not infer universal class support from a single genuine record.

A compound Factory plus Drop Off writer may be admitted only when all required reference, reconstruction and lifecycle evidence exists.

If evidence remains insufficient, retain read-only or explicitly restricted support.

E2. Wingman and craft families.

Continue genuine-record discovery.

The five VSR conversion stems are not proof of a native Craft writer.

No serializer based solely on ODF class labels.

E3. ObjectSpawn and WpnPower.

Retain truthful unsupported or read-only states until genuine binary records establish semantics.

E4. Environment.

Preserve the eight verified writable SKY fields.

Investigate uninterpreted weather, layered fog, lightning and water-environment chunks using genuine-record differential analysis.

Do not confuse SKY water environment with terrain/WAT water authoring.

E5. Every admitted writer requires:

- Byte-level reconstruction.
- Exact record boundaries.
- Version admission.
- Reference integrity.
- Create/edit/duplicate/delete.
- Undo/redo.
- Save/reopen.
- Merge and recovery where applicable.
- Export/reimport.
- Unrelated-byte preservation.
- Object Browser and Attributes integration.
- Updated capability matrix.

Native runtime status must remain NOT_RUN until a genuine authorized BZCC witness succeeds.

## 7. WAVE F — PRODUCT MATURITY AND BEGINNER EXPERIENCE

Continue unfinished NS16 Wave E.

The first-run Open/New/Recover panel is useful but does not complete onboarding.

Build a coherent beginner workflow:

Create or open a map.
Sculpt terrain.
Paint textures.
Place objects.
Edit attributes.
Create paths.
Configure environment and water.
Manage layers.
Undo and redo.
Recover interrupted work.
Export and prepare playtest.

Prefer progressive disclosure over modal clutter.

Preserve expert workflows, existing shortcuts, one command registry, one workspace state authority and Wintage design.

Validate:

1120×690
1280×720
1920×1080

Include available DPI configurations, resizing, docking, focus loss, restart and workspace restoration.

Distinguish synthetic GUI witnesses from real desktop interaction.

Unavailable physical scenarios must remain NOT_RUN.

## 8. WAVE G — NODE STUDIO AND LAYERS

Continue unfinished NS16 Wave F.

Audit every supported layer type against:

Selection, visibility, solo, grouping, opacity, masks, reorder, preview, bake, undo, redo, save, reopen, merge and recovery.

Preserve deterministic composition.

Improve node-graph discoverability, typed connections, parameter inspection, invalid-connection feedback and diagnostics.

Editor-only shader effects must be visibly distinguished from native Battlezone export capabilities.

Do not advertise unsupported native rendering features.

Use existing state and command authorities rather than introducing competing subsystems.

## 9. WAVE H — RECOVERY STORE

Preserve NS16 isolated prototype behavior.

Inspect changes in RecoveryStore.ps1 and Test-RecoveryStore.ps1 that occurred after the latest certificate.

Run the complete isolated recovery matrix on the final implementation.

Cover:

- Interrupted migration.
- Concurrent writers.
- Missing and corrupted dependencies.
- Shared immutable baselines.
- Dependency-aware garbage collection.
- Manual retention.
- Merge to autosave to recovery.
- Recovery after source deletion.
- Rollback.
- Disk exhaustion.
- Crash during publication.

Test destructive garbage collection only against disposable fixtures.

Measure logical storage size, unique physical size and recovery latency.

Live recovery migration and live destructive garbage collection remain separately authorized operations.

No recovery may be reported COMPLETE when dependencies are absent.

## 10. WAVE I — RUST FIRST

Consult the centrally maintained rust-anything dependency where appropriate.

Prefer Rust for suitable new isolated computational components and proven migration candidates.

Do not rewrite the editor for language statistics.

Candidate kernels:

- Binary decoding and serialization.
- Terrain comparison.
- Chunk hashing.
- Sparse merge primitives.
- Asset indexing.

Require before admission:

- Measured hotspot.
- Comparable benchmark.
- Behavioral parity.
- Floating-point precision.
- Determinism.
- Binary compatibility.
- Packaging verification.
- Fallback.
- Rollback.

Account for FFI and deployment costs.

If no suitable hotspot is demonstrated, retain GDScript and document the measurement-based decision.

## 11. WAVE J — SAIPEN AUTONOMY AND CLOSURE TRUTH

Do not close incomplete obligations merely because a shift has ended.

Audit NS16 ledger rows marked PARTIAL, OPEN or NOT_RUN against BOARD.md.

A completed research ticket may close, but unresolved implementation requirements must remain explicitly tracked through actionable successor tickets.

Reopen incorrect closure where necessary.

Preserve independent operator-only blockers:

T-90: historical provenance authority.
T-94: native launch and restart witness.
T-109/T-125: unavailable reference evidence where genuinely required.
T-120: live recovery migration and retention authority.
T-128: authorization to weaken mandatory witnesses is not granted.

Reconcile umbrella tickets T-121 and T-131 with their remaining obligations.

Do not reconstruct LOG-002.

Do not fabricate provenance.

Accepted historical loss must not prevent unrelated engineering.

Inspect the pending improve reconciliation plan from STATE.md and integrate actionable findings without creating duplicate work.

## 12. WAVE K — RECURSIVE INDEPENDENT AUDIT

Perform repeated review cycles:

IMPLEMENT
MEASURE
TEST
AUDIT
DISCOVER
REOPEN
REPAIR
REVERIFY

Review implementation independently from the agent that wrote it wherever available.

Audit the validators themselves.

Specifically search for:

False-green predicates.
Vacuous assertions.
Historical evidence mistaken for current evidence.
Skipped checks counted as successful execution.
Stale pointers.
Uncertified implementation changes.
Aliasing.
Data loss.
Resource leaks.
Orphaned child processes.
Concurrency races.
Unbounded caches.
Main-thread blocking.
Misleading compatibility claims.

Do not merely repeat identical scans after convergence. Expand into meaningful unverified behavior and regression surfaces.

Continue until all actionable defects discovered within the current wave have verified dispositions.

## 13. FINAL ACCEPTANCE BOUNDARY

Before declaring completion:

1. Finish implementation and independent review.
2. Commit all implementation changes.
3. Confirm clean implementation state.
4. Build the final exact subject with RequireClean.
5. Execute canonical RELEASE with GPU.
6. Keep the 480000 ms canonical target unless a measured stage-specific exception is justified.
7. Execute the independent truthful headless route.
8. Validate release identity and checkpoint generation.
9. Verify acceptance summary reconciliation.
10. Verify the actual rendered current-state section.
11. Verify no unexpected failures, timeouts, blocked stages or SCRIPT ERROR.
12. Validate recovery safety.
13. Confirm no unrelated processes were stopped.
14. Reconcile BOARD, ledger and evidence.
15. Update AUDAPACK contract and current-wave documentation.

Run:

Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000

Run the appropriate FAST/headless route separately.

After final certification, do not modify implementation or build-affecting files without rebuilding and recertifying.

Documentation-only updates are permissible when their classification is mechanically established.

Never confuse local artifact publication with remote publication.

Final status must independently report:

CURRENT_HEAD_CERTIFIED
SYNTHETIC_VERIFIED
GPU_VERIFIED
NATIVE_NOT_RUN or NATIVE_VERIFIED
PUBLICATION_PENDING or actual authorized publication
PROJECT_EVIDENCE_COMPLETE or explicit missing evidence
SAIPEN_HISTORY_PARTIAL_ACCEPTED

## 14. FINAL DELIVERABLE

Create:

docs/NIGHT_SHIFT_17_LEDGER.md

Update acceptance-summary.json, EVIDENCE.md, current checkpoint, compatibility matrices, performance evidence and relevant oracle registry.

Preserve this full handoff verbatim with its SHA-256 sidecar.

Report actual implementation changes, before/after measurements, new regression tests, exact certified revision, artifact identity, unresolved limitations and next actionable work.

No arbitrary ticket-count ceiling.

No premature DONE.

No invented evidence.

QUALITY OVER TIME.

END OF HANDOFF.