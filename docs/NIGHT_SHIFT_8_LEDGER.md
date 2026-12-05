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

## T-94 continuation — runner truthfulness and independent recovery (2026-11-30, second pass)

Subject: working tree on `ed1c139` (dirty by this pass). No SAIPEN lifecycle
statement is made here: the canonical memory is blocked, see the last section.

### Wave A — runner verdict, exit code and receipt are one mapping

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1-1 | A READY verdict must not coexist with exit 2 | VERIFIED | The runner tail no longer references the out-of-scope `$releaseReady`. `Get-BzmagAcceptanceOutcome` is the single mapping from verdict to exit code, run-record completion, receipt result and the master-log `FAILURES` line; `tools/Test-Acceptance.ps1` exits only through `exit $outcome.exitCode`. |
| A1-2 | Verdict, JSON report, console, exit code, receipt and run record must agree | VERIFIED | Real FAST run: `VERDICT=PASS_PARTIAL EXIT=0`, `acceptance-report.json` `verdict=PASS_PARTIAL exitCode=0`, `runRecord={verdict:PASS, ok:true, receiptResult:PASS_PARTIAL}`, `.bzmag-run.json` `verdict=PASS`, receipt `result=PASS_PARTIAL`; master log `Counts: PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, `FAILURES: 0`. |
| A2-1 | An incomplete requested profile must not report a misleading PASS/exit 0 | VERIFIED | Matrix cases: empty FAST records, FAST/INTEGRATION/PERFORMANCE/GUI each missing one required stage, a skipped required FAST stage and a GAME level with a missing witness all return NOT_READY, exit 2, run record FAIL; `Acceptance-Verdict.ps1` gates every level on synthetic profile completeness, not only on aggregate counts. |
| A3-1 | Synthetic readiness and native verification are separate facts | VERIFIED | `syntheticProfileComplete`, `strictSyntheticReady`, `nativeVerification.status` and `requestedPolicySatisfied` are computed independently; matrix proves synthetic PASS + native FAIL/BLOCKED and native PASS + synthetic FAIL, and that FAST profile completion is never strict release readiness (`strictSyntheticReady=false`). |
| A4-1 | Strict stage inventory: names, duplicates, statuses, skip reasons | VERIFIED | Unknown stage identities, duplicate identities, empty names, blank status, invalid stage level, unreasoned skips and a routine RELEASE that lost an opt-in GAME skip row all block readiness and are named in the report. |
| A5-1 | Structural failures visible in log, exit, record, receipt, cleanup | VERIFIED | `FAILURES:` counts stage failures plus structural policy defects (`structuralDefects`), the report carries `exitCode`, and cleanup still requires `PASS|FAIL` run records plus an `EVIDENCE.md` citation. |
| A6-1 | Inexpensive runner integration oracle, existing 18 scenarios kept | VERIFIED | `tools/Test-AcceptanceVerdict.ps1` grew from 18 to 157 assertions: the original scenarios, incomplete-profile cases, synthetic/native separation, strict inventory, the outcome mapping, a real run-record/receipt write in a throwaway folder, and source-level assertions that the runner consumes the single mapping and contains no hard-coded exit. FAST stage `acceptance-verdict`, log SHA-256 `9F8B...` see EVIDENCE. |

### Wave B — recovery loads the pre-conflict baseline, not the live folder

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1-1 | Immutable original bytes survive an external rewrite | VERIFIED | `MapPackage` captures the editable member bytes at open (`original_members`); `RecoveryState.encode_baseline` embeds them content-addressed (SHA-256 per member) in the schema-2 artifact. `conflict_recovery.gd`: after the source BZN is rewritten externally, the artifact still reopens from `embedded-baseline` with the local height edit and the complete original member identity. |
| B1-2 | Recovery survives external deletion and artifact relocation | VERIFIED | The oracle deletes every source member after the snapshot and reopens the artifact with the edit intact; a copied artifact in another folder reopens identically. Recovery no longer touches the live folder at all in baseline mode. |
| B1-3 | A corrupt or tampered artifact is refused, not partially applied | VERIFIED | A flipped baseline byte fails member SHA verification ("corrupt"); an edited journal that disagrees with `stateFingerprint` is refused; the writer reopens every artifact it publishes and reports failure instead of "saved" when the fingerprint does not reproduce. |
| B1-4 | A partial artifact is labelled partial and reports its missing members | VERIFIED | `baseline.complete=false` with `missing`/`reason`/`excluded`; the reader falls back to the historical observed-bytes contract, reports `recovery_baseline=observed-fallback`, and refuses a further external change. Bounded storage: 32 MiB editable-member budget, image/code companions excluded. |
| B1-5 | Changed object/path ordering and changed terrain dimensions | PARTIAL | Indices are applied to the embedded original baseline, so an externally reordered or resized source cannot receive them; no fixture produces a reordered/different-dimension external source yet. |
| B3-1 | Reload after recovery must not silently discard newer work | IMPLEMENTED | `reload_from_disk()` refuses while an edit gesture/preview is active, and discards unsaved state only when a recovery artifact still matches the exact `edit_revision` and state fingerprint and its bytes still hash to the recorded value; the message names the artifact. No automated editor-level witness of Cancel/discard yet. |
| B2/B5 | Explicit rebase and semantic three-way merge | DEFERRED | Not implemented. Nothing in this pass applies indexed edits to a different identity or claims a merge capability. |

### Wave C — watcher state model completed

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1-1 | The full unresolved set is reported, including settled facts | VERIFIED | `verify_now()` re-observes baseline ∪ unresolved against `original_baseline` and reports `unresolved_modified/deleted/added` plus the legacy arrays; a settled deletion, an adopted addition and a mixed conflict are each named, and repeated revalidation stays truthful. |
| C2-1 | One coherent audit candidate identity | VERIFIED | `_confirm_candidate()` moves `_audit_pending` with the fresh sha; a second hidden edit inside the debounce window settles on the freshest bytes (`the settled hidden edit reports the freshest bytes, not the stale observation`). |
| C3-1 | No generation-scoped state leaks across documents | VERIFIED | `watch()` clears `_audit_pending`; reusing one watcher across two maps with overlapping member names reports no pending candidate or unresolved fact from the previous document. |
| C4-1 | Reversion and membership semantics | VERIFIED | A→B→A resolves; deletion→identical bytes resolves; an added member that disappears resolves; an added member that stays is an unresolved addition; a self-written adoption advances the documented identity. |
| C5-1 | Bounded INF parsing, damaged-package membership | VERIFIED | `package_members_for()` reads at most 1 MiB of INF and still returns stem-resolved members when the INF or a required member is missing, so the watcher keeps working on a damaged package. |
| C5-2 | Case collisions, Save As, autosave, export, playtest prep | PARTIAL | The resolver still refuses an ambiguous (case-colliding) set without reporting it as a specific conflict; Save As/autosave/export paths reuse the same watcher and were exercised by the suite but not by named witnesses. |

Verification subject boundary: the first FAST run started before the last
watcher edits, so its `external-change` stage executed the pre-change oracle
(44 assertions, log `16F9022C...`). A second FAST run on the final tree ran the
new watcher oracle (66 assertions, `FAILURES: 0`, log `84807A4A...`) and the
recovery oracle (36 assertions, log `043E6881...`); `VERDICT=PASS_PARTIAL
EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log
`6DA2214F0895F64B8C7F11738E9D15BDB3FD36A61188FE3AD13938965BCFC16E`, artifact
unverified (dirty tree, no rebuilt package) so nothing here is a release claim.

### SAIPEN memory blocker (operator action required)

`saipen checkpoint` appended `E-1458`, then post-write verification refused the
ledger: `.saipen/LOG.md:2` (`E-1358`) declares `parent: E-1357`, and the sealed
segments it references (`LOG-001.md`, `LOG-002.md`, still listed in
`.saipen/GC_STATE.json` as sealed closure sources) are absent from
`.saipen/logs/`. `saipen validate` reports the same dangling parent plus five
pre-existing improve-sweep link findings; `saipen recover` refuses because the
recovered state still fails that verifier; `storage store list` has no store to
restore from. No sanctioned command can repair the sealed history, and hand
editing `LOG.md` is forbidden.

Consequences, recorded honestly:

- The pending op `checkpoint-c47ecc86141a43469989ee36579b1679` stays pending, so
  `saipen status` reports `checkpoint-invalid` and every further lifecycle write
  (transition, checkpoint, `source disp`) is unavailable.
- SRC-042 dispositions were **not** updated through `source disp`; the counts
  remain 84 VERIFIED / 11 IMPLEMENTED / 8 BLOCKED. The clauses this pass
  actually changes are R022/R025/R026/R027/R028/R032/R033/R035 (recovery
  baseline, bounded storage, partial honesty, unresolved visibility) and the
  runner clauses behind R082/R086 (still IMPLEMENTED pending a clean RELEASE).
- This pass is **uncommitted** by design: with no route to STATE/BOARD/LOG the
  protocol forbids commit/push and forbids declaring DONE. The changed files are
  listed in `docs/EVIDENCE.md`.
- T-94 stays DOING / BUILD. T-90 remains operator-blocked. No coverage, receipt,
  publication or native witness was fabricated.

## T-94 continuation — integration verification and environment repair (2026-11-30, third pass)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D3-1 | A missing generated local tool must not be mistaken for a product defect | VERIFIED | `terrain-workflow` failed with "Could not create child process: build\terrain_oracle.exe". The binary is generated and was absent; `tools/terrain_oracle.cpp` is tracked. New `tools/Build-TerrainOracle.ps1` restores it (rebuilt decoder: 29.45 ms decode, `HeightsOnly: changed 0`); the stage then PASSed standalone (`FAILURES: 0`) and in INTEGRATION run 2 (131.0 s). |
| D3-2 | A hard 30 s cap on a nested validator process is too tight for host variance | VERIFIED | Cold `-ValidateOnly` measured 13 847 ms; the cap was exceeded under concurrent load and reported a passing validation as a TIMEOUT. `Start-Playtest.ps1 -ValidatorTimeoutMs` (default 90 000) bounds it; validation semantics unchanged. `playtest-assets` PASS 299.1 s in INTEGRATION run 2. |
| D3-3 | The hygiene oracle must not race the OS for a child's identity | VERIFIED | Two load-time failures ("Dry run did not distinguish registered and untracked children") came from asserting immediately after `Start-Process`; CIM can expose the process before its command line. `Test-RunHygiene` now waits (15 s bound) for both fixture children and asserts they became observable; assertions unchanged. Three consecutive standalone PASS plus suite PASS (13.6 s). |
| D3-4 | INTEGRATION product stages on the changed tree | VERIFIED (product) | Run `bzmag-accept-5579be22dd7741d6b19486adc6258eb8`: 25 PASS / 2 FAIL. `terrain-workflow`, `compatibility-truth`, `object-authoring`, `env-and-mission`, wire and dock stages PASS; the two FAILs were `run-hygiene` (fixed and re-verified) and `build-integrity` (expected stale root artifact). |
| D3-5 | `build-integrity` must pass | BLOCKED (human) | It correctly refuses the root package published from an earlier commit while live `app/` and `tools/` bytes changed. Passing it needs a clean commit and `Build-Desktop.ps1 -RequireClean -ToRoot`; both are unavailable while the SAIPEN memory block forbids commit. A `-dirty` root publish was refused as misrepresentation. |
| D3-6 | Final FAST on the completed tree | VERIFIED | `VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `A6740827...`, report `exitCode=0`, run record `PASS`, `structuralDefects=0`; artifact unverified (dirty tree) and GAME witnesses skipped by policy. |

### Update to the SAIPEN memory blocker

The blocker is unchanged: `.saipen/LOG.md:2` (`E-1358`) cites `E-1357`, whose
sealed segments are absent from `.saipen/logs/`; no sanctioned command repairs
it; `recover` refuses; `storage store list` has no store. All lifecycle writes,
`source disp` coverage updates, DONE and commit remain unavailable. The
uncommitted file set now also includes `tools/Build-TerrainOracle.ps1`,
`tools/Start-Playtest.ps1`, `tools/Test-RunHygiene.ps1` and `AGENTS.md`.

## SAIPEN memory — exact write-lock diagnosis (2026-11-30, after the repair pass)

Deeper inspection of the runtime (`8.1.2`) establishes why no agent-side route
exists, not merely that `saipen continue` refuses:

- Every plan apply (`plan.py:204`) runs `fast_check.validate_project` as its
  `core_fast` semantic verifier. That verifier reports
  `LOG: E-1358 parent E-1357 does not exist in the ledger` for this repository,
  so **every** mutation (checkpoint, transition, ticket done, source disp) is
  refused after its write and rolled back. Earlier checkpoints today (E-1456,
  E-1457) succeeded, so `.saipen/logs` existed then and disappeared afterwards.
- Only two engine paths declare `inherited_findings` so the verifier judges the
  write instead of the repository history: `ticket compact` (BOARD repair) and
  the protocol-level `reconcile_protocol_state`. The latter cannot run while any
  pending operation exists, and `ticket compact` cannot close a ticket.
- The pending `checkpoint-c47ecc86141a43469989ee36579b1679` has all three
  targets applied (`conflicts: false`) and failed only post-write verification.
  The sanctioned journal resolver refuses all three classes for the same reason:
  `accept_live`/`replan` re-verify the untouched repository, and
  `recover resolve ... --resolution reconcile` returns
  `NEEDS_REPAIR: reconciling leaves an invalid repository: LOG: E-1358 parent
  E-1357 does not exist in the ledger`. It writes zero net bytes.
- The sealed segments are unrecoverable on this host: the settled seal operation
  record (`.saipen/recovery/settled/seal-log-b5371dd4ebc846598e14f4bf954f40c0`)
  preserves only hashes (LOG-002 `8a7b9138d30bc50b`), the settled index stores
  manifests rather than event text, `storage store list` is empty, and a bounded
  search of the project, the SAIPEN runtime and the temp root found no copy.

Therefore T-94 cannot be closed from inside the session and the board will keep
reporting it as actionable. The human action is exact: restore
`.saipen/logs/LOG-001.md` and `LOG-002.md` from a backup or machine that has them
(the seal record gives their hashes, so the restore is verifiable), or
re-initialize the project memory under operator authority; then `saipen recover`
settles the pending op and normal lifecycle writes resume.

### INTEGRATION run 3 (2026-12-01)

`bzmag-accept-d31a766354974713aeadb75161df3d9b`, master log `F418B141...`:
26 PASS / 1 FAIL (only `build-integrity`, stale root artifact) / 0 TIMEOUT /
0 BLOCKED / 3 SKIPPED, `NOT_READY` exit 1 (recorded, not rewritten). The three
stages repaired in this pass are green in the profile that previously failed
them: `run-hygiene` 20.5 s, `terrain-workflow` 90.8 s, `playtest-assets` 304.6 s.
This is the strongest acceptance state reachable without a commit, and the
remaining FAIL is the release-artifact gate that requires one.

## T-94 continuation — recovery safety, atomic identity and export (2026-12-01)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R022/R025/R026/R027/R028/R032/R033/R035 | A partial recovery must never be reported or used as a complete recovery | VERIFIED | `RecoveryState` classifies `COMPLETE_INDEPENDENT`, `COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES`, `PARTIAL`, `FAILED`; the writer declares the class and verifies the reopened artifact; the reader re-derives it and refuses disagreement; the reload guard accepts only a decoded complete class and re-reads the artifact. `conflict_recovery.gd` 56 PASS / `FAILURES: 0`. |
| C1 | Hashes, parsing and baseline capture must come from one byte observation | VERIFIED | `MapPackage.open()` reads each member once and uses those bytes for hashing, parsing and baseline capture; non-editable companion bytes are released after open. `Test-Terrain` three chained `FAILURES: 0`; final FAST and INTEGRATION green. |
| C2 | The baseline schema must reject malformed records before allocation | VERIFIED | Strict decoder checks schema, complete flag, required manifests, name shape/traversal, case collisions, member and total sizes, Base64 shape, decoded size and digest. New adversarial cases in `conflict_recovery.gd` all PASS. |
| C4 | A recovered map must export honestly when its original folder is gone | VERIFIED | Recovered BZN/TRN export uses embedded bytes; the oracle exports after deleting the editable source members and refuses with a named external member when a required companion is removed. |
| B3 | Explicit discard must be separate from guarded reload | VERIFIED | File > `Discard Unsaved and Reload…` is a confirmed, separate action; `reload_from_disk` still refuses without a complete verified guard. |
| G4/H | Clean release artifact and coverage dispositions | BLOCKED (human) | Final INTEGRATION `bzmag-accept-a5b0da0c5df54b9c960b377446b355fe`: 26 PASS / 1 FAIL (`build-integrity`, stale root artifact) / 0 product FAIL / 3 policy skips, `NOT_READY` exit 1. A clean commit and root rebuild are forbidden by the SAIPEN memory block, so coverage dispositions remain unchanged. |

The SAIPEN block itself is unchanged and now has a documented search result: the
01.12 audit archive contains no `.saipen/logs`, the named 30.11 archive is absent
from the mounted drives, and no file of the historical sizes exists on C: or V:.
The exact inputs remain `LOG-001.md` (`09b5a14630565d81`) and `LOG-002.md`
(`8a7b9138d30bc50b`) under `.saipen/logs/`.

## SAIPEN memory — resolved through the supported acceptance (2026-12-01 15:52Z)

The blocker sections above are historical. The installed runtime (8.1.4)
supports the owner-authorized exit for a ledger whose only defect is a missing
parent edge, and the operator continuation handoff covers this condition
(bounded search, no mission stop, "use supported alternative lifecycle
recovery"). The acceptance was bound to that handoff's exact bytes:

- `saipen recover accept-history-loss --authority-file
  "V:/___VAC/_PIC/_Clipboard_stuff/SAIHANDOFF-BZ_MAP_MAG-59.md"`
  -> `HISTORY_LOSS_ACCEPTED`;
  record `.saipen/recovery/history-retention/accept-584504204b82.json`
  (`record_sha256 7c2be76ce7436882…`, `authority_sha256 8a3ab53dd234961e…`),
  edge `E-1358 -> E-1357`, `retired_before 1358`, `history_complete: false`.
  The surviving `LOG.md` was not rewritten and no event was fabricated.
- `saipen validate --json` -> `VALID`, `CURRENT_PASS`, 2 warnings (the retired
  parent and the legacy sweep links whose cycles predate the acceptance date).
- `saipen recover --json` -> `RECOVERED
  checkpoint-c47ecc86141a43469989ee36579b1679` (all targets had been applied;
  only the post-write verifier had refused).
- `saipen continue --json` -> `PHASE BUILD T-94`.

The waiting tree is committed on top of `ed1c139`: `fd7d84c` (recovery
baseline), `a982686` (watcher), `7ecfac1` (acceptance outcome), `8e384c4`
(playtest timeout), `66f77ec` (hygiene race), `2edc724` (TER decoder builder).
Focused oracles were re-run on the exact committed tree: external-change 66
PASS / `FAILURES: 0`, conflict-recovery 56 PASS / `FAILURES: 0`. The
`build-integrity` gate that was BLOCKED on a clean commit is now reachable and
is re-proven in the evidence entry for this pass. Restoring the exact sealed
segments later remains valid and is not forbidden by the acceptance record.

## T-94 continuation — clean synthetic RELEASE (2026-12-01)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| G4 | Clean packaged artifact with exact source identity | VERIFIED | `Build-Desktop.ps1 -RequireClean -ToRoot` on HEAD `2cfcd8f`, clean tree, produced `2cfcd8f-0d925d85b86c-clean-ded17582a9cb`; live PCK `fe5ebb57464b5da8…` and EXE `ae29b51b12e607fe…` match the release pointer; manifest records source digest `0d925d85b86ca342…` and helpers `069efda11deea18e…`. |
| H / R082 / R086 | Canonical synthetic RELEASE, zero required skips | VERIFIED | Run `bzmag-accept-d94cef0b109e4c8b85cc3a8384b7646f`: `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log `36F943CD…` (`FAILURES: 0`, `Dirty=False`, `Verified=True`), run record `PASS` with the same log hash, receipt `result=PASS`, `strictReleaseReady=true`. The two skips are the reason-coded opt-in GAME rows; no game was launched. |
| Native witness set (R088–R091) | Real BZCC export/reimport, normal exit, zero SAVEGAME CORRUPT, tile witnesses | BLOCKED (operator opt-in) | The canonical synthetic run reports `nativeVerification.status=NOT_REQUESTED` and reason-codes both GAME rows. Per the operator policy that real BZCC is explicit opt-in, no game session was started and no historical native result is transferred. |

The earlier `G4/H BLOCKED (human)` row is superseded by this section; it is kept
above as the historical record of the state under the memory block.

## T-94 continuation — Wave A complete editor-state recovery (2026-12-01)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1/A2 draft loss | An uncommitted Node Graph draft must never be dropped by a reload; the recovery boundary must cover every unsaved user-state component | VERIFIED | `RecoveryState.state_record()` embeds the draft and the state fingerprint covers it; a document-only fingerprint is refused; the guard captures the draft; reopening the artifact restores the exact graph parameter as an uncommitted draft. `conflict_recovery.gd` 66 PASS / `FAILURES: 0` plus the production-editor `t81-open-cancel` section. |
| A3 discard safety | Explicit discard is confirmed, bound to the document that asked, and a failed reload keeps the live state | VERIFIED | `t81-open-cancel` proves Cancel/Confirm, a stale confirmation after a document switch, ordinary reload refusing without a complete guard, and a failed target reload preserving both the document and the draft. |
| Wave A release | The Wave A bytes ship with an exact clean synthetic RELEASE | VERIFIED | Artifact `0fb7b20-4cf90cf48430-clean-d052753ad15e`; run `bzmag-accept-0a55ca4b8a3e44b48c14c6919fc2370f`: `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips; master log `94857AEE…`, `Verified=True`. |

An intermediate RELEASE attempt (`bzmag-accept-9086a2ce…`) failed only
`t81-open-cancel` because the runner passes backslash paths and `open_map`
normalizes them; the six failures were comparison artifacts, fixed in `0fb7b20`
and re-proven. Product behavior was not involved.

## T-94 continuation — Wave B manifest truth (2026-12-01)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1 | Every member name must be safe before any filesystem operation | VERIFIED | `original_manifest_problem()` applies the decoder's name and digest rules to `originalFiles`: traversal, separators, absolute forms, malformed digests and case collisions are refused; the check runs before any recorded name reaches `package.files`. `conflict-recovery` 73 PASS / `FAILURES: 0`. |
| B2 | A complete baseline must account for the original package exactly | VERIFIED | Every original member must be embedded or declared external, every embedded member must carry the declared original hash, a member cannot be both, and an editable member cannot be reclassified as an external dependency. The check is independent of `baselineIdentity`, so self-consistent metadata alone never proves the manifest. |
| B4 | The validated artifact itself must authorize the operation | VERIFIED | The reload guard hashes, parses and classifies one byte observation; an appended byte that keeps the record parseable still refuses the reload (`t81-open-cancel`, `FAILURES: 0`). |
| Release | Wave B bytes ship in an exact clean synthetic RELEASE | VERIFIED | Artifact `e5f2002-bb47a87e694f-clean-c28f00044299`; run `bzmag-accept-38f27a48b6fb4f19aaa9cd54abee0e8c`: `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `688C2831…`, `Verified=True`. |
| R096 publication | No invalid publication references | VERIFIED | The RELEASE `build-integrity` stage verified the complete publication graph (pointer, immutable release directory, manifest, helper bytes; log `D1F3177D…`) and `tools/Test-BuildPublication.ps1` reported `FAILURES: 0`. |

## T-94 continuation — named clause closure, clean artifact and synthetic RELEASE (2026-12-01)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R017 | Case-insensitive Windows paths | VERIFIED | `external_change.gd` 74 PASS / `FAILURES: 0` (log `91E30905…`): a differently cased map path resolves the same package with the on-disk casing; `conflict_recovery.gd` 76 PASS (log `DC2340AF…`): `BRAVELILTOASTER.BZN` opens with the complete on-disk member identity. |
| R018 | Case-colliding names | VERIFIED | Collision refusal is witnessed at the reachable boundaries: `RecoveryState.decode_baseline` refuses case-colliding baseline members and `MapDocument.open` refuses case-colliding `originalFiles` (`conflict_recovery.gd`, 76 PASS). A same-stem collision pair cannot exist on this case-insensitive NTFS volume; `MapPackage.open` and `package_members_for` refuse the ambiguous set instead of choosing a member. |
| R019 | Deleted or renamed members | VERIFIED | `external_change.gd`: a same-stem rename `map.sky → map.des` is a deletion plus an addition, a rename leaving the stem is only a deletion, a settled deletion stays unresolved, identical bytes restore resolves it. |
| R020 | Newly introduced INF companion references | VERIFIED | `external_change.gd`: an INF rewritten after the watch to add `maptga = extra.tga` makes the differently stemmed companion a reported addition and the INF edit a reported modification. |
| R050 | Concurrent readers and writers | VERIFIED | `Test-PlaytestAssets.ps1` PASS (log `0F8CBBB2…`): two concurrent launcher processes validated one uncached subject, produced the same route/status, and every published entry was complete and parseable. |
| R067 | Partial fixture creation | VERIFIED | Same oracle: a truncated final cache entry is a miss and is repaired by a real validation; a fresh `.tmp` stage survives a concurrent writer's orphan reap; a one-hour-old stage is reaped. |
| R071 | Failed restoration reporting | VERIFIED | `Test-BuildPublication.ps1` `FAILURES: 0` (log `7B1144A6…`): an unverifiable restoration throws `PUBLICATION_RECOVERY_REQUIRED` naming the item, keeps the journal and leaves the live bytes untouched; interruption and hard-kill recovery restore the previous set or complete the new one. |
| R088 | Native export and reimport | VERIFIED (offline only) | `Test-Terrain.ps1` three chained `FAILURES: 0`, edited export with reimport 914.7 ms (log `2A57FE8F…`); recovered native export/reopen in `conflict_recovery.gd`. No game was launched; R089/R090/R091 stay BLOCKED because real BZCC execution is explicit operator opt-in. |
| R102 | Complete final report | VERIFIED | The final report below carries every required category, including the honest unfinished work and the separate native runtime status. |

### Final report (T-94 countersign)

- **Actual new editor-facing capabilities this pass:** none. This pass added
  oracle coverage only; the previously recorded recovery, conflict and
  draft-safety capabilities are unchanged. Wave A native pitch/roll, object
  serializers, environment authoring and sound-point creation remain
  unimplemented and are the next engineering obligation.
- **Native offline compatibility:** terrain workflow edited export and reimport
  with three chained `FAILURES: 0`; a recovered package exports its embedded
  native BZN. No native runtime claim is made.
- **Large-map recovery support:** unchanged. The embedded baseline is bounded
  at 32 MiB of editable members; no map above that budget has a recovery
  witness, so R032's VERIFIED scope is the supported bounded baseline, not
  comprehensive large-map recovery.
- **Actual semantic merge scope:** none. Three-way merge remains unimplemented
  and no unsupported merge capability is exposed.
- **Product performance before/after:** no new measurement this pass. The
  previously recorded Grayscale improvements stand (Draft Safety 169.426 →
  120.338 s, mask/grayscale subset 86.071 → 40.633 s). The current full
  `draft-safety` stage measured 169.9 s, so the 45–60 s target is not met.
- **FAST and INTEGRATION timings:** FAST profile 795.7 s (13 m 16 s),
  INTEGRATION product stages 343.1 s, PERFORMANCE 74.2 s, GUI 152.1 s; whole
  canonical run about 22 m 45 s. FAST is above the 2–3 minute objective.
- **Storage footprint:** the RELEASE evidence folder is under
  `V:/_TEMP_/bzmag-accept-30292c9d21bc4bbea7ac35d5192583c0`; generated
  `build/` run folders are pruned under the uniform keep contract.
- **Audited requirement dispositions:** 103 derived clauses; 99 VERIFIED and 4
  BLOCKED. The BLOCKED set is R068 (machine restart), R089 (normal BZCC exit),
  R090 (zero SAVEGAME CORRUPT) and R091 (native Color Layer/TileTexture
  witnesses) — all requiring an operator-controlled restart or game session.
- **Exact verified distribution artifact:** `b54be0d-bb47a87e694f-clean-c28f00044299`
  (PCK `241cbf1a2e302282…`, EXE `ae29b51b12e607fe…`, source digest
  `bb47a87e694f3ea2…`, helpers `069efda11deea18e…`), published to the repo
  root from clean HEAD `b54be0d`.
- **Synthetic release readiness:** `READY_FOR_RELEASE`, exit 0, 28 PASS / 0
  FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log
  `8B97E64744CE78CCF4D66D379004FDD3384E9D4EA5BB634C0EA5DF034BF6A977`,
  `strictReleaseReady=true`.
- **Separate native runtime status:** `nativeVerification.status=NOT_REQUESTED`;
  both GAME rows were skipped with the opt-in reason. No Battlezone process was
  started, stopped or manipulated.
- **Genuine remaining limitations:** embedded-baseline budget and dependency
  semantics still bound independent recovery; no large-map witnesses; no
  semantic merge; no native pitch/roll, sound-point or environment authoring;
  FAST and draft-safety performance objectives unmet; desktop/native witnesses
  remain opt-in.
- **Honest unfinished work:** handoff Waves A (native editor expansion), C
  (bounded large-map recovery), D (semantic merge) and the remaining B/E items
  are not implemented in this pass. R068 (machine restart) and R089–R091
  (native runtime) stay BLOCKED and nonterminal because they require an
  operator-controlled restart or game session; T-94 therefore remains open.
  The mission's product obligations are carried forward.
- **Actual parallel execution evidence:** none this pass. All work ran
  sequentially; the only concurrency was the controlled two-process cache
  oracle, which is a test subject, not parallel engineering lanes.
- **Current SAIPEN lifecycle state:** BUILD T-94; history `PARTIAL_ACCEPTED`,
  `history_complete=false`, acceptance `accept-584504204b82`; no synthetic
  event was created.

## T-94 continuation — product increment: native pitch/roll, live gray mask, stale-discard safety (2026-12-02)

| ID | Change | Status | Evidence |
|---|---|---|---|
| A1 | Native Pitch/Roll authoring | VERIFIED (offline) | `MapDocument.rotate_object_local` and `set_object_rotation` write the complete 3x3 basis; `object_authoring.gd` `FAILURES: 0` proves undo/redo, `.bzmag` reopen, native export/reimport, float32-exact matrix bytes and unaffected records (log `685AA1C9…`). |
| A1-ui | Accessible editor controls | VERIFIED | The docked Attributes panel exposes writable Pitch/Roll fields and local-axis tilt buttons; Scale stays read-only with an explicit in-game caveat. |
| B2 | Gray View mask painting | VERIFIED | Mask strokes are admitted in the matching gray domain and update only touched samples with a dirty-rect repaint. `draft_safety.gd` 104 tests `FAILURES: 0`; microbenchmark 1024² full rebuild 946 us vs 112 us for a 256-sample dab; FAST `draft-safety` stage 151.9 s (was 169.9 s). |
| D1 | Stale discard authorization | VERIFIED (RED/GREEN) | The confirmation binds document id, complete-state fingerprint (draft included) and edit generation; `t81_open_cancel.gd` `FAILURES: 0` proves a draft-only and a same-document change retire the pending answer instead of reloading. |
| Release | Exact clean artifact and canonical RELEASE | VERIFIED | Artifact `4b203d5-6bc3dac1b78b-clean-82729dfb44b4` (PCK `dde20599…`, EXE `ae29b51b…`, source `6bc3dac1…`, helpers `069efda1…`); run `bzmag-accept-83696a9e105245f7a2ce498a27d85ea7`: `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `CEB234A4…`, `strictReleaseReady=true`. |

### Final report update (T-94 countersign)

- **New editor-facing capabilities:** writable Pitch and Roll (fields plus
  local-axis quick buttons) through the verified native basis writer; mask
  brush painting is now live inside Gray View with incremental overlay updates.
- **Changed production files:** `app/core/map_document.gd`,
  `app/ui/object_attributes_panel.gd`, `app/editor.gd`.
- **Native offline compatibility:** the authored basis survives native
  export/reimport with twelve float32-exact matrix words and every unaffected
  record intact; terrain export/reimport remains three chained `FAILURES: 0`.
- **Large-map recovery scope:** unchanged. The embedded baseline stays bounded
  at 32 MiB; no map above that budget has a recovery witness.
- **Actual semantic merge scope:** none. Three-way merge remains unimplemented.
- **Performance before/after:** FAST `draft-safety` 169.9 s -> 151.9 s on this
  host; gray mask dab update 112 us vs 946 us full rebuild (8.4x) with a 16x16
  repaint instead of the full map. The 45-60 s draft-safety target is not met.
- **FAST and INTEGRATION timings:** this run summed 1233.5 s of stage time
  (FAST 677.6 s, INTEGRATION product 321.8 s, PERFORMANCE 73.1 s, GUI 161.0 s),
  about 20 m 34 s wall time. FAST remains above the 2-3 minute objective.
- **Storage footprint:** generated build folders and superseded evidence are
  pruned under the uniform retention contract; the newest PASS run is kept.
- **Audited requirement dispositions:** unchanged at 99 VERIFIED / 4 BLOCKED
  (R068, R089-R091, all external opt-in or machine-restart authority).
- **Exact verified distribution artifact:** `4b203d5-6bc3dac1b78b-clean-82729dfb44b4`.
- **Synthetic release readiness:** `READY_FOR_RELEASE`, exit 0, 28 PASS / 0 FAIL.
- **Separate native runtime status:** `nativeVerification.status=NOT_REQUESTED`;
  no Battlezone process was started, stopped or manipulated.
- **Actual parallel execution evidence:** none this pass; the waves ran
  sequentially. No parallel jobs are claimed.
- **Genuine remaining limitations and unfinished work:** Job C (bounded
  large-map baseline storage and semantic three-way merge) is not implemented;
  additional native serializers, sound-point creation, environment authoring and
  the TileTexture regional fixture remain from Wave A; the performance targets
  are unmet. These stay carried forward for the next shift.
- **Current SAIPEN lifecycle state:** BUILD T-94; history `PARTIAL_ACCEPTED`,
  `history_complete=false`; no synthetic event was created.

## T-94 continuation — bounded durable baseline storage (2026-12-02, sidecar increment)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | A baseline above the embedded budget must publish bounded, durable, independently verifiable bytes | VERIFIED (offline) | Recovery baseline schema 2 stores members as content-addressed sidecar blobs (`<artifact>.bzmag.blobs/<sha256>`) with a 256 MiB bound; the writer stages artifact and blobs privately, re-hashes and reads back every blob, publishes blobs before the artifact and rolls the blob folder back if the artifact rename fails. |
| C1-large | A real large native package must recover independently of the source folder | VERIFIED (offline) | `conflict_recovery.gd` 105 PASS / `FAILURES: 0`, log `30A00633…`: a 4096 m map with a maximal layered TER (29,551,876-byte baseline) publishes a 4,321-byte artifact plus 5 blobs in 1,219 ms, reopens with the height edit and exact fingerprint, survives deletion of every editable source member, exports natively and reopens after relocation. |
| C3 | Recovery classifications stay honest for sidecar storage | VERIFIED | A missing blob refuses the open, classifies PARTIAL and cannot establish the reload guard; a corrupt blob refuses with a named error and classifies FAILED; a pre-existing blob folder refuses the snapshot without publishing an artifact. |
| C1-retention | Bounded retention and cleanup of older recovery generations | PARTIAL | One blob folder per artifact; repeated recovery saves create independent generations, and no automatic pruning of recovery snapshots or their blob folders exists yet. The 256 MiB sidecar bound is a hard refusal, not an unlimited store. |
| C1-fast | The changed tree passes the focused FAST profile | VERIFIED (dirty tree) | `VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `74E1A56C…`; `conflict-recovery` 105 PASS in 19.6 s (log `97EE403A…`); total stage time 549.9 s. Not a release claim. |
| C1-release | The sidecar bytes ship in an exact clean artifact with a canonical synthetic RELEASE | VERIFIED | Artifact `e63b024-a41dbd865f38-clean-47fe0cf9364f` (PCK `8af91fe3…`, EXE `ae29b51b…`, source `a41dbd86…`); run `bzmag-accept-11700f6a…`: `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `8F90E36F…`, `strictReleaseReady=true`, artifact verified. |
| C2-merge | Actual semantic three-way merge | DEFERRED | Not implemented; no unsupported merge is exposed. |

### Final report update (sidecar countersign)

- **New editor-facing capability:** conflict-safe recovery now covers large
  native maps without a ~39 MB Base64 JSON artifact; the artifact stays
  kilobytes and the immutable bytes live in verified content-addressed blobs.
  Reload authorization re-verifies those blobs on every decision.
- **Changed production files:** `app/formats/recovery_state.gd`,
  `app/bridge/snapshots.gd`, `app/core/map_document.gd`,
  `app/formats/map_package.gd`, `app/editor.gd`.
- **Native offline compatibility:** the recovered large map exports its native
  BZN and TER after every editable source member is deleted; the existing
  1024x1024 embedded-baseline cases are unchanged.
- **Large-map recovery scope:** bounded baseline capture at 256 MiB (sidecar)
  and 8 MiB (embedded). No map above 256 MiB is supported. Blob folders are
  per-artifact and are not shared or automatically reaped.
- **Actual semantic merge scope:** none.
- **Measured performance:** 29.5 MB baseline snapshot 1,219 ms end-to-end
  (stage, blob hashing/read-back, artifact publication, full reopen); artifact
  4,321 bytes, 5 blobs. The embedded path for the 6.1 MB Brave fixture is
  unchanged.
- **Clean artifact and canonical RELEASE:** artifact `e63b024-a41dbd865f38-clean-47fe0cf9364f`
  (PCK `8af91fe36f8195be…`, EXE `ae29b51b12e607fe…`, source digest
  `a41dbd865f38f640…`, helpers `069efda11deea18e…`), published from clean HEAD
  `e63b024`. Run `bzmag-accept-11700f6abfbb43abaa4658dd8b99644e`:
  `READY_FOR_RELEASE`, exit 0, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded
  opt-in GAME skips, master log
  `8F90E36F5723BD9EFE6D50D775C59F4C48CA1DFEAB7497DB982AB61C6B88FC6F`,
  `strictReleaseReady=true`, artifact `verified=true`, `gitDirty=false`.
- **FAST and INTEGRATION timings (RELEASE run):** FAST 667.3 s, INTEGRATION 159.8 s,
  PERFORMANCE 67.8 s, GUI 210.7 s; 1105.6 s of stage time. FAST alone on the dirty
  tree measured 549.9 s (`draft-safety` 130.8 s, `conflict-recovery` 19.6 s).
- **A4 sound-point investigation (bounded negative result):** no genuine
  `vrv_sndpoint` BZN record exists in the local references. A content search over
  the VRV checkout archive (1,005 BZNs), the VRV source tree, the installed BZ2R
  content and `map_references` found the class only in DLL strings
  (`VRV/Core/Missions/Instant.dll`, `Strategy02.dll`) and in the editor's
  label-crafted fixture, whose body belongs to a different native class. A
  from-scratch sound-point builder was therefore not invented; it stays pending
  until a real reference record is available.
- **Storage after this pass:** `Clean-Build.ps1 -Apply` removed 121.37 MiB of
  generated run folders; `Clean-TempEvidence.ps1 -Apply` removed two superseded
  acceptance folders and freed 1,145.01 MiB. `build/releases/` holds 53 entries
  (1.6 GB); its dry run proposes 654.9 MB of older snapshots, left in place
  because several are historical dirty builds cited in `docs/EVIDENCE.md`.
- **Honest remaining limitation:** the 32 MiB embedded limit was nearly the
  maximum editable native baseline (29.5 MB measured for a 2048² layered TER),
  so this increment is a storage/portability guarantee rather than access to
  previously unsupported map sizes. Automated retention of old recovery
  generations and semantic merge remain open.

## T-94 continuation — orientation scale preservation, atomic Apply and sidecar interruption adoption (2026-12-02)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Orientation editing must not destroy a read-only native transform property | VERIFIED | `object_orientation.gd` decomposes the basis into a right-handed rotation and positive axis scales; absolute and local orientation rebuild the same scale columns. `object_authoring.gd` `FAILURES: 0` (log `6496F65E…`) proves uniform (2,2,2) and nonuniform (2,3,4) survival, mirrored/sheared/nearly-singular refusals with no mutation and no history, and an unchanged unit-basis path. |
| A2 | Real editor controls and one logical Apply transaction | VERIFIED | The docked panel disables orientation fields/buttons with an explicit reason for unsupported bases; Apply preflights, then commits position and orientation in one `set_object_transforms_batch()` undo entry. Tests cover field apply, world yaw, local tilt, refresh-cancel, multi-selection and undo/redo; a refused Apply leaves the object unmoved. |
| A3 | Euler edge cases and no silent rewrite | VERIFIED | Tests cover ±90° pitch, 180° yaw, near-gimbal pitch, repeated identical orientation as a no-op with no history, and a finite near-gimbal basis. |
| A4 | Independent byte witness scope | VERIFIED | The export witness compares all twelve authored float32 words (nine basis + three origin) and proves every unaffected object record is byte-identical in the native export. |
| A5 | Class capability boundaries | PARTIAL | All 77 objects the object reader decodes across local Stock/VSR/1200 references are unit rotations, so the supported form is bounded and mirrors the recorded classes; VRV 1197 object records are not decodable, so no claim is made about their bases. Every unsupported form is refused rather than normalized. |
| E2 | Interrupted sidecar publication must recover without deleting a foreign folder | VERIFIED (offline) | `conflict_recovery.gd` 112 PASS / `FAILURES: 0` (log `E2381FD9…`): an interrupted publication whose sidecar is byte-for-byte the needed manifest is adopted and reopens with the exact state; a mismatched folder is refused explicitly and publishes no artifact; a folder created by this attempt is removed only when no artifact exists. |
| A-fast | FAST on the changed tree | VERIFIED (dirty tree) | `VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `F1AE117C…`, 574.6 s stage time; not a release claim. |
| A-release | Scale-safe orientation and sidecar adoption ship in an exact clean artifact | VERIFIED | Artifact `65a19b8-23aeb5f1e618-clean-4d6cc687cb00` (PCK `5b413233…`, EXE `ae29b51b…`, source `23aeb5f1…`); run `bzmag-accept-f97ab5b8…`: `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `7B12ACFD…`, `strictReleaseReady=true`, artifact verified, `gitDirty=false`. |

### Final report update (orientation countersign)

- **New editor-facing behaviour:** Pitch/Roll/Yaw authoring now preserves the
  native scale columns for the supported rotation+axis-scale form, refuses
  mirrored/sheared/singular bases with a visible reason, and commits combined
  position+orientation Apply as one undo step.
- **Changed production files:** `app/core/object_orientation.gd` (new),
  `app/core/map_document.gd`, `app/ui/object_attributes_panel.gd`,
  `app/bridge/snapshots.gd`.
- **Native orientation and scale semantics:** the supported form is a
  right-handed unit rotation times positive axis scales; unit bases remain
  byte-exact, scale columns survive orientation edits, and unsupported forms are
  refused without mutation. VRV 1197 object bases are not decoded locally.
- **Offline compatibility:** the authored transform survives native export and
  re-import with twelve float32-exact words and byte-identical unaffected
  records; a recovered sidecar map still exports natively after source deletion.
- **Recovery storage and interruption guarantees:** sidecar reuse requires an
  exact manifest match; adopted folders are never deleted; a mismatched folder
  publishes no artifact.
- **Clean artifact and canonical RELEASE:** artifact
  `65a19b8-23aeb5f1e618-clean-4d6cc687cb00`; run `bzmag-accept-f97ab5b8…`:
  `READY_FOR_RELEASE`, 28 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in
  GAME skips, master log `7B12ACFD…`, `strictReleaseReady=true`, artifact
  verified, clean tree.
- **FAST and INTEGRATION timings (RELEASE run):** FAST 632.3 s, INTEGRATION 249.0 s,
  PERFORMANCE 72.9 s, GUI 266.0 s; 1220.2 s stage time. Standalone dirty-tree FAST was
  574.6 s and is not a controlled comparison.
- **Actual semantic merge scope:** none. Three-way merge remains the next
  product milestone.
- **Genuine remaining limitation:** orientation editing does not expose scale or
  shear authoring; unsupported bases are refused. Automated retention of old
  recovery generations remains open.

## T-94 continuation — semantic three-way terrain merge (2026-12-02)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| M1 | A non-destructive three-way merge of terrain heights must exist in the product | VERIFIED | `app/core/semantic_merge.gd`: preview reads the documented baseline, the committed local field and the external `.TER`; per-sample take-external / keep-local / converge / conflict rules at native float32 precision. `semantic_merge.gd` 114 PASS / `FAILURES: 0` (log `114084D0…`). |
| M2 | The workflow must be reachable through ordinary editor controls | VERIFIED | File > Merge External Changes… and a top-bar `Merge` button open the docked `MergeDialog` (preview counts, conflict navigation with viewport focus, Keep Local / Take External, Apply, Cancel, Recheck). `merge_ui.gd` drives the real editor scene and dialog headlessly (`FAILURES: 0`, log `691F92CB…`). A real desktop/mouse witness is not claimed. |
| M3 | A merge preview must not modify the document or the source package | VERIFIED | Core oracle: preview leaves `edit_revision`, heights and disk hashes unchanged; cancel leaves the same state. `semantic_merge.gd` cases 1 and 10. |
| M4 | Conflicts must be explicit and decisions complete before mutation | VERIFIED | Unresolved conflict refuses with a named decision error; a decision for a non-conflict sample is refused; refused commits leave heights, baseline, member identity and history untouched. Local and external decisions both produce the expected field. |
| M5 | The commit must be transactional and undoable | VERIFIED | One history entry carries both sides (`base`, committed heights, edits, `.TER` bytes, block offsets, member hashes, captured original members); Undo restores the pre-merge identity and Redo the accepted external identity without rewriting the source. `package.check_sources()` is false after Undo while the disk still holds the external bytes, so the conflict is honestly re-armed. |
| M6 | Unsupported categories and incompatible grids must fail safely | VERIFIED | Membership changes, non-TER member changes, layout/version/granularity changes, terrain dimensions/origin changes and external colour/tile sample changes are refused before mutation; the resize case is witnessed with and without a WATR companion. |
| M7 | Layers must not be flattened to simplify the merge | VERIFIED | A sculpt layer added before the merge is byte-identical after the commit, and native export/reimport composes its delta over the merged field at the expected sample. |
| M8 | Native offline round-trip after a merge | VERIFIED | The merged document exports and re-imports; the unaffected BZN member hash is byte-identical, the grid and origin are preserved, and the merged external height plus the preserved sculpt delta appear in the re-imported TER. |
| M9 | Honest bounded scope | VERIFIED | Only the `.TER` height layer is merged. Colour samples, objects, paths, environment, layer deltas and Graph Studio drafts are outside the merge; no unsupported capability is exposed (R036/R037 remain honoured). |
| M10 | Focused and suite verification on the changed tree | VERIFIED | `Test-Terrain` three chained `FAILURES: 0`; `conflict_recovery` 112 PASS; FAST `VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `09B4A439…`, new stages `semantic-merge` 34.4 s and `merge-ui` 39.8 s PASS. Clean artifact `8aba038-14dec367fa6c-clean-3eb5e44f74c1` and canonical RELEASE `bzmag-accept-206fec0826eb434c9545d8f6a0a1d257`: `READY_FOR_RELEASE`, 30 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `2AD8F91D…`, `strictReleaseReady=true`, artifact verified, clean tree. |

Honest limits: the merge is a terrain-height merge, not a general package
merge; historical BZN/TER blind byte merging remains forbidden. A real
desktop/mouse witness of the dialog and colour/object/path/environment merge
categories remain open. The release claim above covers exactly artifact
`8aba038-14dec367fa6c-clean-3eb5e44f74c1`.

## T-94 continuation — TER channel integrity, conflict scalability and merge transactions (2026-12-02, SAIHANDOFF-65)

Subject: working tree on `235d914` (the audit's archived HEAD), changed by this
pass. The historical RELEASE for artifact
`8aba038-14dec367fa6c-clean-3eb5e44f74c1` is a prior subject and is not a claim
for this tree.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1/A2 | A height-only merge must not silently adopt any non-height TER channel | VERIFIED | RED: the old core compared only colour and tile ids; a new oracle failed 32 checks for changed layers 2, 3, 4, 5 and 7, material-only changes and mixed local/external materials (log `324A4181…`). GREEN: `SemanticMerge._layer_equal()` compares layers 1-7 per block with uniform/expanded equivalence; every difference refuses before mutation and names the channel. `semantic_merge.gd` 243 PASS / `FAILURES: 0` (log `4B6CA9CA…`). |
| A3 | Independent byte and semantic witnesses per non-height channel | VERIFIED | Case 12 changes heights plus each protected lane on real Brave packages and proves refusal, no history, no document change. Case 13 forces identical samples into expanded encodings and proves no false conflict. Case 14 refuses material-only changes instead of reporting up to date. Case 15 keeps a local colour edit across a refused external material change. Expected values come from the independent fixture reader (block table derived in the test), not from the merge helper. |
| A4 | Material refresh contract | VERIFIED (height-only scope) | The merge leaves every material channel semantically invariant, and case 13 compares the Top View material images (`slots`, `colors`, `weights`) before the merge, after it, after Undo and after Redo: all equal. `terrain_changed` (full region) plus `merge_state_changed` therefore remain the complete refresh contract while the scope is height-only. Cached 3D texture/shader refresh is not separately driven because no material data changes. |
| A5 | Near-linear conflict handling | VERIFIED | `MergeDialog` keeps a conflict-set dictionary and incremental counts; `commit` validates decisions through a set instead of `Array.has`. Scaling oracle on real 1024² Brave packages: 100 / 1,000 / 10,000 / 100,000 conflicts measured preview 682-757 ms, individual decisions 1-1,873 ms, bulk 0-31 ms, commit 799-1,190 ms; per-decision cost 21.2 us -> 18.7 us across the 10x step (log `262CC6DE…`). Single observations on this host, not medians. |
| A6 | Bulk conflict controls | PARTIAL | Keep All Local, Take All External and Reset All Decisions are implemented and driven through the real dialog (`merge_ui.gd` 45 PASS). Region-scoped keep/take/reset are NOT implemented; they depend on the region selection and heatmap work. |
| A7 | Conflict regions and heatmap | DEFERRED | No spatial grouping, region counts or Top View overlay yet. No claim is made. |
| A8 | Preview usability | PARTIAL | The dialog is now non-modal (`exclusive = false`) so the viewport can be inspected while the preview is open, and Apply revalidates the exact subject. No OS-level desktop/mouse witness and no integrated dock workspace; a real desktop review remains NOT RUN. |
| A9 | Preview bound to the exact document | VERIFIED | The plan records `documentId`; the commit refuses a plan from another document (including an identical same-bytes copy) and the result names the document that changed. Editor document switches call `merge_dialog.reset()`. `semantic_merge.gd` case 19 and `merge_ui.gd` switch case. Graph-draft and active-gesture cases remain unwitnessed. |
| A10 | Native height bounds | VERIFIED | The commit bound is now `min(100000, granularity * 32000)`, matching the production setters and the VRV reference `HeightLimit()`; only values newly introduced by the merge are checked. Case 16 proves 3200.0 m accepted, 3200.5 m refused with no mutation, and an off-grid 1234.567 m value preserved through export/reimport. |
| A11 | Layered editing intent | PARTIAL | Unchanged: layer stacks are still preserved byte-identically and compose over the merged field; the merge UI still does not display a composed preview and overlapping external height changes versus local sculpt deltas are not separately witnessed. |
| A12 | Save, recovery and autosave integration | VERIFIED (offline) | Case 17 saves the merged document as a project and reopens it with the accepted external height and the local edit; case 18 forces a fresh external conflict after the merge, writes a recovery snapshot, deletes every editable source member, and reopens the merged baseline plus local edit; `merge_ui.gd` autosaves the merged state and reopens it. Case 20 covers repeated merges and Undo/Redo of both generations. Application restart is approximated by new `Document` instances. |
| A13 | Memory release | VERIFIED | The dialog releases its plan, conflict structures, decisions and document reference after Apply, Cancel, a visibility change and an editor map switch; `merge_ui.gd` asserts the released state. Repeated 2048² merge memory is not separately measured. |
| A14-A17 | RGB, material-tuple, object/path and environment merge | DEFERRED | No additional merge category was implemented in this pass. Height-only remains the complete claim. |
| Release | Clean artifact and canonical RELEASE for these bytes | NOT RUN | The working tree changed; the historical `8aba038` RELEASE does not transfer. A clean rebuild and the canonical synthetic RELEASE remain pending for the next integration pass. |
| FAST | FAST on this tree | VERIFIED (clean tree, partial profile) | Run `bzmag-accept-6ee18524b0824ec09394339ec18351b8` on clean HEAD `9e80d33`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `8AE7ECBD…`, `gitDirty=false`, `profileComplete=true`; `semantic-merge` 57.2 s and `merge-ui` 44.4 s PASS; artifact unverified because FAST does not rebuild, and the GAME rows remain reason-coded opt-in skips. Not a release claim. |

Honest limits: region selection/heatmap, an integrated merge workspace,
RGB/material/object/path/environment merge, composed layered previews and a
real desktop witness remain open. The 100,000-conflict measurement is on the
1024² Brave fixture, the largest supported fixture available locally; no
2048² dense-conflict map was constructed.

## T-94 continuation — scaled Attributes readout (2026-12-02)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | Attributes readout, comparison and editing must use the authoritative rotation/scale decomposition | VERIFIED | `ObjectOrientation.editable_euler()/editable_scale()` now feed both the panel readout and `apply_transform()`'s current-angle comparison. RED: the old panel displayed pitch 90°/yaw 5°/roll 0° for a true 20°/35°/10° mixed rotation with (2,3,4) scale, rewrote the basis on a position-only Apply and was not idempotent (9 FAIL, log `3CF0F2B2…`). GREEN: `object_authoring.gd` `FAILURES: 0` (log `1E183BC1…`) proves accurate display, refresh without rewrite, position-only preservation of all nine components, repeated Apply no-op, pitch-only scale preservation, exact Undo/Redo and a finite extreme 1e6 scaled basis. |
| C1-native | Native export/reimport of the authored basis | VERIFIED (carried, unchanged writer) | The same oracle's float32-exact twelve-word export witness remains green; this pass changed no writer code. |

## T-94 continuation — native RGB merge and colour-conflict decisions (2026-12-02)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A14 | The three-way merge must cover the verified native RGB channel | VERIFIED (offline) | `SemanticMerge.preview()` merges committed colour samples with the same original/local/external rule at RGB8 precision; the commit adopts the external TER base and rebuilds `color_edits` relative to it; Undo/Redo restore both sides; project save/reopen keeps both the accepted external colour and the local edit. `semantic_merge.gd` 284 PASS / `FAILURES: 0` (log `2F7D43FA…`), cases 21-24. |
| A14-fast | FAST on the RGB-merge production code | VERIFIED (clean tree, partial profile) | Run `bzmag-accept-fbd42cd6c656423f8d984297355596fd` on clean HEAD `0dceb53`: `PASS_PARTIAL`, 16 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 16 out-of-profile skips, master log `281065DA…`, `gitDirty=false`, `semantic-merge` 109.8 s and `merge-ui` 81.1 s PASS. A later test-only save/reopen addition is covered by the focused oracle; production code is unchanged, but no FAST claim is made for that later revision. |
| A14-ui | Colour conflicts are reachable and decidable in the production dialog | VERIFIED | The dialog builds a combined conflict list with `c:<index>` keys, shows height and colour counts, describes a colour conflict in RGB, and requires a per-category decision; `merge_ui.gd` 53 PASS (log `B15F3ED6…`) drives one colour conflict to an applied external choice. |
| A14-layers | Procedural Color Layers must not be flattened | VERIFIED | Case 24 keeps the layer stack byte-identical, composes the painted sample over the merged native colour, and the exported/re-imported TER matches the composition. |
| A14-perf | The added channel must not regress the large-map merge path | VERIFIED (measured) | Block-fill sampling replaced per-sample accessors: 1024² preview ~1.0-1.1 s and commit ~1.2-1.7 s at 100-100,000 conflicts (log `5FE90524…`); the first per-sample version measured ~7.1 s and was not kept. Single observations on this host. |
| A15 | Material-tuple merge (tiles, rotation, blending weights, drawn flags) | DEFERRED | Unknown or coupled material lanes remain protected by `_changed_material_layer()` and the merge refuses any external difference in them. No claim is made. |
| A14-scope | Per-component versus per-sample colour conflict granularity | BOUNDED | Conflicts are per RGB sample; an independent per-component edit is not modelled. This is recorded in the merge UI scope and is not claimed as component-level merge. |

## T-94 continuation — SAIHANDOFF-67 live-state reconciliation (2026-12-03)

The 21:40 audit archive is a snapshot taken before this session's commits; it
does not describe the live tree. Live HEAD `f073477`, clean tree, SAIPEN
`VALID`/`CURRENT_PASS` (`receipt-788c386eea04`). The archive's
`PROTOCOL_INCOMPLETE` is the accepted-history state (`PARTIAL_ACCEPTED`,
`history_complete=false`, missing sealed `LOG-002.md`), not stale success.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Protect every non-height/non-colour TER channel | VERIFIED | Earlier section: layers 2-5, 6 and 7 are semantically compared and refused on change; RED 32 failures against the old core; `semantic_merge.gd` 284 PASS. |
| A2 | Near-linear conflict processing | VERIFIED | Indexed dialog + set-based commit; 100/1,000/10,000/100,000 conflicts on real 1024² packages: preview ~1.0-1.1 s, bulk 0-44 ms, per-decision cost near-linear. |
| A3 | Bulk resolution and unresolved navigation | PARTIAL | Keep All Local, Take All External, Reset All and unresolved-only navigation work in the production dialog. Spatial region selection and the Top View heatmap are NOT implemented. |
| A4 | Transaction identity, bounds, lifecycle, memory | VERIFIED | `documentId` binding, VRV/production height bound, project/autosave/recovery/reopen/repeated-merge/Undo/Redo/export witnesses, plan release on close and map switch. |
| A5 | Expand semantic merge scope | PARTIAL | Native RGB merge is implemented and shipped; material-tuple, object/path and environment merge remain open. |
| B | Production performance | NOT RUN this pass | FAST on the final tree is 922.4 s summed (draft-safety 191.1 s, playtest-assets 263.5 s); no optimization was claimed. A same-tree FAST under load produced one playtest-assets TIMEOUT, re-run clean and green. |
| C1 | Scaled orientation UI | VERIFIED | Earlier section: decomposed readout/comparison, position-only basis preservation, idempotent Apply, extreme-scale witness. |
| C2/C3 | Additional serializers / environment authoring | DEFERRED | No new native class or environment control was implemented this pass. |
| D | Recovery concurrency/storage/validation/interruption | DEFERRED | Previous findings remain actionable; no new witness this pass. |
| FAST | FAST on the final tree | VERIFIED (partial profile) | Run `bzmag-accept-e431f869202d4f44ade149c577f33fee`, HEAD `f073477`: `PASS_PARTIAL`, 16 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED, master log `9BAB4799…`, `gitDirty=false`. |

## T-94 continuation — clean artifact and synthetic RELEASE for the merge increment (2026-12-03)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| Artifact | Exact clean distribution artifact for this tree | VERIFIED | `Build-Desktop.ps1 -RequireClean -ToRoot` on clean HEAD `ba12bfa` published `ba12bfa-65a0713d2601-clean-489b40a85d70` (PCK `7204049102…`, EXE `ae29b51b…`, source digest `65a0713d26…`, artifact digest `489b40a85d70…`) with pointer, release directory, manifest and helper identities consistent. |
| Release | Canonical synthetic RELEASE, zero required skips | VERIFIED | Run `bzmag-accept-d9f305cb9a8f40d7985c6b83d54e1182`: `READY_FOR_RELEASE`, exit 0, 30 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 2 reason-coded opt-in GAME skips, master log `34071D38…`, `strictReleaseReady=true`, artifact `verified=true`, `gitDirty=false`. Stage time 1,004.4 s (FAST 622.1, INTEGRATION 137.8, PERFORMANCE 56.6, GUI 187.9). |
| GAME | Real BZCC native runtime | BLOCKED (operator opt-in) | `nativeVerification.status=NOT_REQUESTED`; both GAME rows are reason-coded skips. No game session was started or manipulated and no historical native result is transferred. |

Final report (this increment)

- **New editor-facing functionality:** the merge now protects every TER
  channel, resolves conflicts with indexed bookkeeping and bulk controls,
  binds previews to the exact document, enforces the native height range,
  releases its state on close, and merges the native RGB channel while
  preserving procedural Color Layers. The Attributes panel reads the true
  decomposed orientation of a scaled object.
- **Changed production files:** `app/core/semantic_merge.gd`,
  `app/core/map_document.gd`, `app/core/object_orientation.gd`,
  `app/ui/merge_dialog.gd`, `app/ui/object_attributes_panel.gd`,
  `app/editor.gd`.
- **Independent witnesses:** `semantic_merge.gd` 284 PASS, `merge_ui.gd`
  53 PASS, `merge_scaling.gd` 100-100,000 conflicts, `object_authoring.gd`
  scaled/basis cases, three chained `Test-Terrain` suites, FAST and the
  canonical RELEASE above.
- **Measured performance:** 1024² preview ~1.0-1.1 s and commit ~1.2-1.7 s
  with 100,000 conflicts; per-decision bookkeeping near-linear; RELEASE stage
  time 1,004.4 s. FAST remains above the 2-3 minute objective.
- **Honest remaining work:** spatial region selection, Top View conflict
  heatmap, integrated merge dock, material-tuple/object/path/environment
  merge, additional native serializers, environment authoring, recovery
  concurrency/storage/validation and performance objectives are NOT delivered.
  R068 and R089-R091 remain BLOCKED on operator-controlled restart or native
  game execution.

## T-94 continuation — merge decision integrity and identity-only acceptance (2026-12-03, SAIHANDOFF-68 §4)

Subject: working tree on `5ad81f3` (the 12:23 archive HEAD), changed by this
pass. The `ba12bfa` RELEASE is a prior subject; no RELEASE is claimed for these
bytes. This pass addresses the four concrete findings in handoff §4 plus the
scope-wording item; it does not attempt the spatial workspace milestone.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Committed RGB must be revalidated exactly, not only by `edit_revision` | VERIFIED (offline) | `commit` compares `baselineColors`/`localColors` arrays; a direct `apply_materials()` write after preview (no revision change) refuses with "the committed colour channel changed". Case 25. RED with the comparisons removed: 22 FAIL across cases 25-27 (log `19A0BE96…`); GREEN `semantic_merge.gd` 343 PASS / `FAILURES: 0` (`7ECE646A…`). |
| A2 | A value-identical external representation must have an explicit identity-only acceptance route | VERIFIED (offline) | New `STATE_IDENTITY_ONLY` when all decoded height/colour/protected values are equal but the native identity differs; `commit(..., accept_identity=true)` adopts the exact external member bytes, keeps effective local edits, Undo re-arms the old identity. Case 27 proves state, gate, `check_sources()`, save/reopen and native export/reimport; `merge_ui.gd` drives watcher badge -> "Accept External Identity" -> badge cleared -> Save Project -> native export. No desktop/mouse witness. |
| A3 | Resolve Remaining must preserve earlier decisions; Replace All must be explicit | VERIFIED | Separate "Resolve Remaining Local/External" and "Replace All with Local/External" actions with matching tooltips and hint. Two-conflict editor case: manual local choice survives Resolve Remaining External, is overwritten only by Replace All, and Reset clears. RED with old overwrite behaviour: 3 FAIL (`A976A497…`); GREEN `merge_ui.gd` 84 PASS / `FAILURES: 0` (`2FAAEF8C…`). |
| A4 | Decision keys must be strict canonical identities | VERIFIED | Integer or exact decimal string for height, exactly `c:<index>` for colour; signs, padding, suffixes, radix, whitespace, floats, booleans, negatives, out-of-range, wrong category, unknown side and integer/string aliases are refused with no mutation; canonical alias still commits (case 26). The RED run accepted `1025abc`, float, negative and alias keys. |
| A5 | User-visible scope must describe height and colour support | VERIFIED | The protected-channel refusal now names the "height and colour layers"; no cosmetic-only pass was spent. |
| Scale | Conflict handling must stay near-linear after the changes | VERIFIED | `merge_scaling.gd` 30 PASS on real 1024² packages: 100 / 1,000 / 10,000 / 100,000 conflicts; preview 766/930/844/863 ms, individual 1/11/124/1,296 ms, commit 957/1,088/1,128/1,360 ms; per-decision ≈10 µs -> 13 µs (log `A5B9838D…`). Single observations, no medians. |
| Regression | External-change watcher oracle on the changed tree | VERIFIED | `external_change.gd` 74 PASS / `FAILURES: 0` (log `91E30905…`). |
| Release | Clean artifact and canonical RELEASE for these bytes | NOT RUN | Production bytes changed; the historical `ba12bfa` artifact does not transfer. A clean build and canonical synthetic RELEASE remain for the integration pass. |
| Desktop | Real desktop/mouse merge witness | NOT RUN | The production dialog workflow is headless; no OS-level input or DPI witness is claimed. |

Honest limits: new/removed conflicts after a preview are covered by the array
and identity comparisons but have no separately named fixture; Graph Studio
drafts and active gestures remain outside the merge subject (the preview refuses
an active gesture or preview context), so no draft-stale decision exists to
exercise. Spatial grouping, Top View heatmap, region-scoped decisions, composed
layer previews, the integrated merge dock and material/object/path/environment
merge remain unimplemented. The 2048² dense-conflict case and median latency are
not measured; 100,000 conflicts on the 1024² Brave fixture remains the largest
local witness.

## T-94 continuation — spatial conflict regions and region-scoped decisions (2026-12-03)

The previous section's "spatial grouping ... unimplemented" is the state of that
earlier pass; this section supersedes it. Subject: working tree on `2324c95`,
changed by this pass. No RELEASE is claimed.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A6 | Spatial conflict model based on the actual native storage unit | VERIFIED (offline) | `_conflict_regions()` maps conflicting samples to native 16x16 blocks, groups them by four-neighbour connectivity and numbers regions by ascending block order; the plan carries sorted block membership, conflict counts and a mapping parallel to the conflict list. Case 28 proves an adjacent two-block region plus an isolated region, one colour region, `[0,0,1]` assignment and identical output on a repeated preview. `semantic_merge.gd` 359 PASS / `FAILURES: 0` (log `A0190E0A…`). |
| A6-ui | Total/region counts, category filter, deterministic navigation, current region | VERIFIED | The dialog counts height and colour regions, filters Both/Height/Colour, navigates previous/next region (preferring a region with an undecided conflict in the selected category), and labels the current region. `merge_ui.gd` 112 PASS / `FAILURES: 0` (log `62365A46…`). |
| A8 | Region-scoped production decisions | PARTIAL | Keep Local in Region, Take External in Region, Reset Region, Remaining Local/External in Region are implemented and prove outside-region preservation, region reset, skip-to-undecided navigation and a combined commit. Regions are single-category by construction. Select/focus are realised as region navigation + viewport focus; the dedicated integrated dock is absent. |
| A7/A9 | Top View conflict heatmap and integrated merge workspace | DEFERRED | No overlay or dock exists; no unit, material, object or path merge is claimed. |
| A11 | Efficient navigation for heavily pre-resolved maps | PARTIAL | Active and per-region undecided counts and the region lookup are incremental; the first implementation scanned per decision and measured 31,071 ms at 10,000 conflicts (partial log `8D09CE21…`), caught before commit. Final scaling: individual 3/43/433/3,960 ms at 100/1k/10k/100k conflicts, reset 0/1/19/194 ms, bulk 0/2/17/298 ms, commit 1,263/1,373/1,254/2,107 ms; preview 1,057/1,049/1,111/1,310 ms; `FAILURES: 0` (log `18217C34…`). `_seek` still walks the filtered list in adversarial sparse cases. |
| Release | Clean artifact and canonical RELEASE for these bytes | NOT RUN | Production bytes changed; a clean build and canonical synthetic RELEASE remain for the integration pass. |
| Desktop | Real desktop/mouse witness | NOT RUN | The workflow is driven headlessly through the real editor scene and dialog; no OS-level input/DPI witness is claimed. |

Honest limits: the heatmap, integrated dock, composed layered preview,
material-tuple/object/path/environment merge, 2048² dense-conflict fixture,
median latency and native runtime remain open. Region navigation scans the
region list and sparse conflict navigation still has a linear worst case. The
region build adds about 0.2-0.5 s to a 100,000-conflict preview.

## T-94 continuation — orientation decomposition numerical safety (2026-12-03)

Subject: working tree on `6f907e7`, changed by this pass. Job C1 from
SAIHANDOFF-68 §8. No RELEASE is claimed.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | Finite inputs must not overflow derived scale, determinant or normalized rotation | VERIFIED | `decompose()` validates the derived column lengths, normalized rotation, finite non-degenerate determinant, then the mirrored sign. `compose_local()` rejects an axis whose squared length overflows and verifies the normalized direction is finite and unit-length. A finite `1e20` single-precision component produces an infinite `length()`. |
| C1-editor | Unsafe orientation must refuse before history or document mutation | VERIFIED | The huge finite basis is placed as a fixture; `set_object_rotation` refuses, names the derived scale, leaves the basis untouched, creates no history, and `object_orientation_problem` reports it unsupported. RED against the pre-fix math: 4 FAIL (`0E047FA1…`). GREEN `object_authoring.gd` `FAILURES: 0` (`227C75B8…`). |
| C1-native | Positive-scale semantics and native round-trip stay unchanged | VERIFIED (carried) | The unchanged writer path still passes the uniform/nonuniform scale, mixed-orientation, refused-form, extreme 1e6-scale and float32-exact export cases in the same oracle. |
| Release | Clean artifact and canonical RELEASE for these bytes | NOT RUN | Production bytes changed; a clean build and canonical synthetic RELEASE remain for the integration pass. |

Honest limits: the determinant guard is defensive (constructible dependent axes
are rejected by the orthogonality check first, so no fixture isolates it); scale
authoring remains unexposed and unsupported bases are refused, not normalized.
The overflow fixture relies on single-precision `Vector3` lengths as shipped.

## T-94 continuation — FAST on the combined tree (2026-12-03)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| FAST | The combined A1-A5, spatial-region and orientation tree passes the canonical FAST profile | VERIFIED (partial profile) | Run `bzmag-accept-0a0f99accdd4408ba4314338dbc92ecc` on clean HEAD `89c6469`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log `D20EDC71…`, `Dirty=False`. FAST stages: `draft-safety` 136.1 s, `playtest-assets` 287.3 s, `semantic-merge` 123.4 s, `merge-ui` 95.2 s, `t81-open-cancel` 62.4 s, `run-hygiene` 32.7 s, `conflict-recovery` 27.5 s; 838.0 s summed. The 16 skips are out-of-profile rows, not required FAST stages. |
| Release | Clean artifact and canonical synthetic RELEASE for these bytes | NOT RUN | The artifact was not rebuilt; the production bytes changed after `ba12bfa`, so FAST is not a release claim. |
| Native | Real BZCC runtime | NOT REQUESTED | Both GAME rows remain reason-coded opt-in skips; no game was launched. |

## T-94 continuation — scaling threshold and bounded FAST regression (2026-12-03)

Subject: test-only change on `5870b2c`; production bytes are identical to the
FAST-tested `89c6469` tree.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B4 | The scaling oracle must not mistake quadratic growth for linear | VERIFIED | The misleading 25x threshold/100x comment is replaced by 3x + 5 µs; per-decision 45.150 µs at 10,000 -> 40.797 µs at 100,000. `merge_scaling.gd` 30 PASS / `FAILURES: 0` (log `33167D20…`). |
| B4-pipeline | An appropriately bounded regression must run in the normal pipeline | VERIFIED | `merge_ui.gd` (a FAST stage) builds 10,000 conflicts, decides all through the real dialog with viewport focus, and caps the loop at 20 s; measured 4,170 ms versus the fault-injected scanning implementation's 31,071 ms. 118 PASS / `FAILURES: 0` (log `44BADF82…`). No new stage or inventory row. |
| FAST | Re-run the profile for this test-only change | NOT RUN | Production bytes are unchanged and already covered by the FAST run above; the new case was executed standalone through the production editor. |
| Release | Clean artifact and canonical synthetic RELEASE | NOT RUN | Test-only change; no release claim. |

## T-94 continuation — interrupted hardlink replacement transaction (2026-12-04)

Subject: working tree on `088cf77`, changed by this pass. Job D / Wave F3.
No RELEASE is claimed.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| F3 | A forced termination must not leave a retained release payload missing | VERIFIED | The duplicate name is never removed before a verified blob link exists; a staging link is renamed over it with `MoveFileExW(REPLACE_EXISTING)`. Deterministic kill at the `STAGED` barrier leaves the exact bytes present and one staging link; the next Apply reclaims the link and completes the blob link. Kill at `REPLACED` leaves the completed read-only blob link. `Test-ReleaseStore.ps1` ends `FAILURES: 0` (log `V:/_TEMP_/bzmag-release-store-txn/store.log`, SHA-256 `813c67e1…`). |
| F3-recovery | An interrupted staging link is reclaimable without mutating the blob | VERIFIED | Orphan removal requires the link to hash to a blob and share its file identity, then deletes it with `FILE_DISPOSITION_FLAG_IGNORE_READONLY_ATTRIBUTE`; the blob stays read-only and its link count drops by one. The unrecognized-file branch leaves foreign files with a warning. |
| F3-idempotence | Repeated dedupe must not rewrite already-deduplicated entries | VERIFIED | "Already deduplicated" is keyed on the blob identity, including the sort-first canonical when a pre-existing blob predates it. Real store: second Apply 0.04 MiB across 1 file (canonical), third and dry runs 0 across 0. |
| F4/accounting | Measured physical result on the real store | VERIFIED (bounded) | Dry run 5,141.83 MiB logical duplicate; Apply reclaimed 1,284.50 MiB across 103 files, `skipped=0`; blob store 221.83 MiB; `du -sh build/releases` 302 MiB for 5,706,830,932 logical bytes. `du` coalesces hardlinks; no NTFS volume-level allocation accounting was added. |
| Release | Clean artifact and canonical synthetic RELEASE for these bytes | NOT RUN | Only helper scripts changed; the current product artifact was not rebuilt and no RELEASE claim is made. |
| Residual | Destination attribute window | ACCEPTED LIMIT | The destination's own file object is briefly writable for the atomic rename. A kill exactly there leaves one byte-intact writable duplicate; the next Apply re-links it and restores read-only. The blob and every existing link are never made writable. |

## T-94 continuation — isolated validator service and Playtest Assets cost (2026-12-04)

Subject: working tree on `088cf77`, changed by this pass. Job B / SRC-042 C5.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B-C5 | Cold Playtest Assets validator startups must be reduced without weakening validation | VERIFIED | `--validate-playtest-service` answers per-subject requests in one headless process; each request runs the same `validate()` against live bytes. Stage 287.3 s -> 131.5 s profiled (54.2 %); repeats 147.2/151.0/153.9 s (46-54 %). Final PASS log SHA-256 `64ec647b…`; timing profile SHA-256 `2641b0c9…`. |
| B-C5-equivalence | The service must agree with the canonical single-process route and retain independent process witnesses | VERIFIED | Full `compatibility` JSON equality for a convert subject and a native subject against `-NoValidatorCache` single processes; two-process concurrent reader/writer case, `powershell.exe -File` boundary and the cache-corruption/stale-origin matrix are retained. |
| B-C5-isolation | Per-subject document state and no inherited mutable compatibility state | VERIFIED (bounded) | Each request creates fresh `MapPackage`/`CompatibilityEngine` state; the discovered registry is read-only after discovery and reused only per `(game, vrv)`; the installation is declared fixed for the harness lifetime. Production creates and discovers its own registry per evaluation. |
| B-C5-sessions | Production stamp-session semantics must not change | VERIFIED | `asset_index.gd` nests sessions; one production begin/end still clears at both ends. `compatibility_truth.gd` proves outer-scope reuse and outermost-end clearing, `FAILURES: 0` (log SHA-256 `ab7ed5f3…`). |
| B-C5-limit | Harness assumptions must be stated | ACCEPTED LIMIT | The service would not re-discover a game/Workshop change during its lifetime, and the outer stamp session also reuses the map-folder stamp; mission/TER bytes are read directly and no map-folder ODF/INF changes in this stage. Only two subjects have full single-process equality witnesses. |
| FAST | Re-run the canonical FAST profile | NOT RUN | The production bytes changed; the next FAST/INTEGRATION run must cover this tree. No release claim. |

## T-94 continuation — FAST observation on the validator-service tree (2026-12-04)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B-C5-FAST | Playtest Assets in the canonical FAST profile | VERIFIED (this stage) | Run `bzmag-accept-7329ec64405a4305bed546a131484288`: `playtest-assets` PASS 143.7 s versus 287.3 s in the 2026-12-03 FAST. |
| FAST-green | A complete green FAST verdict for the changed tree | NOT GREEN | 15 PASS / 1 FAIL: `semantic-merge` exit 124 at the fixed 180000 ms cap while the host reported 100 % CPU load and every stage was inflated (merge-ui 229.2 s vs 95.2 s). The same oracle run standalone: 137.4 s, `FAILURES: 0` (log SHA-256 `17351fd7…`). No assertion failed; the timeout is not inherited as PASS. No timeout, stage or assertion was relaxed. |
| Release | Clean artifact and canonical synthetic RELEASE | NOT RUN | No release claim for this tree. |

## T-94 continuation — Top View merge heatmap and viewport region selection (2026-12-04)

Subject: working tree on `c2c7948`, changed by this pass. Job A. These rows
supersede the earlier A7/A9 DEFERRED and A8 PARTIAL rows.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A7 | Editor-only Top View conflict heatmap | VERIFIED (model; pixels not asserted) | The dialog publishes its plan; `top_view.gd` marks every conflicted native 16x16 block, warm for height and cool for colour, coalescing row runs. `merge_ui.gd` asserts the 10,000-conflict plan reaches the Top View and an empty plan clears it. |
| A8 | Viewport region selection scoped to spatial subdivisions | VERIFIED | A drag through the production `view_input` path selects the intersecting native regions; Keep Local / Take External / Clear Selection act on exactly those conflicts. The 10,000-conflict case selects and decides the whole region, then clears. RMB and plan closure retire the mode. |
| A9 | Integrated Merge Workspace | PARTIAL | The dialog was already non-modal; it now coordinates a live viewport overlay and region scoping. It is still a dialog, not an integrated dock; no unit/material/object/path/environment merge is claimed. |
| A7-limit | Real desktop mouse/DPI witness | NOT RUN | The input path is exercised with synthetic events headlessly; no OS-level input, DPI or multi-monitor claim is made. |
| Release | Clean artifact and canonical synthetic RELEASE | NOT RUN | Production bytes changed; no release claim. |

## T-94 continuation — indexed selection, explicit scope actions and resolution heatmap (2026-12-05)

Subject: working tree on HEAD `cb4b319`, changed by this pass. Job A. These rows
supersede the A7/A8/A9 rows in the previous section where they overlap.

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1/A2 | A selected region must not reintroduce quadratic work through control refreshes | VERIFIED | Membership is cached per selection/filter/plan change; `selection_decided` is incremental; individual decisions never rebuild. 10,000 individual decisions with a 10,000-conflict selection keep `selection_rebuilds` and `selection_key_scans` constant; 500 forced control refreshes change neither. `merge_ui.gd` 177 PASS / `FAILURES: 0` (log SHA-256 `af74d925…`). |
| A3 | Deterministic scaling with selected and unselected paths, mixed categories, repeated resets and filters | VERIFIED (1024²) | `merge_scaling.gd` 100/1,000/10,000/100,000 height plus 10 % colour conflicts: whole-map region selection, block-mode strict subset, exact-sample subset, remaining/reset/replace and one selection action all pass; individual decisions with the selection active never rescan. 75 PASS / `FAILURES: 0` (log SHA-256 `4ad2e1d0…`). Densities at 2048² are not measured. |
| A4 | Region selection must be distinguishable from block and exact sample selection | VERIFIED | `select_regions_in_rect(rect, category, mode)` supports connected regions, intersected native blocks and exact samples. Region mode selects all 10,000 conflicts for a small rectangle touching the big region; block mode selects 640; exact-sample mode 320. Empty and fully off-map rectangles clear instead of clamping. |
| A5 | Selection actions must never silently overwrite earlier decisions | VERIFIED | Separate Remaining Local/External (preserve), Replace Selected Local/External (explicit overwrite), Reset Selected Decisions and Deselect; verified on mixed height/colour selections, including decision preservation outside the scope. |
| A6 | The declared category argument must have real semantics | VERIFIED | Category is captured at selection time (both/height/colour); later filter changes narrow the active count without losing membership or decisions in the other category; labels separate region/block cou

## T-94 continuation — canonical FAST on the indexed-selection tree (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| FAST-green | A complete green FAST verdict for this tree | VERIFIED (partial profile) | Clean HEAD `471d8a6`, run `bzmag-accept-e77d01e3dc6b40c281fea0eb06af95a7`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log SHA-256 `5159775B…`, `Dirty=False`. `semantic-merge` 107.8 s (under its 180 s cap), `merge-ui` 88.8 s, `playtest-assets` 92.0 s, `draft-safety` 107.8 s. The 16 skips are out-of-profile rows; the two GAME rows remain reason-coded opt-in. |
| Release | Clean artifact and canonical synthetic RELEASE for this tree | NOT RUN (this row) | The root artifact was stale (`ba12bfa…`, `verified=false`); no release claim is made for `471d8a6` yet. |

## T-94 continuation — canonical synthetic RELEASE (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| RELEASE | A current synthetic RELEASE for the exact product bytes | VERIFIED | Clean HEAD `8d4a041`, artifact `8d4a041-d0ee58c13ffe-clean-0d3d913bac0e` (sourceDigest `d0ee58c1…`, PCK `703e9162…`, EXE `ae29b51b…`, helpers `9126c553…`). Run `bzmag-accept-9e134d30809a402cae9fff5b9b68fa32`: `READY_FOR_RELEASE`, exit 0, 30 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, only the two reason-coded opt-in GAME skips; master log SHA-256 `93FF433B…`; `strictReleaseReady=true`, artifact `verified=true`, `gitDirty=false`. |
| RELEASE-native | Real BZCC runtime status | NOT_REQUESTED / BLOCKED | No GAME switch was added and no Battlezone process ran. R089-R091 stay BLOCKED; the synthetic certificate is not a native claim. |
| RELEASE-limit | Rendering and integrated workspace | PARTIAL | Heatmap state is model-tested, not pixel-asserted; no desktop mouse/DPI witness; merge remains a dialog, and material/object/path/environment merge remains unimplemented. |

## T-94/T-95 continuation — gesture lifecycle closure and release-store identity hardening (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A7-closure | Recheck, mask/tool/view/layout competition, RMB/Escape, focus loss and lost release must not leave a live merge rectangle | VERIFIED | Plan publication (Recheck), Escape, RMB, competing mask selection, center-mode switch, workspace tool switch, brush start, focus-loss hook and lost-release fallback all cancel; cross-viewport motion/release cannot commit. `merge_ui.gd` 183 PASS / `FAILURES: 0` (log SHA-256 `8530d88c…`). |
| D1 | A failed file identity query must never count as proof of shared identity | VERIFIED | Nonempty identities are required for orphan reclamation, already-linked skipping, staged-link verification and post-replacement verification; an unreadable source identity throws. `Test-ReleaseStore.ps1` `FAILURES: 0` (log SHA-256 `1f3c922b…`). |
| D2 | Existing writable blobs and interrupted attribute windows | VERIFIED (bounded) | An existing writable blob is restored read-only; the blob is never made writable. The destination's brief writable window remains the accepted limit from the prior transaction work. |
| D3 | Accounting must not present replaced directory entries as physical bytes | VERIFIED (bounded) | The `Reclaimed:` line is retained, and a second line states replaced directory entries versus hardlink-dependent physical reclamation and the `du`-coalesced measurement limit. |
| D4 | A failed restoration must emit a specific diagnostic and staging must reset per transaction | VERIFIED | The empty catch is replaced by a warning naming the path and error; `$stagePath` is cleared before each transaction. |
| Residual | Concurrent recovery, physical containment and shared retention | NOT RUN | No new witness this pass; the earlier bounded negative/partial state stands. |
| Release | Current artifact for the changed bytes | STALE | The verified artifact predates the editor and release-store edits; a rebuild and rerun are required before any release claim. |

## T-94/T-95 continuation — certified artifact for the lifecycle/storage tree (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| RELEASE-current | A synthetic RELEASE for the exact lifecycle/storage product bytes | VERIFIED | Clean HEAD `3ef1929`, artifact `3ef1929-46c7e016bbcc-clean-c3c2224ae0f9` (sourceDigest `46c7e016…`, PCK `c3914bb4…`, EXE `ae29b51b…`, helpers `9126c553…`). Run `bzmag-accept-3d8078a936ae44fd95857d1072204f50`: `READY_FOR_RELEASE`, exit 0, 30 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, two reason-coded GAME skips; master log SHA-256 `26D21ECC…`; `strictReleaseReady=true`, artifact `verified=true`, `gitDirty=false`. |
| SRC-043-coverage | Every appended clause must carry a disposition | PARTIAL (98 VERIFIED / 28 BLOCKED) | `SRC-043` coverage records 98 VERIFIED and 28 BLOCKED. The blocked set is concrete: 2048² dense selection, lost-release/layout/paint witnesses, validator-service lifecycle (publication failure, termination, timeout, late/malformed/stale/schema/stop), concurrent recovery writers/retention, empty-files/missing-identity/contradictory-diagnostics/inherited-ODF/PAK cache cases. No clause is left UNKNOWN. |
| Native | Real BZCC runtime status | NOT_REQUESTED / BLOCKED | No game process; R089-R091 remain BLOCKED. |

## T-94/T-95 continuation — validator service publication and cache-identity hardening (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B3-publish | A failed service response publication must keep the only request record | VERIFIED | The writer verifies the published file; the request is removed only on success; failures retry at most five times and log `SERVICE_PUBLISH_FAILED`. The forced-failure harness case keeps the request, publishes no response and the service answers a later request. |
| B3-malformed | A malformed service request must get an explicit error and bounded cleanup | VERIFIED | A direct malformed request produced a published `error` response and its request record was retired only afterward. |
| B3-timeout | A client timeout must not silently destroy the request record | VERIFIED | The timeout path keeps the request and reports its path; a restarted service can answer it. |
| B3-schema | An unexpected service response schema must not be cached | VERIFIED (code; no injection witness) | The client requires native/convert route, nonempty files and the compatibility schema; otherwise it throws with observed keys/route/error. No fake-service schema-injection fixture exists. |
| Cache-identity | Empty files and missing mandatory identities must be cache misses | VERIFIED | The cache reader requires a nonempty files object containing the mission leaf with a 64-hex digest; both tamper cases revalidated (`Test-PlaytestAssets.ps1` PASS twice, logs `8f32c6a6…`, `e20baf59…`). |
| B3-residual | Service termination/late response/stale directory/stop and cache authority separation | BLOCKED | No dedicated witnesses; R053 remains blocked because the service and single-process routes share the cache schema. |
| Release | Current artifact for the changed bytes | STALE | The `3ef1929` artifact predates startup.gd and Start-Playtest.ps1; rebuild and rerun required. |

## T-94/T-95 continuation — final certified artifact and SRC-043 coverage (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| RELEASE-final | Synthetic RELEASE for the exact final product bytes | VERIFIED | Clean HEAD `d792b3b`, artifact `d792b3b-aca69e48f163-clean-0c3f2d5144c8` (sourceDigest `aca69e48…`, artifactDigest `0c3f2d51…`). Run `bzmag-accept-af13e3d1372b46818795b32dcb5d7bb9`: `READY_FOR_RELEASE`, exit 0, 30 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, two reason-coded GAME skips; master log SHA-256 `184D5233…`; artifact `verified=true`, `gitDirty=false`. |
| SRC-043 | Every appended clause has a terminal disposition or an honest external blocker | PARTIAL (102 VERIFIED / 24 BLOCKED) | Coverage `SRC-043` records 102 VERIFIED and 24 BLOCKED; no UNKNOWN. Blocked: 2048² dense selection, lost-release/layout/paint, cache authority separation, service termination/late/stale/stop/schema injection, destination attribute window, concurrent recovery writers/retention, contradictory cache diagnostics, inherited-ODF/PAK cache identity. |
| Native | Real BZCC runtime | NOT_REQUESTED / BLOCKED | No game process; the two GAME stages are reason-coded opt-in skips. |

## T-94/T-95 continuation — service lifecycle matrix and cache authority separation (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1-authority | A fixed-installation service result must not acquire production cache authority | VERIFIED | The service route neither reads nor writes the production cache; a focused assertion requires zero service-written entries, and cache hit/tamper cases now use the canonical single-process route. |
| B3-matrix | Timeout, late response, termination, stop, stale directory and schema injection | VERIFIED (bounded) | Slow-service timeout keeps the request; the late response is published but a new id is unaffected; termination leaves the request and no partial response; stop-during-request yields a parseable response or the retained request; stale directory times out; `{"bogus":true}` is refused by the schema gate. `Test-PlaytestAssets.ps1` PASS (log `f9af7f17…`). |
| A7-lifecycle2 | Lost release, layout switch and brush start must cancel the merge rectangle | VERIFIED | `merge_ui.gd` drives the `_process` lost-release fallback, a workspace preset switch and a brush start through production paths; 186 PASS / `FAILURES: 0` (log `f39ea5da…`). |
| Residual | Recovery concurrency/retention, 2048² dense selection, attribute window, contradictory diagnostics, ODF/PAK cache identity | BLOCKED | No new witness; these remain the named SRC-043 blockers. |
| Release | Current artifact for the changed bytes | STALE | The `d792b3b` artifact predates this pass; rebuild and rerun required. |

## T-94/T-95 continuation — certified service-lifecycle artifact and final SRC-043 state (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| RELEASE-service | Synthetic RELEASE for the exact service-lifecycle bytes | VERIFIED | Clean HEAD `b3e76a6`, artifact `b3e76a6-efcd71a479c8-clean-629e53543e60` (sourceDigest `efcd71a4…`, artifactDigest `629e5354…`). Run `bzmag-accept-e0a159c9337d4e619a7a86dc3d5374df`: `READY_FOR_RELEASE`, exit 0, 30 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, two reason-coded GAME skips; master log SHA-256 `DF8CBA22…`; artifact `verified=true`, `gitDirty=false`. |
| SRC-043-final | Coverage of the appended mission | PARTIAL (112 VERIFIED / 14 BLOCKED) | Remaining blocked: 2048² dense selection, destination attribute window, concurrent recovery writers/ownership/retention, contradictory cache diagnostics, inherited-ODF/PAK cache identity. No UNKNOWN. |
| Native | Real BZCC runtime | NOT_REQUESTED / BLOCKED | No game process; T-94 remains blocked on the operator-only R068/R089-R091 clauses. |

## T-95 continuation — recovery publication ownership, 2048² selection and cache identity (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D6 | Concurrent recovery publication must not lose adopted blobs | VERIFIED | Target-scoped lock; live owner refuses, dead owner reclaimed; published blobs never deleted on a failed artifact rename. Independent-process witness: A killed at BLOBS, B adopts and publishes; A killed at ARTIFACT leaves both valid. 17 PASS, log `02b5a375…`. |
| D1-attr | Destination attribute-window termination | VERIFIED (bounded) | `ATTR` barrier kill leaves exact bytes; next Apply reclaims staging and completes the read-only blob link. `Test-ReleaseStore.ps1` FAILURES 0, log `55f7624f…`. |
| A3-2048 | Dense selection on a 2048² map | VERIFIED | Generated 4096 m Stock map, 100,000 conflicts: preview 4,182 ms, individual 6,823 ms, selection 938 ms, commit 5,392 ms; no selection rebuild/rescan; log `c587e267…`. |
| Cache-deps | Inherited ODF and PAK identity | VERIFIED | Subject listing carries physical file identity plus ODF/PAK SHA-256; replacement and in-place edits with preserved size/mtime both change the key; contradictory READY/ok=false is a miss; `Test-PlaytestAssets.ps1` PASS, log `371f9622…`. |
| Retention | Bounded retention | ACCEPTED LIMIT | Immutable blob folders are never deleted, which protects every complete recovery but leaves orphan storage for a future ownership-aware cleanup. |
| Release | Current artifact for the changed bytes | STALE | Production files changed; rebuild and rerun required. |

## T-95 closure — final certified artifact and full SRC-043 coverage (2026-12-05)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| RELEASE-final | Synthetic RELEASE for the final product bytes | VERIFIED | Clean HEAD `6a499d8`, artifact `6a499d8-3daa3e42fe35-clean-0179446d5560` (sourceDigest `3daa3e42…`, artifactDigest `0179446d…`, helpers `f964069f…`). Run `bzmag-accept-1f1a67c58f814d798a0941257f93f636`: `READY_FOR_RELEASE`, exit 0, 30 PASS, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, two reason-coded GAME skips; master log SHA-256 `60F49A54…`; artifact `verified=true`. |
| SRC-043 | Every derived clause terminal with evidence | VERIFIED (126/126) | Coverage `SRC-043`: 126 VERIFIED, 0 BLOCKED, no UNKNOWN. T-95 closed through BUILD/VERIFY/REVIEW/SHIP/DONE; SRC-043 closed. Declared INTEGRATION suite PASS record SHA-256 `b42fd1a6…`. |
| Native | Real BZCC runtime | BLOCKED (operator) | T-94 R068/R089-R091 remain the only native gates; no game process was run. |
