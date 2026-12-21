# Current certification evidence (2026-12-21, T-276)

Pre-certification evidence for the current artifact (`43fde5f-0a5803847490-clean-9618201ddc51`,
source `43fde5fbb7e4637e6f2bff830f9ba8b95c379864`). Nothing in this folder is a
certificate: the last certified artifact remains `9bf6794-a86032f8bf5c-clean-8b7f31920181`
until the final canonical RELEASE pass is recorded in `docs/EVIDENCE.md`,
`docs/acceptance-summary.json` and `docs/ROADMAP_BZMAG_CHECKPOINT.md`.

## Files

- `release-attempt-1-oom.out` — first RELEASE attempt (`bzmag-accept-445927...`):
  `draft-safety` memory errors and `semantic-merge` 600 s timeout. Superseded,
  never a product verdict.
- `release-attempt-2-notready.out` / `.json` / `release-attempt-2-master-godot.log`
  — second RELEASE attempt (`bzmag-accept-83f831b914654abd918cb18a7bdf8e5c`):
  `VERDICT=NOT_READY PASS=50 FAIL=2 SKIPPED=0` (all 49 synthetic stages and
  `game-playtest` PASS; two GAME stages failed while the operator desktop was
  actively in use).
- `tile-texture-playtest-stage.log`, `tile-texture-proof.json`,
  `tile-witness-trace.log` — the tile witness failed capture only because
  foreground focus was repeatedly taken by other windows (`focus=False`).
- `ns25-native-game-stage.log`, `ns25-native-game-results.json` — the native
  stage inside attempt 2: Stock and VRV PASS, VSR validation READY, then a
  `battlezone2` session was present and `Start-Playtest` refused.
- `native-portability-standalone.log` / `.json` — standalone
  `tools/Test-Ns25NativeGame.ps1` PASS at `43fde5f`: the same 7-file exported
  package, relocated to an independent temp directory, launched in Stock, VRV,
  VSR and `custom:ws-2319244444`; original package and project hashes unchanged.
- `ns25-architecture.log`, `ns25-export.log`, `ns25-edit-cost.log` — focused
  regression and GPU edit-cost stage logs from the same source revision.
- `terrain-dirty-cost.log`, `terrain-frame-budget.log` — dirty-region and frame
  budget measurements.
- `shader-p95-before.log`, `shader-p95-after.log` — 9-sample median/p95 preview
  admission comparison for `3f76981`.

Final canonical RELEASE logs for the rebuilt current artifact are added here
after that run passes; the certificates and summaries are updated only from
that exact artifact's report.
