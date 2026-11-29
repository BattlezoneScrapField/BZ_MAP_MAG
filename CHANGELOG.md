# Changelog

## Unreleased (2026-11-29)

- Canonical `RELEASE -WithGpu -IncludeGame -RequireGame` on clean `0d4275a`: `READY_FOR_RELEASE`
  with 27/27 PASS, real BZCC MISSION/RUN, normal exit, zero `SAVEGAME CORRUPT`, and both the Color
  Layer and TileTexture pixel witnesses passing.
- One machine-wide game slot now covers the acceptance runner, standalone Playtest and the
  TileTexture witness, with delegation-aware nesting, token ownership, fail-closed liveness and a
  cross-account ProgramData location; destructive cleanup refuses a foreign live owner.
- Concurrent acceptance runs refuse with a named holder instead of deleting each other's staged
  scratch; the lock reclaim path no longer deletes a live file.
- `build-manifest/4` separates source, build-environment and artifact identity, and RELEASE requires
  the exact verified PCK/EXE; the PCK's import-cache dependence is documented rather than hidden.
- Budgeted asynchronous 2D Top View repaint (T-83) and its test drain paths; asset truth, focus-loss
  gesture cancellation and non-destructive Open/Cancel oracles remain green.
- `Clean-Build.ps1` now matches every generated folder shape (`obj-playtest`, `t71-focused-*`,
  `duel_map_*_autosave_*-stock`, fixed `T-60-probe`/`bzn-probe-obj`), and loose scratch files are no
  longer kept in `build/`.

## 0.0.1

- First versioned release of the native Battlezone Combat Commander terrain editor.
- Sculpt and Color Layer authoring with sparse data, live 2D/3D composition, one-undo gestures, mask brushes, BZMAG persistence and validated native export.
- Empty-composition preview ownership fixed for Color Preview, Sculpt Opacity and Color Opacity; behavioral RED/GREEN regressions and canonical INTEGRATION evidence recorded in `docs/EVIDENCE.md`.
- Canonical acceptance: focused `draft_safety.gd` `FAILURES: 0`; `tools/Test-Acceptance.ps1 -Level INTEGRATION` `VERDICT=PASS_PARTIAL PASS=12 FAIL=0`.
