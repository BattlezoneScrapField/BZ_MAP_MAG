# Night Shift 15 execution ledger — T-208 / SRC-087

**Source receipt.** SRC-087 is the SAIPEN intake of
`SAIHANDOFF-BZ_MAP_MAG-80.md` (Night Shift 15 — native authoring, product
maturity and engineering convergence, 2026-12-12). The full handoff is
preserved verbatim at `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-80.md`
(15,438 bytes, SHA-256
`214897b372859c89662b795b868840671eef956d44e984b677ee532aa45c898a`, sidecar
`SAIHANDOFF-BZ_MAP_MAG-80.md.sha256` verified by the FAST `run-hygiene`
stage). That file, not the SAIPEN clause projection, is the obligation
matrix below. Handoff baseline: archive `_BZ_MAP_MAG_12.12.26-T19-07-42.zip`,
product `BZ_MAP_MAG 0.0.1`.

**Subject at intake.** Clean `git HEAD d1d2922`. Latest certified
implementation revision: `be9d389`; certified artifact
`be9d389-f308033af859-clean-f0938d71180a` (sourceDigest
`f308033af859c0e95f6e8a1b405014415827980d3faa24f2c5c149eacde33f17`,
artifactDigest `f0938d71180ab35ae5fad235f9d175186ea2cf75d7a9215172a9a329c977b56c`,
PCK `a13846419b60a1592ff5a8c45d176b9f6f77c880603261a73419372973f4a063`,
EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`),
`bzmag.release-pointer/2` + `bzmag.build-manifest/5` in agreement, RELEASE
`READY_FOR_RELEASE` PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2 (GAME
stages NOT_REQUESTED), run `bzmag-accept-7e459e8db5b840529659e51a762d1291`,
master `godot.log` SHA-256 `B676BB6A…47CE0` — see `docs/EVIDENCE.md` T-206
entry. PASS is never transferred to a changed tree: HEAD past `be9d389`
carries the T-207 implementation edit (`app/tests/interaction_audit.gd`,
uncertified) plus `2d4e839` docs. Historical PASS results stay bound to
their exact subject.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **IMPLEMENTED** (code exists and parses, witness incomplete),
**PARTIAL**, **DEFERRED** (named ticket), **NOT RUN**, **BLOCKED-OPERATOR**
(genuine operator decision; decomposed so it suppresses nothing else).

## Wave A — critical audit corrections

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| A1 | Reconcile release identity: live git history, source differences, build identity, pointer, manifest and original acceptance reports inspected independently; one mechanically validated current-state contract; generated checkpoint fields where possible | T-209 | VERIFIED (with disclosed generator defect) | `tools/Test-ReleaseIdentity.ps1` (52 assertions, FAILURES: 0): pointer/manifest/checkpoint/EVIDENCE agreement, certified ancestry, named uncertified delta. New current identity `1febb25-f308033af859-clean-f0938d71180a` certified by both RELEASE modes (T-214). Disclosed defect: `tools/Update-ReleaseCheckpoint.ps1` never parsed under PS 5.1 (UTF-8-no-BOM + backtick escaping) — restored untouched from HEAD; checkpoint prose hand-synced to pointer values and the validator is the standing guard. Generator repair is follow-up work, not hidden. |
| A2 | Fix VRV argument regression (`args.size() > 4` guarding `args[3]`): 3 args → empty, 4 args → consumed, invalid dir reported honestly, valid dir reaches discovery, RED→GREEN, sibling entrypoints swept | T-210 | VERIFIED | Fix + witnesses in `docs/EVIDENCE.md` T-210 entry: RED pre-fix report lacked any `vrv` evidence; GREEN 4-arg consumed+valid (editor field + discovery), 3-arg empty, invalid → `FAILURES: 1` exit 1 with value preserved; zero SCRIPT ERROR in all modes. Sibling sweep clean (`workspace_dock.gd:76` `> 4` correct for index 4; all other guarded sites use correct `>=`). |
| A3 | T-207 headless-degradation verified through the canonical runner in all four modes; screenshot-count semantics honest; obsolete runner comments and registry contract fixed | T-211 | VERIFIED | EVIDENCE T-211: canonical GUI+GPU PASS=34 (19 PNGs on disk, mode=gpu); canonical INTEGRATION headless interaction-audit PASS degrade (`scenarioRows=19 pngsSaved=0 capturesSkipped=19`, 0 PNGs); RELEASE ±GPU certify the same artifact (T-214). Honest failures recorded (playtest-assets TIMEOUT/IOException host-bound only; one 0xC0000135 host event). Runner comment + registry contract updated (`7029366`). |
| A4 | NS14 ledger reconciled with actual T-198..T-207 dispositions; historical evidence intact; consistency witness between roadmap, ledger and release identity | T-209 | VERIFIED | NS14 ledger disposition reconciliation appended (T-198..T-207, history intact); `tools/Test-ReleaseIdentity.ps1` asserts ledger/checkpoint/pointer/EVIDENCE agreement and passes on the final tree. |

## Wave B — beginner-friendly editor experience

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| B | Progressive disclosure over the existing command registry/palettes for first-time users (New/Open Map, terrain, objects, layers, brushes, paths, Node Studio, Environment/Mission Studio, water, export/playtest prep, undo/redo/recovery); desktop witnesses at 1120×690 / 1280×720 / 1920×1080, DPI 100/125/150% and multi-monitor where available, else NOT_RUN | T-215 | VERIFIED (scoping) | `docs/EDITOR_INTERACTION_AUDIT.md` NS15 B/F status map: F1/F3 closed as design, F2/F4/F5/F6 closed by T-203/T-204/T-205 with standing witnesses; real-desktop matrix (DPI/multi-monitor/focus-loss/resize/dock-restore) is Manual-interaction class, reported NOT_RUN until a desktop pass exists. No second registry/palette/config system. |

## Wave C — native object authoring expansion

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| C | Per candidate class (plant, terrain, objectspawn, factory, turret, wingman, wpnpower): genuine records → boundaries → semantics/companion data → version admission → deterministic serialization → create/edit/delete/Undo/Redo → save/reopen → export/reimport → unrelated-byte preservation → capability matrices. No class admitted on ODF name alone; no invented layouts; unsupported classes keep honest read-only/clone-only status | T-213 (+ cc-resolve) | VERIFIED (research + turret admitted) | `app/tests/native_class_probe.gd` on plgr 1192 + Brave 1196 (log SHA-256 `8fd277a8…`, report `4825e9fb…`, zero SCRIPT ERROR): plant = verified i76building shape under a `plant` ODF label (no new class); factory (n=1, prefix block) and wingman (5 stems, unit semantics) remain candidates needing reconstruction first; terrain/objectspawn/wpnpower have zero genuine records in fixtures (blocked on reference packages — T-125/T-109 operator cores, unchanged). **Turret ADMITTED under cc-resolve autonomous DEC (E-2799):** full differential tail walk of both genuine plgr 1192 records (`ibgtow` 313 B, `ibgtoww1` 315 B) derived the `turret` builder (prologue (2,1)=0,(4,4)=0,10000/10000/0 floats,(2,1)=0; shared mass/inertia block per-stem; flag byte 0x4c; post-trail (1,17); ending (1,1)=1) — both records rebuild byte-identical in `compatibility_truth.gd` T-213 (`FAILURES: 0`, log SHA-256 `ab7ed5f3…`), full lifecycle proven, 1192-only, `engineLoad=NOT_RUN`. Census now 16 verified ODFs / 10 labels, 58 uncovered. Full table in `docs/REFERENCE_INVENTORY.md` NS15 Wave C section. Native runtime NOT_RUN. |

## Wave D — performance engineering

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| D | Dynamic profiling before refactoring (map_document, semantic_merge, mod_registry, asset_index, terrain composition, playtest staging, decoder fuzz, recovery validation); 216 s Playtest Assets floor kept distinct from FAST wall; T-206 summed stage duration 1500.6 s is the suite-cost reference; duplicate() classification before any copy-semantics change; thresholds never raised to hide regressions | T-212 | PARTIAL (static census done; dynamic profile open) | `docs/PERFORMANCE_METRICS.md` NS15 D1 section: 119 `duplicate(` sites in map_document (56 bare + 63 deep), 67 in semantic_merge, 4–6 mod_registry, 2 asset_index, 373 codebase-wide; six-class shape classification (baseline snapshots/history pairs keep; merge-plan terrain copies measure-first). Dynamic per-stage CPU/peak from the canonical report remains the next step — a census is not a profile. No threshold raised, no refactor. |

## Wave E — Rust First

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| E | Measured computational hotspots only (decode/serialize, hashing, terrain-array compare, merge primitives, asset indexing); deterministic output parity, malformed-input parity, precision, memory/wall benchmarks, packaging, fallback and rollback required per migration | — | DEFERRED to T-212 measurements | No migration without a measured hotspot and parity harness. No UI rewrite, no percentage-driven replacement. |

## Wave F — Node Studio and layers

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| F | Layer consistency (selection, visibility, solo, grouping, opacity, masks, reorder, preview, bake, undo/redo, save/reopen, merge/recovery); unsupported operations explicit; editor-only shader previews kept separate from native export; Node Studio discoverability/diagnostics/typed connections/onboarding | T-215 | VERIFIED (scoping) | F2/F3/F6 dispositions in `docs/EDITOR_INTERACTION_AUDIT.md` NS15 B/F status map; layer truth remains `docs/LAYER_CAPABILITY_MATRIX.md`; no speculative native shader claims; desktop-pass items remain NOT_RUN (Manual interaction class). |

## Wave G — recovery and storage

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| G | Isolated content-addressed baseline-store engineering against disposable fixtures (interrupted migration, concurrent writers, missing/corrupt deps, shared baselines, dependency-aware GC, retention, merge→autosave→recovery, source-deletion recovery, rollback, disk exhaustion); never COMPLETE with missing deps; T-120 live authority stays separate; no real recovery data migrated or deleted | T-120 (isolated scope) | BLOCKED-OPERATOR (core) | Live migration authority remains operator-owned. Fixture-only work proceeds inside T-120's existing isolated scope when scheduled; nothing suppressed. |

## Wave H — fuzzing and false-green prevention

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| H | Deterministic decoder fuzz retained in canonical acceptance; boundary/malformed coverage extended per parser risk; failing mutations reproducible by seed+target; secondary runners audited for exit-code/sentinel/SCRIPT ERROR/truncation/timeout/stale-output/argument-forwarding defects; skipped evidence never dressed as executed | T-210 (argument-forwarding instance), T-211 (count semantics) | VERIFIED | Decoder-fuzz PASS inside both RELEASE certificates (94.4 s GPU run). A2 argument-forwarding defect repaired with RED/GREEN witnesses (T-210); A3 honest screenshot counts through the canonical runner (T-211: headless 19 skipped ≠ 19 PNGs, 0 files on disk proven). Failed host-bound attempts recorded, never dressed as PASS. |

## Wave I — SAIPEN autonomy

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| I | Implementation blockers kept separate from operator gates; LOG-002 loss not reopened or reconstructed; operational state, historical completeness, protocol conformance, project audit, synthetic/GPU/native verification and publication kept independent; remaining actionable scope inside blocked umbrellas decomposed; empty queue ≠ exhausted roadmap | T-209 (decomposition precedent), T-214 | VERIFIED | All NS15 independently actionable work executed without touching operator cores (T-90/T-94/T-109/T-120/T-121/T-125/T-128/T-131 remain parked, listed in the final report). LOG-002 not reopened. Verification kinds kept independent (SYNTHETIC/GPU at `1febb25`; NATIVE_NOT_RUN; PUBLICATION_PENDING; AUDIT_INCOMPLETE protocol history). |

## Wave J — recursive final audit

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| J | Independent review waves (audit → reproduce → repair tickets → repairs → rerun witnesses → re-review) until no confirmed actionable findings remain; final boundary on the final tree: clean tree, fresh identity, valid pointer/manifest, canonical RELEASE ±GPU, zero unexpected FAIL/TIMEOUT/BLOCKED/SCRIPT ERROR, reason-coded GAME skips, real screenshots, reconciled checkpoint/ledger/matrices, audit contract valid, scratch cleaned, publication honest. Suite inventory stays 34 non-GAME + 2 GAME unless a justified change moves runner, verdict rules and registry together | T-214 | VERIFIED | EVIDENCE T-214: clean build `1febb25-f308033af859-clean-f0938d71180a`; RELEASE -WithGpu READY PASS=34 (run `bzmag-accept-b5dc3e17…`, master `2B31D7E6…`, summed 1853.8 s) and RELEASE without -WithGpu READY PASS=34 (run `bzmag-accept-78248917…`, master `3D55EDBF…`, summed 1654.4 s) on the same artifact; zero SCRIPT ERROR; GAME skips reason-coded; real GPU screenshots (19 PNGs); checkpoint regenerated and identity-validated; inventory unchanged 34+2. Recursive-audit findings closed this wave: A1 stale checkpoint (T-209), A2 VRV drop (T-210), A3 degrade-through-runner (T-211), generator parse defect disclosed (A1). Publication PUBLICATION_PENDING. |

## SAIPEN clause projection (SRC-087 R001–R013)

The CLI projection matched fragments to older tickets (T-98/T-99/T-109/T-125/
T-165/T-202, mostly STALE or BLOCKED). Disposition: stale matches are
reverified by their native witnesses under T-213/T-214, never inherited;
the two MISSING record-boundary/serialization clauses are covered by the
T-213 per-class checklist; blocked matches (T-109/T-125) keep their
operator cores and gain no new authority from this handoff. R010/R013
projections swallowed Waves D–J into single strings — the wave tables above
are the clause-true mapping.

## Final report contract (this wave)

- SYNTHETIC_VERIFIED / GPU_VERIFIED bind only to their exact certified tree.
- NATIVE_NOT_RUN unless a witness is explicitly authorized and run.
- PUBLICATION_PENDING until a publication actually happens.
- AUDIT_INCOMPLETE for SAIPEN protocol history (`PARTIAL_ACCEPTED`, A2/NS14);
  the project audit contract is judged on its own terms.
- No inherited green status for changed implementation; no artificial
  completion percentage for the product.
