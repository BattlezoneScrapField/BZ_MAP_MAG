# Night Shift 7 execution ledger — T-92

Source receipt: SRC-040. This ledger keeps the granularity of the handoff instead
of collapsing it into one ticket status. Status vocabulary is the same as the
Night Shift 6 ledger:

- **VERIFIED** — implemented and demonstrated by a recorded oracle or native run.
- **IMPLEMENTED** — code exists and focused checks pass; the witness named in the
  clause is not yet recorded.
- **PARTIAL** — a stated part of the clause is verified, the rest is not.
- **DEFERRED** — actionable but not done in this pass; the reason is stated.
- **BLOCKED** — impossible here without operator authority or external hardware.

Historical T-88/T-91 results are not inherited as proof for this tree.

## Intake

The handoff arrived as a 967-line operator document. Its obligations are
projected below one row per independently verifiable clause; `docs/NIGHT_SHIFT_6_LEDGER.md`
carries the previous shift's unresolved rows forward by reference. The native
SAIPEN intake for this cycle could not express the clause set (the improve cycle
assigned at session start was a self-audit, not this handoff), so this file is
the project-local authoritative matrix. Nothing here is derived from a summary.

## Wave A — performance

Measured on the reference host with the real game install, the real VRV checkout
and the Brave fixture. Numbers are wall time for the named stage.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Repeatable measurements; distinguish summed stage time from wall time | PARTIAL | Per-stage wall/CPU/peak are recorded by `Add-StageResult`; `BZMAG_PROFILE_TESTS=1` now prints per-scenario time for `draft_safety.gd`. Disk I/O volume and cache hit counters are still not instrumented. |
| A2 | `playtest-assets` reduced by ≥60 % where the measured bottleneck supports it | PARTIAL (≈11–20 % cold, ≈47 % warm) | Historical 311–358 s. Measured after the change: **278.4 s** inside the canonical FAST run (cold page cache) and **299.0 s** in a second isolated run, against **176 s** for a warm-cache isolated run. The 176 s sample is reported as an outlier, not as the achievement. Three measured causes were removed: recursive **content** hashing of every tracked file in every asset root (structural signature now, 8.1 s → ~1.3 s per plan), a full headless validator process per launcher call (opt-in content-keyed result cache; hit 14 s → 2 s), and repeated whole-root stamp walks inside one compatibility evaluation (one stamp session per evaluation; validator 10.1 s → 7.4 s). Remaining: 14 genuinely distinct validator subjects per run, each a real engine process (~7.4 s ≈ 104 s), ~2 s of PowerShell per cached call (≈32 s), and about 39 s of asset-root stamping across ~30 launcher calls. |
| A2 | Cache keys account for mod scope, ordered roots, package identity, precedence, dependency changes | VERIFIED | Validator cache key = mission bytes + every sidecar in the mission folder + validator identity (engine hash or packaged EXE/PCK hash) + app source and import digests + game/mods/Workshop/Missions/VRV shallow listings + Workshop `.ini` hashes + asset profile bytes + asset roots + mod/mission profile + noscript. |
| A2 | Invalidation tested: modification, same-size replacement, timestamp-preserving edit, add/remove, root order, package contents, corrupt index, missing root, concurrent readers | PARTIAL | `Test-PlaytestAssets.ps1` proves: identical repeat is a cache hit that does not rewrite the entry; a cache-disabled call agrees; a modified mission does not reuse the stale result; the ODF index invalidates on an added duplicate ODF; the 600-file same-size + forced-timestamp case still invalidates `Get-AssetRootStamp`. Missing roots and corrupt cache entries are handled (miss + rebuild) but not asserted as separate named cases. |
| A2 | Retain a strict uncached route and independent process witnesses | VERIFIED | `-NoValidatorCache` forces a real process; production callers pass no cache. The oracle asserts the cache-disabled route agrees with the cached one and that the first call of a subject really recorded an entry. |
| A3 | `draft-safety` reduced to ≈45–60 s without losing coverage | NOT MET (176 s baseline, 188 s after instrumentation) | Profiling (`BZMAG_PROFILE_TESTS=1`) shows the cost is real mask work over 1024² terrain (`test_grayscale_live_mask_edits` 10.5 s, `test_top_view_grayscale_parity` 7.8 s, `test_grayscale_export_after_edits` 7.1 s), not fixture setup (copy 20 ms + open 430 ms per document). Reaching 45–60 s would require either smaller terrains in tests that currently exercise full-size compositions or a rewrite of the mask compose path; neither was done in this pass. Coverage is unchanged and every scenario still runs. |
| A3 | Test isolation, no shared mutable state, representative native witnesses retained | VERIFIED (unchanged) | Each scenario builds its own document from the fixture; the suite is unchanged except for timing instrumentation and scratch cleanup. |
| A4 | `workspace-dock` profiled and reduced without losing end-to-end witnesses | DEFERRED | Not profiled in this pass; its historical 125–144 s is unchanged. |
| A5 | Separated verification profiles; no silent SKIPPED growth | VERIFIED (unchanged) | FAST/INTEGRATION/GUI/RELEASE/GAME separation is unchanged; the new `external-change` oracle was added to FAST, so SKIPPED did not grow. |
| A5 | FAST below 2–3 min; INTEGRATION below 8 min | NOT MET | FAST measured **633.5 s of stage time** (12 PASS / 0 FAIL / 0 BLOCKED / 16 SKIPPED_WITH_REASON) with `draft-safety` 193.5 s, `playtest-assets` 278.4 s and `run-hygiene` 49.7 s dominating. INTEGRATION was not re-measured this pass. Both targets are reported as unmet. |

## Wave B — temporary storage, evidence, staging

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1 | Ownership-aware inventory; logical and physical bytes reported separately | VERIFIED (measurement) | `V:/_TEMP_/` held 23 `bzmag-*` entries totalling **21 770 MiB logical**; four acceptance roots account for 14 680 MiB and `draft-safety-scratch` alone for 3 335 MiB of each. `build/` is 4 760 MiB logical, of which `build/releases` is 4 679 MiB logical against ≈276 MiB physical after content-addressed dedupe. |
| B2 | Repair evidence recognition: multiline citations, structured receipts, no name-only inference | VERIFIED | `Clean-TempEvidence.ps1` now parses `docs/EVIDENCE.md` into evidence RECORDS (paragraph, list item with continuation, table row, heading, fenced line) and requires the hash to belong to the same record, scanning forward only until the next run token. A `bzmag.evidence-receipt/1` receipt is accepted only when it matches the folder, the `.bzmag-run.json` bytes (hash), the verdict and the actual `godot.log` hash; a present-but-mismatched receipt is tampering and keeps the folder. `-SelfTest` covers 26 cases, all PASS. |
| B2 | Reproduce the cases named by the handoff: single-line, multiline, duplicate name, wrong hash, missing hash, hash of another run, incomplete receipt, PASS_PARTIAL, NOT_READY, BLOCKED, FAIL | VERIFIED | Same 26-case self-test: each is a named PASS line. |
| B3 | Separate durable evidence from expendable staging; compact retained logs | PARTIAL | `draft-safety` now releases its per-test fixtures at the end of the run (0 entries left; previously 3 335 MiB per acceptance run). The four historical acceptance roots still retain their staged trees because their `godot.log` hashes are not recorded in `docs/EVIDENCE.md`; the conservative cleaner keeps them rather than inventing a receipt. |
| B4 | Reduce the 3.8 GiB per-run staging footprint without hardlinking writable game data | PARTIAL | The 3.8 GiB was dominated by `draft-safety-scratch`, not by game staging; that is now bounded and released. A shared immutable game-input tree with isolated writable overlays was not implemented. |
| B5 | Every acceptance run finalizes ownership; success leaves no unnecessary full staging tree | VERIFIED (new) | `Test-Acceptance.ps1` now writes a `bzmag.evidence-receipt/1` next to the run record after completing it, so the next cleanup can prove ownership and the exact master-log hash without parsing prose. |
| B5 | Repeat cleanup is a no-op; documented directories only; AGENTS.md hygiene | VERIFIED | `Clean-TempEvidence.ps1 -SelfTest` asserts idempotent `-Apply`; scratch scripts for this shift live under `V:/_TEMP_/bzmag-ns7/`. |

## Wave C — residual infrastructure

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | Physical path containment, not lexical prefix matching | VERIFIED | `Resolve-BzmagContainedPath` resolves the root once and then every existing component through its own handle (`GetFinalPathNameByHandleW`), rejecting any component whose physical target leaves the physical root; a reparse point that cannot be resolved fails closed. Nonexistent components are allowed only below contained ancestors, and the full requested tail is preserved (a defect found and fixed while writing the oracle: the walk used to truncate at the first missing component). Tree walks used by release deletion never traverse a reparse point. |
| C1 | Tested with nested junctions, reparse-point store roots, aliased paths, substitution | VERIFIED | `Test-BuildPublication.ps1` cases: plain contained path, nested junction refused, junction store root accepted, the same nested junction refused through a junction root, absolute path refused, release directory junction to outside refused during graph verification. |
| C2 | Missing mandatory manifest field must not silently pass | VERIFIED | For `bzmag.build-manifest/5` the graph now requires `buildRevision`, `publicationId`, `sourceRevision`, `sourceDigest`, `artifactDigest`, `helpersDigest`, `pckSha256`, `exeSha256`, a non-empty helper map and a complete `buildEnvironment`; each must be a non-empty string (SHA-256 fields must be lowercase hex), and `publicationId` must equal `buildRevision`. `bzmag.release-pointer/2` requires its full identity set. Removing, emptying or retyping any of them fails with a named problem. |
| C2 | Historical schema support separately defined; digests recomputed from canonical inputs | VERIFIED | Schema 3/4 keep only the fields those versions wrote; the oracle proves a schema-3 graph still verifies by its own rule. `artifactDigest` is still recomputed from PCK/EXE/helpers hashes. |
| C3 | Hardlink immutability (attribute change through a temporary link) | VERIFIED — defect confirmed and fixed | The concern was real. `File.Replace` refuses a read-only source, so the old dedupe cleared `ReadOnly` on a staging hardlink — which is the SAME file object as the blob. Every already-linked artifact therefore became writable for the duration of the swap, and permanently when the swap failed, because the error path only restored the duplicate's own object. Measured RED: after a failed dedupe of a locked duplicate, both the blob and the existing links were writable (`FAILURES: 2`). Fix: delete the duplicate's own entry, then create the hardlink at its final name, so no staging link exists and no cleanup path can touch the shared attribute; a failure restores the bytes from the blob and re-verifies the hash. GREEN: `Test-ReleaseStore.ps1 FAILURES: 0`, now also asserting that a write through a linked release name is refused and leaves the blob byte-identical. |
| C4 | Blob garbage collection | NOT IMPLEMENTED | `Clean-Releases.ps1` still excludes `.blobs`; no mark-and-sweep was added without a demonstrated safe reference owner. |
| C5 | Physical storage accounting | PARTIAL | `Get-ArtifactInventory.ps1` already reports logical/unique/duplicate bytes; the cleaner still prints freed bytes from directory-entry lengths. No new claim of reclaimed bytes is made from those numbers. |
| C6 | Continuous deduplication | NOT IMPLEMENTED | Unchanged; a post-publication manual `Optimize-ReleaseStore.ps1 -Apply` is still required. |

## Wave D — editor functionality

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D1 | Reliable external change detection for BZN, TER, INF and relevant sidecars | VERIFIED | `app/core/external_change.gd` + `app/tests/external_change.gd` (24 named cases, `FAILURES: 0`): untouched package unchanged; poll interval honoured; an external edit is PENDING during the debounce and then reported; the modified member is named; untouched siblings are not; a settled change is not re-announced; reload adopts it; a same-content rewrite is never reported as modified; deletion is debounced then reported; a new tracked sidecar is reported; an unrelated file is ignored; a save adopts the new bytes; a missing folder never crashes. |
| D1 | Distinguish unmodified state, unsaved local edits, BZ_MAP_MAG's own writes, and other tools' changes | VERIFIED | Own writes carry a recorded hash and are adopted silently (`STATE_SELF_WRITTEN`); content identity (SHA-256), not timestamps, decides; the editor's `poll_external_change` reports the conflict explicitly when `has_unsaved_changes()` is true. |
| D1 | Non-destructive conflict handling; safe reload; no silent overwrite; actionable diagnostics; bounded background scanning | VERIFIED | `reload_from_disk()` refuses while a gesture is active or unsaved edits exist; it is a File-menu action, never automatic. Diagnostics are per-member sentences. Polling is one stat per member per interval and hashes only a member whose metadata moved. |
| D1 | Debounce repeated filesystem notifications; content identity where timestamps are insufficient; no excessive disk scanning | VERIFIED | Same oracle cases (`poll inside the interval does not scan`, `a fresh external edit is PENDING`, etc.). |
| D1 | Editor surface: no modal proliferation, consistent with the workspace | IMPLEMENTED | One File-menu entry plus status-line reports; no new modal window. A visible desktop witness is not recorded (headless oracle only). |
| D2 | Three-way merge toward external package changes | DEFERRED | Not attempted; D1's detection and non-destructive reload are the deliverable for this shift. |
| D3 | Native pitch/roll/scale exposure | DEFERRED (unchanged) | Still read-only; no native witness exists. |
| D4 | Additional native classes | DEFERRED (unchanged) | No new serializer was added. |
| D5 | Sound Point / SKY semantics | DEFERRED (unchanged) | VRV runtime still unavailable. |
| D6 | Editor usability: Golden Default Wintage, sliders, Houdini-style fields, minimal empty space | VERIFIED (unchanged) | No UI work this pass; the existing contract is untouched. D6 interaction timings on 512²/1024²/2048² were not measured. |

## Wave E — desktop and native verification

| Case group | Status | Evidence / limitation |
|---|---|---|
| Real desktop witnesses (focus loss, lost release, panel focus/close, dock restore, maximize, tool switching, Open/Cancel, undo during repaint, map replacement, export during repaint) | NOT RUN THIS PASS | The environment cannot drive OS-level Alt+Tab, DPI or multi-monitor input, and no new Win32 harness was added. Headless event coverage is not claimed as equivalent. |
| TileTexture oracle painted-region vs unchanged-region | DEFERRED (unchanged) | The fixture/camera work from the handoff was not done. |
| Game-slot handling: act only on live state, never disturb an operator session | VERIFIED | The recorded historical PID was not acted on: the live slot was re-discovered, found free, and used. The earlier blocked attempt was an external VRV-client session that had exited; no operator process was terminated or manipulated. |
| Native MISSION/RUN verification | VERIFIED | After re-discovering a free live slot (no `battlezone2.exe`, no slot record), the canonical `-Level RELEASE -WithGpu -IncludeGame -RequireGame` run returned `READY_FOR_RELEASE` with 28 PASS / 0 FAIL / 0 BLOCKED / 0 SKIPPED on clean artifact `b81e9be-3ba7d9543829-clean-01884e69d39b`. Engine log `Battlezone 2026-11-29 22.19.14.1437.log` (sha256 `22204d88e86eac…`) entered MISSION and RUN, `QUIT requested`, `System shutdown normally`, zero `SAVEGAME CORRUPT`; tile witness control 1.98 % / painted 0.08 % within the 3.00 % ceiling, painted change 47.73 %. |
| TileTexture oracle painted vs unchanged region | PARTIAL (measured, fixture unchanged) | The oracle's control-vs-control noise and painted change are now recorded on a quiet desktop (1.98 % / 0.08 % / 47.73 %). The handoff's dedicated fixture with a genuinely unchanged visible region was not built; the painted bbox still covers the frame. |

## Wave F — lifecycle and requirement truth

| Requirement | Status | Evidence |
|---|---|---|
| Do not recreate T-81/T-90 work, do not add E-134 tickets, do not edit sealed logs, do not fabricate authority | VERIFIED (complied) | No sealed file was edited; T-81/T-90 were not claimed; no ticket was added for E-134. |
| Correct misleading product-local status statements | VERIFIED | This ledger states the unmet performance targets, the deferred waves and the external blockers explicitly instead of "one external item remains". |
| Keep unfinished obligations durable | VERIFIED | This file, `docs/EDITOR_PARITY.md` and `docs/ENGINE_LIMITATIONS.md` carry the deferred items. |
| T-90 / E-134 operator gate, re-verified | OPERATOR_REQUIRED | The sanctioned preview for `E-134` still returns `code PLAN`, `authority_status UNKNOWN`, an exact capsule binding the event to line sha256 `2b3c3329…` and empty `statement`/`expires_at`; `debt_authority.source_shape` rejects an event or lineage ("an event or lineage is not an operator Source") and authentication stays with the broker. The router then proposes `ticket add`, which the engine refuses with `DUPLICATE_WORK_OWNED` naming live T-90 and pointing at `claim T-90`, and `claim T-90` refuses with `TICKET_NOT_WORKABLE` ("carries a blocker; explicit priority override does not override authorization"). `saipen continue` therefore ends `NO_ADMISSIBLE_WORK`. Every autonomous route is closed by the engine itself; the human action is an operator-carrier `SRC-###` holding that capsule with a statement and an expiry, or an explicit decision to leave the sealed line as a permanent known deviation. |

## Final acceptance (this pass)

| Step | Status |
|---|---|
| Current subject established | HEAD recorded before the run; the tree is dirty with this shift's changes, and every claim below is bound to that working tree, not to an artifact. |
| Focused RED/GREEN oracles | VERIFIED — `Test-BuildPublication.ps1 FAILURES: 0` (identity, graph, containment, mandatory fields); `Clean-TempEvidence.ps1 -SelfTest` 26/26; `external_change.gd` 24 cases, `FAILURES: 0`. |
| Real publication graph on this tree | VERIFIED — `Test-BzmagPublicationGraph` reports `problems=0` under the strict mandatory-field rules. |
| FAST | VERIFIED — 12 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, 16 SKIPPED_WITH_REASON, 633.5 s of stage time; run `bzmag-accept-1ad16b372f654c69bc5cac5afe49c1b5`, master log sha256 `4b047426f149b23a7ce3f4fe66ba96a0126d15198b3a14ba48e65fa1c090f2f1`. |
| Artifact rebuild | VERIFIED — clean `b81e9be-3ba7d9543829-clean-01884e69d39b` from source `b81e9be`, `gitDirty=false`, PCK `18a3e438dc21…`, EXE `ae29b51b12e6…`; the strict publication graph reports zero problems. |
| INTEGRATION | VERIFIED — 25 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, 3 SKIPPED_WITH_REASON, 1 275.3 s of stage time, `artifact.verified=true`; run `bzmag-accept-de7aeea96ab6488991677eea0a0d2a2c`, master log sha256 `c829220674d65eba228ca3362ead9fdf54bc9b35a51e5e114645624e2e44878`. The run captured `gitDirty=true` because uncommitted documentation edits were present while it ran; the artifact's own identity is clean and every stage that reads sources verified against it. |
| RELEASE + GAME | VERIFIED — `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 0 SKIPPED, `artifact.verified=true`; run `bzmag-accept-cff0b91b08d74a4c95b5f90aad81c14f`, master log sha256 `01e908c71549bd3053546c8c7bdbda05fc51b9a7a4b4ce40b97306506097aaf6`. Native MISSION/RUN, normal BZCC exit, zero `SAVEGAME CORRUPT`, Color Layer and TileTexture witnesses all pass on this artifact. |
