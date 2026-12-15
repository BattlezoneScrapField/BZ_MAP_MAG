# NIGHT SHIFT 20 ledger — SAIHANDOFF-BZ_MAP_MAG-85 (MODE 2)

Subject: T-262 (SRC-092). Certified implementation `4b000a9`
(artifact `4b000a9-3164b5810d82-clean-8762a21ba6e7`). Policy
QUALITY > TIME; recursive convergence. Supersedes the NS19 archive
snapshot facts (handoff §1 audited `0e70837` as uncertified candidate;
the live repo had already recertified through `74a85f2` before this
shift — verified against live Git, never assumed).

## Wave dispositions

| Wave | Content | Status | Witness |
|---|---|---|---|
| A | Failed T-260 suite recovered: failed stage = playtest-assets saturation (76/257 lost @150 s), subject a8035d1, master SHA matches handoff; class = harness deadline + unbounded pass, service sequential-correct | VERIFIED | original acceptance-report.json + godot.log re-read live; RED→GREEN recorded in run history |
| B | Candidate/certified separation: root pointer is transactional (journal + backup + pointer-last, Publish-BzmagRootArtifact); failed builds never reach publication (provenance fixtures). Current artifact certified on final tree | VERIFIED | RELEASE attempt READY PASS=38 on 4b000a9; identity 640+ assertions PASS (see boundary) |
| C | Structured failures[] inventory in acceptance-report/2; AUDAPACK requires NIGHT_SHIFT_20_LEDGER (absence refuses completeness); checkpoint NS18-current prose fixed in regen | VERIFIED | report record carries failures[]; oracle registry updated |
| D | F85-06 CONFIRMED by fixture: nested pipe-holding descendants → bounded 10 s drain + OUTPUT_DRAIN_TRUNCATED (never PASS); short-lived descendant sampling bound measured (contributes 0 between 1 s samples) | VERIFIED | Test-StageLifecycle 7 assertions PASS PS5.1+PS7 |
| E | Top-3 profile from certified attempt 5: playtest-assets wall≈tree CPU; semantic-merge peak tree 2196.7 MiB outlier; no acceleration claimed | VERIFIED (profile) | PERFORMANCE_METRICS NS20 section |
| F | T-128 semantics: blocker is operator-authenticated (reblock refused by design); correction recorded project-side — 216 s is the playtest-assets stage floor, suite summed 776+ s; direction = deeper optimization | DISPOSITIONED | checkpoint E-3251+ records; no forged board edit |
| G | Dialog-level journey: wizard activation → create → open → shell toggles; SYNTHETIC_GUI_VERIFIED only | VERIFIED | gui-journey stage PASS in RELEASE (30.16 s) |
| H | Node/layer boundaries carried; journey bake = 1 Undo (NS19) | VERIFIED (carried) | standing suites PASS in RELEASE |
| I | Native maturity preserved; Factory census not rerun; ObjectSpawn/WpnPower 0 | DISPOSITIONED | NS19_WAVES_D_L.md stands |
| J | Recovery isolation; T-120 parked untouched | VERIFIED (carried) | autosave/recovery stages PASS |
| K | Rust: no admission (no GDScript bridge; no measured hotspot clears FFI) | DISPOSITIONED | re-entry condition recorded NS19 |
| L | Completion integrity: T-260 closed only after suite PASS + RELEASE READY + identity PASS on the same subject chain | VERIFIED | see boundary |

## Reviews I–III

- **Review I** (via NS19 carry-over + this shift's fixtures): drain bound,
  failure inventory mechanical classification, AUDAPACK current-wave
  requirement — all verified by construction + fixtures.
- **Review II** (perf/concurrency): F85-06 reproduced by fixture before
  repair (two false fixture shapes corrected by probing real pipe
  inheritance); tree sampling error measured, not hidden.
- **Review III** (usability/evidence): GUI journey honest tiers
  (SYNTHETIC_GUI_VERIFIED; physical/native NOT_RUN); 1280×720 widths
  measured (top 312px in wizard-open layout) and reported, not
  thresholded into usability claims.

## Certification boundary

- Canonical: `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`
  → READY_FOR_RELEASE PASS=38 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2,
  run `bzmag-accept-bcbd75a414224f0681a951713be8c48d`, master SHA-256
  `B752DD1AA1F7AF2C99F52036E94F1B84468DFDD5FA6828DA4FC631BE4CBF98B1`,
  summed PASS 1505.4 s (loaded host).
- Supersession chain (honest): `412a4bd` (NS19 attempt 4) →
  `0e70837` (saturation bound, attempt 5; the handoff-85 archive
  snapshot subject, then uncertified) → `74a85f2` (stage bound 900 s,
  attempt 6) → `4b000a9` (NS20: drain bound + failures inventory +
  gui-journey stage, this certification). Each step recertified;
  no certificate transferred across subjects.
- Identity: validator PASS on final tree (EXACT_HEAD_CERTIFIED at
  4b000a9 before records commit; IMPLEMENTATION_EQUIVALENT after).
- Native verification: NOT_REQUESTED. Publication: PENDING.

## Finding disposition table (F85-01…10)

Corrected in NS21 Wave H (`docs/NIGHT_SHIFT_21_LEDGER.md`): this table had
shifted F85-03/04/05 and used F85-10 for the AUDAPACK classifier. The
handoff's original mapping is authoritative; the identifiers below are
restored and the disposition text kept.

| ID | Finding | Disposition |
|---|---|---|
| F85-01 | Current artifact uncertified (archive time) | RESOLVED by recertification chain to 4b000a9 (Wave B) |
| F85-02 | Failed T-260 verification unexplained | RESOLVED: stage recovered, root-caused, repaired, GREEN (Wave A) |
| F85-03 | Checkpoint stale (NS18-current, 412a4bd) | FIXED by regen at each certification |
| F85-04 | AUDAPACK current-wave ledger missing | FIXED: contract requires the current-wave ledger; NS21 derives it from `docs/WAVE_REGISTRY.json` instead of hardcoding a wave name |
| F85-05 | Suite receipt lacks failed-stage identity | FIXED project-side: failures[] inventory (Wave C); SAIPEN receipt shape is central (T-261) |
| F85-06 | Pipe-drain timeout candidate | CONFIRMED + FIXED bounded drain (Wave D) |
| F85-07 | Top-3 stage cost | PROFILED, no acceleration claimed (Wave E) |
| F85-08 | Document-level journey only | EXTENDED dialog-level (Wave G, honest tiers) |
| F85-09 | T-128 216 s semantics | CORRECTED project-side; board text operator-authenticated (Wave F) |
| F85-10 | BZNTools excluded scope | EXCLUSION SAFE: different Git origin (`vacterro/BZNTools` @ `7ee7de2`, MIT); not required by the build, native conversion or verification. The chained layout suite pins the same independent counts (Brave 23 paths / 76 objects), so the exclusion loses no witness. If ever required, vendor at the pinned revision. |

Separately, the generic AUDAPACK zero-oracle classification is explained by
the project's explicit custom oracle inventory (`docs/ORACLE_REGISTRY.md`),
not by a missing contract; that note is not a finding identifier.

## Operator-parked (unchanged)

T-90, T-94 (native opt-in), T-109/T-125 (reference evidence),
T-120 (live recovery migration), T-128 (FAST objective decision),
T-121/T-131 umbrellas. LOG-002 absent, accepted historical loss.
SAIPEN/AUDAPACK central defects: see T-261 (swept CONFIRMED) and the
separate maintenance notes in this ledger's Wave C row.
