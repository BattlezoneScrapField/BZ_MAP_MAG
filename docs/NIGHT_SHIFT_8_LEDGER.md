# Night Shift 8 execution ledger — T-93 / T-94

**Source receipts.** SRC-041 is the 346-character native projection of the handoff.
The full `SAIHANDOFF-BZ_MAP_MAG-53.md` handoff was preserved verbatim as SRC-042
(103 derived clauses, projected as T-94) after `saipen authority capture` refused
it as lacking an operator-authority capsule. This file is the project-local
authoritative clause matrix exactly because a one-line ticket cannot express the
handoff. Historical Night Shift 6/7 ledgers remain authoritative for their waves;
their unresolved rows are carried forward here by reference, never re-verified by
inheritance.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **IMPLEMENTED** (code exists and parses, witness incomplete), **PARTIAL**,
**DEFERRED**, **NOT RUN**. Historical PASS results are never transferred to the
changed working tree.

Initial subject: `git HEAD 9c2f2f8013e5750433914a57723c629765b57079`, clean tree.
Historical clean artifact `b81e9be-3ba7d9543829-clean-01884e69d39b` is a prior
subject, not proof for this tree.

## Wave A — conflict-safe editing

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Timestamp-preserving changes must not be invisible | VERIFIED | RED: `poll()` skipped hashing on size+mtime; rapid same-size rewrite was undetected (`FAILURES: 7` across the RED matrix). GREEN: `CONTENT_AUDIT_POLLS = 60` bounded content audit plus `verify_now()` mandatory revalidation detect the hidden edit; `external_change.gd` now reports `same-size timestamp-preserving edit is detected by the bounded content audit`, `verify_now detects a hidden content change without polling`, `FAILURES: 0`. |
| A1 | Native filesystem notifications / Windows change information / debounced audit / bounded periodic audit | PARTIAL | Portable debounced bounded audit and critical revalidation implemented. Native notifications and Windows FILE_NOTIFY_INFORMATION were not integrated; no claim is made that they were. |
| A2 | One authoritative package-membership resolver | VERIFIED | `MapPackage.package_members_for()` enumerates same-stem members in `MAP_EXTENSIONS` plus INF-referenced companions; `ExternalChange` calls it instead of scanning every directory file by a private extension list. RED failures for `other.bzn` false addition and missing `wat/des/tga/odf/aip`; GREEN: six named companion cases plus unrelated-file rejection, `FAILURES: 0`. |
| A2 | Multiple maps, case-insensitive/colliding names, deleted/renamed members, new INF references | PARTIAL | Multiple maps and unrelated files are covered by the oracle. Case-collision refusal already existed in `MapPackage.open()`; no separate watcher case-collision fixture was added. |
| A3 | Persistent conflict separated from acknowledged notification | VERIFIED (core) | Watcher now keeps `original_baseline`, `baseline`, `unresolved`, and a compact `[EXTERNAL CONFLICT]` badge in the status bar; badge clears only on reload/reset. `has_unresolved_conflict()` remains true after a settled announcement. A real desktop witness is NOT_RUN. |
| A3 | Conflict indicator remains accessible when status text is overwritten | IMPLEMENTED | Separate badge Label, not the `status` message line. Its visibility under diagnostics overwrite has not been driven in a real desktop session. |
| A4 | Save/reload deadlock and safe recovery route | VERIFIED (core) | `conflict_recovery.gd`: ordinary save refuses a changed source with `Source changed or disappeared`; `save_recovery_snapshot()` writes schema-2 `recovery-*.bzmag` without `check_sources()`; `Document.open()` accepts schema 2, validates against `observedFiles`, and reopens the local height edit and edit journal. 10 named cases, `FAILURES: 0`. |
| A4 | Preserve all layer/object/path/environment/profile categories in recovery | PARTIAL | The recovery record reuses the full ordinary snapshot payload (layers, masks, objects, paths, environment, profiles, tile/color edits). Only the height-edit category has a named reopen witness; the others are structurally present but not individually witnessed. |
| A5 | Incremental semantic three-way merge | DEFERRED | Not implemented. No unsupported byte merge was attempted. |
| A6 | Full editor integration oracle through export/reimport/native comparison | PARTIAL | `conflict_recovery.gd` covers open → local edit → external change → detect → ordinary save refusal → recovery snapshot → reopen with edit. Export/reimport/native byte comparison and failed/interrupted recovery cases remain unwitnessed. |

## Wave B — mask engine optimization

T-94 advanced the measured grayscale hot path. `show_mask_grayscale()` in
`app/core/map_document.gd` now fills a `PackedByteArray` with the quantized
default strength and overwrites only the sparse sample dictionary, preserving
the exact `roundf(strength * 255.0)` quantization and the same sparse-over-default
precedence. No layer data, history, preview ownership or native export path changed.

`BZMAG_PROFILE_TESTS=1 res://tests/draft_safety.gd` was run before and after on
the Brave fixture. Baseline: 104 tests 169,426 ms, 37 mask/grayscale tests
86,071 ms; named tests `test_mask_grayscale_visualization` 3,309 ms,
`test_grayscale_live_mask_edits` 12,369 ms, `test_grayscale_export_after_edits`
7,830 ms, `test_top_view_grayscale_parity` 7,313 ms. After: 120,338 ms (-29%),
40,633 ms (-53%), and 494 / 628 / 2,588 / 2,755 ms. Both logs report
`FAILURES: 0`: `V:/_TEMP_/bzmag-gray-bench-pre/godot.log` and
`V:/_TEMP_/bzmag-gray-bench-post/godot.log`. Dirty rectangles, packed composition
buffers and GPU-assisted composition remain NOT_RUN; the 45–60 s full-stage target
is not yet met.

## Wave C — validator and asset cache correctness

T-94 fixed a concrete stale-cache defect. The validator subject key in
`tools/Start-Playtest.ps1` previously hashed sidecars only up to 4 MiB while
`MapPackage.check_sources()` verifies every package member up to 128 MiB. RED:
a 5 MiB sidecar rewritten with its original timestamp reused the same cache
entry. GREEN: unbounded sidecar hashing, strict validation of the cached
`bzmag.validator-result-cache/1` and `bzmag.compatibility-result/1` shapes,
10-minute reaping of owned stale `.tmp` stages, and reject-and-replace staged
publication. `tools/Test-PlaytestAssets.ps1` passed with the new large-sidecar,
tampered-verdict and repeated-call cases. Nested asset roots, inherited ODF
changes, converter dependency hashes, resolved mod precedence and lock-free
concurrent writers remain open.

## Wave D — workspace dock and editor responsiveness

Carried forward from NS7: workspace-dock profiling and 512²/1024²/2048² editor
latency measurements NOT RUN in this pass.

## Wave E — native editor capability expansion

E1 pitch/roll/scale, E2 additional serializers, E3 sound points/SKY/weather,
E4 TileTexture oracle fixture: DEFERRED unchanged from NS7. No new native
capability was claimed.

## Wave F — temporary evidence and storage hygiene

F1–F5 carried forward from NS7. This pass added only scratch output under
`V:/_TEMP_/`; no release-store mutation or destructive cleanup was performed.

## Wave G — actual desktop verification

NOT RUN. No OS-level input, DPI or multi-monitor witness was produced. Headless
oracles are not claimed as equivalent.

## Wave H — lifecycle truth

T-90 stays OPERATOR_REQUIRED; E-134 was not reopened, no duplicate ticket was
created, sealed logs were not edited, no fake operation ID or operator carrier
was fabricated. T-93 remains a local implementation ticket; SRC-042/T-94 carries
the full handoff obligations.

## Final acceptance (this pass)

| Step | Status | Evidence |
|---|---|---|
| Exact identity | VERIFIED | HEAD `9c2f2f8013e5750433914a57723c629765b57079`; working tree changed by this pass; see `docs/EVIDENCE.md` for run identities. |
| Focused RED/GREEN | VERIFIED | 7 RED failures before fix, 0 after; `external_change.gd FAILURES: 0`; `conflict_recovery.gd FAILURES: 0`. |
| Test-Terrain | VERIFIED | Three chained `FAILURES: 0` blocks (terrain workflow, BZN layout profiles, autosave failure injection). |
| FAST | VERIFIED | 13 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 16 SKIPPED_WITH_REASON, including new `conflict-recovery` stage. |
| Artifact rebuild | VERIFIED | Clean artifact `2aa0d7a-a204d1e31e9c-clean-73378dfff2ff` from git `2aa0d7a`, published to the repository root with `Build-Desktop.ps1 -RequireClean -ToRoot`. |
| INTEGRATION (first dirty run) | PARTIAL | `bzmag-accept-2290e0b4bd504a3eb999e6212017f964`: 24 PASS, 2 FAIL. `playtest-assets` timed out and `build-integrity` correctly refused the stale root artifact. Not claimed as green. |
| INTEGRATION (final clean artifact) | PARTIAL (no product FAIL) | `bzmag-accept-540b995a41e04361920665d7384a4cb3`: 25 PASS, 0 FAIL, 1 TIMEOUT, 0 BLOCKED, 3 SKIPPED. The only TIMEOUT was `run-hygiene` (480 s under an external game session's machine load); the same oracle rerun standalone returned `PASS: build, profile, temp, concurrency lock, and ownership-safe cleanup`. Master log sha256 `a9df53618b27bbcabe812bc58b91bc721276f486aba7098b2f8c69c59192183e`. NOT_READY is reported honestly because the TIMEOUT is not inherited as PASS. |
| RELEASE + GAME | NOT RUN | No new artifact was built or published for this dirty tree; historical RELEASE does not transfer. |

## T-94 continuation — acceptance verdict gate repair (2026-11-30)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D-gate | Explicit `-RequireGame`/`-IncludeGame` RELEASE can reach READY_FOR_RELEASE | VERIFIED | `tools/Acceptance-Verdict.ps1`; synthetic matrix case 2 returns READY_FOR_RELEASE with native PASS. The old `(-not $RequireGame)` clause is gone. |
| D-required | Required non-game SKIPPED, a missing stage or a duplicate identity blocks readiness | VERIFIED | Synthetic matrix cases 4-6 return NOT_READY and name the offending stage; FAST/INTEGRATION/GAME partial semantics unchanged (case 10). |
| D-report | Synthetic readiness and native status reported separately | VERIFIED | FAST report `V:\_TEMP_\bzmag-accept-682a4bc8964f4f8b96a8ff5b5e1453f7\acceptance-report.json`: `syntheticReadiness.ready=true`, `nativeVerification.status=NOT_REQUESTED`, `requiredStages=14`, `missingStages=[]`, `verificationPolicy.syntheticOnly=true`. |
| D-matrix | Complete synthetic verdict matrix without launching BZCC | VERIFIED | `tools/Test-AcceptanceVerdict.ps1` 18 scenarios, `FAILURES: 0`; wired as FAST stage `acceptance-verdict` (PASS, 2.2 s). |
| D-fast | FAST suite on the changed tree | VERIFIED | `VERDICT=PASS_PARTIAL PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`; master log SHA-256 `ABBAB28FE1D42D745D2E46AB84AAF54182103757EF7630F9A8EFC740E22364A1`. Dirty-tree partial is not a release claim. |
| D-release | Canonical synthetic RELEASE on a clean rebuilt artifact | NOT RUN | Source and helper bytes changed; the historical `f334645` READY does not transfer. The verdict repair must be re-proven by the next clean artifact run. |

Reconciliation note for the "Final acceptance (this pass)" table above: it
describes the earlier pass on `9c2f2f8` plus `2aa0d7a` and stays as history.
The rows here supersede nothing by inheritance; the still-open rows
(RELEASE + GAME NOT RUN, Waves E/F/G) remain open.

Coverage correction through sanctioned `saipen source disp`: R081's evidence
now records the added `acceptance-verdict` stage and the repaired skip rows;
R082 and R086 moved VERIFIED -> IMPLEMENTED because the old READY run used the
retired predicate and a clean rebuilt-artifact RELEASE is still pending. The
current SRC-042 dispositions are 84 VERIFIED, 11 IMPLEMENTED, 8 BLOCKED.

## T-94 continuation — watcher conflict truthfulness (2026-11-30)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A2-1 | `verify_now()` must not ignore an already-known unresolved conflict | VERIFIED | `verify_now()` reports the full unresolved set. RED/GREEN `external_change.gd`: `verify_now re-reports an already-known conflict`, 7 failures before, `FAILURES: 0` after. |
| A2-2 | Automatic recovery must not depend only on newly detected entries | VERIFIED | `editor.save_project()` refuses on `has_unresolved_conflict()`, not on the new-report arrays, so a second save after a conflict still captures a recovery snapshot. |
| A2-3 | Persistent deletion represented in unresolved state | VERIFIED | `poll()` holds a confirmed deletion in `unresolved`; RED/GREEN deletion cases. |
| A2-4 | Newly added package members in critical revalidation | VERIFIED | `verify_now()` scans `package_members_for()` additions and adopts them into the observed baseline; RED/GREEN addition cases. |
| A2-6 | Recovery destination honors the selected writable location | IMPLEMENTED | Snapshot is written to the selected save folder and falls back to the per-user `user://autosaves` root; no oracle drives a read-only source through the editor yet. |
| A2-7 | Repeated changes not suppressed by textual summary | VERIFIED | `conflict_signature()` (content-bearing) replaces the prose comparison in `poll_external_change()`; RED/GREEN signature case. |
| A2-8 | Audit candidate confirmation verifies fresh content | IMPLEMENTED | `_confirm_candidate()` re-hashes at the debounce boundary and restarts on changed bytes; no dedicated stale-confirmation oracle. |
| A2-5 | Reload after successful recovery | NOT RUN | `reload_from_disk()` still refuses while unsaved edits exist; explicit discard/reload while retaining recovery belongs to A3. |
| A2-9 | Duplicate MapPackage membership implementations | PARTIAL | The watcher uses the single `MapPackage.package_members_for` resolver. `open()` keeps its loader-specific INF companion loop, which agrees with the resolver but is still a second implementation. |
| A2-10 | Unbounded or ambiguous INF resolver | PARTIAL | The resolver accepts bare same-folder names only and rejects paths/colons/dot names; duplicate-key and case-collision ambiguity are not separately witnessed. |
| A2-fast | FAST integration after the watcher/editor change | VERIFIED | `VERDICT=PASS_PARTIAL PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`; master log SHA-256 `5F124A5E6613C9D68882210C4470689BEA7602D0151B20E6FD40A5F02ED0A25F`. Artifact unverified at FAST because `app/` changed; not a release claim. |
