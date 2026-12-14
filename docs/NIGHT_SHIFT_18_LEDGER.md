# Night Shift 18 ledger — certification convergence, native expansion, engineering completeness

Handoff: `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-83.md` (SRC-090, SHA-256
`626879b7664bbcfa99155e4e19a11ff15aff52fdad1c383329ff96743969e5bc` in its
`.sha256` sidecar). Umbrella: T-250. Successor/work tickets: T-251 (A–D),
T-252 (E), T-253 (F/G), T-254 (H–O), T-255 (T-242 residual profiling),
T-256 (T-243 residual A/B), T-257 (T-245 residual resolutions),
T-258 (Factory second-record search).
Baseline: archive HEAD `2797a88`; latest certified implementation
`4e98a3b` (artifact `4e98a3b-cdd2dbc06466-clean-ee564d207e74`).

Vocabulary (handoff §3/§16/§18, normative — the validator now prints these):
`CERTIFICATE_IDENTITY_VALID` / `EXACT_HEAD_CERTIFIED` /
`IMPLEMENTATION_EQUIVALENT` / `CURRENT_IMPLEMENTATION_UNCERTIFIED` /
`WORKTREE_DIRTY` / `PROJECT_EVIDENCE_PRESENT` /
`PROJECT_EVIDENCE_SEMANTICALLY_VALID` / `NATIVE_NOT_RUN` /
`NATIVE_VERIFIED` / `PUBLICATION_PENDING` / `SAIPEN_HISTORY_PARTIAL_ACCEPTED`.
A valid historical certificate never implies current HEAD is certified; a
documentation-only commit may be `IMPLEMENTATION_EQUIVALENT` and is never
reported as `EXACT_HEAD_CERTIFIED` when the Git hashes differ.

## Wave table

| Wave | Scope (handoff §) | Ticket | Status | Evidence |
|---|---|---|---|---|
| A | Validator control flow: reproduced the `$newestCert` use-before-init (generated-certificate block at old lines 181–195 guarded by `$null -ne $newestCert` before its line-207 initialization — unreachable dead coverage) with an empty-section mutation; restructured parse-first (load/parse → schemas → derived facts → identities → certificate relationships → rendered presentation → verdict); explicit initialization everywhere; machine-format git queries | T-251 | VERIFIED | Commit `fab5e34`. New `tools/Test-ReleaseIdentity.ps1` (Phase 1–9). Fixture M02 (empty section, valid boundaries) FAILs naming the section; GREEN restored control passes. PS 5.1 + PS 7. |
| B | Certified vs live identity separation: independent certified/current identities, exact implementation delta (name-status `-z`, renames name both paths), metadata-only classification, structured derived statuses; build-input scope documented (app/+tools/+export_presets/project.godot; docs/.saipen excluded as non-build-affecting; app/.godot cache excluded as importDigest-covered); stale empty `uncertifiedDelta` over the Wingman delta reproduced live (validator FAIL) and repaired by regeneration | T-251 | VERIFIED | Live validator: `CURRENT_IMPLEMENTATION_UNCERTIFIED` naming `app/formats/bzn_objects.gd` + `app/tests/compatibility_truth.gd` past `4e98a3b` — the exact regression the handoff demanded. Generator delta query made byte-identical in scope/format to the validator (declared == computed by construction; the old `--name-only` generator silently dropped rename sources — fixture-proven). Metadata-only HEAD advance → `IMPLEMENTATION_EQUIVALENT` in fixtures. |
| C | Release identity binding: every mandatory `bzmag.acceptance-summary/1` field bound (schema, subject, cleanliness, artifact/pointer blocks, source/helper digests, run id, master log, invocation, level, timeout, exit code, verdict, strict readiness, artifact verification, counts); per-stage validation (known unique name from the verdict module, expected status, reason-coded skip, integer exit, finite nonnegative duration, executed-stage log witness, graphics mode); counts/GPU partitions/screenshot sums **recomputed** from stage records against declared fields; GREEN fixture implements the complete schema | T-251 | VERIFIED | 622 live assertions. Partitions recompute under the real `bzmag.acceptance-graphics/1` semantics (gpuCapable = gpu-backed mode; backed = PASSed subset; headless = headless-state-only executed). Mutations M10/M11/M15–M19 (effective=false, native lie, malformed schema, missing invocation, flipped stage status, partition lie, verified=false) all FAIL. |
| D | Checkpoint/publication boundary: NS17 atomic `File.Replace` + explicit markers retained; `FAIL/TIMEOUT/BLOCKED`, `nativeVerification.status`, `syntheticReadiness.strictReleaseReady`, `artifact.verified` now derived from the newest EVIDENCE certificate (missing facts fail closed; no hardcodes); stale current claims outside generated sections made explicitly historical (NS14 date line, NS15 ledger pointer, `e031245` verification kinds) | T-251 | VERIFIED | `tools/Test-ReleaseCheckpoint.ps1`: 43 assertions PASS PS 5.1+7 incl. derived-facts GREEN (tuple/native/strict/verified strings) and missing-facts RED with destination byte-identical. Live checkpoint regenerated for `4e98a3b` with the true 2-file delta. |
| E | Validator-service publication: bounded completion contract replaces the two-size-probe heuristic (per-request deadline default 30 s, env-overridable `BZMAG_SERVICE_REQUEST_DEADLINE_MS`; quiet window + stable size; unparseable stable requests retry to the deadline, then one bounded terminal Malformed; empty retries to deadline; oversized immediate bounded terminal error; idempotent duplicate-id suppression; capped request state with vanished-file pruning); production client keeps owned-temp + flush + atomic rename; `JSON.new().parse()` replaces `JSON.parse_string()` (the latter logs an engine ERROR per retry — found live in the orphan service log, 70 KB of false errors) | T-252 | VERIFIED | Commit `fab5e34`. `tools/Test-PlaytestAssets.ps1` PASS incl. new witnesses: paused-then-completed in-place write (1.5 s pause > probe interval) receives the canonical result; duplicate id retired without replacing the first response; permanently empty + oversized (>1 MiB) receive bounded terminal errors on the short-deadline instance; publish-failure/slow/stop/termination/stale witnesses retained. Service logs: zero `SCRIPT ERROR`. |
| F | SAIPEN completion truth: NS17 ledger honestly carried PARTIAL rows for T-242/T-243 while BOARD marked all three DONE; mechanical completion matrix below; wrong closures split into live successors instead of silent reopen (board history immutable); central-runtime DONE-gate defect noted as engine finding (below) | T-253 (+T-255/256/257) | VERIFIED (matrix) / successors OPEN | See completion matrix. LOG-002 not reconstructed; `SAIPEN_HISTORY_PARTIAL_ACCEPTED` stands. |
| G | Performance: real measurements, no attribution without comparable host conditions; NS17 RELEASE 1041.0 s vs NS16 1599.6 s (−34.9%) and FAST 990.7 s vs 1020.8 s (−2.9%) recorded as observed variance, NOT attributed (host conditions differ); largest RELEASE stages carried forward; T-128 stays a witness-reduction authorization blocker only | T-253 (+T-255/256) | PARTIAL → successors | Deep profiling (process-tree CPU, stalls, peaks, cold/warm, child startup, host load) and controlled alternating A/B are T-255/T-256 with explicit verify contracts; this shift does not claim them done. Stage attribution refresh lands with the NS18 final certification run (owner: final boundary). |
| H | Wingman finalization: delta past `4e98a3b` recomputed live (2 files); five genuine-record reconstructions byte-identical; 1192-only admission (1196 refused); lifecycle place/edit/duplicate/delete/undo/redo/save/reopen/export/reimport witnessed; sequence/reference paths through the production builder; `engineLoad/gameplayBehavior=NOT_RUN` (no native claim) | T-254 | VERIFIED (synthetic) | `app/tests/compatibility_truth.gd` T-248 block re-verified this shift via the playtest-assets/compatibility-truth stage path; census 21 verified ODFs / 11 labels / 57 uncovered stands. Writer rides the NS18 final rebuild+certification (4e98a3b certificate does not cover it — now honestly named in the checkpoint delta). |
| I | Factory + native class discovery: corrected NS17 finding preserved (plgr `ipdrop` belongs to the Armory, seq 19; pointer-word semantics unresolved; companion hypothesis stays disproved); no second genuine Factory record admitted this shift — search obligation lives as T-258; ObjectSpawn/WpnPower remain 0 genuine records; maturity levels (discovered/decoded/reconstructed/read-only/writer/lifecycle/native) kept distinct in the matrix | T-254 (+T-258) | PARTIAL → successor | No writer admitted on similarity or single-record inference. |
| J | SKY/environment: NS17 census negative evidence preserved (68 Stock files, zero isolating chunk pairs for NIAR/TLPS/GOF/TLOB/RTAW); identical census not repeated; eight writable `1YKS` fields retain individual round-trip witnesses; terrain WAT kept separate from SKY water | T-254 | VERIFIED (no new admission) | Admission precondition unchanged: a genuine isolating pair or engine-side field witness. |
| K | Beginner UX + workspace: NS17 WorkflowPanel + 1120×690 synthetic witness stand; 1280×720/1920×1080 + physical DPI/focus scenarios are T-257 (NOT_RUN stays NOT_RUN, never inherited from generic green) | T-254 (+T-257) | PARTIAL → successor | No workflow-navigation claim upgraded to full-journey proof. |
| L | Node Studio + layers: document-level shader solo preview-only semantics stand (export ignores solo; Bake refusal explicit); cross-layer matrix retained; no parallel state authority added | T-254 | VERIFIED (carried) | Tier A remains `EDITOR_ONLY`-labeled; no native shader claim added. |
| M | Recovery store: NS17 isolated 88-check matrix stands; live migration/GC remain operator-authorized (T-120 parked); no live data touched to make a test green | T-254 | VERIFIED (carried) | `COMPLETE` never reported with absent dependencies. |
| N | Rust-first: NS17 no-admission decision stands (no measured hotspot + benchmark pair; FFI/packaging cost unpaid); re-entry requires T-255/T-256 measurements first | T-254 | VERIFIED (decision) | Justified no-admission does not replace profiling — T-255 owns the measurements. |
| O | AUDAPACK semantic evidence: project-owned semantic preflight = the NS18 `Test-ReleaseIdentity.ps1` phases (archive snapshot identity, current implementation identity, certificate identity, manifest hash, summary relationships, checkpoint freshness, uncertified delta, oracle evidence, handoff integrity) — statuses separated as `PROJECT_EVIDENCE_PRESENT` (file contract) vs `PROJECT_EVIDENCE_SEMANTICALLY_VALID` (identity preflight) vs `CURRENT_IMPLEMENTATION_CERTIFIED` | T-254 | VERIFIED (project preflight) | Central AUDAPACK generic-extension need (if any) is an engine finding below; project status is never faked. Handoff integrity: run-hygiene re-hashes `SAIHANDOFF-BZ_MAP_MAG-83.md` against its sidecar (verified at intake). |
| P | Recursive independent audit: every confirmed finding this shift got an implemented+verified disposition (uninitialized `$newestCert`, unreachable assertions, silent status emission, hardcoded generator facts, rename-dropping delta query, porcelain Trim path corruption, JSON error-flood, stale-empty delta) or a live successor ticket | T-250 | VERIFIED (this wave) | Remaining known-unverified areas are successors T-255…T-258, not hidden DONE. |

## Completion-truth matrix (Wave F)

Requirement → implementation status → witness → subject → residual → disposition.
A PARTIAL implementation is DONE on the board only when every residual has a
successor below; tree-identity/generic-green/attestation never substitute.

| Req | Implementation | Witness required | Witness this shift | Residual | Disposition |
|---|---|---|---|---|---|
| T-242 deep profiling | PARTIAL (NS17 census + CoW measured; deep profiles PARTIAL) | profile artifact (tree CPU/stalls/peaks/cold-warm/host load) | none claimed | all deep-profile numbers | T-255 OPEN successor |
| T-243 A/B measurement | PARTIAL (attribution+decision only) | controlled alternating before/after | none claimed | A/B protocol execution | T-256 OPEN successor |
| T-245 resolutions | PARTIAL (1120×690 synthetic only) | 1280×720 + 1920×1080 synthetic; physical NOT_RUN | none claimed | two sizes + physical scenarios | T-257 OPEN successor |
| Factory writer | NOT admitted (evidence only) | second genuine record + reconstruction | none claimed | pointer-word semantics | T-258 OPEN successor |
| Wingman writer | VERIFIED synthetic | byte-identical ×5 + lifecycle | T-248 block PASS (NS17, re-verified path this shift) | native engineLoad NOT_RUN (operator) | rides NS18 certification |
| SKY new fields | none admitted | isolating chunk pair | NS17 census: none exists in corpus | new evidence source | precondition recorded (T-249 closed as research) |
| Release identity | VERIFIED | live validator + mutations | 622 live / 44+43 fixtures PS5.1+7 | — | no residual |
| Service protocol | VERIFIED | adversarial writers | Test-PlaytestAssets PASS | — | no residual |

Research-vs-feature closure rule (applied): T-248/T-249 closed as *research*
tasks whose deliverable was evidence (reconstruction census / no-pair
record) — legitimate. T-242/T-243/T-245 closured *feature/measurement*
objectives with PARTIAL evidence — incorrect; corrected here via successors,
not by rewriting board history.

Engine finding (central SAIPEN runtime, transferable): the DONE gate accepted
closure of T-242/T-243/T-245 while their own ledger rows recorded PARTIAL /
missing witnesses. Required regression: a ticket whose ledger row carries an
unresolved PARTIAL residual without a successor reference must refuse DONE.
Project-owned portion (this matrix + successors) is repaired above; the gate
itself lives in the central runtime.

## Final boundary (filled at certification)

- Implementation commits: `fab5e34` (Waves A–E), `aebcfef` (records),
  `902139b` + `0b03850` (attempt-2/3 fixes), `129e63f` (validator
  metadata-only allowance), `e408a92` (this boundary's records).
- Certified subject: `129e63f` — artifact
  `129e63f-ba1ded43c2c6-clean-a92ad6d0bb1b`, sourceDigest `ba1ded43c2c6…`
  (identical implementation delta to `0b03850`; the `129e63f` commit is
  tools-validator-only). Rebuilt clean with `-RequireClean -ToRoot`.
- Canonical: `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`
  → READY_FOR_RELEASE PASS=35 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2, run
  `bzmag-accept-f25a136fa5c843ad80378e825cdafe16`, master SHA-256
  `BAA07E29E56333E4352D0358732D0AAB6C1D2AF6DF21F103F295DBF16B037B55`,
  summed PASS 1134.1 s (loaded host; not attributed vs NS17).
- Headless route: PASS_PARTIAL PASS=19 FAIL=0, run
  `bzmag-accept-f7918456f1614f6db94b961d9154a0f2`, master SHA-256
  `486E034C58753DAF7BBAC60763761DC6716D1CB88027217ADAB6F67FD403C391`.
- Checkpoint regenerated; `tools/Test-ReleaseIdentity.ps1` 622 assertions
  PASS with `IMPLEMENTATION_EQUIVALENT` after the docs commit (exact
  HEAD differs by documentation only; never reported as
  `EXACT_HEAD_CERTIFIED`). No implementation changes after certification
  without rebuild+recertification.
- Attempt history: attempt 1 NOT_READY (service deadline race, stale
  wingman oracle, stage timeout); attempt 2 FAST-route deadline race
  reproduced 5/5 in isolation and fixed by grace unification; attempt 3
  (`902139b`) READY but superseded by the validator-allowance
  recertification. No witness weakened at any attempt.

## Operator-parked (unchanged, not suppressed work)

T-90 (provenance authority, Decision B), T-94 (native launch + restart
witness), T-109/T-125 (reference/target evidence), T-120 (live recovery
migration + retention authority), T-128 (witness-reduction authorization
not granted; 180 s stays an objective), T-121/T-131 umbrellas.
`SAIPEN_HISTORY_PARTIAL_ACCEPTED` (LOG-002 genuinely absent; never
reconstructed). Remote publication: `PUBLICATION_PENDING`.
