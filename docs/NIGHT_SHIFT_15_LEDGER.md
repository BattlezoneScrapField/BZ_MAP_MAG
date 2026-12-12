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
| A1 | Reconcile release identity: live git history, source differences, build identity, pointer, manifest and original acceptance reports inspected independently; one mechanically validated current-state contract; generated checkpoint fields where possible | T-209 | IN PROGRESS | SCOUT finding: `be9d389..HEAD` is exactly two commits (`2d4e839` docs-only; `d1d2922` T-207 degrade in `interaction_audit.gd`) — the certified-to-HEAD implementation diff is that one test file, so no product source changed past the certificate unnoticed. Stale current-truth text confirmed: checkpoint Live-state block still names `4ceedfa`/PASS=32 while its Verification snapshot names `be9d389`/PASS=34. Pointer, manifest, release store and EVIDENCE T-206 agree on `be9d389-f308033af859-clean-f0938d71180a`. Validator + checkpoint regeneration land under T-209. |
| A2 | Fix VRV argument regression (`args.size() > 4` guarding `args[3]`): 3 args → empty, 4 args → consumed, invalid dir reported honestly, valid dir reaches discovery, RED→GREEN, sibling entrypoints swept | T-210 | VERIFIED | Fix + witnesses in `docs/EVIDENCE.md` T-210 entry: RED pre-fix report lacked any `vrv` evidence; GREEN 4-arg consumed+valid (editor field + discovery), 3-arg empty, invalid → `FAILURES: 1` exit 1 with value preserved; zero SCRIPT ERROR in all modes. Sibling sweep clean (`workspace_dock.gd:76` `> 4` correct for index 4; all other guarded sites use correct `>=`). |
| A3 | T-207 headless-degradation verified through the canonical runner in all four modes; screenshot-count semantics honest; obsolete runner comments and registry contract fixed | T-211 | OPEN | Direct-script evidence exists (EVIDENCE T-207); canonical-runner evidence is the missing half. Runner comment at `tools/Test-Acceptance.ps1:480-482` still says the audit "refuses to run headless by design" — stale since T-207. |
| A4 | NS14 ledger reconciled with actual T-198..T-207 dispositions; historical evidence intact; consistency witness between roadmap, ledger and release identity | T-209 | OPEN | NS14 ledger rows B1 (DEFERRED), G1 (PARTIAL), G2 (DEFERRED) predate T-200/T-203/T-206 outcomes on the board. Reconciliation appends dispositions; history is not rewritten. |

## Wave B — beginner-friendly editor experience

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| B | Progressive disclosure over the existing command registry/palettes for first-time users (New/Open Map, terrain, objects, layers, brushes, paths, Node Studio, Environment/Mission Studio, water, export/playtest prep, undo/redo/recovery); desktop witnesses at 1120×690 / 1280×720 / 1920×1080, DPI 100/125/150% and multi-monitor where available, else NOT_RUN | T-215 | VERIFIED (scoping) | `docs/EDITOR_INTERACTION_AUDIT.md` NS15 B/F status map: F1/F3 closed as design, F2/F4/F5/F6 closed by T-203/T-204/T-205 with standing witnesses; real-desktop matrix (DPI/multi-monitor/focus-loss/resize/dock-restore) is Manual-interaction class, reported NOT_RUN until a desktop pass exists. No second registry/palette/config system. |

## Wave C — native object authoring expansion

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| C | Per candidate class (plant, terrain, objectspawn, factory, turret, wingman, wpnpower): genuine records → boundaries → semantics/companion data → version admission → deterministic serialization → create/edit/delete/Undo/Redo → save/reopen → export/reimport → unrelated-byte preservation → capability matrices. No class admitted on ODF name alone; no invented layouts; unsupported classes keep honest read-only/clone-only status | T-213 | VERIFIED (research) | `app/tests/native_class_probe.gd` on plgr 1192 + Brave 1196 (log SHA-256 `8fd277a8…`, report `4825e9fb…`, zero SCRIPT ERROR): plant = verified i76building shape under a `plant` ODF label (no new class); turret (2 stems, class-stable) strongest candidate, factory (n=1, prefix block) and wingman (5 stems, unit semantics) candidates — none admitted, all need byte-identical reconstruction first; terrain/objectspawn/wpnpower have zero genuine records in fixtures (blocked on T-125/T-109 reference). Full table in `docs/REFERENCE_INVENTORY.md` NS15 Wave C section. Native runtime NOT_RUN. |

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
| F | Layer consistency (selection, visibility, solo, grouping, opacity, masks, reorder, preview, bake, undo/redo, save/reopen, merge/recovery); unsupported operations explicit; editor-only shader previews kept separate from native export; Node Studio discoverability/diagnostics/typed connections/onboarding | T-215 | OPEN | Current truth: `docs/LAYER_CAPABILITY_MATRIX.md`. No speculative native shader claims. |

## Wave G — recovery and storage

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| G | Isolated content-addressed baseline-store engineering against disposable fixtures (interrupted migration, concurrent writers, missing/corrupt deps, shared baselines, dependency-aware GC, retention, merge→autosave→recovery, source-deletion recovery, rollback, disk exhaustion); never COMPLETE with missing deps; T-120 live authority stays separate; no real recovery data migrated or deleted | T-120 (isolated scope) | BLOCKED-OPERATOR (core) | Live migration authority remains operator-owned. Fixture-only work proceeds inside T-120's existing isolated scope when scheduled; nothing suppressed. |

## Wave H — fuzzing and false-green prevention

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| H | Deterministic decoder fuzz retained in canonical acceptance; boundary/malformed coverage extended per parser risk; failing mutations reproducible by seed+target; secondary runners audited for exit-code/sentinel/SCRIPT ERROR/truncation/timeout/stale-output/argument-forwarding defects; skipped evidence never dressed as executed | T-210 (argument-forwarding instance), T-211 (count semantics) | OPEN | Decoder-fuzz stage (T-195/T-201) is the standing witness. A2 is the live argument-forwarding instance found by this wave's own sweep. |

## Wave I — SAIPEN autonomy

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| I | Implementation blockers kept separate from operator gates; LOG-002 loss not reopened or reconstructed; operational state, historical completeness, protocol conformance, project audit, synthetic/GPU/native verification and publication kept independent; remaining actionable scope inside blocked umbrellas decomposed; empty queue ≠ exhausted roadmap | T-209 (decomposition precedent), T-214 | OPEN | Genuine operator cores unchanged: T-90 provenance registration, T-94 real-BZCC opt-in + restart, T-120 live migration, T-125 reference package, T-128 decision, T-109 target class. None suppresses NS15 product work. |

## Wave J — recursive final audit

| ID | Requirement | Ticket | Status | Evidence |
|---|---|---|---|---|
| J | Independent review waves (audit → reproduce → repair tickets → repairs → rerun witnesses → re-review) until no confirmed actionable findings remain; final boundary on the final tree: clean tree, fresh identity, valid pointer/manifest, canonical RELEASE ±GPU, zero unexpected FAIL/TIMEOUT/BLOCKED/SCRIPT ERROR, reason-coded GAME skips, real screenshots, reconciled checkpoint/ledger/matrices, audit contract valid, scratch cleaned, publication honest. Suite inventory stays 34 non-GAME + 2 GAME unless a justified change moves runner, verdict rules and registry together | T-214 | OPEN | Inventory verified at intake: FAST 18 / RELEASE 34 / known 36 (`tools/Test-AcceptanceVerdict.ps1:89-95`). |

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
