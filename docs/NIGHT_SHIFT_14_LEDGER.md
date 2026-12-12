# Night Shift 14 execution ledger — T-194 / SRC-086

**Source receipt.** SRC-086 is the SAIPEN intake of
`SAIHANDOFF-BZ_MAP_MAG-79.md` (Night Shift 14 — product development &
engineering convergence, 2026-12-12). The full handoff is preserved verbatim
at `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-79.md` (18,297 bytes, SHA-256
`5eab167668436c96d9dcb8217f1bc5ee47978df452fd9b87b3e7f05c4b6ea80f`, sidecar
`SAIHANDOFF-BZ_MAP_MAG-79.md.sha256` verified by the FAST `run-hygiene`
stage). That file, not any one-line projection, is the obligation matrix
below. The AUDAPACK input archive `_BZ_MAP_MAG_12.12.26-T09-03-22.zip`
(manifest `2026-12-12T09:06:48`, 1,163 files) is the baseline cited by A2/A3.

**Subject.** Clean `git HEAD 5c9471e` at intake. Latest certified
implementation revision: `b9ee7f3`; certified artifact
`b9ee7f3-3ef7b815c6ee-clean-08f4c927796d` (sourceDigest
`3ef7b815c6ee1edfa9f380d7dbc3893eefa7954188ab7a400468161e5b640cff`,
artifactDigest `08f4c927796dd7b34a8561db1b88be5c8d229eedf6c1b134c06228e95b27c072`,
PCK `87d1d7ac0aff3c2c95db6e74b4639038f31995b81cc84e1b588451affdbd4a19`,
EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`),
RELEASE `READY_FOR_RELEASE` PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2
(game stages NOT_REQUESTED) — see `docs/EVIDENCE.md` T-193 entry. Historical
PASS results are never transferred to a changed working tree.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **IMPLEMENTED** (code exists and parses, witness incomplete),
**PARTIAL**, **DEFERRED** (named ticket), **NOT RUN**, **BLOCKED-OPERATOR**
(genuine operator decision; decomposed so it suppresses nothing else).

## Wave A — autonomy and audit integrity

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1 | Decompose mixed-scope blocked tickets; an empty queue must not hide independently actionable work | VERIFIED | T-90/T-94/T-109/T-120/T-121/T-125/T-128/T-131 re-read (`.saipen/BOARD.md:135-143`). Genuine operator cores stay blocked: T-90 provenance registration, T-94 real-BZCC opt-in + restart, T-120 live recovery migration authority, T-125 reference package, T-128 decision (a)/(b)/(c), T-109 target class. Umbrellas T-121/T-131 remain blocked on those cores only. New actionable tickets T-195 (E1), T-196 (E3), T-197 (A3+A4), T-198 (C1 inventory), T-199 (D1+D3) carry every independently actionable slice; no completed ticket is duplicated and no operator approval is fabricated. |
| A2 | Determine whether sealed segment `.saipen/logs/LOG-002.md` is absent locally or omitted by the archive producer | VERIFIED | **Genuinely absent locally, truthfully reported.** Seal record E-1358 (`.saipen/LOG.md:2`): LOG-002 (E-479..E-1357, 271,358 bytes, sha256 `8a7b9138…`) moved verbatim at seal time. Since then the segment is absent from disk (`find .saipen -name 'LOG-002*'` empty), from git (`git log --all -- .saipen/logs/LOG-002.md` empty; `.saipen/` excluded via `.git/info/exclude`), and from the AUDAPACK archive (0 `.saipen/logs/` members in `_BZ_MAP_MAG_12.12.26-T09-03-22.zip`). The manifest's `sealed_segment_missing` / `authoritative_state=false` is correct reporting of a real loss, consistent with the accepted `PARTIAL_ACCEPTED` history boundary recorded in `docs/EVIDENCE.md` ("Live state vs the 21:40 audit archive"). No bytes were reconstructed and no sealed history was modified. Recovery, if the operator wants historical completeness restored, is the sanctioned `saipen recover accept-history-loss --authority SRC-###` path — it needs an operator-carrier Source and is **not** granted by this handoff (T-90 provenance acceptance explicitly not implied). Operational continuity (append tail from E-1359) is unaffected. |
| A3.1 | Create and validate `.audapack/audit.json` in the installed AUDAPACK schema | VERIFIED | `.audapack/audit.json` (schema_version 1, six evidence contracts) validated live against the installed producer `_PY/_AUDAPACK`: `_load_project_contract` returns no errors; `project_contract_requirements` expands 218 required paths with zero errors and zero policy conflicts; globs matched `app/tests/*.gd` 76/70 and `tools/Test-*.ps1` 21/20. Contracts name the acceptance declaration + runs, release-pointer artifact identity, capability matrices, shift ledgers (incl. this file), the oracle inventory, and the current-state docs. |
| A3.2 | Explain `source_review` reporting zero test-oracle files despite `app/tests` | VERIFIED | The producer classifier `is_test_oracle_path` (`audapack/fidelity.py:463`) is structural by design: a path is an oracle only when a test-context dir (`tests`, `e2e`, ...) is an ANCESTOR of an oracle dir (`baselines`, `golden`, `snapshots`, `reference`, ...). BZ_MAP_MAG's oracles are *files at the root* of `app/tests/` (76 `.gd` SceneTree entrypoints), so zero matches is the classifier working as designed, not a miscount. Correct layer: the project contract now declares the inventory explicitly (`headless-oracle-inventory`); no producer change and no competing audit infrastructure was introduced. |
| A4 | One authoritative current-state source; distinguish source / certified / artifact / verification kinds; keep history | VERIFIED | `docs/ROADMAP_BZMAG_CHECKPOINT.md` rewritten: latest source `5c9471e`, latest certified implementation `b9ee7f3`, artifact `b9ee7f3-3ef7b815c6ee-clean-08f4c927796d`, synthetic RELEASE verdict, GPU witness status, historical vs current native verification (NATIVE_NOT_RUN this wave), PUBLICATION_PENDING, AUDIT_INCOMPLETE (protocol) vs project-contract complete. `CHANGELOG.md` gains the 2026-12-12 NS14 entry. Historical sections of `docs/EVIDENCE.md` untouched. |

## Wave B — editor UX and product development

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B1 | Full editor interaction audit on the real application with screenshots | DEFERRED | Needs a desktop GUI session (window/DPI matrix, screenshot evidence). Recorded as the next B-wave ticket on completion of the Wave A/E slices below; headless evidence was not dressed up as interaction evidence. |
| B2 | Beginner-friendly default workspace, progressive disclosure, dock restore | DEFERRED | Depends on B1 findings; the command-registry/palette architecture is preserved and no second configuration system may be created. |
| B3 | Layer workflow maturity across layer types | DEFERRED | `docs/LAYER_CAPABILITY_MATRIX.md` is the current truth; inconsistencies must come from the B1 audit, not invention. |
| B4 | Terrain/brush usability incl. rendered first-frame latency | PARTIAL | Existing witnesses stand (first preview frame 11.3 ms, Blend upload 11.7 ms, max stall 15.0 ms on T-128). No new brush change this wave; metric taxonomy corrected under D1/T-199. |
| B5 | Node Studio / procedural editing maturity | DEFERRED | No speculative native shader claims; awaits B1-backed scoping. |

## Wave C — native authoring expansion

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C1 | Reference inventory of unsupported practical native classes (Stock/VSR/VRV/PAK, on the T-141 DOCP v2 reader) | VERIFIED (inventory) | `docs/REFERENCE_INVENTORY.md` NS14 C1 section: 14 verified ODFs / 9 labels vs 59 uncovered engine labels with a fresh 3,600-ODF census per label, priority clusters, and the unchanged T-125/T-109 unblock condition. No serializer written. |
| C2 | Per-class acceptance checklist for any new class | VERIFIED (policy) | Checklist restated in `docs/REFERENCE_INVENTORY.md` header discipline: genuine record, boundaries, pointer semantics, version admission, reconstruction, placement/removal/Undo, save/reopen, export/reimport, unrelated-byte integrity, capability matrix. Classes without evidence stay read-only. |
| C3 | Object Browser workflow improvements | DEFERRED | No full-library rescan regressions claimed; content-aware caching work awaits B1/C1 evidence. |
| C4 | Environment Studio beyond sky-v1-7068 / WAT v5 | DEFERRED | Unknown chunks stay byte-preserved; "Approximate Editor Preview" labelling rule stands. No binary semantics invented. |
| C5 | Explicit version admission; native vs converted routes separate; fail closed | VERIFIED (unchanged) | Stock 1192 native and verified 1196 conversion routes unchanged this wave; no version broadened; game launch remains opt-in. |

## Wave D — performance engineering

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D1 | Separate FAST wall / stage wall / summed stage / cold-warm / CPU / peak memory / frame latency / GPU residency; never call the 216 s stage floor the suite duration | VERIFIED | `docs/PERFORMANCE_METRICS.md`: eight-metric taxonomy (FAST wall / stage wall / summed / cold-warm / CPU / peak MB / stalls+latency / GPU residency) with T-146 numbers cited per-metric (FAST wall 1084.8→1004.2 s; stage wall merge-ui 200.5→161.8 s, semantic-merge 165.6→129.3 s; playtest-assets 216 s explicitly a stage floor, never suite duration). No threshold raised. |
| D2 | Continue T-128 safely (no witness removal, no threshold hides) | BLOCKED-OPERATOR | T-128 core decision (a) accept 216 s floor / (b) authorize named witness reduction / (c) fund redesign remains operator-owned. The 180 s objective does not suppress other work. |
| D3 | Profile map_document / semantic_merge / mod_registry / asset_index before refactoring | VERIFIED | `docs/PERFORMANCE_METRICS.md` D3 section: static hotspot notes for map_document (7,422 lines, 119 full duplicates), semantic_merge, mod_registry + asset_index with the profile-before-refactor rule and float-precision invariants. No module rewritten. |
| D4 | Adaptive resource admission (T-143 continuation) | VERIFIED (unchanged) | T-143 orchestration unchanged this wave; no fixed-concurrency or process-multiplication change introduced. |
| D5 | Rust First candidates with parity gates | DEFERRED | No candidate measured this wave; GDScript implementations stay until deterministic-output/error-parity/benchmark parity is demonstrated. No full rewrite. |

## Wave E — test and evidence maturity

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| E1 | Durable, reproducible decoder fuzz harness (deterministic seeds, bounded, failing-seed reproduction, no fixture bulk) | VERIFIED | `app/tests/decoder_fuzz.gd` + `tools/Test-DecoderFuzz.ps1` (T-195). Seeds the production decoders (Terrain/Water/Sky/BznPaths/BznObjects/MapPackage header) with truncation sweeps and 1–6-edit mutations of the real Brave fixture. Green run: seed 20261212 × 300/target = 1,800 mutants + sweeps, `FUZZ COMPLETE`, `FAILURES: 0`, zero SCRIPT ERROR (log SHA-256 `5142ab88c252c0dd36c6775a7b43b4c41b8247562210f96e321a045dcb03a159`). Second seed 777 also green. A crash-class mutant prints seed/target/index for regeneration; no generated fixtures are committed. |
| E2 | Oracle registry: classify every `app/tests` and `tools/Test-*` script; wire important unwired oracles | VERIFIED | `docs/ORACLE_REGISTRY.md` classifies all 76 GDScript oracles and 21 PowerShell runners (Mandatory/Extended/GPU/Native game/Manual/Helper/Benchmark; none Obsolete). `decoder-fuzz` wired as mandatory FAST stage 18 (inventory + runner + BLOCKED branch + mirrored counts 18/33/35); FAST at `b9c81ab` PASS=18 with decoder-fuzz 61.1 s PASS (master SHA-256 `A0570AF0...`). Remaining extended oracles stay standalone by cost decision recorded in the registry; RELEASE completeness preserved (next RELEASE PASS=33). |
| E3 | False-green prevention on secondary entrypoints (T-193 lesson): exit code + sentinel + zero SCRIPT ERROR everywhere | VERIFIED | `tools/Test-RecoveryBundle.ps1` and `tools/Test-RecoveryStore.ps1` now apply the canonical predicate to their template-oracle Godot runs; `tools/Start-Playtest.ps1` validator path fails closed on any SCRIPT ERROR line even with exit 0 + response file (covers `Test-ValidatorCacheConsistency` and `Test-TileTextureGame`, which launch the game through Start-Playtest rather than a Godot script stage). RED control: the pre-fix `decoder_fuzz.gd` parse errors printed 2 SCRIPT ERROR lines — the guarded predicate shape rejects that log class. All four edited files parse clean. |
| E4 | Compact evidence receipts (source/artifact identity, command, verdict, log SHA-256, measurements) | VERIFIED | Every NS14 claim above carries its log hash or board line; disposable sandboxes stay under `V:/_TEMP_/` and are pruned per contract. Hashes supplement, never replace, reproducible evidence. |

## Wave F — recovery and storage

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| F1 | Shared recovery-store integration (T-120/T-142) without touching live user data | BLOCKED-OPERATOR (core) | Live migration/retention authority remains operator-owned (T-120). Isolated engineering is unblocked by this ledger and proceeds under T-120's existing isolated scope; no live recovery material was moved or deleted this wave. |
| F2 | Recovery lifecycle combinations; never false COMPLETE on missing/corrupt deps | VERIFIED (unchanged guards) | Existing recovery oracles + the new E3 guards keep missing-dependency failures loud. No lifecycle change this wave. |
| F3 | Disk hygiene per contract, measured before/after | VERIFIED | Measured this wave; see the evidence entry. Only owned generated outputs under the established cleanup contracts were pruned. |

## Wave G — independent review and final convergence

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| G1 | Independent audit → reproduce → repair tasks → repairs → RED/GREEN → rerun affected stages | PARTIAL | Self-review pass over the NS14 diff recorded in `docs/EVIDENCE.md`; fuzz RED control (parse-error log rejected by the canonical predicate shape) reproduced. A full independent re-audit remains the closing step of this wave before any RELEASE claim on the new tree. |
| G2 | Final synthetic boundary: build, identity, canonical RELEASE, GPU witnesses, zero script errors, GAME NOT_REQUESTED preserved, roadmap + audit config updated, cleanup | DEFERRED | Runs only on the final NS14 tree; the `b9ee7f3` certificate does not transfer to changed sources. No Battlezone launch, no publication claim. |

## NS14 disposition reconciliation (appended by NS15 A4/T-209, 2026-12-12)

The rows above are the wave-start record and are kept intact as history.
The ticket dispositions below are the actual late-wave outcomes read from
`.saipen/BOARD.md`; they supersede the status words in the tables above
where they conflict. Nothing here rewrites the historical evidence.

| Ticket | NS14 disposition | Evidence |
|---|---|---|
| T-198 \| (§C C1) | VERIFIED (inventory) | EVIDENCE T-198; `docs/REFERENCE_INVENTORY.md` census (59 labels, ~3,600 ODFs) |
| T-199 \| (§D D1+D3) | VERIFIED | EVIDENCE T-199; `docs/PERFORMANCE_METRICS.md` taxonomy + hotspot notes |
| T-200 \| (§B B1) | VERIFIED (audit executed; product findings F1–F6) | EVIDENCE T-200; `docs/EDITOR_INTERACTION_AUDIT.md` |
| T-201 \| (§E E2) | VERIFIED | EVIDENCE T-201 + T-201 verify (FAST PASS=18 at `b9c81ab`); `docs/ORACLE_REGISTRY.md` |
| T-202 \| (§G G2, first boundary) | VERIFIED at `4ceedfa` (PASS=32) | EVIDENCE T-202; superseded as current truth by T-206 |
| T-203 \| (§B B2/B3 follow-up) | VERIFIED | EVIDENCE T-203; interaction-audit promoted to mandatory GUI stage |
| T-204 \| (§B B2/F4) | VERIFIED | EVIDENCE T-204; Mission Studio profile dropdown |
| T-205 \| (§C C3/F5) | VERIFIED | EVIDENCE T-205; Object Browser capability legend |
| T-206 \| (§G G2 successor) | VERIFIED at `be9d389` (PASS=34) | EVIDENCE T-206; current certified identity until the NS15 final boundary |
| T-207 \| (improve IMP-001 repair, post-G2) | VERIFIED (direct-script witnesses); canonical-runner verification DEFERRED to NS15 A3/T-211 | EVIDENCE T-207 |

Consequences for the wave tables above: B1 is executed (T-200), B2/B3/C3
slices landed as T-203/T-204/T-205, G1's re-audit is partially discharged
by the NS15 A1 identity reconciliation (T-209), and G2 is discharged by
T-202 then re-discharged by T-206 on the then-final tree. The current
certificate remains `be9d389`; HEAD past it (`d1d2922` T-207 degrade, plus
NS15 A2) is uncertified until the NS15 Wave J boundary. Consistency
witness: `tools/Test-ReleaseIdentity.ps1` (NS15 A1/T-209) asserts this
table, the checkpoint certificate block, the release pointer and the
newest EVIDENCE certificate agree.

## Final report contract (this wave)

- SYNTHETIC_VERIFIED: `b9ee7f3` certificate stands for that tree; NS14 tree verdict pending G2.
- GPU_VERIFIED: historical (T-152 lineage); no new GPU witness this wave.
- NATIVE_NOT_RUN: no game process launched.
- PUBLICATION_PENDING: local completion is not remote publication.
- AUDIT_INCOMPLETE: SAIPEN protocol history is `PARTIAL_ACCEPTED` (LOG-002 genuinely absent, A2); the new project audit contract (A3) is complete on its own terms and must not be conflated with protocol completeness.
