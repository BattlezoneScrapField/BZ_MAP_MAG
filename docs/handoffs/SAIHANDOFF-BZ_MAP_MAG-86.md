# SAIHANDOFF-BZ_MAP_MAG-86
## NIGHT SHIFT 21 — MODE 2
### POST-HUNT CONVERGENCE, RESPONSIVE EDITOR, REAL-TIME CORRECTNESS

PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SNAPSHOT: _BZ_MAP_MAG_15.12.26-T11-18-16.zip
POLICY: QUALITY > TIME
EXECUTION: AUTONOMOUS RECURSIVE CONVERGENCE
STATUS: LATEST_INTEGRATION_PASS / CURRENT_IMPLEMENTATION_UNCERTIFIED / STATIC_DEFECTS_CONFIRMED

## 0. Authoritative execution instructions

Continue from the actual live tree.

Do not restart the editor project or repeat completed NS20 investigations.

Preserve all successful NIGHT HUNT repairs.

Complete the remaining Night Hunt stages 8–10 where outstanding.

Prioritize real product correctness and user-visible responsiveness.

Use the centrally configured DeepSeek worker for routine implementation, source inventory, translations, test expansion, documentation reconciliation and independent reviews.

The primary orchestrator retains responsibility for architectural correctness, integration and final acceptance.

No artificial ticket-count or fixed worker-count cap.

Use resource-adaptive scheduling.

Run independent workstreams concurrently where safe.

Do not repeat full expensive integration gates after every small edit. Use targeted RED/GREEN verification during development, dependency-aware combined verification, and complete final mandatory gates.

Do not weaken mandatory witnesses.

Preserve Wintage Golden Default styling.

Do not publish remotely or perform unauthorized native Battlezone launches.

## 1. Independently established archive facts

ZIP CRC: PASS.

Archive members: 1324.

AUDAPACK included inventory: 1322 files, zero excluded or failed within the admitted inventory.

GDScript oracle files: 82.

PowerShell Test-* scripts: 29.

Archived Git HEAD:

`f07367faf6a62c853fa0518f6bcb867535680c66`

Archive Git state: DIRTY.

Current root artifact:

`f07367f-128e1dc8d6c1-dirty-ea810b74-0775301fa1cd`

Current sourceDigest:

`128e1dc8d6c168beea9e4b2ec84aca7e828d0c8670ad7de8e14f08b04de26fc7`

The external auditor independently reconstructed Source Digest V2 from 159 application files and obtained exactly this value.

Current artifactDigest:

`0775301fa1cd605f2fa9ab9b4a250cc8580399d1734d583c622f0b8ad2b7fb11`

Current PCK:

`3fae0b502d6ba0f7e09a6f16257ee575bbaf193604a53279e9f4adf16c010f5c`

Root manifest SHA-256:

`1ad26affce905f59ec49c0e3021e78df3a849071f5593d82ef9b7f305fe895e8`

The manifest bytes and all seven available PowerShell helper hashes independently match their recorded identities.

Compiled EXE, PCK and mesh-preview.exe are not contained in the archive and were not independently verified.

Last certified implementation:

`4b000a942bb0fe522cf98e72bed2c52f6a87c474`

Certified artifact:

`4b000a9-3164b5810d82-clean-8762a21ba6e7`

Historical RELEASE:

READY_FOR_RELEASE
PASS=38
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

Current artifact must not inherit that certificate.

## 2. WAVE A — autosave clock correctness

Finding F86-01.

Priority: P1 HIGH.

CONFIRMED by direct source inspection.

File:

`app/editor.gd`

Relevant locations in archived tree:

- Lines 199–205: AUTOSAVE_INTERVAL, IDLE_TICK_SECONDS, autosave_seconds.
- Lines 5718–5725: _idle_housekeeping.
- Lines 5781–5797: idle timer and frame processing.
- Lines 6107–6124: autosave_now.

Current code increments autosave_seconds by IDLE_TICK_SECONDS on every invocation of _idle_housekeeping.

However, _process invokes _idle_housekeeping on every active frame.

At 30 FPS, 180 nominal seconds can accumulate in approximately six seconds of continuous frame processing.

The actual publication may be deferred by active-gesture guards, but the elapsed-time calculation remains incorrect.

### Required repair

Separate real-time accounting from frame-rate processing.

Preferred architecture:

- One monotonic autosave time authority.
- Time.get_ticks_msec or equivalent monotonic clock.
- Explicit autosave due time.
- Explicit retry scheduling.
- No dependence on FPS.
- No dependence on number of input events.
- No dependence on the idle timer firing exactly on schedule.

Audit existing reset semantics for open, successful manual save, recovery publication and failed autosave.

A failed publication must not be silently treated as a successful recovery checkpoint.

Preserve gesture deferral.

Do not serialize unfinished paint, sculpt, mask, object, path or numeric gestures.

Do not introduce a synchronous disk-write storm.

### Mandatory RED witnesses

With an injectable clock or deterministic time harness:

1. 180 frame callbacks must not imply 180 elapsed seconds.
2. 30, 60, 100 and 144 FPS must produce equivalent elapsed-time behavior.
3. Continuous input events must not accelerate autosave.
4. Mouse movement over inactive controls must not accelerate autosave.
5. Active camera movement must not accelerate autosave.
6. Idle-to-active and active-to-idle transitions must not double-count time.
7. A delayed housekeeping callback must not lose elapsed time.
8. Autosave due during a gesture is deferred without corrupting the pending edit.
9. Failed publication uses bounded retry and preserves the previous good recovery slot.
10. A successful manual save resets the appropriate recovery schedule.

Mutation witness:

Reintroduce fixed one-second increments per frame.

The new oracle must fail.

## 3. WAVE B — camera motion lifecycle

Finding F86-02.

Priority: P1.

Relevant source:

`app/editor.gd`

- _has_live_frame_work
- _process
- _begin_view_motion
- _end_view_motion
- push_view_history
- back_view

The new early idle return bypasses the lower motion-finalization code when the final live input disappears.

A previous movement can leave _view_motion_active true.

A subsequent independent movement may then fail to capture its starting view history.

Required:

- Reproduce separate camera movements with idle between them.
- Explicitly finalize motion before entering idle.
- Handle key release, focus loss and keyboard ownership changes.
- Preserve grouping of continuous camera movement.
- Preserve view history deduplication and 16-entry retention.
- Keep camera history separate from document Undo.

Acceptance:

Move A → release → idle → move B → release → Back → Back.

Both independent starting snapshots must be recoverable.

Exercise Orbit, RTS and Fly navigation.

Add a mutation witness that bypasses motion finalization at the sleep boundary.

## 4. WAVE C — adaptive frame pacing

Finding F86-03.

Priority: P1.

Current production editor sets Engine.max_fps = 30 globally in _ready.

This contributes to the measured idle improvement but imposes a permanent active-rendering limit.

The user values responsive DCC-style editing and uses 100 Hz displays.

Do not discard the idle optimization.

Replace the permanent global cap with a controlled activity-aware frame policy.

Suggested initial profiles, subject to measurement:

- Unfocused: 5–15 FPS.
- Focused idle: 15–30 FPS.
- Active ordinary UI: 60 FPS or user preference.
- Camera movement, painting, dragging, live previews: up to configured display refresh.
- Explicit configurable maximum.

Respect vsync.

Avoid oscillation between states.

Use bounded idle hysteresis and immediate wake on meaningful interaction.

Ensure correct scheduling for:

- Camera input.
- Brush gestures.
- Object and path dragging.
- Node graph editing.
- Deferred preview generation.
- Terrain chunk rebuilding.
- Pending materials.
- Object worker completion.
- Thumbnail delivery.
- Playtest process notifications.
- Focus changes.
- Window resize.
- Multi-window or monitor transitions where supported.

Do not force full frame-rate processing merely because an external process remains alive.

Prefer appropriate event or bounded polling routes.

### Measurements

Measure packaged production executable, not only the test harness.

Compare:

- Focused idle.
- Unfocused idle.
- 2D terrain sculpting.
- 3D terrain sculpting.
- Fly navigation.
- Orbit navigation.
- Object placement and transforms.
- Node Studio interactions.
- Large-map repaint.
- Background asset indexing.
- External-change polling.

Capture:

- Actual FPS.
- P50/P95/P99 frame time.
- Input-to-first-visible-update latency.
- Longest main-thread stall.
- Process CPU.
- Process-tree CPU.
- GPU utilization.
- Peak memory.
- Disk activity.
- Wake transitions.

Preserve the measured idle improvement wherever possible.

Do not claim headless idle measurements prove windowed idle performance.

Do not assume vsync makes windowed CPU consumption lower without measurement.

## 5. WAVE D — bounded native member reads

Finding F86-04.

Priority: P1.

Candidate race requiring controlled reproduction.

File:

`app/formats/map_package.gd`

Function:

`_read_bounded_live`

The file handle length is checked against MAX_MEMBER_BYTES, then queried again to determine the read allocation.

A concurrent external writer may change the length between these operations.

Required:

- Snapshot the checked length once.
- Validate length before allocating.
- Never request more than the validated bound.
- Handle short reads and concurrent truncation.
- Verify post-read consistency as required by the existing content-identity contract.
- Preserve existing source-digest refusal.
- Preserve baseline-mode semantics.
- Preserve legitimate empty-file semantics where applicable.
- Audit equivalent native loaders for check/read divergence.

Use temporary copies and deterministic interleaving fixtures.

Do not modify tracked native map fixtures or original user maps.

Extend the existing decoder_fuzz stage.

Add mutation coverage for:

- Removed size gate.
- Second unchecked length retrieval.
- Short-read acceptance.
- Growth during bounded read.

The original NS20/NIGHT HUNT oversized-member repair remains valuable and must not be reverted.

## 6. WAVE E — autosave publication lock and recovery concurrency

Finding F86-05.

Priority: P1.

Inspect:

`app/core/autosave_store.gd`

The NIGHT HUNT repair serializes concurrent autosave publication using a per-project .publish-lock directory, held owner handle, delete-probe reclaim and read-back proof.

Two-publisher witness is already implemented.

Extend verification beyond two contenders.

Candidate risks:

- Concurrent stale-lock reclaim.
- Delayed reclaimer deleting a newer generation.
- Ownerless grace expiration during slow acquisition.
- Owner record visibility before complete publication.
- Same-process multi-thread contention.
- Different-process contention.
- Owner process hard termination.
- Unexpected storage sharing semantics.
- Main-thread blocking for the complete wait budget.
- Slot rotation after interrupted publication.

Use three or more independent contenders with explicit barriers where appropriate.

Prove:

- Each successful publication owns a distinct sequence.
- No successful writer returns a slot already lost because of a race.
- No active owner is reclaimed.
- No stale reclaimer deletes a successor's generation.
- Previous valid recovery data remains available after failure.
- Retention never removes active dependencies.
- No unrelated directory is removed.
- Timeout remains bounded.
- Failure diagnostics identify the actual ownership condition.

Do not assume Windows open-file deletion behavior applies universally.

If correctness depends on specific filesystem semantics, document and enforce the supported boundary.

### RecoveryStore follow-up

T-266 was closed after bounded read retries and extensive passing stress tests.

The original intermittent failure was not reproduced under capture.

Do not claim the historical root cause was experimentally confirmed.

Preserve the distinction:

PLAUSIBLE_WINDOW_REPAIRED / ORIGINAL_FAILURE_NOT_REPRODUCED.

Continue deterministic fault-injection for manifest visibility versus readability where practical.

No need to repeat the identical 20-round stress run endlessly without a new interleaving or new evidence.

## 7. WAVE F — Night Hunt completion and current release certification

Finding F86-06.

Current SAIPEN state in archive:

T-270
REVIEW
Last event E-3366

T-260 and T-262 are DONE.

T-263 through T-269 are DONE.

Latest declared suite:

`.saipen/evidence/suite/cf60ece0538d32ac-20261214T235719316365Z.json`

PASS_PARTIAL
PASS=35
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=5
duration_s=1918.0

Run:

`bzmag-accept-2590552b005e4957857a8d658e29e339`

Master log SHA-256:

`B39CB5AE6B5E71C4EC14B7EBB9F86D56089C3F2C6C197ED86B313FA020007F1B`

Receipt subject_before equals subject.

tree_changed_during_run=false.

This establishes the recorded successful INTEGRATION on its own subject.

It does not establish a current clean RELEASE certificate.

Required:

1. Reconcile T-270 with the already executed prosecution work.
2. Preserve all six mutation witnesses.
3. Complete outstanding NIGHT HUNT stages 9 and 10 using their actual authorized source requests.
4. Do not invent missing request content.
5. Integrate F86 corrections.
6. Review the complete dirty implementation delta.
7. Ensure all temporary mutants were reverted.
8. Ensure no scratch scripts or probe artifacts entered product source.
9. Create a coherent local implementation commit.
10. Build from the intended clean implementation subject.
11. Run the mandatory INTEGRATION against the final implementation.
12. Execute complete RELEASE with GPU.
13. Regenerate current certificate metadata.
14. Validate identity and implementation equivalence after documentation-only recording.

Canonical RELEASE:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000
```

No inherited certificate.

No dirty build admitted as a clean certified artifact.

No skipped mandatory stage.

No unauthorized native execution.

Remote publication remains independently PENDING.

## 8. WAVE G — candidate versus certified launch authority

The NS20 publication transaction protects against interrupted artifact deployment.

However, the current root pointer now names a successfully built dirty candidate while the durable certificate still names 4b000a9.

This is not necessarily a transaction failure: build integrity and acceptance certification are separate facts.

Make the distinction visible to users and automation.

Determine the intended semantics of:

- BZ_MAP_MAG.release.json
- BZ_MAP_MAG.manifest.json
- BZ_MAP_MAG.cmd
- Root executable
- Immutable release store
- Historical certified artifact
- Current development candidate

Provide an unambiguous certified launch route and candidate launch route.

A candidate must never become certified by mere successful publication of its bytes.

Do not introduce two competing authoritative release stores.

Preserve rollback to the last known certified artifact.

Test:

- Valid previous release + uncertified new candidate.
- Failed candidate acceptance.
- Interrupted candidate build.
- Successful candidate certification.
- Candidate rollback.
- Missing or corrupt candidate.
- Missing certified artifact.

The user must always know which implementation is being launched.

## 9. WAVE H — documentation and audit evidence reconciliation

Finding F86-07.

Correct:

- Stale NS18 reference in ROADMAP_BZMAG_CHECKPOINT.md.
- Incorrect F85 finding-ID mapping in NIGHT_SHIFT_20_LEDGER.md.
- Missing separate disposition of BZNTools scope.
- Current artifact versus certified artifact language in the AUDAPACK contract.
- Current-wave requirement when NS21 is introduced.

Original F85 mapping:

F85-03 — stale roadmap checkpoint.
F85-04 — outdated AUDAPACK current-wave requirement.
F85-05 — missing failed-stage identity in compact suite evidence.
F85-10 — BZNTools excluded scope.

Do not substitute a different finding under an existing identifier.

The generic AUDAPACK zero-oracle classification is separately explained by the project's explicit custom oracle inventory.

Current archive contains 82 GDScript and 29 PowerShell test scripts.

BZNTools remains excluded because of different Git origin.

Determine whether it is required by current build, native conversion or verification.

If required, record pinned dependency revision, provenance and reproducibility.

If not required, record evidence of exclusion safety.

Do not vendor unrelated projects unnecessarily.

The current-wave requirement should derive from a maintained authoritative wave registry rather than another permanently stale introduction.

Preserve accepted historical loss. LOG-002 must not be reconstructed.

## 10. WAVE I — actual editor feature development

After resolving correctness defects, continue useful product development.

Avoid turning BZ_MAP_MAG into an acceptance framework that happens to contain a map editor.

Prioritize:

### I1. Terrain editing responsiveness

- Frame-budgeted brush updates.
- Dirty-region updates.
- Incremental terrain chunk rebuilds.
- Material upload coalescing.
- Large-map editing.
- Stable visual feedback during gestures.
- Deterministic brush output.

### I2. Layer workflow

- Groups and layer ordering.
- Visibility and solo.
- Opacity controls.
- Masks.
- Color and Shape Layers.
- Native export boundaries.
- Undo/redo transactions.
- Multi-layer selection where appropriate.

### I3. Node Studio

- Responsive graph editing.
- Typed connections.
- Invalid-cycle refusal.
- Localized reevaluation.
- Preview cancellation.
- Dependency-aware caching.
- Deterministic bake.
- Single-transaction Undo.
- No duplicated document authority.

### I4. Object authoring

Preserve the honest NEW versus BIN distinction.

13 engine-witnessed classes versus eight binary-verified classes whose engine-load or gameplay verification remains NOT_RUN.

Improve practical placement, transform and object-browser workflows.

Do not invent unsupported native layouts.

### I5. Environment

Continue Water, Fog, Lighting, Weather and terrain-material development.

Preserve eight supported SKY writes and the byte-exact unknown-chunk contract.

### I6. Beginner UX

Make opening, creating, editing, saving, validating and exporting maps intuitive.

Preserve disabled-action reason tooltips.

Extend real control-level journey coverage.

Distinguish synthetic GUI interaction from actual physical desktop input.

## 11. WAVE J — measurable performance engineering

NS20 observed summed PASS durations:

1505.4 s compared with NS19 1828.8 s.

This is an observed difference, not controlled causal acceleration.

Largest NS20 stages:

- Playtest Assets: 243.51 s.
- Merge UI: 173.86 s.
- Semantic Merge: 129.11 s.
- Draft Safety: 117.18 s.
- Workspace Dock: 98.72 s.
- Terrain Workflow: 88.97 s.

The top three account for approximately 36.3 percent of summed NS20 PASS duration.

Continue targeted profiling.

Avoid repeated broad profiling without an actionable hypothesis.

Prioritize:

- Redundant terrain-array copies.
- Semantic merge allocation peaks.
- Unnecessary fixture reconstruction.
- Repeated validator work.
- Main-thread autosave blocking.
- Object worker wake behavior.
- Render work during inactivity.
- Frequent filesystem polling.
- Long-session memory growth.

Use controlled alternating before/after trials.

Preserve full output parity.

Treat the 180-second objective using the corrected Playtest Assets stage semantics, not an invented entire-FAST baseline.

Do not reduce verification witnesses without explicit authorization.

## 12. WAVE K — RUST FIRST, evidence driven

Use the centrally maintained SAIPEN Rust-first dependency and guidance.

Prefer Rust for justified new native computational components.

Candidates remain:

- Large terrain-array transformations.
- Sparse merge computation.
- Binary decoding.
- Asset indexing.
- Content hashing.
- Deterministic procedural computation.

Do not rewrite the entire Godot editor.

Admission requires:

- Measured hotspot.
- Bridge overhead measurement.
- Deterministic results.
- Float precision parity.
- Native binary compatibility.
- Error-path parity.
- Windows deployment.
- Fallback and rollback.
- Proven improvement beyond measurement variance.

If no candidate passes admission, record the reason and continue other work.

## 13. WAVE L — independent recursive reviews

Review I: temporal correctness.

Audit every elapsed-time, frame-time, debounce, retry, timeout and scheduling calculation affected by the idle optimization.

Review II: concurrency correctness.

Audit autosave publication, lock generations, recovery dependencies, external file reads, process ownership and transactional artifact publication.

Review III: user experience and performance.

Audit active FPS, input latency, idle CPU, actual editor usability, capability labels and complete user journeys.

Review IV: verification truth.

Audit mutation witnesses, stale certificates, evidence subject identity, missing test stages and current-state claims.

Every confirmed defect must be repaired or explicitly classified with evidence.

Every important candidate defect must receive a focused reproduction attempt.

Do not promote static assumptions into runtime verification.

Repeat relevant gates after each repair.

## 14. Central SAIPEN and AUDAPACK transfer

Preserve T-261's recorded central-runtime findings.

Do not claim those central defects were fixed by project-side work.

Provide separate maintenance notes for:

- Stale suite-record selection.
- Structured failed-stage evidence retention.
- Incorrect resume of old draft seats.
- Background-run progress opacity.
- Custom oracle classification ambiguity.
- Nested-component dependency evidence.

Do not implement competing SAIPEN or AUDAPACK engines inside the product.

## 15. Final acceptance

Required:

- Correct real-time autosave cadence.
- Independent camera-motion history.
- Responsive active editing without unconditional 30 FPS cap.
- Preserved idle CPU improvement or documented measured tradeoff.
- Bounded native file reads.
- Autosave lock interleaving verification.
- Completed authorized Night Hunt requests.
- Current implementation clean and coherent.
- Mandatory INTEGRATION PASS.
- Current exact RELEASE PASS.
- Certificate and artifact identity agreement.
- No weakened mutation witnesses.
- No unauthorized native launch.
- No false physical-desktop verification claim.
- No destructive recovery migration.
- No fabricated historical evidence.
- No stale current-state claims.
- No repository-root scratch files.
- Remote publication status independently recorded.

Deliver:

- docs/NIGHT_SHIFT_21_LEDGER.md
- Updated NIGHT_HUNT.md
- Updated docs/EVIDENCE.md
- Updated docs/PERFORMANCE_METRICS.md
- Updated docs/acceptance-summary.json
- Updated docs/ROADMAP_BZMAG_CHECKPOINT.md
- Updated docs/ORACLE_REGISTRY.md
- Updated .audapack/audit.json
- F86-01 through F86-07 disposition table
- Corrected F85 disposition mapping
- Central SAIPEN/AUDAPACK maintenance handoffs where relevant

QUALITY > TIME.

AUTONOMOUS RECURSIVE CONVERGENCE.

PRESERVE CORRECTNESS WHILE OPTIMIZING.

REAL TIME IS NOT FRAME COUNT.

NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-86.