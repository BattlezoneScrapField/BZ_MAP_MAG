# Night Shift 17 ledger — certification integrity, product maturity and performance

Handoff: `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-82.md` (SRC-089, SHA-256
`db9ff18c…90800a27d6` in its `.sha256` sidecar). Umbrella: T-238.
Baseline: archive HEAD `7d4f689`; latest certified implementation
`c08c87d` (artifact `c08c87d-b0c214f593b2-clean-7fee66db83f0`), recorded
delta at intake = the 3 NS16 post-certificate files
(`app/tests/env_and_mission.gd`, `tools/RecoveryStore.ps1`,
`tools/Test-RecoveryStore.ps1`), recomputed live at intake — not assumed.

Vocabulary (unchanged, normative): `CERTIFICATE_IDENTITY_VALID` /
`CURRENT_HEAD_CERTIFIED` / `SYNTHETIC_VERIFIED` / `GPU_VERIFIED` /
`NATIVE_NOT_RUN` / `NATIVE_VERIFIED` / `PUBLICATION_PENDING` /
`AUDIT_INCOMPLETE`. A valid historical certificate never implies current
HEAD is certified.

## Wave table

| Wave | Scope (handoff §) | Ticket | Status | Evidence |
|---|---|---|---|---|
| A | Certificate generator repair: reproduced false-green first (archived checkpoint: generator exit 0 PASS, zero bytes written — live/prose patterns matched nothing), explicit GENERATED markers (exactly one begin/end pair per section + exactly one machine block; missing/duplicate/reversed fail closed before any write), same-volume atomic `File.Replace` (flush, Move only for first creation; backup owned and cleaned), byte-stable CRLF regeneration, unexpanded-variable guard, no literal dollars in generated prose | T-239 | VERIFIED | Commit `fd27c0f`. `tools/Test-ReleaseCheckpoint.ps1`: 37 assertions PASS under PS 5.1 + PS 7 (RED: missing/dup/reversed markers, sharing violation preserves destination byte-identical, no temp litter). Live checkpoint now names c08c87d + 480000 + run `33549e41…` from the pointer/EVIDENCE, not hand prose. |
| B | Release-identity validation: section-scoped parsing of the generated current-state/certificate sections; binds HEAD, certified rev+full SHA, artifact, source/artifact digests, PCK/EXE, helpers, manifest SHA (existing), run id, master log, timeout, GPU mode, PASS/FAIL/TIMEOUT/BLOCKED, native status; summary↔pointer↔checkpoint agreement; status derivation printed (CERTIFICATE_IDENTITY_VALID / CURRENT_HEAD_*) | T-240 | VERIFIED | Commit `172ee3c`. Validator: 92 assertions on the live tree. New `tools/Test-ReleaseIdentity-Fixtures.ps1` (25 assertions, PS 5.1+7): GREEN consistent fixture; RED for stale section revision (archived NS16 shape), revision-only-in-history, stale timeout, missing/duplicate markers, mixed run id + master log, wrong HEAD, stale declared delta incl. delete/move, dirty + untracked trees, summary mismatch, corrupted manifest bytes, literal unexpanded vars. Audit found + fixed: short-SHA containment (hex-boundary match) and `` ``$certShort`` `` backtick-escape never matching (now plain Contains). Delta scope app/+tools/ retained: NS17 evidence shows it covers the build inputs (sourceDigest = app non-test sources; helpers = 7 named tools scripts — tools/ delta is the conservative superset and stays). |
| C | Acceptance evidence truth: `bzmag.acceptance-graphics/1` partitions gpuCapable/gpuBacked(PASS)/gpuSkipped/gpuFailed + executed/skipped headless; screenshots reconcile on-disk PNGs ↔ audit-report.json ↔ stage record (ok=false fails the verdict NOT_READY/exit 1/FAILURES+1); interaction-audit scratch moved inside its stage dir (root cause of 0-vs-19) | T-241 | VERIFIED | Commit `70f725b`. `tools/Test-AcceptanceGraphics.ps1`: 22 assertions PASS PS 5.1+7. New FAST stage `acceptance-graphics`; inventory 36→37, RELEASE required 34→35 (verdict matrix 157 assertions PASS). NS16 summary stays historical truth (10 listed gpu-backed incl. 2 skipped, screenshotsPerformed=0 with 19 PNGs) — the schema now makes that shape unrepresentable. |
| D1/D2 | Profiling + duplicate() census refresh; measured copy elimination only | T-242 | VERIFIED (copy path) / PARTIAL (deep profiles) | Commit `93f5271`. Counts: map_document 119 (push_history 12, apply_merge_state 10…), semantic_merge 67, mod_registry 6, asset_index 2, terrain_view 1. Sparse CoW in compose path: lanes copy only on external write; weights lane-level; `_compose_side` aliases plan arrays; both views shallow-copy preview (aliased-safety audited: views read-only). NS15 Keep/Measure classification stands for the rest. Recorded in `docs/PERFORMANCE_METRICS.md` NS17 D1/D2. |
| D3 | Acceptance-infra optimization without deleting witnesses; T-128 reconciliation (216 s = playtest-assets stage floor, never suite time; 180 s stays an objective) | T-243 | VERIFIED (attribution+decision) | Commit `91caa2f`. NS16 attribution: merge-ui 244.3 s, playtest-assets 221.4 s, semantic-merge 145.4 s (44 full document opens). Parallel workers rejected for this wave (shared game slot + import cache; deterministic evidence outranks wall). A/B protocol recorded for final certification; no witness removed, stage inventory only grew (+1 graphics). |
| E | Native authoring expansion (Factory/Wingman/ObjectSpawn/WpnPower/Environment) | T-244 | PARTIAL (evidence VERIFIED, nothing admitted) | Commit `69d78c6`. Factory `ibfact` 304 B fully walked (202/202 tail bytes); pointer word `0x0090000c` = 144<<16\|12, `ibrecy` corroborates shape (`0x0070000a`) — but the following plgr `ipdrop` is the Armory's (seq 19), **correcting** the NS16 companion hypothesis: low-word 12 does not resolve to it, semantics unknown, second genuine record required. Wingman: 5 genuine plgr records share one unit tail signature (new evidence vs NS16) — reconstruction witness filed as T-248, still not admitted. ObjectSpawn/WpnPower: 0 genuine records. SKY: 8 writable 1YKS fields stand; NIAR/TLPS/GOF/TLOB/RTAW chunk-pair evidence filed as T-249. Coverage unchanged 10/68 labels, 16 stems; engineLoad NOT_RUN. |
| F | Beginner workflow completion + resolutions | T-245 | VERIFIED (synthetic) | Commit `b2a40b8`. Opened-document WorkflowPanel strip (sculpt→paint→place→paths→environment→water→layers→playtest) through existing callables only; no modal, no second registry. `workspace_dock.gd` witness FAILURES: 0 at 1120×690 headless. 1280×720/1920×1080/DPI/focus-loss physical scenarios remain NOT_RUN (synthetic GUI witness only, honestly labeled). |
| G | Node Studio + layered audit | T-245 | VERIFIED (solo parity) | Commit `eee69ec`. Audit found the missing cell: shader layers had no document-level solo (matrix claimed `shader_solo_uid`; only studio per-node Solo existed). Added `set_shader_solo` + `_shader_solo_stack` + preview-only compose + Bake refusal; export ignores solo like the other domains. `unified_layers.gd` FAILURES: 0 headless. Tier A remains EDITOR_ONLY-labeled; no native shader claim added. |
| H | Recovery Store: post-certificate delta review (NS16 T-234 GcApply, `52b2af0`) + full isolated matrix + measure | T-246 | VERIFIED | Commit `c25b9ed`. Matrix 88 checks PASS on final impl (interrupted migration, concurrent writers, missing/corrupt deps, shared baselines, dep-aware GC, retention, merge→autosave→recovery, source deletion, rollback, exhaustion, guarded GcApply). MEASURE line: logical 6,197,331 = unique blobs 6,197,331, observed 6,208,484, Verify 31 ms (fixture). No COMPLETE with absent deps; live migration/GC untouched (T-120). |
| I | Rust-first measurement decision | T-247 | VERIFIED (no admission) | Commit `1e38b7d`. Central rust-anything consulted; no kernel has a measured hotspot + benchmark pair; FFI cost unpaid. Retain GDScript by evidence; re-entry condition recorded. |
| J | Ledger audit vs BOARD; reopen wrong closures; umbrellas T-121/T-131 | T-247 | VERIFIED | All NS16 PARTIAL rows map to live successors (T-239…T-249) or parked operator blockers (T-90/94/109/120/121/125/128/131 unchanged, still open on BOARD with OPERATOR_REQUIRED). No wrongly-closed row found: every VERIFIED NS16 row carries its own evidence/commit; PARTIAL rows were never closed as DONE. LOG-002 not reconstructed; no provenance fabricated. Improve-reconciliation plan (STATE next_action at intake) integrated as this audit — no duplicate work created. |
| K | Recursive independent audit (false-green/vacuous/historical/skipped-as-passed/aliasing/races/leaks) | T-247 | VERIFIED (this wave) | Findings repaired in-wave: generator silent-skip (A), substring current-state (B), short-SHA containment (B), backtick-escape Contains that could never match (`Test-ReleaseIdentity` EVIDENCE short-rev check — fixed to plain Contains, fixture-proven), screenshot 0-vs-19 (C), skipped-as-GPU-evidence (C), shader-solo matrix claim (G). Converged: remaining substring checks are secondary signals behind section/exact checks; no further confirmed actionable defect found this shift. |
| Final | Clean build + canonical RELEASE @480000 + headless route + checkpoint/summary/evidence + hygiene | T-238 umbrella | see Final boundary below | Recorded at certification time. |

## Final boundary (filled at certification)

- Implementation commits: `fd27c0f` (A), `172ee3c` (B), `70f725b` (C),
  `93f5271` (D), `91caa2f` (D3 docs), `69d78c6` (E docs), `b2a40b8` (F),
  `eee69ec` (G), `c25b9ed` (H), `1e38b7d` (I docs) + this ledger.
- Rebuild: `tools/Build-Desktop.ps1 -RequireClean -ToRoot` on the exact
  certified subject (recorded in the T-238 EVIDENCE entry).
- Canonical: `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`.
- Headless route run separately; checkpoint regenerated + identity
  validated (`Test-ReleaseIdentity.ps1`); no implementation changes after
  certification without rebuild+recertification.

## Operator-parked (unchanged, not suppressed work)

T-90 (provenance authority, Decision B), T-94 (native launch + restart
witness), T-109/T-125 (reference/target evidence), T-120 (live recovery
migration + retention authority), T-128 (witness-reduction authorization
not granted; 180 s stays an objective), T-121/T-131 umbrellas over the
same. `SAIPEN_HISTORY_PARTIAL_ACCEPTED` (LOG-002 genuinely absent).
Remote publication: `PUBLICATION_PENDING` — local artifact publication is
not remote publication.

## Post-certification addendum (T-248/T-249 follow-ups, after 4e98a3b)

- **T-249 (SKY census, commit `de21ccc`):** 68-file Stock census —
  zero isolating chunk pairs for NIAR/TLPS/GOF/TLOB/RTAW; no new
  writable field admitted; 8 `1YKS` fields stand.
- **T-248 (Wingman admission):** all five genuine plgr 1192 wingman
  records rebuild byte-identical through the production `wingman`
  builder (specs + `_build_wingman_block` in
  `app/formats/bzn_objects.gd`); lifecycle witnessed in
  `compatibility_truth.gd` T-248 block (place/edit/duplicate/delete/
  undo/redo/save/reopen/export/reimport, FAILURES: 0). 1192-only;
  `engineLoad/gameplayBehavior=NOT_RUN`. Census now **21 verified
  ODFs / 11 labels** (57 uncovered). Factory still unadmitted
  (pointer-word semantics + second genuine record needed).
  These follow-ups ride the next rebuild+RELEASE boundary; the
  4e98a3b certificate does not cover them.
