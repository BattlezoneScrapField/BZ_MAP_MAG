# SAIHANDOFF-BZ_MAP_MAG-87
## NIGHT SHIFT 22 — MODE 2
### TERRAIN ENGINE, RESPONSIVE AUTHORING, PRODUCT MATURITY

PROJECT: BZ_MAP_MAG
VERSION: 0.0.1
SNAPSHOT: _BZ_MAP_MAG_15.12.26-T17-11-19.zip
POLICY: QUALITY > TIME
EXECUTION: AUTONOMOUS RECURSIVE CONVERGENCE
BASELINE: LOCAL_RELEASE_PASS / IMPLEMENTATION_DIGEST_MATCH / PUBLICATION_PENDING

## 0. Execution priorities

Continue from the actual live repository.

NS21 and the ten Night Hunt stages are complete according to the archived ledger. Do not restart them or repeat exhausted investigations.

This shift must prioritize actual editor development.

Recommended engineering attention:

- 30% Terrain Engine and map editing.
- 25% Layers and Node Studio.
- 20% runtime performance and responsiveness.
- 15% new correctness findings.
- 10% final integrated verification.

These are priorities, not time quotas.

Preserve all previous fixes, native compatibility boundaries, recovery safety and Wintage Golden Default styling.

Use centrally configured independent workers and DeepSeek where available. Allocate work according to real resource availability and dependency boundaries.

No artificial ticket-count or fixed concurrency cap.

Use targeted RED/GREEN tests during development, combined dependency-aware verification and complete mandatory final gates.

Do not publish remotely, move Git tags, launch native Battlezone or alter live user recovery data without applicable authorization.

## 1. Independently established baseline

ZIP CRC: PASS.

Archive members: 1352.

AUDAPACK admitted inventory: 1350 files, zero failed or excluded within the admitted inventory.

GDScript test files: 84.
PowerShell Test-* scripts: 32.

Archived Git HEAD:

`2f3942d822c04ee48c55c3184eadd17aaa49fdea`

Archived Git state: CLEAN.

Certified implementation:

`df454790f141308e8c0c0846631b1fd1b30e9cee`

Current certified artifact:

`df45479-df3e9f8911a4-clean-c8c203e8ff94`

Source Digest V2:

`df3e9f8911a4e6be2861114f8578886c9e72049c9d7d0b3cd4d49c60841835ab`

The external auditor independently reconstructed this digest from 161 archived application files and obtained an exact match.

Artifact digest:

`c8c203e8ff94be96bcd4c818b7a0e13b8275c78e53ac30f673cb5fe1972fb8de`

PCK:

`127e26c1da68715752d63ef588806bfec5d241c8d9e45a32a060a2265f1e3011`

EXE:

`ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`

Manifest SHA-256:

`25198b9d9582b845fbfa1a71d26249b1589a8b1f3a8ce076af2398fe683e17eb`

The external auditor verified the manifest bytes and all seven archived PowerShell helper hashes.

Compiled EXE, PCK and mesh-preview.exe are absent from the archive and were not independently verified.

NS21 canonical RELEASE:

READY_FOR_RELEASE
PASS=42
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=2

Run:

`bzmag-accept-eacb8b0a7a3e457bab93aca2eccbd4dc`

Latest mandatory INTEGRATION:

`.saipen/evidence/suite/cf60ece0538d32ac-20261215T141914191647Z.json`

PASS=39
FAIL=0
TIMEOUT=0
BLOCKED=0
SKIPPED=5
duration_s=1654.5

Receipt subject unchanged during execution.

SAIPEN state: DONE, no active task, last event 3386.

Native verification: NOT_REQUESTED.

Remote publication: PENDING.

The external audit confirms source digest equivalence, not the complete Git commit delta. Verify that locally using actual Git history.

## 2. WAVE A — production launcher correctness

Findings F87-01 through F87-03.

Priority P1.

### A1. Production entrypoint bypass

File: BZ_MAP_MAG.cmd, approximately lines 61–77.

The default launcher checks only the existence of the root EXE and PCK. It does not consume the decision of Get-LaunchRoute.ps1.

The resolver can classify the candidate as CORRUPT while the ordinary launcher still starts it.

Repair the actual production entrypoint, not only the resolver.

Required:

- One authoritative launch decision.
- Distinct certified, candidate and explicitly requested development routes.
- No silent launch of a rejected candidate.
- No silent development fallback after an integrity failure.
- Clear explanation when a candidate is missing, corrupt or uncertified.
- Preserve convenient launch with an optional map argument.
- Preserve dry-run support.
- Measure startup overhead.

Use one coherent resolver result per launch. The current certified launcher separately resolves the executable and working directory; avoid inconsistent decisions from independently read metadata.

### A2. Mandatory identity fields

File: tools/Get-LaunchRoute.ps1, approximately lines 56–104.

The current hash checks permit missing expected hashes:

`(-not [string]$summary.artifact.exeSha256) -or (...)`

An absent expected hash must not be interpreted as valid integrity.

Require valid mandatory certificate and pointer fields.

Use existing authoritative release identity and safe-path helpers where appropriate. Avoid creating a competing schema validator.

Reject malformed, incomplete or inconsistent current metadata with bounded diagnostics.

Preserve historical certificates as historical evidence without allowing unsupported historical schemas to certify current artifacts.

### A3. Exact artifact equivalence

AVAILABLE_CERTIFIED currently depends on matching buildRevision after independently checking candidate and certified metadata.

Require exact artifact identity agreement.

Compare actual EXE/PCK hashes and all other mandatory identity fields defined by the canonical certificate contract.

A build label is not proof of byte equivalence.

Verify all required runtime companion files, manifest and helper identities according to the supported release contract.

### A4. Production regression tests

Extend tools/Test-LaunchRoute.ps1 and add end-to-end entrypoint tests.

Existing fixture tests exercise the resolver but do not prove that the ordinary launcher consumes its refusal.

Required isolated fixtures:

- Valid certified artifact.
- Valid uncertified candidate.
- Missing candidate.
- Corrupt candidate.
- Missing mandatory hash.
- Malformed certificate or pointer.
- Inconsistent artifact identities.
- Equal build labels with different artifact bytes.
- Missing required companion files.
- Interrupted publication.
- Explicit development launch.

Exercise the actual CMD entrypoint in dry-run and safe isolated launch fixtures.

Use benign temporary files and isolated directories.

Verify exit codes, diagnostics and the absence of unwanted process starts.

Preserve the previous certified release while new work remains uncertified.

## 3. WAVE B — autosave concurrency and latency

Findings F87-04 and F87-06.

### B1. Deterministic stale-generation proof

File: app/core/autosave_store.gd, approximately lines 145–205.

NS21 added valuable coverage for three-way in-process contention, three independent processes, active-owner refusal and hard-killed owner reclaim.

Do not discard those tests.

The residual candidate risk concerns separate owner-file deletion and directory removal during reclaim.

Build deterministic interleaving fixtures using explicit barriers:

- Reclaimer pauses after an ownership observation.
- Another contender completes reclaim.
- A successor attempts lock acquisition.
- The delayed reclaimer resumes.
- All ownership and publication invariants remain valid.

Prove that a stale observer cannot remove a successor generation or invalidate a valid publication.

Where the existing mechanism is safe on the supported Windows filesystem, establish the exact reason with executable evidence.

If it is not safe, use a generation-safe mechanism with clearly documented filesystem assumptions.

Do not perform destructive experiments in real user recovery directories.

### B2. Full autosave transaction cost

NS21 limits lock waits on the UI thread to four probes of approximately 25 ms.

This is not a bound on the entire autosave transaction.

Profile separately:

- Source identity verification.
- Dirty-state snapshot.
- Terrain serialization.
- Object and path serialization.
- Node draft preservation.
- Content hashing.
- Compression, if applicable.
- Filesystem writes.
- Lock acquisition.
- Publication.
- Retention.
- Main-thread blocking.

Measure clean, lightly modified and heavily modified large maps.

Use a staged immutable snapshot and background worker only where ownership and consistency can be proven.

Never allow background serialization to race with mutable document state.

Preserve:

- Exact document revision identity.
- Active-gesture deferral.
- Previous good recovery slot.
- Monotonic autosave scheduling.
- Bounded retry.
- Save/recovery parity.

Do not claim asynchronous autosave merely because one sub-operation was moved off-thread.

### B3. Newly created pathless documents

NS21 intentionally skips autosave for documents without source_path.

Determine whether real user-created unsaved maps can enter this state.

If yes, consider a stable temporary project identity and recovery generation for unsaved new work.

Do not fabricate source paths or silently write into original map folders.

Preserve the existing pathless synthetic-document refusal until a proper user-document identity model is established.

## 4. WAVE C — physical desktop responsiveness

Findings F87-05 and F87-07.

Inspect:

- app/editor.gd
- _notification
- _on_child_window_focus_changed
- _display_refresh
- _frame_policy_target
- _apply_frame_policy
- _has_live_frame_work

Verify whether focus on floating panels correctly keeps the application active.

Verify refresh-rate selection for the monitor hosting the active window.

Preserve current adaptive policy:

- Unfocused: 10 FPS.
- Focused idle: 30 FPS.
- Active: display refresh or configured limit.
- Activity hysteresis: 750 ms.

Treat these as existing defaults, not immutable optimal values.

Measure and improve where supported by actual results.

The target operator uses three 100 Hz displays.

Required measurement scenarios:

- Focused idle.
- Unfocused idle.
- Floating panel focus.
- Returning from another application.
- Moving between monitors.
- 2D terrain sculpting.
- 3D terrain sculpting.
- Camera movement.
- Object placement and dragging.
- Node editing.
- Large-map refresh.
- Background indexing.
- Autosave under active editing.

Capture FPS, P50/P95/P99 frame time, longest main-thread stall, input-to-visible-update latency, process CPU, GPU load, peak memory and disk activity.

Preserve headless measurements as independent evidence.

If physical desktop access is unavailable, record NOT_RUN and continue other work. Do not claim physical verification from synthetic input events.

## 5. WAVE D — Terrain Engine

Primary product development workstream.

The previous shift explicitly left terrain brush frame budgeting and dirty-region incremental updates unfinished.

Start by mapping the existing terrain editing pipeline.

Trace:

- User input.
- Brush sampling.
- Height or material mutation.
- Dirty-region generation.
- Terrain chunk invalidation.
- CPU geometry update.
- GPU upload.
- Visible frame.
- Undo transaction.
- Native export.

Profile existing large-map paths before modifying architecture.

### D1. Brush responsiveness

Improve:

- Raise/lower.
- Flatten.
- Smooth.
- Shape application.
- Texture painting.
- Color painting.
- Layer-mask painting.
- Brush falloff and strength.
- Continuous strokes.

Avoid performing unnecessary complete terrain rebuilds during individual brush samples.

Use bounded work scheduling, dirty-region coalescing and incremental chunk invalidation where justified.

Do not make final brush output dependent on monitor FPS.

Verify stroke parity across different frame rates and input-event frequencies.

Preserve undo semantics and deterministic native output.

### D2. Dirty-region correctness

Establish explicit region ownership and update dependencies.

Include:

- Terrain heights.
- Normals.
- Chunk borders.
- Neighbor dependencies.
- Materials.
- Water intersections.
- Grid and wireframe overlays.
- Top View.
- 3D View.
- Layer previews.

An optimized partial update must produce the same final output as a complete reference rebuild.

Test border brushes, overlapping dirty regions, rapid repeated edits and interrupted work.

### D3. Large-map scaling

Benchmark representative existing small, medium and large fixtures.

Use real supported terrain sizes and existing native compatibility limits.

Measure memory amplification from:

- Full array copies.
- Undo history.
- Layer composition.
- Preview buffers.
- Merge snapshots.
- Chunk geometry.
- Texture buffers.

Prefer bounded, sparse and incremental work where parity is demonstrated.

Avoid introducing hidden native format restrictions for performance convenience.

## 6. WAVE E — Layers workflow

Advance the existing Color and Shape Layers architecture toward a coherent DCC-style workflow.

Inventory implemented, partial and missing capabilities before coding.

Prioritize:

- Layer ordering and grouping.
- Visibility.
- Solo.
- Opacity.
- Masks.
- Layer selection.
- Layer duplication.
- Clear rename/delete semantics.
- Attributes panel.
- Immediate preview feedback.
- Undo and redo.
- Save/reopen persistence.
- Native export boundaries.

The application should have one document authority.

UI controls, Top View, 3D View and Node Studio must reflect the same authoritative layer state.

Avoid parallel incompatible layer systems.

Preserve the Wintage Golden Default design system and existing workspace architecture.

Distinguish editor-only effects from native-compatible baked results.

Do not silently remove unsupported effects during export.

## 7. WAVE F — Node Studio

Develop Node Studio as an actual useful procedural authoring environment, not merely a demonstration graph.

Audit current node inventory and graph evaluation architecture.

Prioritize:

- Clear typed sockets.
- Connection compatibility.
- Cycle refusal.
- Deterministic evaluation.
- Dependency-aware reevaluation.
- Local preview invalidation.
- Preview cancellation.
- Responsive parameter editing.
- Undoable graph edits.
- Deterministic baking into supported layers.
- Save and recovery.

Improve node graph interaction without rebuilding the complete graph for every parameter change unless necessary.

Cache only where the complete dependency identity can be established.

Rapid input must not accumulate obsolete preview tasks.

An outdated preview result must not overwrite a newer graph revision.

Baking must remain a coherent document transaction.

Preserve reproducible graph output and native export parity.

## 8. WAVE G — object and environment authoring

Continue practical user-facing workflows.

Object Browser:

- Preserve NEW versus BIN evidence distinction.
- Responsive search and filters.
- Selection and preview.
- Placement.
- Transform controls.
- Duplicate.
- Delete.
- Multi-object manipulation where supported.
- Undo and redo.

Environment:

- Water.
- Fog.
- Lighting.
- Weather.
- Terrain materials.
- SKY settings.

Preserve all established native format boundaries.

Eight supported SKY writes remain supported.

Unknown chunks remain byte-preserved until genuine evidence permits additional writing.

Do not invent unsupported ObjectSpawn, WpnPower, Sound Point or compound-object layouts.

Do not repeat exhausted native corpus searches without new data or a new method.

## 9. WAVE H — real user journeys

Expand actual product interaction coverage.

Walk the complete editor workflow:

New map → profile → terrain → layers → procedural graph → objects → mission paths → environment → save → close → reopen → validation → export → reimport.

Where possible, exercise real control activation, keyboard/mouse interaction and GPU rendering.

Validate at supported window sizes including 1120×690, 1280×720 and 1920×1080.

Inspect:

- Workspace switching.
- Dock collapse and resizing.
- Floating panels.
- Viewport maximization.
- Top View usability.
- Attributes controls.
- Clear disabled-action reasons.
- Recovery navigation.
- Error diagnostics.

A user should be able to understand the editor without reading its source code or acceptance ledger.

Preserve separate maturity labels:

MODEL_VERIFIED
SYNTHETIC_GUI_VERIFIED
GPU_RENDER_VERIFIED
PHYSICAL_DESKTOP_VERIFIED
NATIVE_ENGINE_VERIFIED

Never promote one into another by implication.

## 10. WAVE I — performance measurement

Historical observed summed PASS durations:

NS19: 1828.8 s.
NS20: 1505.4 s.
NS21: 1448.1 s.

These establish historical observations, not controlled causal acceleration.

NS21 packaged headless idle:

Before: 20.62% of one CPU core, 198 MB WS.
After: 1.95% of one CPU core, 197 MB WS.
Measurement window: 20 seconds.

Preserve idle gains while improving active performance.

Prioritize product runtime performance over repeated harness-only optimization.

Use controlled alternating before/after trials with equivalent fixtures, resource conditions and rendering modes.

Record median, dispersion and worst observed stalls.

Require full output parity.

Do not reduce existing oracle coverage.

For long-session tests, record real elapsed duration and memory trend rather than extrapolating a leak-free claim from a short run.

## 11. WAVE J — RUST FIRST

Consult the maintained rust-anything dependency through the existing SAIPEN integration where available.

Prefer Rust for justified new native computational components.

Potential admission candidates:

- Sparse terrain transformations.
- Large-array processing.
- Deterministic brush evaluation.
- Terrain merge computation.
- Binary decoding.
- Asset indexing.

Do not rewrite the entire Godot editor.

A migration requires:

- Actual measured hotspot.
- Bridge and serialization overhead.
- Deterministic parity.
- Float precision parity.
- Native binary compatibility.
- Windows deployment.
- Failure handling.
- Fallback.
- Rollback.
- Measurable benefit beyond variance.

If a candidate does not qualify, preserve the current implementation and proceed with other improvements.

## 12. WAVE K — certification and release identity

Keep the existing NS21 release certificate immutable.

New implementation changes require new verification.

Complete coherent local implementation commits, then build the intended clean subject.

Run final mandatory INTEGRATION.

Run canonical RELEASE:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000
```

Require:

- Exact current source and artifact identity.
- All mandatory stages.
- Valid graphics evidence.
- No unknown stage names.
- No structural verdict defects.
- No stale certificate inheritance.
- No weakened mutation witnesses.
- Actual production launcher coverage.

Keep native game verification separate and authorized.

Do not move remote tags, push or publish without authorization.

The existing v0.0.1 tag must not be silently moved.

## 13. WAVE L — independent recursive reviews

Review I: document and terrain correctness.

Inspect dirty-region dependencies, deterministic brush output, layer authority, undo, save/recovery and native exports.

Review II: runtime performance.

Inspect main-thread stalls, queue backlogs, allocation peaks, GPU uploads, frame policy, autosave cost and long-session behavior.

Review III: launcher and recovery safety.

Inspect mandatory identity fields, production entrypoint decisions, transactional publication, exact artifact equivalence and generation-safe locking.

Review IV: user experience.

Inspect beginner workflow, workspace behavior, viewport responsiveness, visual consistency and actual usefulness of newly added features.

Review V: verification truth.

Inspect evidence subjects, mutation witnesses, missing stages, native limitations, physical desktop limitations and current-state documentation.

Repair confirmed defects, repeat affected verification and perform complete final gates.

Do not reopen previously closed investigations without new evidence.

## 14. Protocol and evidence continuity

Preserve the NS21 Wave Registry authority.

Retain corrected F85 and F86 dispositions.

Do not fabricate LOG-002 or reconstruct missing sealed historical events.

Keep SAIPEN_HISTORY_PARTIAL_ACCEPTED independent from product readiness.

Preserve BZNTools pinned provenance and documented exclusion boundary.

Reopen the dependency assessment only if new implementation work begins using it.

Route central SAIPEN and AUDAPACK defects to their owning projects rather than implementing local replacement engines.

Do not place scratch files, temporary mutants or unneeded probe outputs in the repository root.

## 15. Final deliverables

- docs/NIGHT_SHIFT_22_LEDGER.md
- F87-01 through F87-07 disposition table.
- Updated docs/EVIDENCE.md.
- Updated docs/PERFORMANCE_METRICS.md.
- Updated docs/LAYER_CAPABILITY_MATRIX.md.
- Updated docs/EDITOR_PARITY.md.
- Updated docs/ORACLE_REGISTRY.md.
- Updated docs/acceptance-summary.json.
- Updated docs/ROADMAP_BZMAG_CHECKPOINT.md.
- Updated Wave Registry and AUDAPACK evidence contract.
- Terrain Engine before/after evidence.
- Actual user-visible feature inventory.
- Residual capability and verification limitations.
- Current exact release identity.

The final report must distinguish:

- Implemented features.
- Verified fixes.
- Measured runtime improvements.
- Hypotheses requiring further reproduction.
- Certified artifact.
- Native verification.
- Physical desktop verification.
- Remote publication.

Do not declare success solely because the acceptance framework improved.

Deliver a better map editor.

QUALITY > TIME.
RUST FIRST WHERE JUSTIFIED.
AUTONOMOUS RECURSIVE CONVERGENCE.
PRESERVE NATIVE COMPATIBILITY.
NO FALSE GREEN.

END OF SAIHANDOFF-BZ_MAP_MAG-87.