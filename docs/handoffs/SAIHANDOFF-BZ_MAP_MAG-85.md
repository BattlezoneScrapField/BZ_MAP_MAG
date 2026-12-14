# SAIHANDOFF-BZ_MAP_MAG-85
## NIGHT SHIFT 20 — MODE 2
### RELEASE CONVERGENCE, PERFORMANCE AND EDITOR MATURITY

PROJECT: BZ_MAP_MAG  
VERSION: 0.0.1  
SNAPSHOT: _BZ_MAP_MAG_14.12.26-T14-21-02.zip  
POLICY: QUALITY > TIME  
EXECUTION: AUTONOMOUS RECURSIVE CONVERGENCE  
CURRENT VERDICT: CURRENT_FAIL / CURRENT_ARTIFACT_UNCERTIFIED

## 0. Authoritative instructions

Continue autonomously from the current live repository.

Do not restart the project, discard previous implementation, rewrite working subsystems indiscriminately, or repeat already exhausted research.

First converge T-260, then execute the remaining independent workstreams.

Use multiple independent workers where dependencies and resource availability permit.

Use the centrally configured DeepSeek worker for high-volume mechanical work, source inventory, translations, test inventory, documentation reconciliation and independent reviews.

The primary orchestrator retains responsibility for architecture, correctness, integration and final verification.

No arbitrary fixed ticket or worker-count limit.

Resource admission must be based on actual CPU, memory, GPU, disk pressure and ownership constraints.

Do not stop the entire project because an independently parked ticket requires external authority.

Preserve all existing user-requested features, Wintage Golden Default styling, compatibility boundaries and verification witnesses.

## 1. Independently established archive facts

Archive CRC verification: PASS.

Archive members: 1262.

AUDAPACK source inventory: 1260 included files, zero failed files, zero exclusions within the admitted inventory.

AUDAPACK Git HEAD:

`0e7083760a10d2424cea7ed980440db90262d0bf`

Archived current release pointer:

`0e70837-3164b5810d82-clean-8762a21ba6e7`

Current sourceDigest:

`3164b5810d82df1eb90cafdb646053cad4be3e682e49d0273bb54ed0e6273e3d`

The external auditor independently reconstructed Source Digest V2 from 159 archived application files and obtained exactly this digest.

Current artifactDigest:

`8762a21ba6e712d6c4d9861e8b9feef46e0a65435698d14b321c18f252b062d3`

Current PCK:

`396de2300419868107414d328b266c9a8a2798694fab9598414dc238147fe78d`

Root manifest SHA-256:

`512961f51a487ff78de9e0ac307b72997fe6d395ca8db777647687cb4c8ab978`

The independently calculated manifest SHA-256 matches the current release pointer.

All seven available PowerShell helper files match their recorded SHA-256 values.

The compiled mesh-preview.exe, application EXE and PCK are not included in the audit archive and were not independently verified.

Previous certified revision:

`412a4bd05bc1725efcae1b8a9a508c6797a33552`

Previous certified artifact:

`412a4bd-9d0ad668311c-clean-698caf6ecb32`

Previous certified sourceDigest:

`9d0ad668311ca27fabea440709f56460be3c9dc1feab5b68cac73fa54fa829cd`

The current source digest differs from the certified source digest.

The current PCK differs from the certified PCK.

The current artifact differs from the certified artifact.

The prior RELEASE certificate must not be transferred to the current artifact.

## 2. WAVE A — P0: recover the failed T-260 verification

Finding F85-02.

Current archived SAIPEN state:

- Task: T-260
- Phase: VERIFY
- Execution intent: converge
- Convergence target: done
- Last event: E-3228

Latest mandatory suite receipt:

`.saipen/evidence/suite/cf60ece0538d32ac-20261214T115950087224Z.json`

Receipt SHA-256 independently verified:

`1f8dcf0e8836da9965d255b9659459a7bb67d430240544b4ae47e9f4eefd19bd`

Declared suite:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000
```

Result:

```text
VERDICT=NOT_READY
EXIT=1
PASS=33
FAIL=1
TIMEOUT=0
BLOCKED=0
SKIPPED=5
duration_s=2235.6
```

Original run:

`V:/_TEMP_/bzmag-accept-64361b33f42c4bdb92de89f5aab22784/`

Master log SHA-256:

`42126FBD47B871BEE117BC05F50CCC241CE6D07675317B903DE09BF75E7E6C56`

Required:

1. Recover the complete original acceptance-report.json, master log and failed-stage logs.
2. Identify the exact failed stage.
3. Establish the exact failed subject identity.
4. Distinguish product failure, harness failure, environment failure and stale-artifact failure.
5. Produce a minimal RED reproduction.
6. Implement the smallest correct repair.
7. Demonstrate GREEN against the same reproduction.
8. Execute the complete declared SAIPEN suite against the intended implementation subject.
9. Record the new suite receipt through the authoritative SAIPEN route.

The external archive exposes only the stdout tail, which does not identify the failed stage.

Do not guess its identity.

Do not mark T-260 DONE using the older NS19 RELEASE result.

If original full evidence has already been legitimately pruned, record the missing evidence and reproduce the failure without inventing historical details.

## 3. WAVE B — P0: current artifact certification

Finding F85-01.

Inspect:

- BZ_MAP_MAG.release.json
- BZ_MAP_MAG.manifest.json
- docs/acceptance-summary.json
- docs/ROADMAP_BZMAG_CHECKPOINT.md
- tools/Test-ReleaseIdentity.ps1
- tools/Update-ReleaseCheckpoint.ps1
- tools/Build-Desktop.ps1
- tools/Publication.ps1

Determine the actual implementation delta from 412a4bd to 0e70837 using live Git history.

The external auditor verified the digest difference but cannot establish the exact commit-level delta from the compact archive alone.

Do not assume metadata-only equivalence.

Preserve the previous valid certificate as immutable historical evidence.

Distinguish these facts:

- CURRENT_HEAD
- CURRENT_LOCAL_ARTIFACT
- LAST_CERTIFIED_IMPLEMENTATION
- LAST_CERTIFIED_ARTIFACT
- CERTIFICATE_IDENTITY_VALID
- EXACT_HEAD_CERTIFIED
- IMPLEMENTATION_EQUIVALENT
- CURRENT_ARTIFACT_CERTIFIED
- PUBLICATION_PENDING
- NATIVE_NOT_RUN

If the current pointer deliberately represents an uncertified candidate, expose that status explicitly and do not conflate it with a certified release pointer.

Evaluate whether candidate publication and certified release promotion require separate transactional records.

No parallel authority or ambiguous launcher behavior is permitted.

A failed or interrupted build/certification must never silently replace the last known certified launch target.

Preserve the prior usable artifact until replacement promotion is proven safe.

Mandatory final certificate:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000
```

Run the existing release-identity validator against the final tree and the final exact artifact.

Verify:

- Source revision.
- Source digest.
- Artifact digest.
- PCK and EXE hashes.
- Helper hashes.
- Manifest bytes.
- Run identity.
- Master log hash.
- Required stage inventory.
- Actual graphics mode.
- Native verification status.
- Committed and uncommitted implementation delta.

Require all existing mandatory stages to pass.

Do not weaken the gate, transfer certificates, edit historical receipts or fabricate current verification.

## 4. WAVE C — evidence integrity and AUDAPACK contract

Findings F85-03, F85-04, F85-05 and F85-10.

The archived roadmap still names 412a4bd as current implementation and describes no uncertified implementation delta.

The archived current release pointer names 0e70837 and the independently reconstructed application digest differs.

Reconcile all current-state fields after valid certification.

Do not replace evidence-backed historical records.

The checkpoint introduction still references NS18 as the current wave.

The .audapack/audit.json execution-ledgers contract requires NS18 and earlier ledgers but does not require the NS19 ledger.

Implement robust current-wave evidence admission.

Required regression:

- Historical ledgers present.
- Current mandatory ledger absent.
- Contract must refuse evidence completeness.

Evaluate a versioned current-wave registry or equivalent single-authority mechanism rather than manually accumulating stale hardcoded current-wave declarations.

The archive contains 81 app/tests GDScript files and 28 tools/Test-* PowerShell scripts.

AUDAPACK reports zero test-oracle files in its generic classifier.

Ensure custom project oracle classification reports the actual project inventory, or distinguishes generic classification from explicitly declared project oracles without ambiguity.

Evaluate the BZNTools nested Git component.

The archive records it as excluded because it has a different Git origin.

Determine whether it participates in current product build, native conversion or verification.

If required, record its pinned revision, provenance, dependency contract and reproducibility.

Do not vendor unrelated repositories merely to inflate archive completeness.

Provide a separate AUDAPACK maintenance handoff for producer-owned defects.

### Suite receipt improvements

Ensure failed-stage names and reasons survive compact packaging.

Prefer a bounded structured failure inventory over relying exclusively on stdout_tail.

At minimum preserve:

- Stage name.
- Stage status.
- Exit code.
- Timeout status.
- Failure classification.
- Stage log SHA-256.
- Report SHA-256.
- Relevant bounded diagnostic excerpt.
- Artifact and implementation subject.
- Evidence availability status.

Retain sufficient information to diagnose failed mandatory verification without access to an arbitrary local temporary directory.

Do not require every massive raw log to be included in every archive.

## 5. WAVE D — process lifecycle and timeout hardening

Finding F85-06: candidate defect, requires reproduction.

Inspect tools/Test-Acceptance.ps1, especially Invoke-PsScriptStage around lines 376–438.

The runner:

- Starts asynchronous stdout and stderr collection.
- Applies a process timeout.
- Attempts to terminate the owned wrapper.
- Attempts limited owned-run cleanup.
- Subsequently calls GetAwaiter().GetResult() on both output tasks.

Potential issue:

A surviving descendant may retain inherited output pipe handles after the wrapper exits. Waiting for the output tasks may then outlive the intended stage timeout.

Construct isolated controlled fixtures for:

- Wrapper exits while descendant retains stdout.
- Wrapper exits while descendant retains stderr.
- Wrapper timeout with a live nested child.
- Child output flooding.
- Cleanup refusal due to foreign ownership.
- PID reuse and stale ownership record.
- Short-lived child processes between sampling intervals.

Require bounded process and output-drain deadlines.

Do not terminate unrelated processes.

Preserve existing ownership protection.

Do not classify truncated or incomplete output as a successful stage.

Maintain separate wrapper CPU, sampled process-tree CPU and memory measurements.

Evaluate whether short-lived descendants can be missed by the current sampling cadence.

Do not claim exact process-tree accounting until measurement error and process lifetime coverage are established.

## 6. WAVE E — performance engineering

Finding F85-07.

NS19 recorded PASS-stage duration sum: 1828.8 seconds.

Largest stages:

- Playtest Assets: 312.13 s.
- Semantic Merge: 279.05 s.
- Merge UI: 272.67 s.
- Draft Safety: 132.39 s.
- Workspace Dock: 84.35 s.
- Terrain Workflow: 78.58 s.

The top three account for approximately 47.2 percent of the summed PASS-stage duration.

Prioritize those three workstreams.

### E1 — Playtest Assets

Profile:

- Repeated engine startup.
- Validator request publication.
- Registry reconstruction.
- Asset indexing.
- Fixture generation.
- Content hashing.
- Duplicate staging.
- Cache misses.
- IPC latency.
- Retention sweeps.
- Directory traversal.
- Disk amplification.

Retain saturation, deadline, timeout, lifecycle and production-entrypoint witnesses.

Do not optimize by deleting adversarial tests.

### E2 — Semantic Merge

Profile:

- MapDocument copies.
- Packed array duplication.
- Snapshot construction.
- Sparse terrain changes.
- Layer composition.
- Object and path identity reconciliation.
- Serialization.
- Full-state digest computation.
- Undo/redo transaction cost.

Preserve deterministic merge behavior and alias isolation.

Evaluate incremental and copy-on-write approaches only with complete parity witnesses.

### E3 — Merge UI

Determine how much Merge UI repeats already constructed Semantic Merge fixtures.

Where safe, reuse immutable fixture inputs rather than mutable live document state.

Preserve independent interaction witnesses.

Measure:

- Actual UI responsiveness.
- Merge-plan construction.
- Preview computation.
- Main-thread work.
- First useful frame.
- Peak process-tree memory.

### E4 — controlled A/B

Run alternating before/after trials under equivalent conditions.

Record:

- Host load per trial.
- Fixture identity.
- Cold versus warm state.
- Per-stage wall time.
- Whole-suite wall time.
- Process-tree CPU.
- Peak memory.
- Disk activity.
- Median and dispersion.
- Full output digest.
- Failure-detection parity.

The previous A/B results established functional parity but did not prove a meaningful speed improvement.

Do not claim acceleration when the observed difference lies within variance.

### E5 — accelerated execution route

Explore independent stage execution with isolated mutable state and reusable immutable inputs.

Do not parallelize exclusive native game ownership.

Compare full witness inventories between canonical and accelerated routes.

No existing witness may disappear.

Maintain a serial reference route for reproducibility and diagnosis.

Resource-adaptive scheduling is preferred over arbitrary concurrency limits.

FAST <=180 seconds remains an objective, not permission to reduce verification.

## 7. WAVE F — correct T-128 completion semantics

Finding F85-09.

The board still characterizes approximately 216 seconds as the FAST floor.

NS19 documentation establishes that this figure belongs to the historical Playtest Assets stage, not the entire FAST suite.

Correct the ticket through an authoritative SAIPEN mutation.

Preserve the original historical measurements.

The selected engineering direction in this handoff is deeper optimization without witness reduction.

Continue implementation work that does not require additional operator authority.

Do not interpret the performance objective as a mandatory stop condition for unrelated feature development.

If the final 180-second target remains unachieved, state actual measured performance and residual constraints.

## 8. WAVE G — complete editor user journeys

Finding F85-08.

The NS19 beginner-journey witness proves document-level functionality.

It explicitly does not prove complete dialog-level or physical desktop interaction.

Expand real Godot editor interaction coverage.

Exercise:

1. Create a new project.
2. Choose Stock, VSR or VRV target.
3. Configure terrain dimensions and initial terrain.
4. Sculpt terrain.
5. Create color and shape layers.
6. Change layer order and visibility.
7. Build a procedural Node Studio composition.
8. Preview and bake.
9. Configure environment.
10. Browse compatible objects.
11. Place and transform supported objects.
12. Configure mission paths.
13. Save.
14. Close and reopen.
15. Validate.
16. Export native package.
17. Reimport and compare.
18. Exercise undo/redo.
19. Recover interrupted work.

Test actual control activation and input propagation where the harness permits.

Distinguish:

- MODEL_VERIFIED
- SYNTHETIC_GUI_VERIFIED
- GPU_RENDER_VERIFIED
- PHYSICAL_DESKTOP_VERIFIED
- NATIVE_ENGINE_VERIFIED

Do not claim physical interaction from synthetic method calls.

Inspect usability at 1120×690, 1280×720 and 1920×1080.

Pay particular attention to narrow Top View layouts, dock resizing, panel collapse, workspace presets, viewport maximization and restoration.

A technically visible viewport is not necessarily a usable viewport.

Maintain Wintage Golden Default styling.

## 9. WAVE H — map editing and Node Studio

Continue developing the actual map editor after release convergence.

Prioritize user-visible workflows rather than indefinite certification-only development.

Audit:

- Terrain brush responsiveness.
- Height and texture editing.
- Color and Shape Layers.
- Layer masks.
- Visibility, solo and groups.
- Opacity and ordering.
- Node graph editing.
- Typed connections.
- Cycle rejection.
- Live preview.
- Baking.
- Undo and redo.
- Cross-layer reconstruction.
- Save and recovery.
- Export boundaries.

Preserve deterministic evaluation.

Keep editor-only effects clearly separated from native BZCC-exportable functionality.

Baking a graph into a native-compatible layer must remain a coherent undoable transaction.

Avoid introducing competing document-state authorities.

## 10. WAVE I — native formats and compatibility

Continue evidence-backed native authoring for Stock, VSR and VRV.

Preserve independently recorded capability maturity:

- DISCOVERED
- DECODED
- RECONSTRUCTED
- READ_ONLY
- WRITER_IMPLEMENTED
- LIFECYCLE_VERIFIED
- BINARY_DIFF_VERIFIED
- ENGINE_LOAD_VERIFIED
- GAMEPLAY_VERIFIED

Do not rerun identical exhausted Factory searches without a newly available corpus or method.

Do not invent native record layouts for ObjectSpawn, WpnPower, Sound Point or unsupported compound objects.

Wingman synthetic verification must not become engine-load verification by implication.

Preserve the existing eight writable 1YKS SKY fields.

Preserve the other eleven SKY chunks byte-for-byte until genuine isolating evidence permits safe authoring.

Continue Water, Fog, Lighting, Weather and terrain-material development with explicitly documented native boundaries.

No SAVEGAME CORRUPT regressions are acceptable.

Native Battlezone launches remain explicitly opt-in.

When native execution is not authorized, preserve NOT_RUN and continue independent offline work.

## 11. WAVE J — recovery safety

Preserve active user recovery data.

Continue isolated verification of:

- Interrupted saves.
- Incomplete recovery generations.
- Atomic recovery manifests.
- Hash verification.
- Baseline dependency retention.
- Recovery after merge.
- Multiple document recovery isolation.
- Safe refusal diagnostics.
- Active-dependency-aware garbage collection.

Do not perform destructive live recovery migration.

T-120 remains independently parked pending its existing authority requirements.

Do not let this block unrelated recovery implementation or verification.

## 12. WAVE K — RUST FIRST

Consult the centrally maintained rust-anything dependency through the existing SAIPEN integration.

Rust remains preferred for justified new native computational components.

Potential targets:

- Sparse terrain merge.
- Large-array transformations.
- Binary decoding.
- Deterministic procedural computation.
- Asset indexing.
- Content hashing.

NS19 did not establish a justified migration candidate.

Do not force a Rust rewrite without measured benefit.

Require:

- Real measured hotspot.
- Integration design.
- Exact behavioral parity.
- Binary compatibility.
- Determinism.
- Float precision preservation.
- Measured bridge and serialization overhead.
- Windows deployment verification.
- Fallback.
- Rollback.

Where the GDScript/native bridge cost exceeds the computational gain, preserve the current implementation.

## 13. WAVE L — SAIPEN convergence and protocol honesty

Preserve accepted historical loss.

LOG-002.md remains missing.

Do not reconstruct or invent sealed historical events.

Keep SAIPEN_HISTORY_PARTIAL_ACCEPTED independent from product verification.

Preserve genuine conformance defects as separately tracked protocol issues.

Do not edit sealed history to manufacture a clean report.

T-260 must remain open until the actual required verification passes.

Audit central SAIPEN completion behavior for:

- Failed mandatory suite admission.
- Incorrect inherited certificate use.
- DONE while required work remains unresolved.
- Stale implementation subjects.
- False implementation equivalence.
- Independently parked operator tickets.
- Missing evidence and accepted historical loss.

Transfer protocol-owned defects to the central SAIPEN maintenance project.

Do not recreate the SAIPEN engine inside BZ_MAP_MAG.

## 14. Mandatory recursive independent reviews

### Review I — correctness

Review artifact identity, failed-suite repair, timeout behavior, transaction boundaries, compatibility and recovery safety.

### Review II — performance and concurrency

Review process lifetime, stage isolation, fixture reuse, cache validity, resource admission, profiling accuracy and measured acceleration.

### Review III — user experience and evidence

Review beginner workflow, GUI coverage, current-state claims, capability matrices, audit packaging and completion-truth mappings.

Every confirmed defect must be repaired or explicitly classified with evidence and a genuine residual constraint.

Repeat relevant verification after every repair.

Use dependency-aware targeted runs during development, followed by complete mandatory final gates.

Do not run the entire expensive RELEASE suite after every trivial documentation edit.

Do not omit final certification when implementation or the certified artifact changes.

## 15. Final acceptance criteria

Required:

- T-260 mandatory suite PASS against the correct subject.
- Complete current RELEASE PASS.
- Current artifact and certificate identity match.
- No unexplained source digest mismatch.
- No stale current-state claims.
- Current night-shift ledger included in the audit contract.
- Structured failure evidence survives archive packaging.
- Timeout candidate tested and dispositioned.
- No regression in existing verification inventory.
- Native limitations honestly preserved.
- No unauthorized game launch.
- No unauthorized recovery-data modification.
- No unrelated process termination.
- No fabricated historical evidence.
- No repository-root scratch files.
- Current local release and remote publication status separated.

Produce:

- docs/NIGHT_SHIFT_20_LEDGER.md
- Updated docs/EVIDENCE.md
- Updated docs/PERFORMANCE_METRICS.md
- Updated docs/acceptance-summary.json
- Updated docs/ROADMAP_BZMAG_CHECKPOINT.md
- Updated docs/ORACLE_REGISTRY.md
- Updated .audapack/audit.json
- Updated compatibility and layer capability matrices where relevant.
- F85-01 through F85-10 disposition matrix.
- Separate SAIPEN and AUDAPACK maintenance handoffs for centrally owned findings.

The final report must distinguish verified implementation, verified artifact, historical evidence, measured performance, unresolved constraints and publication state.

QUALITY > TIME.

CONVERGE AUTONOMOUSLY.

PRESERVE VERIFICATION.

NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-85.