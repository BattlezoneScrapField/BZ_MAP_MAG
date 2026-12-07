# SAIHANDOFF 2 — BZ_MAP_MAG
## NIGHT SHIFT 12 — SHARED RECOVERY INTEGRITY, PRODUCT COMPLETION & AUTONOMOUS PERFORMANCE

MODE: 2 / Autonomous Night Shift
POLICY: QUALITY > TIME
AUDIT BASELINE: 2026-12-07 23:35
EXECUTION: Continuous autonomous convergence

## 0. Mission

Preserve the substantial Night Shift 11 improvements:

- Correct complete-recovery retention slots.
- Independent blob verification.
- Canonical recovery loader validation.
- Verified bundle export/import.
- Unified recovery identity checks.
- Independent Graph Studio reconstruction and explicit draft choice.
- Inter-read native package mutation detection.
- Isolated content-addressed recovery store.
- Decision-preserving Recheck.
- Composed terrain and native-object preview.
- Actual rendered witnesses.
- Validator cache publication coherence.
- GPU/frame-time measurement infrastructure.
- Green 31-stage synthetic RELEASE.

Do not reimplement completed functionality.

Resolve concrete new integrity findings and continue independently actionable product development.

The current idle board is not evidence that the full mission is complete.

## 1. Verified external baseline

Archive:

`_BZ_MAP_MAG_07.12.26-T23-35-12.zip`

SHA-256:

`5c5c027c181b689251978faf40f144537bbe20dcbc8619ddf69d82b0b85bd7b5`

Compared directly against:

`_BZ_MAP_MAG_06.12.26-T22-52-26.zip`

Results:

- 927 ZIP entries.
- 24 added paths.
- 29 changed files.
- Zero removed paths.
- 925/925 inventory files verified by SHA-256 and size.
- Zero CRC failures.
- Zero inventory mismatches.

Archived HEAD:

`afb8353c1871adfa790eeca38a6d43e5f8368cdc`

Manifest reports git_dirty=false.

Full Night Shift 11 handoff:

`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-76.md`

Size: 26352 bytes.

SHA-256:

`20401fc900555f377252d3798550585bf221adb56d4b6401fe9c49c88d6a4568`

The complete handoff is present verbatim inside SRC-046.

Preserve this new continuation using the established full-file source contract.

## 2. Lifecycle and autonomous authority

Current archived state:

- Phase DONE.
- Active task none.
- Last event E-1808.
- TODO empty.
- DOING empty.
- SRC-046: one UNKNOWN requirement containing the full mission.

Completed:

- T-122.
- T-123.
- T-124.
- T-126.
- T-127.
- T-129.
- T-130.

Blocked:

- T-121.
- T-125.
- T-128.
- T-120.
- T-109.
- Historical T-94 and T-90.

Use sanctioned SAIPEN intake and ticket operations.

Register the new confirmed and suspected findings as actionable engineering work.

Do not manually forge lifecycle records.

Separate genuine operator-controlled operations from ordinary implementation.

The following do not require new product-direction confirmation:

- Non-destructive engineering redesign.
- Stronger verification.
- Performance profiling.
- Safe test-harness restructuring.
- Disposable-fixture development.
- Native package investigation within established project scope.
- Additional native capabilities supported by evidence.

Do not infer authorization to delete existing user recovery material.

Do not weaken mandatory verification.

## 3. P0 — shared-store concurrent rollback

Inspect:

`tools/RecoveryStore.ps1:221–281`

`Publish-Snapshot()` publishes immutable blobs and objects, then records their paths in `$created`.

Its exception handler deletes every created file.

Once published, a blob or artifact object may already have been adopted by another concurrent writer.

Construct deterministic independent-process witnesses:

1. Writer A publishes shared blob X.
2. Writer B adopts X.
3. Writer B successfully publishes a different snapshot referencing X.
4. Writer A encounters a later publication failure.
5. Writer A executes rollback.
6. Writer B must remain independently recoverable.

Repeat for shared artifact objects.

The existing successful concurrent Add witness does not cover this failure interleaving.

### Required correction

Never roll back publicly adopted immutable payloads solely because this attempt originally created them.

Use a justified publication/ownership contract.

Prefer:

- Private staging cleanup.
- Append-only immutable payload publication.
- Conservative orphan retention.
- Separately synchronized reference-aware GC.

No publicly reachable immutable object may be removed by ordinary failed-writer rollback.

Test concurrent adoption, failure, interruption, retry and subsequent export/import.

Do not introduce destructive GC into live user stores.

## 4. P1 — canonical recovery cache identity

Inspect:

`tools/RecoveryBundle.ps1:131–162`

`tools/RecoveryStore.ps1:131–157`

Both canonical loader caches are keyed by:

- Pathname.
- File length.
- Modification timestamp.
- Validator executable pathname.

This is not physical file identity and is not complete content identity.

A same-length, timestamp-preserving modification of stateFingerprint or another canonical-loader-relevant field may reuse an earlier positive verdict.

### Mandatory RED/GREEN

Use a real writer artifact.

- Validate a newer complete recovery successfully.
- Preserve its length and timestamp.
- Modify its stateFingerprint to an invalid value.
- Re-enter the actual retention path in the same process.
- Confirm that the last genuinely loadable older recovery remains protected.

Also test:

- Sidecar changes.
- Artifact replacement.
- Validator binary replacement at the same path.
- Repeated operations in one PowerShell session.
- Positive JSON paired with nonzero validator exit.

Canonical validation must depend on exact relevant content and the actual validator subject.

For destructive decisions, independently establish current recoverability.

Do not treat pathname metadata as sufficient proof.

Preserve fail-closed behavior without a canonical validator.

## 5. P1 — shared-store verification and containment

Inspect:

`tools/RecoveryStore.ps1:45–130`

`tools/RecoveryStore.ps1:237–265`

`tools/RecoveryStore.ps1:284–435`

### A. Physical containment

The store root is checked for reparse status, but existing objects, blobs, snapshots, retained and staging directories are not all independently validated.

Check every required component and relevant ancestor.

Refuse:

- Junctions.
- Reparse substitutions.
- Invalid Windows names.
- Uncertain path identity.
- Unexpected foreign directories.
- Inaccessible entries.

Use disposable fixtures and external sentinels.

Do not recursively traverse or delete uncertain paths.

### B. Manifest authority

Existing and concurrent-winner manifests are currently accepted primarily by matching artifactSha.

Verify the full manifest correspondence to the actual artifact object.

Require:

- Exact schema.
- Expected manifest filename.
- Valid digest.
- Exact original artifact identity.
- Exact member correspondence.
- Valid storage class.
- Canonical blob directory.
- Correct source identity.
- Correct dependency list.
- No missing, unexpected or contradictory members.

Test corrupted manifest, removed members dictionary, altered source, incorrect classification and malformed digest.

Verify-Store must not report ok=true for an incomplete sidecar reconstruction merely because the remaining listed hashes are correct.

Reconstruct and independently validate representative snapshots.

### C. GcPlan correctness

GcPlan is currently non-destructive.

Preserve that boundary.

Its retention grouping still ranks manifest timestamps without independently validating complete recoverability.

Do not let corrupt or unreadable manifests consume complete-recovery retention slots.

Do not declare unreferenced blobs safely collectible when manifest enumeration is incomplete.

Account for in-flight publications and active readers.

Protect at least the last genuinely recoverable complete state.

Before any future GC apply route exists, establish transaction ownership, reference completeness, revalidation and deterministic interruption witnesses.

## 6. Bundle and retention residual safety

Preserve all 94 RecoveryBundle checks and 36 RecoveryStorage checks.

Strengthen reviewed deletion identity beyond length and timestamp.

Require current artifact content identity and current retain/active-writer state before deletion.

Test deterministic same-size, same-timestamp replacement after planning.

Review rollback ownership for bundle export/import.

Matching file contents alone do not prove that the current operation owns a concurrently published destination entry.

Never delete another writer's publication.

Do not run destructive Prune against existing user recovery material.

## 7. Complete the Integrated Merge Workspace

T-122 delivered a meaningful composed preview, but the original full requirement remains broader.

### Remaining product scope

- Original / Local / External / Composed comparison.
- Actual 3D texture-ID and coverage composition.
- Procedural layer composition.
- Cross-channel texture-ID/coverage dependency resolution.
- Accurate preview of object deletion and preserved/reinserted object state.
- Preview parity with final committed output.

Inspect:

`app/core/semantic_merge.gd:1120–1124`

`app/core/semantic_merge.gd:1446–1551`

`app/render/terrain_view.gd:803–880`

`app/ui/merge_dialog.gd:1863–1875`

The existing Composed toggle is not the complete four-way comparison surface.

The 3D preview uses composed height and RGB. Texture/coverage arrays are currently used by Top View rather than fully composed through the 3D material shader.

Preserve the current safe refusal for material dependencies until explicit valid resolution exists.

### Verification

Independently compare:

- Preview.
- Actual committed result.
- Native export/reimport.

Cover:

- All terrain channels.
- Procedural layer contributions.
- One-sided object deletion.
- Conflicting object deletion.
- Object orientation and scale.
- Path sequences.
- Partial resolutions.
- Unresolved preview state.
- Stale preview retirement.
- Cancel and document replacement.

Do not present an unresolved provisional preview as a guaranteed final merge.

Preserve user decisions and live document state.

Preserve Golden Default Wintage, other existing themes, integrated layers/attributes/viewport, suitable sliders and Houdini-style precise numeric editing.

## 8. Decision-preserving Recheck maturity

Preserve the new exact-conflict replay mechanism.

Inspect:

`app/ui/merge_dialog.gd:755–845`

The signatures currently use textual serialization of values.

Verify that signatures establish exact relevant native semantic identity rather than relying on potentially lossy display formatting.

Test:

- Float32-adjacent values.
- Changed object record identity with unchanged position.
- Reused native pointer IDs.
- Path metadata changes.
- Material dependency changes.
- Same conflict value under different relevant material context.
- Dense conflict decision replay.
- Memory and runtime cost.

Preserve unchanged independently valid decisions.

Retire genuinely stale decisions.

Avoid repeated conversion of full-size packed arrays for every conflict signature.

Use typed exact comparisons or compact canonical signatures where appropriate.

## 9. T-128 — remove the artificial performance blocker

The documented 216.4-second measurement is Playtest Assets alone, not the complete FAST profile.

It is not a mathematically established lower bound.

Current measured stage breakdown:

- 38 service validations: 66.2 s.
- Three production-entrypoint witnesses: 28.3 s.
- Key construction: 12.4 s.
- Restrictions: 3.9 s.
- Cache hits: 1.3 s.
- Startup/lifecycle/cleanup and other work: approximately 104.3 s.

Continue deeper oracle redesign as ordinary authorized engineering.

Do not request permission to reduce verification.

Do not silently remove mandatory witnesses.

Investigate:

- Deterministic lifecycle barriers instead of unnecessary wall-clock waits.
- Short isolated fault-injection timeout fixtures with unchanged production timeout behavior.
- Reusable immutable prepared fixtures.
- Independent component verification with proven equivalent coverage.
- Process-tree startup and teardown.
- Ownership-safe cleanup.
- Safe concurrency of independent tests.
- Host resource admission.
- Repeated scene construction.

Record complete FAST wall time separately from Playtest Assets timing.

Keep the existing objectives as engineering targets.

If an irreducible tradeoff remains after actual redesign and measurement, report it honestly without calling it a completed performance goal.

## 10. Accurate GPU and viewport evidence

Inspect:

`app/tests/gpu_merge_metrics.gd:97–139`

Preserve the corrected indicative FPS labeling.

Latest recorded observation:

- Average frame interval: 9.9 ms.
- First preview frame: 8.5 ms.
- Blend dab to frame: 9.0 ms.
- Maximum frame interval: 13.5 ms.
- Draw calls: 784.
- Primitives: 404298.
- Render objects: 1705.

The reported 207 MiB is Performance.MEMORY_STATIC, not independently measured VRAM residency.

Correct any broader lifecycle claim.

Add actual renderer video/texture/buffer memory measurements where supported.

Confirm that the first measured frame contains the intended changed pixels or verified changed rendered state.

Confirm Blend dab genuinely changes the selected coverage values.

Measure:

- Actual main-thread processing.
- Render submission.
- Texture upload.
- First changed rendered frame.
- Peak GPU resource consumption.
- 512², 1024² and 2048² maps.
- Repeated editing.
- Dense mixed conflicts.
- Preview and commit stalls.

A 5000 ms upper-bound assertion establishes only a loose liveness bound, not acceptable interactive responsiveness.

Use appropriate measured engineering targets without hiding host contention.

## 11. Native product expansion without artificial waiting

T-109 and T-125 retain legitimate evidence limitations.

Do not invent unsupported native serializers.

Do not repeatedly inspect the same exhausted corpus.

Continue independently actionable native development:

- Read-only PAK interior investigation.
- Evidence-backed resource reference resolution.
- Differing-stem package analysis.
- Supported object insertion and deletion scope.
- Path membership and reference integrity.
- Additional verified environment authoring.
- Existing object-creation workflow improvements.

Investigate known Stock/VSR/VRV installation and reference directories within the established project scope.

Do not perform indiscriminate unrelated-drive scanning.

Where a specific unavailable native reference is truly essential, block only that narrow feature.

Do not block the entire editor mission.

Maintain exact per-version capability matrices.

Use independent native byte-level witnesses and offline export/reimport.

Real BZCC execution remains NOT REQUESTED.

## 12. Recovery store integration without live migration

The isolated RecoveryStore tool is a meaningful implementation.

It is not yet a replacement for production automatic recovery storage.

Continue:

- Isolated production autosave adapter.
- Explicit store selection.
- Safe recovery discovery.
- Independent restore.
- Shared dependency protection.
- Portable bundle integration.
- Crash-safe publication.
- Recovery without original sources.

Use disposable test stores.

Do not change existing user recovery files.

Do not make destructive migration authorization a prerequisite for implementing and verifying the new storage architecture.

Prefer Rust for justified new standalone filesystem/process helpers.

Preserve behavioral parity and avoid indiscriminate rewrites.

## 13. Resource-aware orchestration

Use genuine coordinated engineering lanes.

Do not impose an arbitrary fixed global worker cap when independent work and host resources permit more concurrency.

Instead enforce measured resource admission:

- Available RAM and commit headroom.
- CPU contention.
- GPU availability.
- Storage contention.
- Shared project write ownership.
- Godot import-state ownership.
- Build and publication ownership.

The archive documents allocation failures during unrelated project tests.

Do not solve system-wide resource contention solely by elevating process priority.

Coordinate heavy work with the Director where supported.

Do not terminate unrelated processes.

Serialize shared Godot import, release publication and other genuinely exclusive resources.

Independent focused tests may run concurrently where isolation and resource budgets permit.

## 14. Repository hygiene

A new root entry named `CON` appears in the audit archive.

Its content is:

`ARG1=[%~1] ARG2=[%~2]`

This appears to be a command-argument debugging artifact.

CON is a reserved Windows device name.

Investigate the actual Git/index/filesystem origin.

Remove only the confirmed unwanted artifact through a safe, precise filesystem or Git operation.

Do not accidentally access or write the Windows console device.

Prevent future diagnostic output from creating reserved-name or stray repository-root files.

## 15. Preserve latest acceptance evidence

Latest reported certificate:

Artifact:

`16043c2-20fcce0c5c42-clean-6be2e624b357`

Acceptance HEAD:

`4084af1fa512f66dd06cabdde2eeb24beb462ba9`

Source digest:

`20fcce0c5c4272ccfa1584eaa8670c7bb6adf3a9f1409798644a7ef3df794461`

Artifact digest:

`6be2e624b357122d66ddc7f9332fba2517ebd87b8cfac46708894bf8332b023b`

PCK:

`fe5ba7e11b97250269d50e163f0da99305018b772d33888343a8384039e8e902`

Run:

`bzmag-accept-702f3529cde245c79d80421aa095af59`

Master log SHA-256:

`3A9C2B883CF97DA1332FC8650CC05F854E1812677989743CC979803CEECF918F`

Reported:

- READY_FOR_RELEASE.
- Exit 0.
- 31 PASS.
- Zero FAIL.
- Zero TIMEOUT.
- Zero BLOCKED.
- Two reason-coded GAME skips.
- Summed stage duration 1724.2 seconds.
- Playtest Assets 282.9 seconds.

Establish actual current subject equivalence before inheriting this certificate.

Do not repeatedly execute full RELEASE after every minor test-only change when an exact focused verification and subject-equivalence check is sufficient.

Retain mandatory final acceptance for the integrated changed subject.

## 16. Integrated verification and continuation

First reproduce the shared-store rollback defect and stale canonical validation authority.

Repair confirmed critical integrity findings.

Execute focused RED/GREEN regressions.

Continue meaningful editor-facing development.

Conduct recursive independent A1/A2/A3 review:

- Technical correctness.
- Product usability.
- Adversarial verification.

Return every confirmed actionable finding to implementation.

After meaningful integration, build the exact clean distribution and execute:

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`

Require:

- READY_FOR_RELEASE.
- Exit 0.
- All required synthetic stages PASS.
- Zero FAIL, TIMEOUT or BLOCKED.
- Only permitted reason-coded GAME skips.
- Exact verified artifact identity.
- No loss of a concurrent writer's shared immutable payload.
- No stale canonical recovery authority.
- No false store verification.
- No unsafe last-complete retention decision.
- No silent user decision loss.
- Preview/commit parity within the supported scope.
- Native offline round-trip.
- Separate honest native-runtime status.

Do not automatically launch BZCC.

Do not use GAME switches.

Do not reboot the user's machine.

Preserve accepted-history semantics.

Do not modify or delete existing user recovery data without applicable authorization.

Do not stop because the previous campaign was formally completed, a narrow native fixture is missing or one performance target remains unmet.

Persist durable continuation state before compaction.

Continue all independently actionable engineering.

PUBLISHED IMMUTABLE CONTENT IS NOT PRIVATE ROLLBACK PROPERTY.

A PATH AND TIMESTAMP ARE NOT CONTENT IDENTITY.

A CURRENT MEASUREMENT IS NOT A PROVEN PERFORMANCE FLOOR.

RESOURCE-AWARE CONCURRENCY > ARBITRARY WORKER LIMITS.

BUILD THE MAP EDITOR, NOT ONLY ITS INFRASTRUCTURE.

QUALITY > TIME.

PROOF > STATUS.

Start Night Shift 12 and continue immediately.