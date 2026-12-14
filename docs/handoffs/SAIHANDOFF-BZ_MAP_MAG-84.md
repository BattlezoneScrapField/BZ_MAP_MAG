# SAIHANDOFF-BZ_MAP_MAG-84

## NIGHT SHIFT 19 — MODE 2

**Project:** BZ_MAP_MAG  
**Version:** 0.0.1  
**Baseline archive:** `_BZ_MAP_MAG_14.12.26-T09-37-22.zip`  
**Archive HEAD:** d9b139e  
**Certified implementation:** 129e63f2bef8dfe905d459884e52ed7bbaf3ce22  
**Certified artifact:** 129e63f-ba1ded43c2c6-clean-a92ad6d0bb1b  
**Policy:** QUALITY > TIME  
**Execution:** autonomous recursive convergence.

## 0. Mission

Continue development of BZ_MAP_MAG as a comprehensive, beginner-accessible, production-quality Battlezone Combat Commander map editor.

Do not restrict this shift to documentation, administrative ticket closure or acceptance infrastructure.

Advance actual editor functionality, usability, native authoring coverage, performance, reliability and correctness wherever supported by evidence.

Preserve compatibility with Stock, VSR, VRV and existing supported map packages.

There is no artificial ticket-count limit.

Execute as many waves as necessary. Audit, repair, verify, independently review and repeat until all actionable project-owned findings are resolved.

Do not wait for operator decisions unrelated to the currently actionable work.

## 1. Baseline truth

NS18 records:

- READY_FOR_RELEASE
- PASS=35
- FAIL=0
- TIMEOUT=0
- BLOCKED=0
- SKIPPED=2
- GPU-backed PASS stages=8
- Interaction audit screenshots=19
- Native verification=NOT_REQUESTED
- RELEASE summed PASS duration=1134.1 s
- FAST summed PASS duration=778.7 s
- Remote publication=PUBLICATION_PENDING
- SAIPEN history=PARTIAL_ACCEPTED

The external archive audit independently confirmed:

- ZIP integrity.
- Root manifest SHA-256.
- Source digest using the existing algorithm over 83 source files.
- Artifact digest recomputation from declared component hashes.
- Exact acceptance-summary pointer equality.
- Handoff #83 SHA-256.
- Presence of 78 GDScript test files and 25 PowerShell Test-* runners.

Original native executables, PCK bytes, Git history and runtime logs were not supplied in the compact archive and were not independently executed or rehashed.

Do not upgrade this archive inspection to an independent runtime certificate.

## 2. Mandatory Wave A — release identity correctness

### A1. Dirty worktree status

Finding F84-01.

Inspect `tools/Test-ReleaseIdentity.ps1`, especially lines 839–872.

The current exact-head classification is based on Git HEAD equality independently of implementation dirtiness.

Define explicit independent facts:

- CERTIFICATE_IDENTITY_VALID
- CERTIFIED_COMMIT_MATCHES_HEAD
- EXACT_HEAD_CERTIFIED
- IMPLEMENTATION_EQUIVALENT
- CURRENT_IMPLEMENTATION_UNCERTIFIED
- WORKTREE_DIRTY
- METADATA_ONLY_DIRTY

An altered implementation must never receive an unqualified exact-current-implementation certificate.

Add mutation fixtures covering:

- Clean certified HEAD.
- Modified tracked implementation file.
- Staged implementation modification.
- Untracked implementation file.
- Deleted implementation file.
- Rename from implementation scope to metadata scope.
- Rename into implementation scope.
- Documentation-only modifications.
- Invalid certificate with matching HEAD.

Inspect both rename endpoints in porcelain parsing.

Current-state status must be fail-closed and independent of historical certificate validity.

Run Windows PowerShell 5.1 and PowerShell 7 fixtures.

### A2. Build provenance

Finding F84-03.

Inspect `tools/Build-Desktop.ps1`.

Require successful Godot import before export.

Capture import exit code and diagnostic output.

Add controlled failure fixtures proving:

- Import failure cannot publish an artifact.
- Old cached resources cannot silently substitute for failed imports.
- Failed Git identity discovery cannot satisfy RequireClean.
- Source mutation between import/export/manifest creation is detected.
- Missing mandatory build dependencies fail explicitly.
- Previous valid release pointer remains unchanged on failed publication.

Do not mutate the previous release as a recovery shortcut.

### A3. Complete source identity

Finding F84-04.

Audit `Get-BzmagAppSourceDigest` in `tools/Playtest-Assets.ps1`.

Current source digest excludes several asset extensions.

Enumerate every build-affecting input:

- GDScript.
- Scenes.
- Shaders.
- Fonts.
- Images.
- Icons.
- Import settings.
- Export configuration.
- Native helper sources.
- Packaged runtime helpers.
- Build configuration.

Introduce a versioned identity schema if needed.

Preserve verification of historical manifests.

Add mutation tests for PNG, ICO, resource files, helper inputs and newly admitted resource types.

Never silently reinterpret existing historical digests under a new algorithm.

## 3. Mandatory Wave B — validator service convergence

### B1. Deadline correctness under saturation

Finding F84-02.

Inspect `app/startup.gd:203–214`.

Current oldest-state eviction can discard first_seen_ms and recreate the request deadline.

Implement a bounded admission and completion model that preserves monotonic deadlines.

Requirements:

- Every admitted request receives a terminal result or explicit failure within its documented contract.
- Admission saturation produces an explicit outcome.
- Eviction must not indefinitely renew deadlines.
- Unreadable requests cannot indefinitely reset their deadline.
- One malformed request cannot indefinitely block unrelated valid requests.
- Stop and shutdown remain bounded.
- Response publication remains atomic and idempotent.
- No silent loss of accepted requests.

Add adversarial saturation tests:

- 255 requests.
- 256 requests.
- 257 requests.
- 512 requests.
- Mixed valid, empty, malformed and slowly written requests.
- Repeated duplicate IDs.
- Failed response publication.
- Disappearing and reappearing request files.

Use owned temporary directories and bounded fixtures.

### B2. Long-running memory behavior

Finding F84-09.

Inspect request_state, answered_ids, publish_attempts and registry caches.

Measure growth over repeated service requests.

Provide bounded retention or durable lifecycle semantics for request identity.

Do not remove idempotency guarantees to obtain bounded memory.

Test:

- Sequential request batches.
- Duplicate requests after response consumption.
- Failed-publication state cleanup.
- Vanished requests.
- Registry lifecycle.
- Long-running service memory plateau.

Prove the state retention policy with actual measurements.

## 4. Mandatory Wave C — performance instrumentation truth

### C1. Main-thread stall detector

Finding F84-05.

The current busy-wait probe records only approximately 7 ms after a two-second blocking operation.

This does not establish detection of the injected stall.

Develop a calibrated measurement harness with an independently known injected delay.

Test 16, 50, 100, 500 and 2000 ms stalls.

Require:

- Detection of the actual injected delay.
- Clear separation between startup and runtime.
- Monotonic clock.
- No reset that hides the longest observed stall.
- Quantified measurement error.
- Raw timing records.
- Automated RED fixture for a monitor that misses the injected delay.

Do not claim per-stage stall verification from a post-stall sampling window.

### C2. True process-tree profiling

Collect:

- Parent CPU time.
- Child CPU time.
- Aggregate process-tree CPU.
- Peak simultaneous process-tree memory.
- Child-process startup overhead.
- Disk reads/writes.
- Import-cache cost.
- Fixture initialization cost.
- Actual validation cost.
- Allocation/copy volume in hot GDScript paths.

Prioritize playtest-assets, merge-ui, semantic-merge, draft-safety and workspace-dock.

Do not present PowerShell wrapper CPU as total process-tree CPU.

### C3. Controlled A/B completion

Finding F84-06.

T-259 established alternating benchmark execution, but the measured host was loaded at 27–56% CPU.

The observed +2.9% delta is inconclusive.

Extend the benchmark with:

- Local-only decisions.
- External-only decisions.
- Mixed decisions.
- Sparse conflicts.
- Dense conflicts.
- Multiple terrain dimensions.
- Cold and warm cache conditions.
- Representative UI interaction bursts.
- Allocation and memory measurements.

Use full byte-level or canonical semantic digests of all result lanes.

A sum of terrain heights is not sufficient proof of exact parity.

Compare heights, colors, tiles, weights, objects, paths and other affected state.

Include alias-mutation and retained-preview regression cases.

Retain CoW only if correctness and memory/performance behavior justify it.

## 5. Mandatory Wave D — acceptance acceleration without witness loss

FAST target remains 180 seconds.

Current measured summed duration is 778.7 seconds.

Do not claim that 216 seconds represents the complete FAST suite.

Investigate architectural acceleration:

- Immutable shared fixture baselines.
- Per-test writable overlays.
- Reuse of expensive immutable discovery results.
- Isolation of Godot import caches.
- Reusable headless worker processes.
- Deterministic worker initialization.
- Parallel execution of proven-independent stages.
- Dynamic resource admission based on CPU, memory, disk and GPU pressure.
- Preservation of dedicated process lifecycle witnesses.

No arbitrary fixed concurrency cap.

Actual resource limits and isolation requirements remain authoritative.

Do not parallelize native game-slot ownership.

Preserve the complete canonical suite and all required assertions.

Where safe, develop an accelerated execution route and compare its full witness inventory against the existing canonical route.

Optimization is accepted only with before/after evidence and failure-detection parity.

No witness removal is authorized by this handoff.

## 6. Mandatory Wave E — complete editor user journeys

Move beyond isolated panel-presence and method-call tests.

Create an end-to-end beginner workflow harness covering:

1. Create a new map.
2. Select target compatibility profile.
3. Configure terrain dimensions and initial state.
4. Sculpt terrain.
5. Apply Color and Shape Layers.
6. Create a procedural node composition.
7. Edit environmental settings.
8. Browse compatible objects.
9. Place and transform supported objects.
10. Configure paths and mission requirements.
11. Save BZMAG document.
12. Close and reopen.
13. Verify identical authored state.
14. Validate native package.
15. Export into an isolated native package.
16. Reimport and compare.
17. Exercise undo/redo and autosave recovery across representative steps.

Add complete workflow witnesses at 1280×720 and 1920×1080.

Inspect usability of the 173-pixel-wide Top View reported at 1280×720. A mathematically visible viewport is not necessarily a practically usable viewport.

Evaluate:

- Minimum useful viewport dimensions.
- Collapsible panels.
- Viewport maximizing.
- Workspace presets.
- Dock restoration.
- First-time tool discovery.
- Clear compatibility diagnostics.
- Empty project onboarding.
- Non-destructive failure recovery.

Preserve Wintage Golden Default styling.

Avoid adding parallel document-state authorities.

## 7. Mandatory Wave F — native object authoring

Continue evidence-based discovery and implementation.

Maintain maturity levels independently:

- DISCOVERED
- DECODED
- RECONSTRUCTED
- READ_ONLY
- WRITER_IMPLEMENTED
- LIFECYCLE_VERIFIED
- BINARY_DIFF_VERIFIED
- ENGINE_LOAD_VERIFIED
- GAMEPLAY_VERIFIED

Priorities:

- Wingman lifecycle and broader class census.
- Turret authoring.
- Factory record semantics.
- Sound Point creation from scratch.
- Additional genuine native class records.
- ObjectSpawn and WpnPower evidence discovery.
- Mod-profile correctness.
- Reference-safe object removal and duplication.

Reconcile T-258 with its actual search evidence.

If no second genuine Factory record exists in the available corpus, record the searched corpus, method and negative result.

Do not rerun an identical exhausted search every shift.

Do not synthesize arbitrary native records from unverified similarities.

Do not claim native engine behavior from offline serialization.

## 8. Mandatory Wave G — environment and terrain coverage

Continue:

- SKY field inventory.
- Water authoring.
- Fog.
- Lighting.
- Weather.
- Terrain material controls.
- Native versus editor-only composition boundaries.

Preserve unknown native chunks byte-for-byte.

Search for new isolating native evidence rather than repeating the same negative corpus census.

Document the exact boundary between approximate Godot preview and BZCC engine behavior.

Unsupported native fields must remain explicitly read-only.

## 9. Mandatory Wave H — Node Studio and layer workflows

Audit real interactive use of:

- Node creation.
- Connection editing.
- Type compatibility.
- Cycle rejection.
- Live preview.
- Solo.
- Grouping.
- Mask operations.
- Undo/redo.
- Bake.
- Save/reopen.
- Export.
- Recovery.

Expand compositional tests across Sculpt, Color, Shape, Shader Graph and procedural layers.

Ensure editor-only Tier A effects cannot be mistaken for native exported functionality.

Verify complex cross-layer document reconstruction.

Preserve deterministic evaluation.

## 10. Mandatory Wave I — recovery and destructive-operation safety

Continue isolated recovery-store verification.

Test crash boundaries and incomplete dependencies.

Preserve:

- Active baseline dependencies.
- Previous complete recovery generations.
- Atomic recovery manifests.
- Hash verification.
- Recovery refusal diagnostics.
- Independent document recovery.

Never mutate live recovery data merely to satisfy acceptance tests.

T-120 live migration authority remains independently parked.

Continue all isolated implementation and verification work that does not require that authority.

## 11. Mandatory Wave J — RUST FIRST

Consult the centrally maintained rust-anything dependency through the existing SAIPEN integration.

Rust remains preferred for justified new native computational components.

Potential candidates:

- Binary decoding.
- Terrain comparison.
- Sparse terrain merge.
- Deterministic procedural computation.
- Large-array transforms.
- Asset indexing.

Admit a migration only after a measured hotspot is identified.

Require:

- Equivalent before/after fixtures.
- Exact behavioral parity.
- Float precision preservation.
- Binary compatibility.
- Determinism.
- Packaging verification.
- Measured integration overhead.
- Fallback.
- Rollback.

Do not rewrite the editor indiscriminately.

A documented no-admission decision is valid only when the necessary candidate measurements actually exist.

## 12. Mandatory Wave K — SAIPEN completion integrity

Findings F84-07 and F84-08.

The current STATE reports DONE while eight BLOCKED tickets remain and some documentation still describes subsequently completed tickets as OPEN.

Reconcile:

- NS18 ledger.
- Current board.
- ROADMAP checkpoint.
- PERFORMANCE_METRICS.
- ORACLE_REGISTRY.
- Actual source and runtime receipts.

In particular:

- T-255 deep profiling residuals.
- T-256 quiet-host comparison.
- T-257 physical desktop boundaries.
- T-258 Factory evidence.
- T-259 incomplete quiet-host evidence.
- T-128 obsolete FAST-floor wording.
- Stale SAIPEN home statement.

Current STATE points to the V: SAIPEN checkout while checkpoint prose still describes the former stale C:/ProgramData runtime.

Separate historical descriptions from live facts.

T-255's missing allocation/disk measurements and T-259's quiet-host requirement cannot silently disappear under DONE.

Create explicit actionable successor tickets where needed.

Do not rewrite sealed history.

Keep LOG-002 absent and accepted as historical loss.

Transfer the central-runtime completion-gate defect to SAIPEN through its appropriate maintenance route. Do not fork or duplicate the central runtime inside BZ_MAP_MAG.

## 13. Mandatory Wave L — evidence completeness

The existing AUDAPACK project contract is present and structurally complete.

Strengthen semantic evidence with:

- Recomputable source identity.
- Compact stage records.
- Certificate binding.
- Benchmark raw data.
- Mutation-test summaries.
- Exact scope declarations.
- Explicit residual obligations.
- Representative visual evidence.
- Reproducible benchmark harnesses.

Do not leave the sole implementation of an important benchmark in V:/_TEMP_.

Commit reproducible project-owned harnesses under the established tools or tests structure.

Large transient outputs may remain external, with durable receipts and reconstruction instructions.

Preserve repository cleanliness.

## 14. Verification and certification

For every confirmed finding:

1. Reproduce RED where technically possible.
2. Implement the smallest complete repair.
3. Run focused GREEN.
4. Run relevant neighboring regressions.
5. Review independently.
6. Resolve any reviewer findings.
7. Update durable evidence.

After implementation convergence:

- Build clean desktop artifact.
- Run canonical FAST.
- Run canonical RELEASE with GPU.
- Verify artifact identity.
- Verify release graph.
- Run declared extended oracles as required.
- Run release identity mutations on supported PowerShell versions.
- Reconcile stage counts and screenshot counts.
- Regenerate checkpoint.
- Verify implementation equivalence after metadata-only commits.

Canonical final RELEASE command:

`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Native game launches remain opt-in under the existing operator boundary.

No implicit authorization to launch Battlezone or mutate live recovery storage is granted here.

Do not publish remotely without the appropriate authorization.

Do not weaken mandatory witnesses.

## 15. Recursive independent review

Execute at least three independent review waves:

**Review I:** correctness, state transitions, serialization and recovery.

**Review II:** performance, concurrency, resource ownership, service saturation and publication identity.

**Review III:** actual editor usability, beginner workflows, compatibility boundaries and evidence truth.

Each review must examine the actual implementation.

Automatically convert confirmed findings into repair tickets.

Continue recursive review whenever a repair introduces new regressions.

Delegate routine scans, documentation reconciliation, translation, inventory and test-data preparation to available economical workers.

Reserve stronger reasoning for architecture, native format correctness, complex regressions and independent final verification.

No premature termination because the initial ticket batch has finished.

## 16. Operator boundaries

Keep separately visible:

- T-90 historical provenance authority.
- T-94 native game opt-in and restart witness.
- T-109/T-125 missing external reference evidence.
- T-120 live recovery migration authority.
- T-128 witness-reduction authorization not granted.
- T-121/T-131 umbrella dependencies.

These boundaries must not prevent unrelated autonomous work.

Never use an operator-owned blocker as a reason to stop the entire project while actionable implementation work exists.

## 17. Final deliverables

Produce:

- `docs/NIGHT_SHIFT_19_LEDGER.md`
- Updated canonical acceptance summary.
- Updated authoritative checkpoint.
- Updated compatibility and layer capability matrices.
- Updated performance evidence.
- Updated oracle registry.
- Reproducible benchmark harnesses.
- Confirmed finding disposition table.
- Exact certified subject and artifact identity.
- Remaining operator-only boundaries.

Final report must distinguish:

- Implemented.
- Independently verified.
- Synthetic verified.
- GPU verified.
- Native verified.
- Not run.
- Inconclusive.
- Blocked.
- Published.

No generic green attestation.

No artificial ticket ceiling.

No fabricated performance improvement.

No reconstructed sealed history.

No false DONE.

Continue until the actionable implementation and verification work converges.

**QUALITY > TIME.**