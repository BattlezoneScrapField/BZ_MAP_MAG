# SAIHANDOFF-BZ_MAP_MAG-90
## NS24 RESUME — RESTORE PRODUCT DEVELOPMENT

PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SNAPSHOT: _BZ_MAP_MAG_17.12.26-T13-35-00.zip
POLICY: QUALITY > TIME
EXECUTION: AUTONOMOUS CONTINUATION

## 0. Start immediately

Continue development directly using the current ZAICODE agent workflow.

No legacy registration, broker, carrier, external task registration or historical reconstruction is required.

Do not stop at planning.

Use actual source changes, tests and user-visible capabilities as the measure of progress.

Use the centrally configured free DeepSeek worker for independent implementation, investigation, testing, documentation and reviews.

No arbitrary task-count or worker-count cap.

## 1. Independently verified archive comparison

Previous archive:
_BZ_MAP_MAG_17.12.26-T03-05-33.zip

Current archive:
_BZ_MAP_MAG_17.12.26-T13-35-00.zip

Comparison:

- Previous ZIP members: 1292.
- Current ZIP members: 499.
- Added files: 0.
- Removed files: 793.
- Changed common files: 3.
- Identical common files: 496.
- Identical app/ files: 337.
- Changed application files: 0.
- Changed test files: 0.

All removed files belong to the retired .saipen directory.

Only the following files changed:

- .audapack/manifest.json
- .audapack/source-provenance.txt
- _AUDAPACK_MANIFEST.json

Git HEAD remains:

5097712e228c97bb89c1bbecbe0d6f23cba41f56

No NS24 implementation is present in the supplied archive.

No NS24 ledger is present.

Handoff #89 is not present in docs/handoffs.

Determine why the previous request did not result in changes to the archived checkout.

Inspect actual agent sessions, active worktrees and current Git status where available.

Do not assume inactivity in another worktree merely because the archived checkout did not change.

Recover genuinely existing unmerged work if found.

Do not discard another worker's changes.

## 2. WAVE A — eliminate obsolete development prerequisites

Findings F90-01 and F90-02.

Priority P1.

AGENTS.md lines 21–37 still require:

`saipen start '<one-line title>' --file docs/handoffs/<name>.md --json`

This instruction is obsolete.

Update AGENTS.md and other active entrypoint instructions to reflect the current lightweight ZAICODE development workflow.

Preserve useful existing practices:

- Verbatim handoff preservation.
- SHA-256 handoff sidecars.
- Durable work tracking.
- Exact next action.
- Verification evidence.
- Disk hygiene.
- Independent reviews.

Remove obsolete mandatory external registration requirements.

Do not rewrite historical documentation to pretend the old workflow never existed.

Do not create a replacement orchestration framework inside BZ_MAP_MAG.

Preserve archived historical records.

Use a lightweight project-local work register or the currently supported project-memory integration.

Record:

- Task.
- Status.
- Implementation changes.
- Verification.
- Remaining work.
- Exact next action.

Continue immediately into Waves C and D.

Do not turn this migration into another multi-day infrastructure project.

## 3. WAVE B — align project audit contract with compact packaging

Finding F90-03.

The new AUDAPACK policy correctly excludes 794 discovered legacy files.

Compared with the previous archive, 793 legacy ZIP members disappeared.

However, .audapack/audit.json still requires:

- .saipen/evidence/suite/declaration.json
- .saipen/evidence/suite/*.json

Current AUDAPACK result:

SOURCE_REVIEW_READY=true
CONTRACT_COMPLETE=false
EVIDENCE_COMPLETE=false
PROJECT_EVIDENCE_COMPLETE=false
PROJECT_AUDIT_READY=false

Missing required evidence paths: 128.

All 128 missing evidence entries have omission reason:

saipen_retired_legacy

Update the active project evidence contract.

Retain authoritative current acceptance evidence outside retired orchestration storage.

Use existing project-owned artifacts where sufficient:

- tools/Test-Acceptance.ps1
- docs/acceptance-summary.json
- docs/EVIDENCE.md
- docs/WAVE_REGISTRY.json
- Current execution ledger
- Current release identity
- Current source and artifact hashes
- Structured test failure inventory

Preserve genuine historical evidence where available.

Migrate relevant historical receipts only when necessary and without changing their bytes or subjects.

Do not fabricate missing receipts.

Do not reintroduce the entire retired storage tree into every archive.

Do not weaken the actual acceptance suite.

The current source review is valid even though the obsolete project contract remains incomplete.

Do not let this packaging issue block product development.

## 4. WAVE C — Shader Graph user-data safety

Previous findings F89-01 through F89-04 remain unchanged.

Priority P1 HIGH.

### C1. Integrate Shader Graph dirty state

app/editor.gd:3593–3613

has_unsaved_changes() recognizes Node Studio drafts but omits Shader Graph drafts.

Protect Shader Graph user-authored changes during:

- Quit.
- Open another map.
- New map.
- Reload.
- Save and Save As.
- Recovery.
- External-change handling.

Test a clean saved map with only Shader Graph draft modifications.

Closing or replacing the document must not silently discard the draft.

### C2. Preserve drafts across layer and panel switching

app/nodes/shader_graph_studio.gd:233–259

begin() loads graph state and resets draft history.

Preserve draft identity across:

- Switching Shader Layers.
- Reopening the panel.
- Workspace changes.
- Returning to the same layer.
- Creating an uncommitted new graph.

Use document identity, document-open generation, layer UID, base graph identity and draft revision.

Require an explicit discard decision where preservation is not supported.

### C3. Recovery completeness

app/editor.gd:6400–6411

_studio_draft_record() currently serializes only Node Studio.

Extend the existing recovery representation to include Shader Graph drafts.

Support:

- Shader-only autosave.
- Combined Node and Shader drafts.
- Background publication.
- Recovery after process interruption.
- Backward-compatible historical recovery records.

Include all recoverable authored state in recovery fingerprints.

Never claim that an incomplete snapshot protects a dirty draft.

### C4. Conflict-aware commit

app/nodes/shader_graph_studio.gd:959–987

Current commit_shader_layer() updates an existing target UID or creates a new layer.

Reproduce stale-base scenarios:

- Target graph changed externally.
- Global Undo changed the target.
- Target layer removed.
- Document changed.
- Source reloaded.

Do not silently overwrite newer state.

Do not silently recreate a deleted target as an unrelated new layer.

Preserve the draft and provide an explicit conflict outcome.

Reuse the existing Node Studio merge principles where appropriate.

### C5. Verification

Use deterministic RED/GREEN tests.

Add mutation coverage for removal of dirty-state integration, draft-switch protection and stale-base checks.

Protect actual user work before expanding Shader Graph features.

## 5. WAVE D — implement Node Studio v2

Primary product development objective.

This objective has repeatedly been deferred.

Deliver an actual working multi-instance graph vertical slice.

Do not produce only another design document.

Keep the existing v1 implementation operational.

Implement:

- Versioned graph schema.
- Stable unique node instance IDs.
- Multiple instances of identical node types.
- Typed sockets.
- Explicit connections.
- Deterministic evaluation.
- Cycle rejection.
- Per-instance parameters.
- Save/reopen.
- Undo/Redo.
- Preview.
- Bake.

First practical graph:

Input Height → Noise A + Noise B → Blend → Mask → Output Height

The actual UI must support:

- Adding nodes.
- Removing nodes.
- Connecting and disconnecting sockets.
- Editing per-instance parameters.
- Moving nodes.
- Previewing results.
- Baking into the supported layer.

Reuse existing verified height-processing kernels.

Reuse proven Shader Graph UI patterns where useful.

Preserve Wintage Golden Default styling.

Do not introduce a second competing document authority.

Provide explicit v1 compatibility and deterministic migration fixtures.

Unsupported v1 graphs must remain loadable through their existing route.

Do not claim complete migration until numerical parity is demonstrated.

## 6. WAVE E — asynchronous graph evaluation

Continue after the draft lifecycle is safe.

Use:

- Immutable input snapshots.
- Document and graph revision identity.
- Latest-request coalescing.
- Bounded outstanding work.
- Safe cancellation.
- Stale-result rejection.
- Correct worker startup and shutdown handling.

Do not access mutable document state concurrently.

Measure actual preparation, evaluation and result-admission costs.

Preserve deterministic output and atomic bake.

Use Rust for a justified measured computational hotspot, not as a prerequisite for implementing the initial graph.

## 7. WAVE F — remaining runtime improvements

Preserve all NS23 Terrain Engine improvements.

Remaining findings:

F89-05: frame budget permits overshoot through indivisible work and fairness units.

F89-06: direct show_path() drains path-build jobs synchronously.

Relevant source:

app/render/terrain_view.gd:452–477
app/render/terrain_view.gd:2355–2367

Profile and improve the direct interactive path-editing route.

Preserve deterministic final geometry.

Do not starve other queues.

Avoid broad architectural rewrites without measured need.

Continue useful Layers work, including grouping and unified user interactions, where independent capacity permits.

Physical desktop benchmarks may remain NOT_RUN if the environment is unavailable.

Do not block unrelated implementation.

## 8. WAVE G — AUDAPACK maintenance note

Finding F90-04 / previous F89-07.

The new archive still contains:

git_dirty=false
git.dirty=true
source_provenance=DIRTY

Actual inspected Git state:

- Staged: 0.
- Unstaged: 0.
- Untracked: 2.

Separate inventory summary:

494 tracked + 796 untracked.

Clarify producer field semantics.

The archive inventory includes retired files in discovery accounting even though they are excluded from final packaging.

Distinguish Git status from inventory classification.

Transfer producer-owned defects to AUDAPACK separately.

Do not modify the packing engine inside BZ_MAP_MAG.

## 9. Preserve the existing valid release

Last certified implementation:

7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e

Source Digest V2:

aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c

The external auditor independently reconstructed this digest from 161 application files.

Seven available helper hashes match.

Manifest SHA-256:

449bdb4013787dd347cad8cae2cb72160ece810983980761257403a4d391f781

Historical NS23 RELEASE:

PASS=42
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

Do not rebuild or recertify unchanged application code merely because AUDAPACK generated a smaller archive.

Preserve the last known certified launch target while new implementation remains uncertified.

After actual implementation convergence, run the complete mandatory acceptance route.

Final RELEASE:

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Keep native verification and physical desktop verification distinct.

No unauthorized native launches or remote publication.

## 10. Required final result

The next archive must demonstrate actual development progress.

Required:

- Updated active AGENTS.md workflow.
- Current evidence contract independent of retired storage.
- Protected Shader Graph drafts.
- Recovery integration.
- Conflict-aware shader commits.
- Working multi-instance Node Studio vertical slice.
- Actual user-accessible graph UI.
- Relevant regression tests.
- NS24 ledger.
- Updated work register.
- Coherent implementation commit.
- Current release and verification status.

Run targeted verification while developing.

Run complete mandatory gates after implementation convergence.

Use independent reviews and repair confirmed defects.

Keep temporary builds and test artifacts outside the system drive wherever practical.

Clean agent-owned leftovers.

Do not report completion because another archive was generated.

The product must change.

QUALITY > TIME.
PRODUCT DEVELOPMENT FIRST.
PRESERVE USER WORK.
NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-90.
