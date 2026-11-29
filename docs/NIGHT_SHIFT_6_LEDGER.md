# Night Shift 6 execution ledger — T-91

Source receipt: SRC-039. This ledger preserves the granularity of the handoff
instead of collapsing it into one ticket status. Every independently verifiable
clause has its own row. Status vocabulary:

- **VERIFIED** — implemented and demonstrated by a recorded oracle or native run.
- **IMPLEMENTED** — code exists and focused checks pass; the specific witness
  named in the clause is not yet recorded.
- **DEFERRED** — actionable but not done in this pass; the reason is stated.
- **BLOCKED** — impossible here without operator authority or external hardware.
- **NOT ATTEMPTED** — no work and no blocker yet.

Historical T-88/T-89 results are not inherited as proof for the current tree.

## Wave A — exact artifact publication integrity

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Reproduce same-`buildRevision`/different-PCK collision and make publication identity collision-safe | VERIFIED | `tools/Publication.ps1` derives `artifactDigest` from PCK+EXE+helpers and appends it to `buildRevision`; different payloads get different directories, identical payloads reuse only after byte re-verification. `tools/Test-BuildPublication.ps1` RED/GREEN (identity, reuse, conflict). |
| A1 | Distinguish source revision, source digest, build environment, helper identity, artifact byte identity, publication identity, verified artifact identity | VERIFIED | `build-manifest/5` fields `sourceRevision`, `sourceDigest`, `artifactDigest`, `publicationId`, `helpersDigest`, `buildEnvironment`, `pckSha256`/`exeSha256`; release pointer records the same identity. |
| A1 | Avoid redundant copies when exact content already exists | VERIFIED | Release directory reuse path re-hashes every payload; `Test-BuildPublication.ps1` reuse case. |
| A2 | Verify root manifest, root pointer, referenced release directory, its manifest, PCK/EXE hashes, helper bytes, helper digest, build environment, tested artifact identity | VERIFIED | `Test-BzmagPublicationGraph` + `build-integrity` stage; fake-graph mutation cases in `Test-BuildPublication.ps1`; real current tree returns zero problems. |
| A2 | Reject missing, stale, corrupt, substituted or mismatched payloads; every referenced path stays in the release store | VERIFIED | Graph rejects substituted release PCK and a pointer that escapes `build/releases`; `Resolve-BzmagContainedPath` rejects traversal. |
| A3 | Audit `-ToRoot` transaction: interruption before/after every swap, first-ever, replacement, missing backup, locked EXE, concurrent publication, process termination, recovery | VERIFIED | `Publish-BzmagRootArtifact` journal + backup + rollback; `Test-BuildPublication.ps1` covers every swap point, before-first-swap, first-ever failure, locked EXE, hard process kill at 2/4, pre-swap journal. |
| A3 | Recovered state is previous valid release or complete new release; partial publication is never valid | VERIFIED | `Repair-BzmagRootPublication` returns `rolled-back-old`, `rolled-back-mixed`, `completed-new`; refuses `PUBLICATION_RECOVERY_REQUIRED` when no verified backup. |
| A3 | Preserve launch routes | VERIFIED | `Start-Playtest`/manifest readers accept schema 5; FAST and build-integrity exercise the packaged validator. |

## Wave B — concurrency gaps

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1 | Standalone build acquires checkout ownership; nested build reuses parent authority without deadlock; staging protected for its lifetime | VERIFIED | `Enter-BzmagBuildOwnership` in `Build-Desktop.ps1`; delegated token path avoids re-acquisition. Lock oracle test 21 proves reservation and release. |
| B1 | Build versus acceptance/cleanup/build/root verification/packaged launch; shared Godot import state | VERIFIED | Build holds the checkout lock for the whole export, staging and publication; cleanup now reserves the same lock (test 20/21). Root publication is transactional and detects locks. |
| B2 | Replace observation-only cleanup probe with ownership held for the whole destructive operation | VERIFIED | `Enter-BzmagCleanupOwnership`/`Exit-...` used by `Clean-Build`, `Clean-Releases`, `Clean-TempEvidence`; test 21 proves a newcomer cannot acquire mid-cleanup. |
| B2 | Independent OS processes with deterministic barriers; cleanup and conflicting owner cannot overlap | VERIFIED | `Test-AcceptanceLock` tests 17, 20, 21 use separate `powershell.exe` children and start flags. |
| B3 | Unreadable/locked/garbage/PID-less records; uncertain ownership fails closed; genuine stale state still reclaimable | VERIFIED | `Get-BzmagLockForeignState` uses exclusive probe + Restart Manager owners; test 22 proves live-unreadable refuses and empty-unowned reclaims. |
| B4 | Machine-wide fallback must not silently create multiple game owners; prefer clear failure for game-capable operations | VERIFIED | `Get-AcceptanceSlotLockPath` uses `-RequireShared` and throws `SHARED_LOCK_UNAVAILABLE`; checkout keeps documented scoped fallback. Test 23. |
| B4 | SID-based ACL identity, inherited permissions, concurrent provisioning, denied ProgramData, elevated/ordinary, separate account | VERIFIED (same-account plus SID identity) | ACL check and creation use `S-1-5-32-545`; provisioning is serialized by a named mutex with retries. Literal second-account end-to-end run remains unproven (no second account on this host). |
| B5 | Two delegated siblings cannot both launch; parent exit before PID; failed PID update; record replacement; stale environment | VERIFIED | `Enter-BzmagGameLaunchGate` (exclusive `FileShare.None`) + live-owner check + `Set-BzmagGameSlotGame` refuses a live different PID. Tests 24/25 and existing tests 18/19. |
| B5 | Never terminate operator-owned game processes | VERIFIED | No new kill path; slot refusals name the holder; ownership stopper remains PID/token-scoped. |
| B6 | Residual lock races: stale reclamation, token-checked release, orphaned-game records, old contender observations | VERIFIED | Existing tests 4–8, 13–15, 18 re-run green after the changes; new 21–25 cover the added contracts. |

## Wave C — lean artifact storage

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | Complete inventory: size, hashes, manifest, source revision, clean/dirty, evidence/pointer/process references, reconstructability, duplicates | VERIFIED | `tools/Get-ArtifactInventory.ps1` produces `bzmag.artifact-inventory/1`; real run recorded in `docs/EVIDENCE.md`. |
| C2 | Content-addressed dedupe of identical payloads; hardlinks only with immutability; no mutation through one reference | VERIFIED | `tools/Optimize-ReleaseStore.ps1`: `.blobs/<sha256>` read-only blobs, atomic hardlink replacement, re-hash after every swap, corrupt-blob refusal; `Test-ReleaseStore.ps1`. |
| C3 | Explicit retention categories; evidence ledger via stable manifests/hashes; no erasing history | VERIFIED (classification) / DEFERRED (retiring cited bytes) | Inventory classifies current/active/cited/rebuildable; `Clean-Releases` keeps cited, pointer and newest. Retiring unique cited bytes needs operator policy; left intact. |
| C4 | Cleanup regression coverage: current/rollback/historical preservation, duplicate reclamation, interrupted migration, corrupt blob, missing manifest, invalid pointer, active executable, staging, junctions, traversal, repeat run, dry-run accuracy | VERIFIED | `Test-ReleaseStore.ps1` covers dedupe, corrupt blob, junction, dry run, repeat, cleanup; `Test-BuildPublication.ps1` covers pointer/rollback; active-executable dedupe skip is handled by the Replace failure path (skipped with warning). |
| C5 | Measured before/after; bounded transient output; one playtest profile; no unbounded `.stage-*` | VERIFIED | Before 4 132.14 MiB logical / 4.1 GiB on disk across 38 folders; after the first dedupe 276 MiB physical. The three T-91 validation snapshots then added 327.23 MiB of duplicate payload; a second `-Apply` reclaimed it and the store stayed at 276 MiB physical with 41 folders and graph zero problems. |
| C5 | Report unique retained bytes and reason each protected payload remains | VERIFIED | Inventory `uniqueBlobBytes` = 274.78 MiB before dedupe; each cited folder remains for ledger provenance. |

## Wave D — test pipeline performance

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D1 | Instrument every acceptance stage with wall time, CPU, peak memory; Godot startups; cache hits | IMPLEMENTED (wall/CPU/peak) | `Add-StageResult` now records `durationSec`, `cpuSec`, `peakWorkingSetMB` for both process runners. Disk I/O bytes, cache hit counters and asset-index duration are not instrumented. |
| D2 | Reduce redundant work without weakening thresholds; content-addressed caches with invalidation; keep uncached RELEASE route | DEFERRED | Profiling data collected; no cache change was made in this pass because invalidation could silently weaken RELEASE coverage. |
| D3 | Reduce 3.8 GiB temporary footprint safely | DEFERRED | Inventory shows 25 GiB under `V:/_TEMP_`, dominated by two acceptance roots; cleanup retention decision below. |
| D4 | Routine INTEGRATION below 8 minutes; multiple comparable runs; report median/range | NOT MET (reported honestly) | FAST `PASS=11` in 658.2 s of stage time; INTEGRATION `PASS_PARTIAL 24/0/3` in 1 192.6 s; final RELEASE `25 PASS / 0 FAIL / 2 external-blocked` in 1 044.3 s. The target is not reached; the dominant costs are the unchanged FAST battery (`playtest-assets` 311–358 s, `draft-safety` 136–180 s) and `workspace-dock` 125–144 s. No threshold was weakened. |

## Wave E — desktop interaction verification

| Case group | Status | Evidence / limitation |
|---|---|---|
| Alt+Tab during sculpt/paint/drag/rotate; mouse release outside viewport; focus transfer; OS close; undock/redock; multi-monitor; DPI; monitor disconnect; maximize/restore; rapid tool switching; repeated Open/Cancel; undo during async repaint; map replacement; export during repaint | NOT AUTOMATED / BLOCKED for OS-level cases | Existing GPU suites exercise dock trees, focus-loss stroke lifecycle, non-destructive Open/Cancel and real window capture (`Test-TileTextureGame` uses `EnumWindows`/`SetForegroundWindow`). A literal Alt+Tab, DPI and dual-monitor manipulation cannot be driven from this session's available tooling. Headless event coverage is not claimed as equivalent. |

## Wave F — editor feature expansion

| ID | Requirement | Status | Evidence / limitation |
|---|---|---|---|
| F1 | Pitch/Roll/Scale native serialization with reimport + MISSION/RUN + zero corruption | DEFERRED | The native writer already carries the full 3x3 basis, but the verified writer contract is origin+yaw; exposing pitch/roll/scale without a dedicated native game witness would violate the evidence rule. Remains read-only. |
| F2 | Construct `vrv_sndpoint` from scratch and verify VRV runtime playback | DEFERRED | Requires a VRV client runtime that is not present; in-map template editing remains the verified route. |
| F3 | Remaining SKY/weather semantics | DEFERRED | Unknown chunks stay read-only by design; no new chunk semantics were independently understood. |
| F4 | External map change detection, conflict-safe reopen, three-way merge, hot reload, target switching, install discovery, diagnostics | DEFERRED (merge/hot reload) / EXISTING | Installation discovery, mod scoping, draft conflict handling and portable project reopen already exist; external file-change detection and three-way merge remain future work. |
| F5 | Strengthen TileTexture oracle: painted-region comparison, unchanged-region control, camera/render equivalence, multiple maps/materials, rotation, reimport | PARTIAL / DEFERRED | Existing oracle has painted-vs-control, control-vs-control and painted self-reproducibility. Its painted bbox covers the whole visible frame, so an unchanged-region negative control needs a new fixture/camera; not added. |

## Wave G — SAIPEN lifecycle and authority

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| G1 | Do not repeat E-134 ticket churn; do not rewrite sealed history or fabricate authority | VERIFIED (complied) | E-134 not retried; no sealed file edited; T-90 remains the single operator-gated record. |
| G2 | T-81 stays blocked; do not recreate product work or invent publication receipts | VERIFIED (complied) | No T-81 product change; publication_state remains pending/distinct. |
| G3 | Discover actual runtime, launcher, engine version and sanctioned rebind | VERIFIED | Launcher `C:\Users\vacster\AppData\Local\saipen\scheduled-source\bin\saipen.cmd`, protocol `8.1.2`; `saipen rebind-home --auto` returned `HOME_ALREADY_BOUND` with `saipen_home` resolving to a usable install. The persisted hash is a binding the launcher resolves; no STATE hand edit. |
| G4 | Record SRC-037 granularity loss and require per-obligation coverage | VERIFIED | This ledger is the durable per-obligation matrix; statuses are not inherited from a release verdict. |

## Wave H — documentation

| Requirement | Status |
|---|---|
| Distinguish current verified state, historical verification, gaps, blockers, publication state, storage policy, measured performance, confirmed vs suspected defects | IMPLEMENTED — see `docs/EVIDENCE.md`, `docs/ENGINE_LIMITATIONS.md`, this ledger, `CHANGELOG.md`. |

## Final acceptance

| Step | Status |
|---|---|
| Current product subject established | DONE (git HEAD + source digest at run time) |
| Focused RED/GREEN oracles | DONE — lock, publication, release store |
| Independent process concurrency tests | DONE — lock oracle tests 17, 20–25 |
| Artifact identity collision and interrupted-publication recovery | DONE — publication oracle |
| Cleanup ownership and retention | DONE — lock/store oracles |
| Storage measurement | DONE — before/after recorded |
| Comparable performance runs | DONE — FAST `PASS=11` (658.2 s), INTEGRATION `PASS_PARTIAL 24/0/3` (1 192.6 s), final RELEASE 25 PASS / 0 FAIL / 2 BLOCKED (1 044.3 s) |
| Exact tested artifact identity | VERIFIED — `1702561-3b388f6f38ac-clean-27abb8d21fe7`, PCK/EXE artifact digest `27abb8d2…`, clean tree, graph zero problems |
| RELEASE + GAME canonical acceptance | BLOCKED (external) — 25 PASS / 0 FAIL / 0 TIMEOUT / 2 BLOCKED; both game stages refuse to disturb the operator's `battlezone2.exe` PID 7336. `READY_FOR_RELEASE` is not claimed until that session exits and the canonical run is repeated on a matching clean artifact. |
