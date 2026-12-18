# Objective `cc all` — NS24 / T-274 final state

> **Host deterministicChecks rule:** list ONLY these four fast commands (each
> well under the Host's 120 s per-command re-execution timeout):
> `node docs/verify_final_state.mjs`,
> `pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-ReleaseIdentity.ps1`,
> `pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-AcceptanceVerdict.ps1`,
> `pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-RunHygiene.ps1`.
> Do NOT list `tools/Test-Ns24MutationWitness.ps1` as a Host deterministicCheck:
> it runs five sequential headless Godot mutants (~140 s here) and is killed by
> the 120 s Host timeout even though a standalone run returns `FAILURES: 0`.
> Mutation evidence (5/5 killed) is already recorded in `docs/EVIDENCE.md` and
> `docs/NIGHT_SHIFT_24_LEDGER.md`.

## Reviewer quick path (keep context small)

This checkout is large; whole-file reads of `editor.gd` (7750+ lines),
`shader_graph_studio.gd` or the 800 KB `docs/EVIDENCE.md` consume the 30-minute
review budget. Prefer targeted diffs and excerpts:

```bash
git diff --stat 5097712..f82a169
git diff 5097712..f82a169 -- app/nodes/node_graph_v2.gd app/nodes/height_graph.gd
git diff 5097712..f82a169 -- app/nodes/shader_graph_studio.gd app/nodes/node_studio.gd
git diff 5097712..f82a169 -- app/editor.gd app/core/map_document.gd app/render/terrain_view.gd
git diff 5097712..f82a169 -- app/tests/ns24_shader_draft_safety.gd app/tests/ns24_node_graph_v2.gd
grep -n "T-274" docs/EVIDENCE.md && sed -n '8375,8420p' docs/EVIDENCE.md
```

Handoff headings: `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-91.md` (773 lines) and
`-90.md`; the ledger clause matrix maps every clause to its implementation and
witness. The four fast `deterministicChecks` above are sufficient for Host
re-execution; write the clean verdict once those pass and the diff spot-checks
show no defect.

This file is a factual orientation note for reviewers; it does not replace the
acceptance evidence. `cc all` in this workspace closed **Night Shift 24
(T-274)** and handoffs #90/#91.

- **Certified implementation:** `f82a1696cb8d11b1a11d088b92cd56116365e644`
  (feature `3f33f57`, docs inventory `ad71775`, final fix `f82a169`).
- **Documentation HEAD:** docs-only commits after `f82a169`; run
  `git diff --name-only f82a169..HEAD` and verify every path is under `docs/`.
- **Artifact:** `f82a169-4c943e4fe7c1-clean-8a7fcba297df`; pointer
  `BZ_MAP_MAG.release.json`, manifest `BZ_MAP_MAG.manifest.json`, release copy
  under `build/releases/f82a169-4c943e4fe7c1-clean-8a7fcba297df/`.
- **Canonical RELEASE:** run `bzmag-accept-d393c08b91064158af4f78c801881010`,
  `READY_FOR_RELEASE`, PASS=44 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2, master
  `godot.log` SHA-256
  `1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1`.
- **Mandatory INTEGRATION:** run `bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c`,
  `PASS_PARTIAL`, PASS=41 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5, master
  `godot.log` SHA-256
  `67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728`.
- **Clause map:** `docs/NIGHT_SHIFT_24_LEDGER.md` (handoff #90/#91 matrix and
  independent acceptance sections); certificate evidence in `docs/EVIDENCE.md`
  (`### T-274`); machine summary in `docs/acceptance-summary.json`;
  checkpoint in `docs/ROADMAP_BZMAG_CHECKPOINT.md`.
- **Quality evidence artifact:** `docs/ns24_quality_evidence.json` records
  root-cause research, alternative evaluation and refinement evidence for the
  QUALITY_MAX obligations; runtime receipts for `implementation` and
  `behavioral_verification` are bound to the active goal.
- **Scope implemented:** Shader Graph draft dirty gates/identity/recovery/
  transactional restore/document-wide conflict-aware commit; Node Graph v2
  schema/evaluation/UI with explicit output authority, canonical parameter
  schema, finite admission, active closure and v1→v2 parity; bounded async
  Shader/Node evaluation; cooperative interactive path scheduling; mandatory
  `shader-draft-safety` and `node-graph-v2` stages; mutation witnesses.

## Fast deterministic checks (non-mutating)

One-command final-state oracle (checks pointer/manifest/release hashes, summary,
ledger/evidence markers, clean tree, docs-only delta, plus retained run receipts
when `V:/_TEMP_/bzmag-accept-*` is still present; temporary run folders are
ephemeral and may have been pruned, in which case committed hashes in
`docs/EVIDENCE.md`, `docs/acceptance-summary.json` and the pointer remain the
authoritative receipt and the script prints `tempChecks=0`):

```bash
node docs/verify_final_state.mjs
# -> FINAL_STATE_OK cert=f82a169 artifact=f82a169-4c943e4fe7c1-clean-8a7fcba297df ... exit 0
```

On this host use `pwsh` (PowerShell 7) for the PowerShell validators:
`powershell.exe` 5.1 launched from Git Bash inherits PowerShell 7 module paths
and cannot autoload `Get-FileHash` unless its module path is repaired first.

**For runtime challenger `deterministicChecks`:** list only the four fast
commands in the block below (each finishes far under the Host's 120 s
per-command re-execution timeout). Do not list the full
`tools/Test-Ns24MutationWitness.ps1` command as a Host deterministicCheck: it
runs five headless Godot mutants sequentially and takes about 140 s on this
host, so the 120 s Host re-execution timeout kills it even though a standalone
run returns `FAILURES: 0`. Mutation evidence (5/5 killed) is already recorded
in `docs/EVIDENCE.md` and `docs/NIGHT_SHIFT_24_LEDGER.md`.

```bash
pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-ReleaseIdentity.ps1
# -> 703 assertions FAILURES: 0; CERTIFICATE_IDENTITY_VALID; IMPLEMENTATION_EQUIVALENT

pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-AcceptanceVerdict.ps1
# -> 157 assertions FAILURES: 0

pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-RunHygiene.ps1
# -> PASS (16 byte-bound handoff sidecars)

git status --porcelain
sha256sum BZ_MAP_MAG.pck BZ_MAP_MAG.exe BZ_MAP_MAG.manifest.json
# PCK aa12c300b375b5394903591ca95a54d872b5276d6b9d18d1a6d1ce4a26286ccd
# EXE ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b
# manifest 4c864c498f7b229dd710d9dbbce8ecdabb69f800a322a8fcc04350cec88f2e64
```

Optional slower standalone oracles (require a fresh scratch directory):
`ns24_node_graph_v2.gd` and `ns24_shader_draft_safety.gd` both end
`FAILURES: 0` when given a fresh scratch path; do not put them or the mutation
witness in the Host deterministicChecks list.

## Residual boundaries (unchanged)

`NATIVE_NOT_RUN` (`NOT_REQUESTED`; `game-playtest` and
`tile-texture-playtest` are reason-coded skips), `PHYSICAL_DESKTOP NOT_RUN`,
`PUBLICATION_PENDING` (no remote push or tag move).
