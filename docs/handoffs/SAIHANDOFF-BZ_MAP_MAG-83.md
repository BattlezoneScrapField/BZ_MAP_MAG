# SAIHANDOFF-BZ_MAP_MAG-83

## NIGHT SHIFT 18 — CERTIFICATION CONVERGENCE, NATIVE EXPANSION AND ENGINEERING COMPLETENESS

DATE: 2026-12-13
PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
MODE: 2 — AUTONOMOUS RECURSIVE ENGINEERING
SOURCE: _BZ_MAP_MAG_13.12.26-T22-51-34.zip

## 0. EXECUTION DIRECTIVE

QUALITY > TIME.

Implement actual improvements. Do not substitute reports, inventories or explanations for executable engineering work.

Continue autonomously through all actionable waves.

Do not impose an arbitrary ticket count, artificial wave limit or premature DONE boundary.

Discover additional defects, open successor tickets, repair, independently review and reverify until meaningful engineering convergence.

Use economical subagents extensively for bulk analysis, classification, test preparation, translation, documentation reconciliation, fixture inventories and repetitive implementation work.

Where available, delegate routine tasks to the configured DeepSeek worker. The primary agent retains architectural decisions, independent review and final acceptance authority.

Parallelize independent work where isolation and resource admission permit. Do not confuse serial execution with safety: investigate proper isolation rather than permanently rejecting concurrency.

Preserve protected game assets, existing recovery data, native compatibility, deterministic behavior and Wintage design.

No unauthorized live BZCC launch, remote publication, destructive recovery migration, historical reconstruction or unrelated process termination.

Operator-only blockers must not suppress independent implementation.

## 1. INTAKE BASELINE

Archive HEAD:

2797a8849fee4a7ce9bdc881bbf91e0f4ab9772d

Archive git dirty: false.

Latest recorded certified subject:

4e98a3bbe2348ebda485a21fb5adfd5f936ba945

Artifact:

4e98a3b-cdd2dbc06466-clean-ee564d207e74

Canonical recorded invocation:

Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000

Recorded results:

PASS=35
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

GPU-capable stages: 10.
GPU-backed successful stages: 8.
GPU skipped native stages: 2.
Interaction audit PNGs: 19.
Run-root PNGs: 61.
Screenshot reconciliation: ok=true.

Run:

bzmag-accept-a665265347174f448e165585db2e5943

Master log SHA-256:

1AD1D4C2C4727081C1363FA4ED36B81B96C5DA021DE4A0593C4747AF55AD07D4

RELEASE summed PASS duration: 1041.0 seconds.

Independent FAST headless route:

PASS=19
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=18
VERDICT=PASS_PARTIAL

Summed PASS duration: 990.7 seconds.

The FAST route is not strict RELEASE evidence.

Native runtime: NOT_RUN.
Remote publication: PENDING.

The certified subject is historical relative to the archive HEAD.

Wingman authoring was implemented after the last certificate.

Do not inherit certification.

Recompute live baseline before implementation.

## 2. WAVE A — P0 VALIDATOR CONTROL FLOW

Inspect tools/Test-ReleaseIdentity.ps1.

External static audit found that the generated certificate section validation around lines 181–195 references $newestCert before its initialization later in the script.

The conditional block may therefore skip its intended assertions.

Reproduce this behavior with mutation fixtures before repair.

Move all authoritative input parsing before validation.

Recommended architecture:

1. Load and parse all inputs.
2. Validate schemas.
3. Derive structured authoritative facts.
4. Calculate repository and implementation identities.
5. Validate certificate relationships.
6. Validate rendered presentation.
7. Emit machine-readable and human-readable results.
8. Exit according to actual verdict.

Never depend on implicitly uninitialized variables.

Evaluate strict-mode compatibility under PowerShell 5.1 and PowerShell 7.

Use explicit initialization and typed validated inputs.

Mandatory mutation fixtures:

- Wrong timeout only inside generated certificate.
- Correct timeout only in historical prose.
- Wrong PASS only inside generated certificate.
- FAIL=1 instead of FAIL=0.
- TIMEOUT=1.
- BLOCKED=1.
- Wrong SKIPPED.
- Wrong verdict.
- Missing GPU flag.
- Wrong requested/effective GPU state.
- Incorrect native status.
- Empty generated section with valid boundaries.
- Correct values planted in unrelated lines inside the same section.
- Duplicated contradictory identity fields.
- Missing required machine certificate fields.
- Malformed schemas.

For each mutation prove:

Old validator behavior.
New validator rejects.
Restored control passes.
Relevant assertion actually executes.

Do not count unreachable assertions as test coverage.

## 3. WAVE B — SEPARATE CERTIFIED IMPLEMENTATION FROM LIVE GIT HEAD

Resolve the architectural self-reference.

A tracked checkpoint cannot reliably contain the exact hash of the commit that contains that same checkpoint.

Writing the HEAD hash and committing the document creates another HEAD.

Do not solve this by endless regeneration and documentation commits.

Establish independent identities:

- Certified source revision.
- Certified implementation digest.
- Certified build-input digest.
- Certified artifact identity.
- Current repository HEAD.
- Current implementation digest.
- Current build-input digest.
- Exact implementation delta.
- Worktree state.
- Metadata-only revision status.

Design a stable tracked historical certificate and a generated live-state snapshot or equivalent non-self-referential presentation.

The dynamic snapshot must not require its own commit to remain valid.

The project audit package must contain enough information to verify the live snapshot against the actual archived tree.

Distinguish at minimum:

CERTIFICATE_IDENTITY_VALID
EXACT_HEAD_CERTIFIED
IMPLEMENTATION_EQUIVALENT
CURRENT_IMPLEMENTATION_UNCERTIFIED
WORKTREE_DIRTY
LIVE_STATE_STALE
AUDIT_INCOMPLETE

A documentation-only commit may preserve implementation equivalence if mechanically demonstrated.

It must not be reported as an exact certified HEAD when the Git hashes differ.

Build-input identity must cover actual dependencies, not an arbitrary directory assumption.

Maintain conservative coverage of:

- Runtime sources.
- Tests and verification infrastructure.
- Export templates.
- Project configuration.
- Helper scripts.
- Required resources.
- Dependency identities.
- Build-affecting configuration.

Document exclusions with explicit rationale and tests.

Test committed, staged, unstaged, untracked, ignored build-affecting files, rename, delete, copy, newline normalization, quoted paths, Unicode paths and metadata-only commits.

Use unambiguous Git machine formats rather than fragile human-readable porcelain parsing.

Provide regression cases for the current archive's stale empty uncertifiedDelta.

## 4. WAVE C — COMPLETE RELEASE IDENTITY BINDING

Replace partial agreement with schema-backed exact validation.

Current acceptance-summary validation does not bind all mandatory fields.

Validate:

Schema.
Subject revision.
Git cleanliness.
Artifact identity.
Source digest.
Artifact digest.
PCK SHA-256.
EXE SHA-256.
Helpers digest.
Manifest SHA-256.
Run ID.
Master log SHA-256.
Invocation.
Level.
Stage timeout.
Requested graphics mode.
Effective graphics mode.
Native requested flag.
Native result.
Exit code.
Verdict.
Strict release readiness.
Artifact verification.
PASS.
FAIL.
TIMEOUT.
BLOCKED.
SKIPPED.

Validate each stage record:

Known unique stage name.
Expected status.
Actual execution mode.
Reason-coded skips.
Exit code.
Finite nonnegative duration.
Log identity.
Terminal witness predicate.
Screenshot accounting.

Recompute summary counts from actual stage records.

Do not trust duplicated aggregate fields.

Reconcile GPU partitions against actual execution records.

Reconcile interaction PNG counts against interaction witnesses.

Run-root PNG count is separate from interaction PNG count.

Require artifact.verified=true only when the corresponding artifact verification exists.

The GREEN fixture must implement the complete schema.

Missing mandatory fields must fail.

Add mutation coverage for every authoritative field.

The validator must detect contradictions within the same generated section, not merely search for a correct substring somewhere inside it.

Print actual derived statuses.

The current Assert-Identity($true, status message) does not print the message because successful assertions are silent.

Replace this with explicit structured result emission and meaningful operator output.

Separate historical certificate validity from current implementation release readiness.

## 5. WAVE D — CHECKPOINT AND PUBLICATION BOUNDARY

Inspect Update-ReleaseCheckpoint.ps1 and ROADMAP_BZMAG_CHECKPOINT.md.

Retain the successful NS17 improvements:

Explicit generated boundaries.
Duplicate/missing marker refusal.
Atomic File.Replace.
Owned temporary paths.
Flush before publication.
Byte-stable regeneration.

Extend correctness to the whole current-state presentation.

Remove stale current claims outside generated sections.

Current archive contains:

- Updated date referring to NS14.
- Current-wave reference pointing to NS15.
- Verification kinds still claiming e031245.
- Machine certificate with empty delta despite later Wingman implementation.

Move all volatile authoritative status into one controlled source.

Historical prose must be explicitly historical.

Do not hardcode nativeVerification.status=NOT_REQUESTED, syntheticReadiness=true or artifact.verified=true.

Derive all values from verified structured evidence.

Reject mismatched inputs before publication.

Test concurrent writers and stale writer ordering.

Atomic replacement does not by itself prevent an older writer from overwriting a newer snapshot.

Establish generation ownership, monotonic identity or compare-and-swap semantics as appropriate.

Ensure acceptance, certification and AUDAPACK observe a consistent boundary.

If implementation changes after certification:

- Immediately mark the current implementation uncertified.
- Record exact delta.
- Rebuild and recertify before terminal DONE.

Do not leave a stale current-state snapshot at packaging time.

## 6. WAVE E — VALIDATOR SERVICE REQUEST PUBLICATION

Inspect app/startup.gd validator-service loop.

The NS17 size-stability change is a useful mitigation but is not a deterministic publication protocol.

Two identical size probes do not prove completion.

A nonempty malformed partial JSON can still receive a permanent Malformed response.

A permanently empty or oversized request may also require bounded handling rather than endless retries.

Reproduce using adversarial controlled writers:

- Partial nonempty JSON.
- Pause longer than the probe interval.
- Complete after the pause.
- Same-size replacement.
- Truncated file.
- Empty file.
- Oversized file.
- Writer crash.
- Request disappears during read.
- Duplicate request ID.
- Concurrent publication.
- Response publication failure.

Preferred protocol:

Producer writes owned temporary file.
Producer closes and flushes.
Producer atomically publishes final request.
Consumer reads only published immutable request.
Consumer validates schema and size.
Consumer publishes one authoritative response atomically.
Consumer handles idempotent retry and cleanup safely.

For required legacy in-place writers, use an explicit bounded completion/retry contract.

Do not issue permanent malformed results for an incomplete request merely because its size stopped changing briefly.

Malformed completed requests must still receive a bounded terminal disposition.

Provide per-request deadlines, retry accounting, bounded state dictionaries and ownership-safe cleanup.

Test PS5.1, PS7 and Godot integration.

Preserve validator cache semantics and real asset authority checks.

No arbitrary sleeps as the only correctness mechanism.

## 7. WAVE F — SAIPEN COMPLETION TRUTH

Audit BOARD and NIGHT_SHIFT_17_LEDGER.

Confirmed residual obligations:

T-242:

Deep profiling is explicitly PARTIAL.

T-243:

Controlled before/after A/B measurements were requested but not produced. Attribution and parallelism decisions alone do not satisfy the implementation objective.

T-245:

1120×690 synthetic witness exists.

1280×720 and 1920×1080 remain unverified.

Physical DPI/focus-loss/monitor scenarios remain NOT_RUN.

All three tickets are marked DONE.

Reopen incorrect closure or split into explicit actionable successor tickets.

Do not reopen a legitimately completed research task merely because its result is unsupported native authoring. Distinguish research completion from feature completion.

Do not use tree-identity, generic suite green, model-supplied attestation or documentation presence as substitutes for ticket-specific witnesses.

Introduce a mechanically checkable completion matrix:

Requirement ID.
Implementation status.
Witness type.
Witness result.
Subject identity.
Remaining obligation.
Blocker classification.
Successor ticket where needed.

A PARTIAL implementation cannot become DONE unless every residual obligation has an explicit, valid disposition.

Investigate the mechanism allowing SAIPEN to reach phase DONE while actionable requirements remain.

Repair the project-owned portion.

If the defect belongs to the central SAIPEN runtime, produce a precise transferable engine finding with reproduction and required regression.

Continue project work independently.

Preserve accepted historical loss.

Do not reconstruct LOG-002.

Do not block engineering on unavailable sealed history.

## 8. WAVE G — PERFORMANCE: REAL MEASUREMENTS

Recorded NS17 final RELEASE:

1041.0 seconds summed PASS.

NS16 RELEASE:

1599.6 seconds.

Observed improvement: approximately 34.9%.

This is not attributable to code changes without comparable host conditions.

NS17 FAST:

990.7 seconds.

NS16 FAST:

1020.8 seconds.

Observed improvement: approximately 2.9%.

Current largest RELEASE stages:

playtest-assets: 157.47 s
merge-ui: 128.83 s
semantic-merge: 108.75 s
draft-safety: 88.81 s
workspace-dock: 67.87 s
terrain-workflow: 64.71 s
object-merge: 55.04 s
compatibility-truth: 45.49 s
decoder-fuzz: 44.68 s
autosave-store: 36.67 s

Complete residual T-242 profiling.

Capture:

Suite wall duration.
Summed stage duration.
Stage process-tree CPU.
Godot child process CPU.
Process startup cost.
Main-thread stalls.
Memory peak.
Allocation/copy volume.
Disk reads/writes.
Host CPU load.
Cold and warm runs.
GPU frame latency where applicable.

Do not present PowerShell wrapper CPU as process-tree CPU.

Separate actual instrumentation from theoretical discussion.

Run controlled alternating A/B comparisons on equivalent fixtures and equivalent host conditions.

Measure existing sparse CoW composition improvement.

Add mutation-isolation and aliasing regression tests.

Investigate 44 MapDocument opens inside semantic merge.

Retain distinct semantic witnesses while reducing redundant initialization, copying and immutable fixture construction.

Explore:

Reusable immutable baseline fixtures.
Content-addressed fixture storage.
Per-case writable overlays.
Safe resettable document state.
Independent fixture workers.
Isolated Godot import caches.
Resource-aware parallelism.
Engine-service reuse.

No witness removal.

The 180-second target is an engineering objective, not permission to weaken coverage.

Treat T-128 as blocking only witness-reduction authorization, not all performance optimization.

## 9. WAVE H — WINGMAN FINALIZATION

NS17 admitted five Wingman ODF stems.

Recorded coverage:

11 native labels / 68.
21 ODF stems.
57 uncovered labels.

The Wingman writer is not covered by the latest canonical certificate.

Inspect all post-certification changes, especially:

app/formats/bzn_objects.gd
app/tests/compatibility_truth.gd

Recompute full implementation delta.

Verify exact five genuine-record reconstruction.

Verify version admission remains 1192-only.

Verify:

Create.
Edit.
Duplicate.
Delete.
Undo.
Redo.
Save/reopen.
Export/reimport.
Sequence allocation.
Reference remapping.
Merge.
Recovery.
Unrelated-byte preservation.
Object Browser admission.
Attributes behavior.
Unsupported-version refusal.

Inspect differences between reconstructed bytes and original record evidence.

Do not expand support based on class-label similarity alone.

Do not claim engineLoad or gameplayBehavior PASS without native runtime evidence.

Integrate the Wingman writer into a newly certified artifact.

## 10. WAVE I — FACTORY AND NATIVE CLASS DISCOVERY

Preserve the corrected NS17 Factory finding.

The observed ipdrop belongs to Armory rather than the investigated Factory.

The pointer-word semantics remain unresolved.

Do not resurrect the disproved companion hypothesis.

Search authorized reference corpora for additional genuine Factory records.

Compare record variants, object relationships, sequence values and candidate pointer encoding.

Inspect corroborating Recycler and Armory records.

Admit a Factory writer only when reconstruction and lifecycle semantics are adequately established.

Continue native class discovery for:

Additional craft families.
ObjectSpawn.
WpnPower.
Other unsupported native classes with genuine available records.

Prefer evidence-rich classes that unlock useful editor workflows.

For each class distinguish:

Genuine record discovered.
Structure decoded.
Byte-identical reconstruction.
Read-only supported.
Restricted writer admitted.
Full lifecycle witnessed.
Native runtime verified.

These are separate maturity levels.

Maintain the compatibility matrix accordingly.

## 11. WAVE J — SKY AND ENVIRONMENT

T-249 examined 68 Stock files and found no isolating chunk pairs for the unresolved environmental chunk families.

Preserve this negative evidence.

Do not repeat the identical census without new information.

Seek additional authorized evidence sources.

Investigate controlled differential comparisons across:

NIAR
TLPS
GOF
TLOB
RTAW

Where exact field isolation is unavailable, retain read-only semantics and preserve uninterpreted bytes.

Keep terrain WAT separate from SKY water environment.

The existing eight writable 1YKS fields must retain individual round-trip witnesses.

Improve environment UX without advertising unsupported native functionality.

## 12. WAVE K — BEGINNER UX AND WORKSPACE

Continue from the NS17 WorkflowPanel.

Verify synthetic layouts at:

1120×690
1280×720
1920×1080

Where executable, add DPI and resizing matrices.

Physical desktop scenarios unavailable to the agent must remain NOT_RUN and separately tracked.

Exercise complete user journeys:

Create map.
Open existing map.
Sculpt terrain.
Paint textures.
Place native objects.
Edit attributes.
Create paths.
Configure supported environment.
Edit water.
Manage layers.
Undo and redo.
Recover interrupted work.
Export.
Prepare playtest.

Do not treat a workflow navigation strip as proof that the full workflows are usable.

Use existing command and workspace authorities.

Preserve expert workflows and Wintage design.

Audit unreadable labels, clipped controls, modal dead ends, focus loss, disabled-state explanations and unsupported-feature feedback.

Ensure a beginner understands the distinction between editable, read-only and editor-only capabilities.

## 13. WAVE L — NODE STUDIO AND LAYER MATURITY

Preserve document-level shader solo.

Verify preview-only semantics.

Export must ignore solo consistently.

Bake refusal must be explicit and actionable.

Audit the complete cross-layer capability matrix:

Selection.
Visibility.
Solo.
Grouping.
Opacity.
Masks.
Reorder.
Preview.
Bake.
Undo/redo.
Save/reopen.
Merge.
Recovery.

Correct unsupported claims.

Improve typed node connections, parameter discovery, invalid-connection feedback and deterministic composition.

Avoid a parallel state authority.

Keep editor-only shader effects explicitly marked.

Investigate the simplest next high-value Node Studio workflow and implement it with complete lifecycle evidence.

## 14. WAVE M — RECOVERY STORE

Preserve NS17 isolated 88-check matrix.

Add targeted stress and repeated-run testing where evidence remains thin.

Measure logical storage size, unique physical storage, validation time, restore time and garbage-collection overhead using representative disposable fixtures.

Test interruption, concurrent writers, missing dependencies, rollback, disk exhaustion and crash during publication.

Live recovery migration and live destructive garbage collection remain operator-authorized operations.

Never delete live recovery data to make a test green.

Do not report COMPLETE when required dependencies are absent.

## 15. WAVE N — RUST FIRST

Consult the centrally maintained rust-anything dependency.

Complete real profiling before choosing migration candidates.

Prefer isolated kernels with explicit inputs and outputs:

Binary decoding.
Terrain comparison.
Sparse merge.
Asset indexing.
Chunk processing.

Require:

Measured hotspot.
Comparable benchmark.
Behavioral parity.
Determinism.
Floating-point compatibility.
Binary compatibility.
Packaging integration.
Fallback.
Rollback.

Account for FFI and deployment overhead.

A justified no-admission decision is acceptable for an investigated kernel.

It does not replace required profiling.

Do not rewrite the editor wholesale.

## 16. WAVE O — AUDAPACK SEMANTIC EVIDENCE CONTRACT

The current .audapack/audit.json contract proves required file presence and inventory coverage.

It does not independently prove release identity relationships.

The evening archive is PROJECT_EVIDENCE_COMPLETE under its declared path contract while carrying a stale checkpoint and post-certification changes.

Separate:

PROJECT_EVIDENCE_PRESENT
PROJECT_EVIDENCE_SEMANTICALLY_VALID
CURRENT_IMPLEMENTATION_CERTIFIED
SAIPEN_HISTORY_PARTIAL_ACCEPTED

Implement project-owned semantic preflight.

The preflight should validate:

Archive snapshot identity.
Current implementation identity.
Certificate identity.
Manifest hash.
Summary relationships.
Checkpoint freshness.
Uncertified implementation delta.
Required oracle evidence.
Handoff integrity.

If central AUDAPACK needs generic extension support, prepare a transferable engineering request rather than faking project status.

Do not make historical log loss a project implementation failure.

Retain compact durable witnesses:

Stage records.
Terminal predicate excerpts.
Log hashes.
Screenshot manifest with individual PNG hashes.
Host/toolchain identity.
Artifact identity.
Actual invocation.
Native skip reasons.
Verification timestamps.

Include representative compact visual evidence where useful and permitted by the package budget.

Do not include unnecessary large binaries or temporary trees.

## 17. WAVE P — RECURSIVE INDEPENDENT AUDIT

Perform repeated independent cycles:

IMPLEMENT
MEASURE
TEST
AUDIT
DISCOVER
REOPEN
REPAIR
REVERIFY

Audit the actual execution of validators.

Mutation-test the validators themselves.

Search specifically for:

Uninitialized variables.
Unreachable checks.
Always-true assertions.
Missing schema requirements.
Self-referential identities.
Stale certificate inheritance.
Misleading aggregate counters.
Unsafe publication.
Partial-write races.
Lost updates.
Shared fixture races.
Aliasing.
Resource leaks.
Unbounded state.
Main-thread stalls.
Orphaned child processes.
False completion.
Undocumented native assumptions.

Every confirmed actionable finding requires an implemented and verified disposition or a truthful specific blocker.

Do not declare convergence while actionable requirements remain.

## 18. FINAL ACCEPTANCE BOUNDARY

Before terminal DONE:

1. Complete actionable implementation.
2. Independently review changes.
3. Resolve or explicitly track residual obligations.
4. Commit implementation.
5. Confirm clean implementation state.
6. Build exact final subject with RequireClean.
7. Run canonical RELEASE with GPU.
8. Run independent headless route.
9. Run declared SAIPEN integration suite.
10. Validate all identity schemas and relationships.
11. Run validator mutation fixtures.
12. Validate recovery safety.
13. Verify final Wingman admission evidence.
14. Reconcile BOARD and requirement ledger.
15. Generate a fresh live-state snapshot without self-reference.
16. Run semantic AUDAPACK preflight.
17. Confirm no post-certification implementation drift.
18. Confirm no unauthorized actions.

Canonical:

Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000

Do not extend timeout casually.

Any stage-specific exception must have measured justification.

After successful final certification, no implementation or build-affecting changes may be introduced without another build and recertification.

Do not finish a shift by implementing one more feature after its final certificate.

Instead, move the certification boundary after the feature.

The final report must independently distinguish:

CERTIFICATE_IDENTITY_VALID
EXACT_HEAD_CERTIFIED or IMPLEMENTATION_EQUIVALENT
CURRENT_IMPLEMENTATION_UNCERTIFIED where applicable
SYNTHETIC_VERIFIED
GPU_VERIFIED
NATIVE_NOT_RUN or NATIVE_VERIFIED
PROJECT_EVIDENCE_SEMANTICALLY_VALID or explicit failure
PUBLICATION_PENDING
SAIPEN_HISTORY_PARTIAL_ACCEPTED

## 19. DELIVERABLES

Create:

docs/NIGHT_SHIFT_18_LEDGER.md

Update:

docs/EVIDENCE.md
docs/PERFORMANCE_METRICS.md
docs/ORACLE_REGISTRY.md
docs/COMPATIBILITY_MATRIX.md
docs/LAYER_CAPABILITY_MATRIX.md
docs/EDITOR_PARITY.md
Release identity schema and validation.
Acceptance-summary.json.
Checkpoint and dynamic live snapshot.
AUDAPACK evidence contract.
SAIPEN requirement reconciliation.

Preserve this handoff verbatim with SHA-256 sidecar.

Report actual repairs, measured improvements, mutation-test results, exact certified identities, remaining limitations and actionable successor work.

No arbitrary ticket ceiling.

No premature DONE.

No invented witnesses.

QUALITY OVER TIME.

END OF HANDOFF.