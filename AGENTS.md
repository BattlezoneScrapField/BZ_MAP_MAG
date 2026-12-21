# Agent notes (BZ_MAP_MAG)

## MANDATORY DISK HYGIENE — operator order (2026-12-10)

Operator does not archive agent leftovers. This project measured **12.64 GB** on
`V:` today, almost all in `build/` (**12.36 GB**).

- `build/asset-test-*` — dozens of per-asset smoke/acceptance sandboxes. Delete
  every `asset-test-*` directory; they are spent test runs, not deliverables.
- Keep at most the one current release build; delete stale copies.
- Trim generated `.saipen/` evidence only when the ticket closes; the retired
  `.saipen/` tree in this checkout is read-only history, not an active store.
  Never edit it or make new delivery depend on it.

Delete only generated build/test output. Never delete `src/`, `app/`, `docs/`,
assets, git-tracked files or user inputs. Re-measure after cleanup and report
freed space.

Vibe loads this file automatically at every session start in this project, and other
agent CLIs discover `AGENTS.md` the same way. It records the working rules that are
expensive to re-derive between sessions. Keep it short and factual.

## Handoff intake — full source, not a summary (lightweight ZAICODE workflow)

A handoff is the operator contract for the whole wave. Never start one with a
one-line task string: SRC-044 and SRC-045 became 245-byte and 374-byte
projections of real handoffs, losing the clause matrix.

1. Copy the handoff verbatim to `docs/handoffs/<name>.md`; record its exact
   SHA-256 in `<name>.md.sha256` (`<hash>  <filename>`).
2. Work directly in the current ZAICODE session. Track the task, status,
   implementation changes, verification, remaining work and exact next action
   in `docs/WORK_REGISTER.json` and the current wave ledger under `docs/`.
   No SAIPEN start, broker, carrier or external task registration is required;
   the retired 8.x `saipen start` command must not be used.
3. Map every actionable clause to a durable ticket or a terminal disposition in
   the ledger. Unfinished obligations stay as tickets; a generic VERIFIED
   status never replaces the full-source semantics. Preserve historical records
   and old handoffs as they are; do not rewrite them to pretend the old
   workflow never existed.
4. Use actual source changes, focused tests and user-visible behavior as the
   measure of progress. Use the free DeepSeek worker for independent drafts or
   review when useful, but verify every claim locally.
5. `tools/Test-RunHygiene.ps1` re-hashes every `docs/handoffs/SAIHANDOFF-*.md`
   against its sidecar in the FAST `run-hygiene` stage, so drift fails
   acceptance. `docs/WAVE_REGISTRY.json` names the current wave and its ledger;
   keep the registry, ledger and `.audapack/audit.json` contract in agreement.

## Workspace hygiene — every session

Generated playtest/export/QA folders pile up into gigabytes of useless by-products.
Clean them as part of finishing any session, and opportunistically during long ones:

1. Prune `build/`:
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-Build.ps1 -Apply`
   Uniform keep contract, no hidden per-group exceptions: `-Keep 0` removes **every**
   generated run folder (`BZMAG-*`, `test-*`, `desktop-*`, `asset-test-*`,
   `path-profiles-*`, `flat-*`, `ui-bridge-*`, `bzn-185-*`, `bzn-probe-*`, `sdk-*`,
   `obj-playtest*`, `t71-focused-*`, `duel_map_*_autosave_*-stock*`, plus the fixed
   `T-60-probe` / `bzn-probe-obj` probe folders);
   `-Keep N` (0–5) keeps the newest N of each group and removes older ones. Without
   `-Apply` it is a dry run. The tool skips in-use runtimes and unlinks junctions
   before recursing. It never touches `build/object-preview/` or
   `build/terrain_oracle.exe` (compiled local tools). A repeated run is a no-op.
   Release snapshots under `build/releases/` are pruned by
   `tools/Clean-Releases.ps1 -Keep N` (dry run by default); it protects the newest N,
   the release named by `BZ_MAP_MAG.release.json`, and every folder cited in
   `docs/EVIDENCE.md`. The store is content-addressed: identical files are hardlinked
   to read-only blobs under `build/releases/.blobs/` by
   `tools/Optimize-ReleaseStore.ps1` (dry run by default, `-Apply` to dedupe). Never
   edit a release file in place; use the inventory tool
   (`tools/Get-ArtifactInventory.ps1`), which reports logical/unique/duplicate bytes
   and each folder's current/evidence/active/reconstructable status. A `-dirty`
   snapshot is a one-shot uncommitted build and is not reproducible, so it is cited
   before it is ever pruned. `tools/Test-BuildPublication.ps1` is the publication
   oracle (immutable identity, publication graph, interrupted-publication recovery);
   `tools/Test-ReleaseStore.ps1` is the storage oracle (dedupe, corrupt blob,
   junction, active executable, cleanup).
   Never leave scratch scripts, one-off logs or ad-hoc fixtures as loose files in
   `build/` or the repo root: put them inside a generated run folder or `V:/_TEMP_/`.
2. Prune suite output under `V:/_TEMP_/` with
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-TempEvidence.ps1`
   (dry run by default, `-Apply` to remove). A deletion requires a matching
   `.bzmag-run.json` and the run name plus its exact `godot.log` SHA-256 on the
   same line in `docs/EVIDENCE.md`. Keep the newest PASS and FAIL in each suite
   group plus `-Keep N` extra runs. Keep incomplete, unmarked, linked or
   live-referenced folders. Never match temp folders by broad wildcards.
3. Before finishing, stop stray processes the session started — **never by name and
   never anything outside this repository**. Use
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/Stop-OwnedProcesses.ps1`
   (dry run by default). Apply with `-Apply -RunToken <private-run-name>` for
   a specific child you started. The record must match the PID, creation time,
   executable, run token and repository path at the point of stopping. Prefer a
   normal Battlezone exit and verify `System shutdown normally` in its log.
4. Never delete: `build/object-preview/` (compiled VRV mesh adapter),
   `build/terrain_oracle.exe` (reference TER decoder), `tools/`, `map_references/`,
   the installed game, or the VRV checkout. A `desktop-<hash>` export is reproducible
   via `Build-Desktop.ps1` and may be pruned. Suite evidence under `V:/_TEMP_/` is
   pruned only through `Clean-TempEvidence.ps1`, and only after its content is
   recorded in `docs/EVIDENCE.md`.
5. Playtest profile isolation: `Start-Playtest.ps1` always reuses the single constant
   `My Games\Battlezone Combat Commander\BZMAG_Playtest` profile (never per-run
   `BZMAG-<32hex>` folders), and automatically cleans finished `build/BZMAG-*` /
   `%TEMP%/bzm/BZMAG-*` runs. To remove legacy `BZMAG-<32hex>` profile folders from
   older builds safely, run:
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-PlaytestProfiles.ps1 -Apply`
   (dry run by default; never touches `BZMAG_Playtest`, `VRV`, `pilots`, `saved`, or logs).

## Commands and fixed paths

- Godot executable: `V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe`
- Real BZCC is opt-in. `tools/Test-Acceptance.ps1 -Level RELEASE` runs only
  synthetic/GPU/build gates and skips `game-playtest` and `tile-texture-playtest`
  with reasons. Do not add `-IncludeGame`, `-RequireGame` or `-Level GAME` to a
  routine suite; launch the game only for an explicitly requested native witness.
- Test suite (~3–6 min, success ends in three chained `FAILURES: 0` blocks:
  terrain workflow, BZN layout profiles, autosave failure injection):
  `powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Terrain.ps1 -Godot '<godot>'`
  The workflow log goes to `V:/_TEMP_/bzmag-terrain-<guid>/godot.log`, the chained
  stages to `bzmag-layout-<guid>/` and `bzmag-autosave-<guid>/`. A stuck headless run
  can be killed with `tools/Stop-OwnedProcesses.ps1 -Apply -RunToken <private-run-name>`; parse errors abort
  before any checks.
- Playtest (Steam must be running; **never pass `-KeepBznLayout`** — it is now a
  hard refusal for anything but the verified native 1192 layout; Stock 1192 maps
  launch natively with `-ModProfile stock` and **do not require `-VrvSource`**;
  only 1196 maps require `-Converter` / `-VrvSource` for `bzn_compat.py`
  conversion; every other version aborts before launching):
  - Stock 1192: `powershell -File tools/Start-Playtest.ps1 -Godot <godot> -Game <BZ2R> -ModProfile stock -Mission <bzn>`
  - 1196 VRV/VSR: `powershell -File tools/Start-Playtest.ps1 -Godot <godot> -Game <BZ2R> -VrvSource <vrv> -Mission <bzn>`
  `-ValidateOnly` emits the unified `bzmag.compatibility-result/1` contract and launch route without launching.
  Success = `[Main] Entering run code [MISSION]` + `[Mission] Entering run code [RUN]`
  and zero `SAVEGAME CORRUPT` lines in the newest log under
  `C:\Users\vac34\Documents\My Games\Battlezone Combat Commander\` (prefer normal window close `QUIT requested` + `System shutdown normally` -> non-`Crashed` `Battlezone ...log`).
- Game install: `V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R`.
- VRV reference source: `V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv`.
- Reference TER decoder: `build/terrain_oracle.exe` is generated (never committed,
  never pruned). Restore it from source with
  `powershell -File tools/Build-TerrainOracle.ps1 -VrvSource <vrv>`; a missing
  copy otherwise fails `terrain-workflow` with "Could not create child process".
- Python probes: use `py -3.11` (plain `python` heredocs can hang in this shell).

## Working rules

- Evidence first: a feature is done only with a suite check (`FAILURES: 0`), a
  byte-level comparison, or an in-game playtest log. Record each proof in
  `docs/EVIDENCE.md` as it is obtained; never promise an untested behavior.
- Unfulfilled reference features stay documented in `docs/EDITOR_PARITY.md` with the
  concrete blocker (and in `docs/ENGINE_LIMITATIONS.md`), not silently dropped.
- Commit in increments (feat and docs separately) with the Mistral Vibe trailer.
- Push policy (operator, 2026-12-21): always push committed work to both GitHub
  and GitLab (`origin` and `gitlab` remotes), fast-forward only; never force-push
  or rewrite history.
- GDScript 4.7 gotchas: typed-inference failures on untyped accessors are parse
  errors — type the variable; `FileAccess.get_file_as_text` does not exist (use
  `get_file_as_string`); SpinBox assigns snap to `step`; heights snap to
  `package.granularity` (0.1 m).
