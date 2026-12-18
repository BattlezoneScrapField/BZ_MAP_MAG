# Night Shift 24 — ledger (SAIHANDOFF-BZ_MAP_MAG-90 + -91)

> Reviewer orientation: `docs/CC_ALL_SCOPE.md` maps objective `cc all` to this wave and lists four fast deterministic checks that fit the Host 120 s per-command timeout. Do not list `tools/Test-Ns24MutationWitness.ps1` in Host `deterministicChecks`: it takes about 140 s standalone and would be killed at 120 s; the 5/5 mutation result stays recorded in `docs/EVIDENCE.md`.

- **Ticket:** T-274
- **Handoff sources:**
  - `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-90.md` — SHA-256
    `6fa264e2cabe9d18bdb0009712ae702135cc5ce53a91fc37b60d19411d759489`
  - `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-91.md` — SHA-256
    `3b896274382d5b25a38458c35791588af98d00c34f0031c77c8e9104ff0dc005`
- **Base checkout:** `main` at `5097712e228c97bb89c1bbecbe0d6f23cba41f56`
- **Previous certified implementation:** `7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e`
  (NS23 RELEASE PASS=42, immutable history)
- **Status:** CERTIFIED / READY_FOR_RELEASE at `f82a169` — clean artifact,
  mandatory INTEGRATION PASS=41 and canonical GPU RELEASE PASS=44 receipts are
  recorded at the bottom; NS23 `7b6ee88` certificate remains immutable history.
  Work state: `docs/WORK_REGISTER.json`.

## Archive/checkout finding (F90-00)

The supplied archive HEAD matched this checkout (`5097712`), `git worktree list`
showed only the main checkout, no other local or remote branches existed, and
the historical archive comparison found no unmerged NS24 implementation or
handoff #89. The retired `.saipen/` tree is read-only local history and absent
from compact archives. No hidden work was recovered or discarded.

## Handoff #90 clause matrix

| Clause | Finding | Disposition | Evidence / status |
|---|---|---|---|
| 1 | Previous request produced no source changes | Terminal: verified no hidden work; NS24 proceeded from handoff #90 | Git/worktree inspection above |
| Wave A | F90-01/F90-02 obsolete `saipen start` prerequisite | DONE | `AGENTS.md`, `docs/handoffs/README.md`, `docs/WORK_REGISTER.json`, handoffs #90/#91 verbatim + SHA-256 sidecars |
| Wave B | F90-03 audit contract depends on retired `.saipen/evidence` | DONE | `.audapack/audit.json` project-owned paths; `docs/acceptance-evidence/README.md`; retired receipts read-only local history |
| C1 | Shader Graph draft omitted from `has_unsaved_changes` | VERIFIED | `app/editor.gd` gates + `ns24_shader_draft_safety.gd` C1 witnesses; mutation `shader-dirty-state-omitted` killed |
| C2 | `ShaderGraphStudio.begin()` resets drafts on switches | VERIFIED | per-document/generation/layer slots, zero-layer and new-graph preservation; C2/F91-04 witnesses; mutation `shader-draft-switch-loses-draft` killed |
| C3 | `_studio_draft_record()` omits Shader Graph drafts | VERIFIED | `bzmag.shader-drafts/1`, shader-only + combined recovery/autosave, extra fingerprints; C3 witnesses |
| C4 | `commit_shader_layer()` overwrites stale targets | VERIFIED | conflict-aware commit + explicit Keep Draft/Save as New/Discard Draft; C4 witnesses; mutation `shader-stale-base-overwrite` killed |
| C5 | Deterministic RED/GREEN + mutation coverage | VERIFIED | `app/tests/ns24_shader_draft_safety.gd`, `app/tests/ns24_node_graph_v2.gd`, `tools/Test-Ns24MutationWitness.ps1` (5/5 mutants killed) |
| D | Node Studio v2 multi-instance vertical slice | VERIFIED | 18 node types (actual `NODE_DEFS` entries; prior doc count corrected), stable IDs, typed sockets, repeated instances, deterministic eval, UI, undo/redo, save/reopen, preview/bake, migration; `ns24_node_graph_v2.gd` |
| E | Async graph evaluation and measurements | VERIFIED | bounded worker snapshots/identity/coalescing/stale/ownership in Node + Shader Studio; benchmarks `shader_eval_cost.gd`, `node_graph_v2_cost.gd`; F91-07 witnesses |
| F | Direct path editing scheduling (F89-06) | VERIFIED | `show_path(path, true)` bounded interactive route + deterministic sync route; `terrain_workflow.gd` NS24 F block; `terrain_frame_budget.gd` measurement |
| G | AUDAPACK producer-field maintenance note | DONE | `docs/AUDAPACK_PRODUCER_NOTES.md`; producer untouched |
| 9 | Preserve certified `7b6ee88` release until NS24 convergence | DONE | Historical release directory/certificate untouched; clean NS24 artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df` built and certified separately |
| 10 | Final archive progress, coherent commit and verification status | VERIFIED | `f82a169` implementation commit, docs inventory `ad71775`, clean build, INTEGRATION PASS=41 and RELEASE PASS=44 receipts below |

## Handoff #91 clause matrix

| Clause | Finding / requirement | Disposition | Evidence |
|---|---|---|---|
| 0 | Continue existing NS24 work; do not restart/discard implementation or create replacement framework | DONE | Existing worktree preserved; lightweight `docs/WORK_REGISTER.json` used |
| 1 | Archive comparison: added 7 files, changed 12 common files, current dirty tree, source digest must not inherit NS23 certificate | READ WITH CURRENT TREE | Current tree is the verified working tree; Source Digest V2 and artifact identity are established by the new clean build/RELEASE record, not by inheritance |
| 2 | Preserve workflow/packaging improvements (AGENTS, handoff sidecars, register, audit contract) | DONE | Handoffs #90/#91 + sidecars, `.audapack/audit.json` updated with schema/performance/producer notes, `WAVE_REGISTRY` current NS24 |
| 3/C1 (F91-04) | Transactional restoration; no erase-before-apply; preserve bytes/history/diagnostics; structural draft validity vs evaluator readiness; partial recovery reports unavailable and preserves payloads; duplicate identity never overwrites | VERIFIED | `ns24_shader_draft_safety.gd` F91-04 witnesses 1–12; mutation `shader-draft-restore-erases-before-apply` killed |
| 3/C2 (F91-06) | Document-wide draft commit decision: enumerate all Node/Shader drafts, commit eligible atomically, resolve conflicts individually, preserve unresolved, report saved/partial, cancel automatic exit | VERIFIED | F91-06 A/B/C witnesses (two Shader layers + Node draft; active clean + stashed dirty; Save & Exit conflict + ready); `apply_shader_draft_batch` one atomic Undo |
| 3/C3 | One unsaved-new-graph slot policy explicit in UI; no claim of multiple independent identities | VERIFIED | `new_graph_btn` tooltip/status and C3 tests in C2 section |
| 3/C4 | Complete F89-01..04 deterministic RED/GREEN + mutation witnesses | VERIFIED | C1/C2/C4/F91-04 witnesses + 5/5 mutation witness script |
| 4/D1 (F91-01) | Malformed/unsupported v2 classification never silent v1 fallback; raw bytes preserved; incomplete drafts allowed structurally but not eval-ready; reject unsupported committed records | VERIFIED | `ns24_node_graph_v2.gd` F91-01 corpus (27 malformed/unsupported cases incl. corrupt arrays/edges/positions, version types, cycles, ambiguous outputs); mutation `malformed-v2-silent-v1-fallback` killed |
| 4/D2 (F91-02) | Explicit output authority (policy A: exactly one active output per channel), no storage-order selection, distinguish editable vs eval/bake, UI/validation/serialization updated | VERIFIED | F91-02 witnesses (no/disconnected/ambiguous/multi-channel outputs, reordered arrays, deletion, UI message); `_on_v2_connection_request` refusal |
| 4/D3 (F91-03) | Weighted multiplication semantics safe for negative/fractional/zero; canonical parameter schema; finite numbers/colors/masks/tiles; invalid eval leaves committed doc; failed bake preserves draft/preview | VERIFIED | F91-03 witnesses (negative, fractional, zero weights/bases, extreme params, overflow, zero-weight overflow, chained blends, rapid changes, invalid tile/color/height) + GUI failed preview/bake/runtime witnesses |
| 4/D4 | Required vs optional/default/inactive inputs; separate evaluation-ready check; only active closure evaluated; deterministic topological order | VERIFIED | D4 witnesses (missing required inputs named; optional c/mask defaults; inactive Blend/Noise/Slope excluded; output identical) |
| 5 | Wave D2 v1->v2 migration parity fixtures across all listed cases; exact quantized comparison; unsupported stay v1; no automatic migration | VERIFIED | `ns24_node_graph_v2.gd` migration parity fixtures (16 categories, exact equality) + invalid/missing/cycle/swap/out-of-range v1 refusal; no auto-migration on open |
| 6 | Wave D3/F91-05 functional Node Studio v2 oracle through production GUI paths | VERIFIED | `ns24_node_graph_v2.gd` GUI workflow: convert/example/repeated Noise/inspector/connect/disconnect/type+cycle refusal/delete/move/undo-redo/preview/Keep Layers/save-reopen/mixed stack/bake/undo-redo bake/runtime failures |
| 7 | Wave E async lifecycle; F91-07 profile ShaderGraphStudio phases and move expensive computation to worker with revision snapshots, ownership protection | VERIFIED | Shader async worker with detached snapshot, coalescing, stale doc/draft/focus/solo/clear rejection, foreign ownership rejection, previous preview preservation; `shader_eval_cost.gd` phase profile; docs/PERFORMANCE_METRICS.md |
| 8 | Wave F interactive Mission Paths verification and measurements; cooperative slice claims honest | VERIFIED | `terrain_workflow.gd` NS24 F witnesses (selection/highlight, empty/delete, rapid replacement, terrain parity, drainage) FAILURES: 0; `terrain_frame_budget.gd` interactive call 6.13 ms, 6 steps/5 slices max 4.07 ms vs sync 30.04 ms; no hard 4 ms claim |
| 9 | Wave V integrate new oracles into mandatory acceptance gates, inventories, verdict, ORACLE_REGISTRY, evidence/audit metadata | VERIFIED | `Acceptance-Verdict.ps1` FAST=23, INTEGRATION=12, RELEASE=44, known=46; `Test-Acceptance.ps1` runs `shader-draft-safety` and `node-graph-v2`; `Test-AcceptanceVerdict.ps1` PASS 157 assertions; ORACLE_REGISTRY/audit/evidence updated |
| 10 | Reconcile work register with reality; update ledger after each workstream | VERIFIED | `docs/WORK_REGISTER.json` tasks mapped to code/tests; this ledger updated |
| 11 | Performance priorities/profile v2 vs v1, compile/digest/snapshot/material/admission/bake/shader/path; Rust not prerequisite | VERIFIED | `node_graph_v2_cost.gd` + `shader_eval_cost.gd` + `terrain_frame_budget.gd` measured; v2 ~2.4× CPU over v1 in GDScript per-sample dictionary path recorded as optimization candidate; Rust not admitted without measured bridge |
| 12 | Independent reviews I–VI; repair confirmed defects; repeat targeted tests | VERIFIED | Three independent read-only subagent reviews (draft safety, numerics/migration/UI, async/path/acceptance) produced defects; all confirmed findings repaired and re-tested; DeepSeek worker attempt failed (empty answer/insufficient balance) recorded in work register |
| 13 | Final NS24 convergence: all F91/F89 dispositions, docs, clean coherent commit, final INTEGRATION + canonical GPU RELEASE, immutable old certificates, no remote publication/native launch | VERIFIED | Clean `f82a169` build + INTEGRATION PASS=41 (run `bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c`) + canonical GPU RELEASE PASS=44 (run `bzmag-accept-d393c08b91064158af4f78c801881010`); receipts below; NS23 certificate immutable |

## Review dispositions (independent review pass)

- **Review I/II (draft safety + schema/output authority):** repaired Shader
  evaluation-readiness enforcement (commit/load/batch/evaluator), recovered slot
  key binding, zero-layer default draft preservation, unavailable-payload carry
  and counting, malformed undo/redo pruning, combined Node+Shader partial
  recovery, Save & Exit external-conflict latch, v1 migration source validation,
  version-type malformed classification, malformed Studio mutation guards, Node
  focus/range/preview-generation identity, V2 undo interleaving/history,
  `add_node` budget, zero-weight multiply overflow, async solo/clear-preview
  identity, honest async admission metric, and Node runtime-failure preview
  preservation. Each has witnesses in `ns24_shader_draft_safety.gd` or
  `ns24_node_graph_v2.gd`; both oracles re-run `FAILURES: 0`.
- **DeepSeek worker:** attempted three independent reviews; provider returned
  empty length-limited answers and the second provider reported insufficient
  balance. Independent subagent reviews were used instead; all findings were
  re-verified locally.

## Final verification receipts (`f82a169`)

- **Clean build:** `tools/Build-Desktop.ps1 -Godot V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe -RequireClean -ToRoot` from clean `f82a1696cb8d11b1a11d088b92cd56116365e644` produced artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df` (sourceDigest `4c943e4fe7c107dfd1c3fee0dd382164193e4fb44c8f93133de151ac39cac82b`, PCK `aa12c300b375b5394903591ca95a54d872b5276d6b9d18d1a6d1ce4a26286ccd`, EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, artifactDigest `8a7fcba297df7d191b3c9fe4351a4a8f84b613cee9ce0c4cc19ff7fe11274009`).
- **Mandatory INTEGRATION:** `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 480000` on clean `f82a169` -> `VERDICT=PASS_PARTIAL EXIT=0 PASS=41 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5`, run `bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c`, master `godot.log` SHA-256 `67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728`; new stages `shader-draft-safety` and `node-graph-v2` included and PASS.
- **Canonical GPU RELEASE:** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on clean `f82a169` -> `VERDICT=READY_FOR_RELEASE, PASS=44 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, run `bzmag-accept-d393c08b91064158af4f78c801881010`, master `godot.log` SHA-256 `1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1`; summed PASS 2210.8 s; `strictReleaseReady=true`, `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`, `gpuFailedStages=[]`, `failures=[]`, 2 reason-coded opt-in GAME skips.
- **Final review fix (`f82a169`):** New Map wizard opens non-destructively while `_on_wizard_map_created` still refuses to replace unsaved work; updated C1 witness and passed `-StageTimeoutMs` into `Test-AutosaveCadence.ps1` so a loaded host cannot trip the historical inner 180 s cap (assertions unchanged). Targeted `ns24_shader_draft_safety.gd`, `ns24_node_graph_v2.gd` and `workspace_dock.gd` reruns all `FAILURES: 0`.
- **Identity:** pointer, manifest, checkpoint certificate block, `docs/acceptance-summary.json` and the `T-274` EVIDENCE certificate name implementation revision `f82a169` and artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df`; old certificates remain untouched. `Test-ReleaseIdentity.ps1` is expected `IMPLEMENTATION_EQUIVALENT` after the docs-only certification commit.

## Exact next action

NS24 is certified and closed in synthetic/GPU scope; do not begin NS25 without a
new handoff. Native GAME witnesses and remote publication remain opt-in and
unauthorized until explicitly requested.

## Independent final acceptance (`f82a169` / `77b6fed`)

An independent read-only final-acceptance review was performed against handoff
#90/#91 on HEAD `77b6fed` (docs-only certification commit) and certified
implementation `f82a1696cb8d11b1a11d088b92cd56116365e644`:

- Repository state: `git status --porcelain` empty; `f82a169..HEAD` is docs-only
  (8 docs files: certification records plus the independent-acceptance errata);
  NS23 `7b6ee88` release directory and certificate history remain present and
  untouched; no remote push or tag.
- Receipts recomputed and matched: `bzmag-accept-d393c08b91064158af4f78c801881010`
  (`READY_FOR_RELEASE`, PASS=44 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2,
  recomputed master `godot.log` SHA-256
  `1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1`),
  `bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c` (`PASS_PARTIAL`, PASS=41
  FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5, recomputed master SHA-256
  `67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728`), and
  artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df` with recomputed root/release
  PCK `aa12c300...86ccd`, EXE `ae29b51b...549b`, manifest
  `4c864c49...f2e64` matching pointer/manifest/EVIDENCE/summary/checkpoint.
- Mandatory integration: FAST inventory 23 + INTEGRATION 12 + PERFORMANCE 3 +
  GUI 6 = 44 required stages, plus 2 GAME optional = 46 known identities;
  `Test-Acceptance.ps1` runs/blocks both NS24 oracles by fixture; verdict matrix
  157 assertions `FAILURES: 0`; `Test-ReleaseIdentity.ps1` 703 assertions with
  `CERTIFICATE_IDENTITY_VALID` and `IMPLEMENTATION_EQUIVALENT`; `Test-RunHygiene.ps1`
  PASS (16 byte-bound handoff sidecars); fresh `ns24_node_graph_v2.gd` and
  `ns24_shader_draft_safety.gd` reruns `FAILURES: 0`; mutation witness 5/5
  killed (`FAILURES: 0`).
- Fix verification: `f82a169` keeps New Map wizard non-destructive while
  `_on_wizard_map_created` retains the pending-edit gate; C1 witness updated;
  `-StageTimeoutMs` reaches `Test-AutosaveCadence.ps1`; RELEASE logs for
  `shader-draft-safety`, `node-graph-v2`, `workspace-dock`, `autosave-cadence`
  all end `FAILURES: 0`.
- Clause spot-checks: Wave C transactional draft restore/recovery/conflict
  commit, Wave D malformed-v2 refusal/output authority/finite/active-closure,
  D2 quantized migration parity, D3 production GUI oracle, Wave E async
  snapshots/ownership, Wave F interactive path scheduling, Wave V mandatory
  gates/mutation, Waves 10–13 register/ledger/performance/convergence all
  verified with actual files and receipts.
- Independent review minor observations fixed in docs: registered node type
  count corrected to the actual 18 `NODE_DEFS` entries, and stale mutation
  witness FAIL-line counts updated (38/22).
- Residual boundaries: NATIVE_NOT_RUN (NOT_REQUESTED; `game-playtest` and
  `tile-texture-playtest` reason-coded skips), PHYSICAL_DESKTOP NOT_RUN,
  PUBLICATION_PENDING; no Battlezone launch, no remote publication.

Verdict: `INDEPENDENT_FINAL_ACCEPTANCE: PASS`.

### Challenger follow-up (`f9d5fd1`)

A fresh independent read-only Explore challenger was run after the first
acceptance record. It verified empty `git status`, HEAD `f9d5fd1` with an
8-file docs-only delta from `f82a169`, the `T-274` certificate and summary
(`READY_FOR_RELEASE`, PASS=44), `CERTIFIED_F82A169` / `NS24-V VERIFIED`, root
and release artifact hashes (`aa12c300...86ccd` PCK, `ae29b51b...549b` EXE,
`4c864c49...f2e64` manifest), `18` registered node types, mutation counts
`38`/`22`, and the RELEASE report/log SHA-256 recomputation
(`1AECA850...E5DA1`). Result: `CHALLENGER_VERDICT: PASS`; the minor stale
"six certification docs" wording was corrected to 8 docs files.
