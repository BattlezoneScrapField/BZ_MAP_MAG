# NIGHT SHIFT 21 ledger — SAIHANDOFF-BZ_MAP_MAG-86 (MODE 2)

Subject: T-271 (SRC-099, full source `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-86.md`,
SHA-256 `471bb826ecc86e35639a0b6dc293bb7f592a76f90272f6d2fca65767677e80c8`).
Entry certified implementation: `4b000a9` (artifact
`4b000a9-3164b5810d82-clean-8762a21ba6e7`). Entry published candidate:
`f07367f-128e1dc8d6c1-dirty-ea810b74-0775301fa1cd` (uncertified by definition).
Policy QUALITY > TIME; autonomous recursive convergence. T-270 (stage-8
prosecution) was reconciled and closed before this wave began; SRC-098 is
CLOSED with requirement R001 `VERIFIED`.

## Wave dispositions

| Wave | Content | Status | Witness |
|---|---|---|---|
| A (F86-01) | Monotonic autosave clock: one time authority, explicit due/retry, no frame-count accumulation; failed publication is not a checkpoint | VERIFIED | `app/core/autosave_clock.gd`, editor wiring; FAST stage `autosave-cadence`; mutation (per-frame +1 s) → W1/W2 FAIL 3, byte-exact restore → FAILURES: 0 |
| B (F86-02) | Camera motion finalized at the idle boundary, on key release and on focus loss; independent gesture histories | VERIFIED | `app/tests/camera_views.gd` INTEGRATION stage; mutation (skip idle finalize) → 9 FAIL, restore → FAILURES: 0 |
| C (F86-03) | Activity-aware frame policy: unfocused 10 / idle 30 / active display refresh, explicit `frame_fps_cap`, 750 ms hysteresis, headless harness exempt; external playtest process no longer forces full frames | VERIFIED (policy) | `camera_views.gd` policy assertions; headless pacing unchanged at 30 fps; windowed measurement recorded below |
| D (F86-04) | Bounded live member reads snapshot the length once, never allocate past the validated bound, fail closed on short reads; `read_header` same discipline | VERIFIED | `decoder_fuzz.gd` stageD checks (snapshot honoured, short read empty); existing oversized-member pin retained; mutation coverage documented |
| E (F86-05) | Publish lock: bounded wait honoured, owner handle never reclaimed, dead-owner reclaim, ownerless grace, three-way in-process contention, three-process contention, hard-killed owner reclaim, UI budget 4 probes (100 ms) with 1 s schedule retry | VERIFIED | `autosave_store.gd` §10c–10f; FAST stage `autosave-cross-process` (distinct sequences 1/2/3, owner-kill reclaim) |
| F (F86-06) | T-270 reconciliation, clean implementation commit, clean build, mandatory INTEGRATION, complete RELEASE with GPU, certificate regeneration, identity equivalence | PARTIAL → gates recorded below | certification boundary below |
| G (F86-06) | Candidate vs certified launch authority without a second store: resolver + fixture oracle + `BZ_MAP_MAG.cmd --certified`; publication never certifies bytes | VERIFIED | `tools/Get-LaunchRoute.ps1`, `tools/Test-LaunchRoute.ps1` (8 states / 19 assertions, FAILURES: 0), `BZ_MAP_MAG.cmd --dry-run [--certified]` |
| H (F86-07) | F85 IDs restored to the handoff mapping; NS18-current roadmap prose fixed; AUDAPACK says current-published vs certified explicitly; `docs/WAVE_REGISTRY.json` is the current-wave authority; BZNTools exclusion recorded with provenance and safety evidence | VERIFIED | NS20 table corrected; run-hygiene asserts registry/ledger/audapack agreement; this ledger exists |
| I | Responsive editor work: active frame pacing (C), motion lifecycle (B), autosave UI budget (E). Terrain brush frame budgeting / dirty-region incremental chunks remain NOT DONE this shift | PARTIAL (honest) | no unproven claim; re-entry condition recorded |
| J | Targeted performance: main-thread autosave wait reduced from the 6 s store budget to 4×25 ms with a 1 s bounded retry; idle process sleep and 30 fps idle cap preserved; packaged idle measurement below | VERIFIED (targeted) | measurement note below; no broad re-profile without a hypothesis |
| K | Rust-first admission: no candidate passes admission tonight (no measured hotspot clearing FFI/bridge overhead; GDScript terrain arrays remain the measured path) | DISPOSITIONED — no admission | re-entry needs a measured hotspot + bridge parity plan |
| L | Reviews I–IV | recorded below | — |

## F86 finding dispositions

| ID | Finding | Disposition |
|---|---|---|
| F86-01 | Autosave elapsed time advanced one second per processed frame; failure reset the schedule before publication | FIXED (Wave A) with RED/GREEN mutation witness |
| F86-02 | Early idle return bypassed camera motion finalization; second gesture lost its starting snapshot | FIXED (Wave B) with RED/GREEN mutation witness |
| F86-03 | Unconditional `Engine.max_fps = 30` capped active editing; external playtest forced full frames | FIXED (Wave C); policy transitions witnessed; windowed measurement recorded below |
| F86-04 | `_read_bounded_live` queried the length twice; concurrent growth could exceed the bound | FIXED (Wave D); snapshot-once + short-read refusal; deterministic stageD checks |
| F86-05 | Two-contender lock proof was too narrow; open-handle failure could spin; UI thread could wait the full 6 s budget | FIXED/EXTENDED (Wave E); three-way + cross-process + owner-kill + grace + active-owner witnesses |
| F86-06 | T-270 REView/closure and current release certificate | T-270 closed no-publish after an independent current suite record; RELEASE result below; candidate/certified authority separated (Wave G) |
| F86-07 | Stale NS18 reference, shifted F85 IDs, AUDAPACK certified wording, missing wave authority, BZNTools scope | FIXED (Wave H); original F85 mapping restored |

## F85 mapping correction

NS20's table had shifted identifiers. Restored to the handoff's original
mapping: F85-03 stale checkpoint, F85-04 AUDAPACK current-wave requirement,
F85-05 failed-stage identity, F85-10 BZNTools excluded scope. The generic
AUDAPACK zero-oracle classification is explained by the custom oracle
inventory, not by a finding identifier. See `docs/NIGHT_SHIFT_20_LEDGER.md`.

## Night Hunt stages 9 and 10

Stage 9 and 10 source requests were found unconsumed in the project ingress
cache (`ing-8900ca95b4fdd362` = stage 9 "Before dawn: ready to ship",
`ing-28fe2df128572350` = stage 10 "Dawn: the hostile release review",
both `witness: model_supplied`, `declared_by: host_ingress`). Their exact
text is the authority for those stages; no request content was invented.

- Stage 9: artifact road (clean checkout → build → package → install →
  upgrade over existing settings → start → uninstall), documents reconciled,
  leftovers removed, release prepared but not published. Result below.
- Stage 10: hostile review of everything changed, full checks once on the
  final state, main road walked once in the product, morning report.

## Reviews I–IV

- **Review I (temporal correctness).** Every elapsed-time decision now reads
  the monotonic clock: autosave due/retry, frame-policy hold, lock waits.
  The only frame-count-driven behaviours left are the idle tick (1 s timer)
  and the explicit activity hold; both are bounded and tested. Delayed
  housekeeping fires once, never a catch-up burst.
- **Review II (concurrency correctness).** Autosave publication: lock
  acquisition, read-back proof, dead-owner reclaim, ownerless grace,
  three-way in-process and three-process contention, hard-killed owner.
  Bounded reads: snapshot-once, short-read refusal. Publication artifacts:
  candidate/certified routes are separate and fixture-tested.
- **Review III (UX/performance).** Active editing is no longer capped at
  30 fps in windowed sessions; idle keeps the measured 30 fps + sleeping
  `_process`; a foreign autosave publisher costs at most ~100 ms on the UI
  thread instead of 6 s. Headless measurements are labelled as such; no
  physical-desktop DPI/multi-monitor claim is made.
- **Review IV (verification truth).** All six stage-8 mutation witnesses
  remain; T-270's suite record and mutant re-proof are recorded; the new
  stages carry real failure-injection paths; no test was loosened or
  skipped. Stale certificates are not inherited.

## Certification boundary

- **Implementation commits.** `ad07e4e` (NS20+NS21 implementation delta),
  `91f292d` (pathless-document autosave fix), `df45479` (verdict stage
  inventory). Docs commit `457fd8c` preceded the first build; the final
  records commit follows this certification.
- **Clean build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from
  HEAD `df45479` → artifact `df45479-df3e9f8911a4-clean-c8c203e8ff94`
  (pck `127e26c1…`, sourceDigest `df3e9f89…`).
- **RELEASE (canonical, GPU).** `Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 480000` → **READY_FOR_RELEASE PASS=42 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**, run
  `bzmag-accept-eacb8b0a7a3e457bab93aca2eccbd4dc`, master SHA-256
  `F98004F20B8E74E371C15989734AD3511432F8EFDD33EC6EFE36FAB603286737`,
  summed PASS 1448.1 s, `strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
- **Two rejected attempts (honest).** Attempt 1: NOT_READY FAIL=2 —
  `digest()` of an empty buffer raised a HashingContext engine ERROR for
  pathless documents; fixed in `91f292d` (digest guard, publish refusal,
  cadence skip, W11 witnesses). Attempt 2 was stopped before completion
  because the report already exposed four stages absent from the verdict
  inventory (`unknownStageNames`, `structuralDefects=4`); fixed in
  `df45479`. No failure was waived; the final run is the third attempt.
- **Packaged idle.** `BZ_MAP_MAG.exe --headless`, 20 s: clean build 1.95 %
  of one core / 197 MB WS; certified 4b000a9 (pre-idle-work) 20.62 % /
  198 MB. Headless only; windowed/vsync idle, physical DPI and
  multi-monitor remain NOT_RUN.
- **Identity.** Pointer/checkpoint/summary name `df45479`; identity
  validated EXACT_HEAD_CERTIFIED before the records commit and
  IMPLEMENTATION_EQUIVALENT after the documentation-only commit.
- **Publication.** LOCAL ONLY: no push, tag, deploy or native launch.
  Remote publication remains PENDING for the operator.
- **Stage 9 artifact road.** Older certified `4b000a9` installed with real
  settings → start exit 0 → clean artifact upgraded over it → pck/exe
  hash identity → start exit 0 → unknown settings section preserved →
  uninstall removed the app folder and left user settings. Probe:
  `V:/_TEMP_/ns21-stage9-probe.ps1`, result
  `V:/_TEMP_/ns21-stage9-run/result.log`.
- **Stage 10 hostile review.** Rejected two green-looking attempts and
  re-ran the full gate on the corrected state; the vendor-facing claims
  (native, DPI, windowed idle) stay NOT_RUN; see the morning report in
  `NIGHT_HUNT.md`.

## Central SAIPEN/AUDAPACK maintenance notes (T-261 carried)

Observations for the central runtime and AUDAPACK maintainers. No
project-side work claims to fix them, and T-261's recorded findings stand.

- **Stale suite-record selection.** `saipen test suite status` correctly
  reported `current=false` after an untracked docs file changed the subject,
  but the need for a fresh record surfaced only after the phase transition.
  The wrapper run produced the current record; a gate should announce the
  freshness requirement before the transition, not after it.
- **Structured failed-stage evidence retention.** The acceptance report's
  `failures[]` named both failed stages with exit code, classification, log
  hash and diagnostic, durable in the run directory. Retained as evidence
  for the two rejected RELEASE attempts.
- **Background-run progress opacity.** A piped wrapper run whose `tee`
  target directory was missing lost the wrapper JSON while the suite itself
  completed and recorded. The suite record is durable; the live progress
  surface is not, so progress still requires polling stage directories.
- **Incorrect resume of old draft seats.** Not retested this shift; T-261's
  recovery and disposition stand.
- **Custom oracle classification.** The project's explicit `.audapack`
  contract plus `docs/ORACLE_REGISTRY.md` remain the explanation for the
  generic classifier's zero; it is not a missing-contract fact.
- **Nested-component dependency evidence.** BZNTools exclusion is recorded
  with pinned revision (`7ee7de2`), MIT provenance and safety evidence; no
  vendoring.
