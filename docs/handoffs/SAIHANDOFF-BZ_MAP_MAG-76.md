# SAIHANDOFF 2 — BZ_MAP_MAG
## NIGHT SHIFT 11 — RECOVERY SAFETY, NATIVE PACKAGE RESOLUTION & PRODUCT MATURITY

**MODE:** 2 / Autonomous Night Shift  
**POLICY:** QUALITY > TIME  
**EXECUTION:** Continuous autonomous convergence  
**PARALLELISM:** Up to four genuine coordinated engineering jobs  
**AUDIT BASELINE:** 2026-12-06 22:34

## 0. Mission

Night Shift 10 delivered substantial engineering progress:

- Integrated Merge Dock.
- Measured merge memory on 512, 1024 and 2048 sample grids.
- Non-destructive recovery lock release.
- Recovery storage inventory.
- Portable bundle export.
- Explicit operator-confirmed retention commands.
- Independent Graph Studio draft recovery witness.
- Merged object/path recovery without live original sources.
- Per-subject validator cache authority.
- Keyed cache response authentication.
- Green 31-stage synthetic RELEASE.

Preserve these improvements.

However, independently actionable obligations remain.

A new external audit has identified a critical retention safety defect and several additional recovery-tool integrity issues.

Prioritize user-data safety, then resume actual map-editor development.

Do not simply report that `saipen continue` is idle.

## 1. Verified external baseline

Archive:

`_BZ_MAP_MAG_06.12.26-T22-34-08.zip`

SHA-256:

`7e90a4d1323a47d6dbbb7596355256750ce4372c9ff965e7645770d12d4bb44c`

Compared directly against:

`_BZ_MAP_MAG_06.12.26-T16-37-05.zip`

Results:

- 901 ZIP entries.
- 13 added paths.
- 18 changed files.
- Zero deleted paths.
- 899/899 inventory files independently verified by size and SHA-256.
- Zero CRC failures.
- Zero inventory mismatches.

Archived Git HEAD:

`ff089fff4542c710cb47ff249bf76485dfcdb625`

Manifest reports clean Git state.

Changed production application modules:

- `app/bridge/snapshots.gd`
- `app/editor.gd`
- `app/ui/dock_layout.gd`
- `app/ui/merge_dialog.gd`

New recovery tools:

- `tools/Get-RecoveryStorageInventory.ps1`
- `tools/RecoveryBundle.ps1`
- `tools/Test-RecoveryStorage.ps1`
- `tools/Test-RecoveryBundle.ps1`

New focused oracles:

- `app/tests/merge_memory.gd`
- `app/tests/merge_recovery.gd`
- `app/tests/recovery_validation.gd`

The full previous handoff is preserved at:

`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-75.md`

Size: 29,020 bytes.

SHA-256:

`39866c3970c3e85dbf23639031de931b10c7edf38b6638b563dd6d0d0bfd0713`

Its sidecar matches the independently calculated digest.

Preserve this new handoff verbatim using the established full-source contract.

## 2. Lifecycle

Archived STATE:

- Phase DONE.
- Active task none.
- TODO empty.
- DOING empty.
- Blocker none at campaign level.
- Last event E-1702.

T-107, T-108, T-110 and T-114 through T-119 are formally DONE.

T-109 and T-120 are BLOCKED.

Historical T-90 and T-94 remain subject to their existing external limitations.

Use sanctioned SAIPEN operations to register new actionable work.

Do not fabricate ticket IDs or rewrite completed historical lifecycle records.

Separate unfinished implementation from genuinely operator-controlled actions.

A generic VERIFIED requirement or green RELEASE is not evidence that an absent capability has been implemented.

## 3. Mandatory safety and authority boundaries

Do not modify, migrate, prune or garbage-collect existing user recovery material without applicable authorization.

Develop and test new storage mechanisms using disposable fixtures and isolated test stores.

A lack of authorization to delete existing user data must not prevent implementation of a safe future storage architecture.

Do not interpret this handoff as permission to execute destructive migration against live data.

Real Battlezone Combat Commander execution remains explicit operator opt-in only.

Do not automatically launch the game.

Do not use:

- `-IncludeGame`
- `-RequireGame`
- `-Level GAME`

Do not interfere with existing operator-owned processes.

Do not reboot the user's machine to satisfy historical R068.

Offline native inspection, serialization, fixture construction, export/reimport and synthetic verification remain authorized.

Preserve accepted-history semantics.

Do not reconstruct missing history or reopen exhausted T-90/E-134 investigations.

Do not publish externally without applicable authorization.

## 4. P0 — retention can remove the only complete recovery

Inspect:

`tools/RecoveryBundle.ps1:110–158`

Current retention processing groups every recovery artifact by source and sorts all entries by LastWriteTimeUtc.

The first Keep entries become protected regardless of whether they represent complete, partial or failed recoveries.

Non-complete artifacts are independently protected, but still consume the positional Keep allowance.

Example:

- Newest artifact: PARTIAL.
- Second newest: FAILED.
- Oldest artifact: the only genuinely COMPLETE recovery.
- Keep = 1 or 2.

The only complete recovery becomes a pruning candidate.

The same defect is possible with Keep = 3 when three newer incomplete artifacts precede the sole complete recovery.

This violates the documented protection contract.

### A1. Immediate containment

Prevent unsafe destructive pruning.

Until the corrected implementation has passed independent adversarial tests, do not run the existing Apply/Confirm pruning route against real recovery data.

Keep non-destructive inventory available.

### A2. Correct retention semantics

Partition artifacts into independently validated classes before calculating retention.

Preserve:

- Latest genuinely recoverable complete state for each document.
- Last independently recoverable unsaved state.
- At least Keep verified complete recoveries where available.
- Partial and corrupt artifacts pending appropriate explicit handling.
- Manual project artifacts.
- Explicit retain markers.
- Active document dependencies.

Incomplete artifacts must not consume the complete-recovery retention allowance.

Do not trust a JSON classification string as proof of recoverability.

Use canonical recovery validation or an independently justified equivalent.

Group by verified document/source identity.

Missing or ambiguous source identities must fail closed.

A retained artifact must not count as a valid replacement merely because its filename is newer.

### A3. Deterministic RED/GREEN witnesses

Test:

- Keep=1, newer partial, older sole complete.
- Keep=2, newer failed and partial, older sole complete.
- Keep=3, three newer incomplete artifacts.
- Newest artifact claims COMPLETE but has a missing blob.
- Newest artifact claims COMPLETE but has a corrupt blob.
- Multiple document identities.
- Missing source identity.
- Manual project with a recovery-like filename.
- Explicit retention marker added after planning.
- Active recovery publication during pruning.
- Artifact replacement between inventory and apply.
- Failed deletion.
- Interrupted pruning.

Require the last independently recoverable complete state to survive every case.

## 5. P1 — recovery inventory integrity

Inspect:

`tools/Get-RecoveryStorageInventory.ps1:87–120`

The current SHA-256 cache is keyed by declared digest alone.

Two physically distinct files can claim the same digest name and size.

Hashing the first file does not establish the identity of the second.

### A4. Independent blob verification

Reproduce:

- Two separate sidecar folders.
- Same declared digest.
- Same file length.
- One correct payload.
- One corrupt payload.

The corrupt payload must be identified independently.

Cache verification only by a justified physical file identity and stable observation, or hash every independently stored blob.

Do not use the digest filename as proof of content.

Distinguish:

- Logical referenced bytes.
- Unique verified content.
- Duplicate physical payload bytes.
- Actual filesystem allocation.
- Unverified or corrupt material.

Do not describe content-based arithmetic as exact physical storage measurement.

### A5. Cleanup ownership and containment

The new PowerShell recovery tools do not inherit all the protections of the GDScript recovery publisher.

Verify:

- Canonical owning artifact identity.
- Exact expected sidecar folder.
- Reparse-point refusal on all relevant ancestors.
- Junction substitution.
- 8.3 aliases.
- Foreign folders.
- Multiple manifests claiming one folder.
- Unexpected entries.
- Active writer ownership.
- Manifest replacement after planning.

Do not authorize removal based solely on a COMPLETE prefix and a lexically safe leaf name.

Revalidate identity and references immediately before any authorized deletion.

Fail closed on uncertain ownership.

Use disposable fixtures only.

## 6. P1 — complete portable recovery bundles

`tools/RecoveryBundle.ps1` currently exposes Export and Prune.

It does not expose a dedicated verified Import operation.

### A6. Verified export

Require canonical recovery classification before export.

Distinguish:

- COMPLETE_INDEPENDENT.
- COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES.
- PARTIAL.
- FAILED.

A COMPLETE edit-state artifact with external dependencies must not be presented as a fully self-contained native export bundle.

Record required external dependencies explicitly.

Validate source and destination physical containment.

Copy into private staging.

Verify every copied destination blob by size and SHA-256.

Verify the copied artifact's exact identity.

Publish the bundle manifest only after destination verification succeeds.

Handle interrupted and failed exports without reporting a complete bundle.

### A7. Verified import

Implement:

- Bundle inspection.
- Exact manifest verification.
- Artifact identity verification.
- Blob identity verification.
- Dependency report.
- Safe import into an isolated destination.
- Independent recovery without original source files where supported.
- Native export/reimport.

Test tampered bundle.json, corrupted blobs, missing blobs, unexpected members, interrupted copying and destination collisions.

Never overwrite an existing user project implicitly.

## 7. T-120 — separate development from destructive migration

The merged object/path recovery witness is useful and must be preserved.

Recorded result:

- 18 PASS.
- FAILURES 0.
- Live original source directory removed in a test fixture.
- Local effective object transform restored.
- Adopted external object restored by native pointer.
- Local path sequence restored.
- Native export/reimport successful.

However, `merge_recovery.gd` invokes `save_recovery_snapshot()` directly.

It proves recovery publication and restoration, not the entire automatic Editor autosave scheduling and discovery workflow.

Add actual production `autosave_now`, discovery and open-recovered-autosave witnesses where applicable.

### A8. Shared immutable baseline store

Develop a new isolated content-addressed recovery-store implementation.

Do not migrate existing live recovery data.

Require:

- Immutable verified blob identities.
- Durable reference manifests.
- Crash-safe publication.
- Concurrent readers and writers.
- Active dependency tracking.
- Conservative garbage collection planning.
- Portable bundle integration.
- Explicitly retained snapshots.
- Logical and physical storage measurement.

Test against disposable generated data.

Use a staged, opt-in migration design with dry-run reports and rollback.

Actual migration and destructive garbage collection of existing user data remain separately controlled.

Prefer Rust for a justified new standalone native helper where it improves reliable filesystem ownership, process locking or physical identity handling.

Do not rewrite working Godot or PowerShell components merely to satisfy a language preference.

Behavioral parity and native compatibility remain mandatory.

### A9. Unified validation remains incomplete

`app/formats/recovery_state.gd` and `app/core/map_document.gd` did not change in this increment.

Inspect:

`recovery_state.gd:447–468`

`map_document.gd:447–468`

The classifier still treats baselineIdentity as optional and does not visibly perform the same original-manifest validation as the loader.

The new positive recovery-validation witness does not eliminate these differing source paths.

Implement or establish one authoritative validation contract for:

- Current-schema recovery artifacts.
- Explicit legacy artifacts.
- Classifier.
- Loader.
- Writer read-back.
- Reload guard.
- Recovery discovery.
- Bundle verification.
- Retention.
- Export eligibility.

Test missing mandatory identity fields, original manifest disagreement, malformed classifications and oversized artifacts.

Do not allow a modern malformed artifact to gain complete-recovery authority by omitting required fields.

### A10. Graph Studio draft recovery

Preserve the newly added isolated embedded-draft recovery witness.

Inspect:

`snapshots.gd:649`

`editor.gd:3604–3611`

Writer read-back still calculates a fingerprint using the original supplied studio_draft.

Change the independent writer verification to use the actually reconstructed draft.

The editor also offers external draft_payload before the embedded recovered draft.

When both are valid but different, only one is offered.

Implement an explicit comparison and selection mechanism.

Preserve both underlying drafts until the user deliberately resolves them.

Do not silently substitute one draft for another.

### A11. Coherent native observation

The existing witness changes a TER member after Document.open and verifies refusal at save/export.

This is valuable but does not exercise a change between individual package member reads.

Add deterministic inter-read mutation witnesses.

Establish a bounded coherent observation or detection/retry contract.

Do not promise impossible atomicity against arbitrary uncooperative writers.

## 8. T-109 — native package resolution and authoring

Do not fabricate a new serializer without evidence.

The latest scout examined Brave 1196 and a limited set of installed maps.

Brave contains eight observed ODF classes, of which ivscout_vsr is the remaining unregistered unit/Craft class.

Other candidate missions could not be opened as same-stem packages.

This is not evidence that every installed Stock/VSR/VRV authoring class has been exhausted.

### B1. Investigate actual native resource references

Study the existing native package resolver and genuine reference maps with differently named BZN/TRN/INF/TER resources.

Establish:

- Which resources are explicitly referenced.
- Native lookup rules.
- Mod precedence.
- Relative paths.
- Same-stem fallback rules.
- Missing resource behavior.
- Ambiguous resource behavior.

Do not assume all valid native mission packages use one common stem.

Do not silently bind a similarly named but unrelated terrain.

Begin with read-only project reference assets and known game/mod installation locations already within the established project scope.

Do not perform an indiscriminate scan of unrelated user drives.

### B2. Product package-resolution capability

Where the native semantics are established, implement safe support for valid differing-stem packages.

Require:

- Correct reference discovery.
- Explicit missing-resource diagnostics.
- Ambiguity refusal.
- Native package identity.
- Watcher membership consistency.
- Recovery.
- Save/reopen.
- Native export/reimport.

Do not rename native resources automatically without establishing their reference semantics.

### B3. Additional native authoring

Use the expanded valid reference corpus to identify new useful classes.

Prioritize actual mission authoring.

For each selected class establish:

- Native record boundaries.
- Mandatory fields.
- Pointer identity.
- Reference semantics.
- Class-specific constraints.
- Actual independent reference records.
- Byte-level reconstruction.
- Per-version admission.

Integrate verified functionality into normal Object Browser and Attributes workflows.

Verify create/edit/duplicate/delete/undo/save/native export.

If no additional class can be established, continue independently actionable package-resolution, object insertion, path membership or environment improvements.

Do not repeatedly search the same exhausted reference set.

Preserve existing native SKY, fog, lighting and WAT authoring.

Do not invent unsupported environment fields.

## 9. Integrated Merge Workspace completion

T-108 successfully moved the existing merge interface into the right-bottom dock.

Preserve this architecture and its 242-PASS production UI witness.

Do not create another standalone dialog.

### C1. Decision-preserving Recheck

Inspect:

`app/ui/merge_dialog.gd:377–378`

Refresh still clears all decisions.

Implement preservation only when the exact underlying conflict remains valid.

Bind preservation to:

- Document identity.
- Native semantic category.
- Stable sample/object/path identity.
- Original value.
- Local value.
- External value.
- Relevant subject identities.

Invalidate changed conflicts.

Preserve unchanged verified decisions.

Test unchanged Recheck, changed values, removed conflicts, new conflicts, reordered native objects/paths and changed dependency identity.

Do not reuse decisions solely because a key or sample index matches.

### C2. Composed visual preview

Implement actual non-destructive Original/Local/External comparison and composed merged preview.

Include:

- Height.
- RGB.
- Materials.
- Procedural contributions where supported.
- Native object transforms.
- Native path sequences.

Do not mutate live document state merely to preview a candidate.

Preserve all existing layers and unsaved authoring state.

The current cross-channel texture-ID/coverage dependency guard must remain until explicit safe resolution is supported.

Implement meaningful dependency conflicts and user decisions where native semantics permit.

Do not conflate merged plan arrays with an actual viewport preview.

### C3. Graphical evidence

The existing GPU workspace screenshots do not independently establish conflict heatmap pixel correctness.

Add actual rendered witnesses for:

- Height/RGB/material conflicts.
- Mixed conflicts.
- Partial resolutions.
- Local/external decisions.
- Selection boundaries.
- Category filtering.
- Opacity and visibility.
- Overlay removal.
- Object/path focus.
- Relevant theme and DPI configurations.

Preserve Golden Default Wintage, all other themes, integrated layers/attributes/viewport, suitable sliders, Houdini-style precision and minimal unnecessary windows.

## 10. Validator cache residual integrity

Preserve T-118 and T-119.

The ordering defect is materially repaired.

The keyed HMAC is stronger than an ordinary response checksum.

However, DPAPI CurrentUser does not establish isolation from every process running under the same Windows account.

Define the supported trust model accurately.

Do not claim universal cache authenticity.

### D1. Test-only bounded Workshop authority

The environment override:

`BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP=1`

allows bounded Workshop identity to become eligible.

Enforce its test-only nature.

Do not permit an incomplete Workshop observation to grant production authority merely because an inherited environment variable is present.

Test the actual production entrypoint under inherited override conditions.

### D2. Observation and publication consistency

Investigate:

- Dependency changes after subject-key construction.
- Dependency changes during validation.
- Result publication after subject change.
- Concurrent first-time HMAC key creation.
- Key replacement.
- Missing or unreadable key.
- Stale cache entries.

Require coherent subject identity before authoritative cache publication.

Retain uncached validation when authority is uncertain.

## 11. Performance continuation

Latest isolated memory observations:

| Grid | Peak RSS MiB | Preview ms | Commit ms |
|---|---:|---:|---:|
| 512² | 183.1 | 164 | 253 |
| 1024² | 183.0 | 723 | 808 |
| 2048² | 374.6 | 2927 | 3696 |

These fixtures contain one local and one external height edit.

They do not establish dense-conflict, material-rich or full interactive editor peak memory.

Expand actual measurements:

- Dense mixed Height/RGB/material conflicts.
- Object/path conflicts.
- Repeated merges.
- Undo/Redo history growth.
- Memory after closure.
- GPU resources.
- Actual Blend brush uploads.
- First visually updated frame.
- Main-thread stalls.

The latest Playtest Assets stage required 336.9 seconds.

Profile actual validation, recursive dependency enumeration, hashing, cache-adversarial fixtures, service startup and process waits separately.

Optimize genuine repeated work.

Do not weaken mandatory behavioral verification.

Do not increase timeout and call it optimization.

Objectives remain:

- Draft Safety approximately 45–60 seconds.
- FAST approximately 2–3 minutes.
- Routine INTEGRATION below 8 minutes.
- Responsive large-map editing.
- Bounded process memory.

## 12. Preserve acceptance truth

Latest lifecycle-certified clean subject:

`c0363b1`

Artifact:

`c0363b1-a9d3bbed685d-clean-b769a90efc36`

Source digest:

`a9d3bbed685d496f9b9068e4402385acd0831e42cbaec7da74e7b8ad8c35a5b5`

Artifact digest:

`b769a90efc36693f1ba64e3a309c46f00b8a7e6de6cf5e4b045eadb9b3a89dca`

PCK:

`ea1f95ef89618f2ae10edaa3b6e71462fdf9bbc7fae27dbca1f3186273e97b23`

Helpers digest:

`609ed6609d8644a5779c75ee396dd60b086d393acdcd3fc2dcd535d8e7e4b50c`

Run:

`bzmag-accept-ee749bcd5b5a42cc8e3e4dd88f863f1c`

Master log SHA-256:

`5C4835E2AF9D16F595EB601A863324B1F20AE1D618FF4233C916700662A43B0E`

Reported:

- READY_FOR_RELEASE.
- Exit 0.
- 31 PASS.
- Zero FAIL.
- Zero TIMEOUT.
- Zero BLOCKED.
- Two reason-coded GAME skips.
- Wall time 21m50s.
- Summed stage time 1309.3s.

The later-positioned documentation entry for `194b613` describes an earlier certificate.

Use lifecycle order, actual artifact identity and exact source/tool digests rather than document section position.

Current archived HEAD is ff089ff.

Establish actual current subject equivalence before inheriting the certificate.

The audit archive does not contain actual EXE/PCK binaries.

## 13. Engineering structure

Use up to four genuine coordinated jobs where supported.

Job A — P0/P1 recovery safety, bundle integrity and isolated shared-store implementation.

Job B — native package resolution and additional actual authoring capabilities.

Job C — Integrated Merge Workspace completion and visual comparison.

Job D — validator cache integrity, measured performance and independent review.

Critical user-data integrity findings take priority.

Do not indefinitely serialize unrelated product development behind a storage migration approval.

Coordinate overlapping files and shared native semantics.

Serialize shared Godot import state, root publication, release-store mutation and build outputs.

Never fabricate parallel execution evidence.

## 14. Integrated verification

Reproduce the retention defect first.

Repair confirmed critical integrity findings.

Execute focused RED/GREEN tests.

Implement meaningful native editor functionality.

Complete independent review and integrate changes.

Build the exact clean distribution.

Execute canonical synthetic RELEASE:

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Do not add GAME switches.

Current inventory requires 31 synthetic stages and permits two explicitly reason-coded GAME skips.

Require:

- READY_FOR_RELEASE.
- Exit 0.
- Zero FAIL.
- Zero TIMEOUT.
- Zero BLOCKED.
- Zero required SKIPPED.
- Exact verified artifact identity.
- Valid publication graph.
- Last complete recovery always protected.
- No cross-file false hash verification.
- No uncertain filesystem deletion.
- No false portable-bundle completeness.
- No silently discarded Graph Studio draft.
- No stale retained merge decisions.
- Native offline round-trip.
- Separate honest native-runtime status.

Do not execute destructive migration or retention against existing user recovery material as part of routine acceptance.

## 15. Recursive independent A1/A2/A3 review

A1 — Technical correctness:

Retention classification, exact physical identity, native resource resolution, recovery ownership, cache authority and transaction safety.

A2 — Product experience:

Additional map-authoring capabilities, valid differently named native resources, integrated merge preview, portable recovery and responsive Wintage interaction.

A3 — Independent adversarial verification:

Newest partial versus oldest sole complete recovery, duplicate digest filenames with corrupted content, bundle interruption, junction substitution, active readers/writers, conflicting drafts, stale Recheck decisions and incomplete dependency authority.

Every confirmed actionable finding returns to implementation.

Repeat until convergence.

## 16. Autonomous continuation

Do not stop because:

- Night Shift 10 formally finished.
- T-109 lacks a new same-stem fixture.
- Existing recovery migration requires authorization.
- One focused oracle passes.
- One engineering lane finishes.
- The previous RELEASE was green.
- Historical T-94 remains operator-blocked.
- Context compaction is necessary.

Persist durable continuation state.

Separate genuinely blocked operations from independently actionable engineering.

Do not request repetitive operator confirmation for ordinary authorized development.

Final reporting must identify:

- Actual new editor-facing functionality.
- Native package-resolution scope.
- Additional native authoring support.
- Last-complete recovery protection.
- Verified bundle export/import.
- Shared-store implementation and migration boundaries.
- Independent Graph Studio recovery.
- Integrated preview scope.
- Actual graphical witnesses.
- Peak memory and comparative performance.
- Exact verified current distribution.
- Separate native-runtime status.
- Honest outstanding obligations.

NEVER PRUNE THE LAST COMPLETE RECOVERY.

A DIGEST NAME IS NOT CONTENT VERIFICATION.

DESTRUCTIVE MIGRATION AUTHORITY IS NOT DEVELOPMENT AUTHORITY.

BUILD THE MAP EDITOR, NOT ONLY ITS INFRASTRUCTURE.

FULL SOURCE SEMANTICS > GENERIC VERIFIED STATUS.

USER DATA SAFETY > CONVENIENCE.

REAL BZCC IS EXPLICIT OPT-IN ONLY.

QUALITY > TIME.

PROOF > STATUS.

Start Night Shift 11 and continue immediately.