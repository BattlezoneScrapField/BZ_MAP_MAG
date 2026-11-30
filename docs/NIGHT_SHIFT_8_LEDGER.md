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

Carried forward from `docs/NIGHT_SHIFT_7_LEDGER.md`, Wave A: Draft Safety still
measured 193.1 s in this tree's FAST run, against the 45–60 s engineering target.
Grayscale hot paths, dirty rectangles, packed buffers and GPU-assisted composition
were NOT_RUN in this pass. No performance numbers were manufactured and no test
coverage was weakened.

## Wave C — validator and asset cache correctness

Carried forward from NS7: C1–C5 remain open as stated. `Test-Acceptance.ps1 -Level
FAST` reran the existing playtest-assets stage without changing its cache logic;
this is not new evidence of cache correctness.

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
