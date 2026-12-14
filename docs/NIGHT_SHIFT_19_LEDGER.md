# NIGHT SHIFT 19 ledger — SAIHANDOFF-BZ_MAP_MAG-84 (MODE 2)

Subject: T-260 (SRC-091). Certified implementation `74a85f2`
(artifact `74a85f2-3164b5810d82-clean-8762a21ba6e7`, sourceDigest V2;
`412a4bd`/`0e70837` were superseded by the saturation bound and the
measured stage-bound widening, see boundary below).
Policy QUALITY > TIME; recursive convergence.

## Wave dispositions

| Wave | Content | Ticket | Status | Witness |
|---|---|---|---|---|
| A1 | Release identity: independent dirty facts (CERTIFIED_COMMIT_MATCHES_HEAD ≠ EXACT_HEAD_CERTIFIED), rename-endpoint porcelain, WORKTREE_DIRTY/METADATA_ONLY_DIRTY | T-260 | VERIFIED | Test-ReleaseIdentity-Fixtures N01–N09 PASS PS5.1+PS7 (54 assertions) + live validator 640 assertions |
| A2 | Build provenance: import exit gate, post-import fingerprint bracket, fail-closed git identity, explicit dependency failures | T-260 | VERIFIED | Test-BuildProvenance P1–P3 PASS PS5.1+PS7 (10 assertions), pointer bytes preserved |
| A3 | Versioned source digest V2 (denylist admission) + preserved V1 historical recompute | T-260 | VERIFIED | Test-SourceDigest 15 assertions PASS both shells; NS18 pointer ba1ded43… recomputed under V1 pre-recertification |
| B | Validator service: monotonic anchors, explicit saturation refusal, bounded publish attempts, once-per-pass retention sweeps, bounded registry cache | T-260 | VERIFIED | Test-PlaytestAssets saturation 257 mixed requests all terminal + vanish/reappear anchored-deadline witness PASS inside RELEASE |
| C1 | Calibrated stall detector (known injected delays, containing-gap measurement) | T-260 | VERIFIED | stall-calibration stage PASS (errors 0.1–0.2 ms) |
| C2 | True process-tree CPU + peak tree memory per stage | T-260 | VERIFIED | RELEASE attempt-4 summary fields (playtest-assets tree 297.47 s vs wrapper 89.03 s) |
| C3 | Committed merge A/B bench, full-lane digests, alias regressions, envelope verdicts | T-260 | VERIFIED (parity) / variance (timing) | Test-MergeAB 57 assertions PASS PS7; all mixes VARIANCE on a loaded host, no saving claimed |
| D | FAST acceleration: no parallel route without witness-inventory comparison; 180 s stays on parked T-128 | T-260 | DISPOSITIONED | docs/NS19_WAVES_D_L.md |
| E | Beginner journey end-to-end (create→sculpt→layers→nodes→env→objects→paths→save/reopen→export/reimport) | T-260 | VERIFIED (document-level) | beginner-journey stage PASS in RELEASE; dialog-level coverage explicitly out of scope |
| F | Native classes: maturity named per class; Factory census stands unrerun; ObjectSpawn/WpnPower 0 | T-260 | DISPOSITIONED | docs/NS19_WAVES_D_L.md + compatibility matrix vocabulary |
| G | SKY/env: 8 writable 1YKS fields stand, 11 chunks READ_ONLY byte-preserved | T-260 | VERIFIED (carried) | env-and-mission stage PASS in RELEASE |
| H | Node Studio/layers boundaries | T-260 | VERIFIED (carried + journey) | node_onboarding/unified_layers suites PASS; journey bake = 1 Undo |
| I | Recovery isolation; T-120 parked untouched | T-260 | VERIFIED (carried) | autosave-store/recovery stages PASS in RELEASE |
| J | Rust-first: no admission (no GDScript bridge in rust-anything; no measured hotspot clears FFI cost) | T-260 | DISPOSITIONED | docs/NS19_WAVES_D_L.md with re-entry condition |
| K | Completion integrity: checkpoint home prose reconciled, registry counts, successor honesty | T-260 | VERIFIED | docs commits + identity validator |
| L | Evidence completeness: committed harnesses replace V:/_TEMP_ bench | T-260 | VERIFIED | this ledger + EVIDENCE entry |

## Reviews I–III (independent, recursive)

- **Review I** (correctness): saturation write-retry unbounded → fixed
  (bounded attempts); V2 culture-sensitive sort → ordinal; fingerprint
  baseline bracketed import sidecars → baseline after import;
  identityValid staleness → refreshed, misleading HEAD!=certified line
  removed. All fixed in `12d6e3b` et seq., re-verified by fixtures.
- **Review II** (perf/concurrency): per-file retention sweeps →
  once-per-pass; unbounded registry cache → cap 8; tree sampler
  max-not-sum + 250 ms CIM polling → accumulating per-member totals
  at ~1 s cadence with timeout-first checks; t82 wall-gap flaw →
  in-engine step measurement (`412a4bd`). A/B timing confound and
  local-mix alias gap recorded honestly in PERFORMANCE_METRICS.
- **Review III** (usability/evidence): journey wizard/env claims →
  honest scope + real env step + Stock options; Wave H Tier A
  attribution corrected; registry inventory marked registered-not-
  measured (now measured: 37 PASS on attempt 4).

## Certification boundary

- Canonical: `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`
  → READY_FOR_RELEASE PASS=37 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2,
  run `bzmag-accept-0827eb6ed13f4b4e81f491990d84be09`, master SHA-256
  `7AAFFDF521E50691B19EBA43C45D9DB5C3832E5215ECD5B416399DE013A42CEB`,
  summed PASS 2244.3 s (loaded host).
- Attempts: 1 NOT_READY (33/4: V1/V2 alias incoherence, Get-FileHash
  session, shared-lock) → 2 NOT_READY (36/1: inline-if hash parse) →
  3 NOT_READY (36/1: t82 wall-gap) → 4 READY (`412a4bd`) → declared-suite
  saturation FAIL → 5 READY (`0e70837`, saturation bound) → declared-suite
  playtest-assets TIMEOUT at 480 s → 6 READY (`74a85f2`, stage bound 900 s,
  measured justification inline). No witness weakened at any attempt.
- Supersession: the declared-suite INTEGRATION run on the attempt-4
  tree (`412a4bd`) failed saturation (76/257 lost at the 150 s witness
  deadline; sequential ~0.55 s validations inside one unbroken pass).
  Fixed by the bounded pass + measured-cost deadline (`0e70837`) and
  recertified as attempt 5 above. `412a4bd` remains history, never the
  current certificate.
- Identity: 640 assertions PASS PS7 (and fixtures PS5.1+PS7);
  EXACT_HEAD_CERTIFIED at `74a85f2`, IMPLEMENTATION_EQUIVALENT after
  the records commit — never conflated.
- Native verification: NOT_REQUESTED (no game launched).
  Remote publication: PUBLICATION_PENDING.

## Completion-truth matrix (successors, not silent closures)

| Req | Implementation | Witness required | Witness this shift | Residual | Disposition |
|---|---|---|---|---|---|
| F84-01 dirty facts | DONE | mutations both shells | N01–N09 PASS | — | closed |
| F84-03 build provenance | DONE | controlled failures | P1–P3 PASS | — | closed |
| F84-04 source identity | DONE | V1 recompute + V2 mutations | 15 assertions PASS | historical pointers verify under V1 only (by design) | closed |
| F84-02 deadlines | DONE | saturation suite | 257-request witness PASS | — | closed |
| F84-09 retention | DONE | bounded-state proof | sweeps + horizon tests PASS | registry cap is memory-bound, not horizon-bound | closed (bounded) |
| F84-05 stall truth | DONE | calibrated detector | stage PASS | per-stage budgets still gpu-merge-metrics domain | closed |
| F84-06 A/B quiet host | PARTIAL (parity proven, timing variance) | quiet-host delta | envelope verdicts on loaded host | quiet-host rerun possible via committed harness | successor optional, NOT hidden DONE |
| F84-07 completion integrity | DONE (project side) | reconciliation | this ledger + K commits | central DONE-gate defect transfers to SAIPEN maintenance | engine finding recorded |
| F84-08 docs truth | DONE | reconciled prose | checkpoint/registry/perf updates | — | closed |

## Operator-parked (unchanged)

T-90 provenance authority, T-94 native opt-in + restart witness,
T-109/T-125 reference evidence, T-120 live recovery migration,
T-128 FAST-floor/witness decision (180 s objective), T-121/T-131
umbrellas. LOG-002 absent, accepted as historical loss
(`SAIPEN_HISTORY_PARTIAL_ACCEPTED` stands, never reconstructed).

## Finding disposition table (F84-01…09)

| ID | Finding | Disposition |
|---|---|---|
| F84-01 | Dirty worktree identity | FIXED + fixtures (A1) |
| F84-02 | Deadline renewal under saturation | FIXED + saturation suite (B) |
| F84-03 | Build provenance gaps | FIXED + fixtures (A2) |
| F84-04 | Incomplete source digest | FIXED versioned (A3) |
| F84-05 | Stall detector false proof | FIXED calibrated stage (C1) + tree profiling (C2) |
| F84-06 | A/B inconclusive parity | parity FIXED (full digests); timing variance honestly bounded (C3) |
| F84-07 | DONE with BLOCKED residuals | project-side reconciled (K); central gate defect → SAIPEN maintenance route |
| F84-08 | Stale doc claims | FIXED (checkpoint/registry/perf) |
| F84-09 | Unbounded service memory | FIXED bounded retention (B) |
