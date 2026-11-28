# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-11-28 (T-80 release verified with a real BZCC GAME stage; T-81/T-82 Night Shift 3/4 reliability convergence in progress on the live tree).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV: `docs/ROADMAP_BZMAG_METRICS.csv`.

## Live state

- Branch `main`. Latest **release-verified** product tree is T-80 (`42dc294` content; see the T-80 section of `docs/EVIDENCE.md`). Work after it is T-81 (`SRC-035`) and T-82 (`SRC-036`, Night Shift 4), which continue the same mission rather than a new feature goal.
- History, newest first:
  - `42dc294` — T-80 close: static Wire exact pitch at every LOD, floating dock persistence, tile thumbnail cache, unsaved-changes terminal branches, real indexed tile resolution.
  - `0a25386` + `e6d5838..93a8de7` — T-80 source fixes and oracles (wire, dock, thumb cache, close guard).
  - `1f78b0c` — T-79 test-isolation fix (`settings_path` assigned before `add_child(editor)`).
  - `de2eb1a` — T-79 capability matrix + 53-row RTX 3060 metrics CSV.
  - `f11648e` — T-79 P0/P1 forensic fixes (Shader Preview baseline, stale-bake refusal, RGB blending, ownership-verified cleanup, hover-LOD stall fix).
  - `7f6673e` — T-78 single reusable `BZMAG_Playtest` profile.
  - `95bd47e`..`79b5c14` — T-77 Waves A–I.
- T-81/T-82 live work (uncommitted at the time of writing or landing in follow-up commits): focus-loss gesture cancellation for every paint domain, non-destructive Open/Cancel with preserved recovery payloads, per-ODF asset truth (decode vs readable vs unsupported vs corrupt, required vs optional resources, inheritance depth/cycle semantics, packed-corruption handling), progressive static Wire fallback visibility, magnetic dock matrix stage, water layer identity, lost-release drag cancellation.
- Protected assets untouched: `.recovery/`, `.saipen/` (mutated only via `saipen` CLI), `build/object-preview/`, `build/terrain_oracle.exe`, `map_references/`, installed BZ2R game, VRV checkout.

## Verification snapshot

- **T-80 release (latest complete):** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000` on clean `42dc294` → run `V:/_TEMP_/bzmag-accept-f3e17f954ba14fc29c299aaedea6f472`, **`VERDICT=READY_FOR_RELEASE PASS=19 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`**, master `godot.log` SHA-256 `dc750cc921d8bf28…`.
  - Real BZCC 2.0.185 `game-playtest` PASS: `Battlezone 2026-11-27 03.16.40.9046.log` SHA-256 `b9ae58245916d24a99f8eb1983a03ea8afab1628c25c1c14f8bc1d16cc3ac343`, `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`, `System shutdown normally`, `colorLayerRgb=FF8080` at sample `102600`.
  - Packaged identity for that app source: `sourceDigest c2eac23573c3973e7039e778b4f1bbe3d3a386cf86ee417c5411de0ec0ff6116`, `pckSha256 34fb9d4220f2f870d3c65890ff26261de6605c35b7d279b466008611b01c0592`, `exeSha256 ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b` (`42dc294` changed only tools/docs, so the packaged app bytes are unchanged).
- **T-81 P0 oracles:** focus-loss cancellation RED 21 → GREEN 0 (`t81_focus_loss.gd`), non-destructive Open/Cancel RED 33 → GREEN 0 (`t81_open_cancel.gd`), same oracle hashes on the pre-fix and fixed subject. FAST acceptance 10/10 PASS (master `godot.log` SHA-256 `5c6159b69c752ec494c5599f181e115d7046d643c27e9acb6d9d036a9ae7c47f`); INTEGRATION 18 PASS / 1 FAIL where the single FAIL is the intended stale-packaged-PCK `build-integrity` refusal (master SHA-256 `CDF1A653E1F5F98D20DEC426A4734529478D708656408CFFC755E91DA4BB0AEE`).
- **T-82 asset truth:** `t81_asset_truth.gd` covers missing/corrupt/unreadable/unsupported meshes and textures, unreadable material, missing required vs optional textures and sounds, missing parent, engine-native terminal classLabels, parent cycles, depth exhaustion, corrupt packed entries, and ObjectBrowser READY/placement admission. Engine-native labels are derived, not guessed: 3600 Stock+VRV ODFs, 412 classLabels, 72 with no parent ODF, 68 present as NUL-terminated strings in `battlezone2.exe`, only 8/340 ODF-backed labels matching (2.4%); the 4 remainder stay genuine missing parents. RED 2 → GREEN 0 on the shipped-class fixtures (`V:/_TEMP_/t82-native-red/godot.log` SHA-256 `8cf26be45d98d0212e1682349ecb02c99bbdfa3818b79613bb77f9d7c77e8528`, green SHA-256 `d3ed6fd404c1f4c00075a9f8a91a1ceed420c5d89479e9488686a82e2a0c9a4d`).
- **Exact-source RELEASE + GAME for T-81/T-82: not yet claimed.** A clean-tree build and a full `RELEASE -WithGpu -IncludeGame` run on the final T-82 tree are still required; the GAME stage additionally requires that no operator-owned `battlezone2.exe` session is running (never launch over it).
- **Publication state:** local work only; remote publication `pending` (awaiting explicit publish authorization). Local DONE never implies publication.

## Honest open gaps

- **Conformance red that needs the operator (not fixable by an agent):** `saipen validate` reports one blocking finding,
  `log_provenance_marker` on `E-134` (`.saipen/logs/LOG-001.md:135`), a real 2026-11-21 SAIOPS transition whose `[op: ...]`
  id was lost to log rotation. The project already adjudicated it (T-15/T-33/T-50/T-68/T-69, `finding_invalidated`); the
  only two repair routes are accepted-debt registration, which requires an operator-carrier `SRC-###` Decision B source the
  session cannot produce, or rewriting sealed history, which would fabricate provenance. `saipen recover` is CLEAN and the
  validator advertises no executable remediation (`ENGINEERING_REQUIRED`), so a green conformance/SHIP waits on that decision.
- **Runtime home migration:** the project's pinned protocol home `C:/ProgramData/SAI/SAIPEN/runtime/a286cbbd13d81f8b`
  vanished mid-session (a maintenance rotation). It was rebound with `rebind-home` to the surviving install
  `C:/ProgramData/SAI/SAIPEN/runtime/131fcab900131295` (HOME_REBOUND, identical install fingerprint e9fae48f…), and the
  route is healthy again.
- 2D Top View still repaints its whole image synchronously when a view mode changes (864 ms measured on the Brave 2048² fixture inside `editor.show_graph_preview`); tracked as T-83, not counted as green.
- In-game TileTexture pixel proof for an authored tile region (the T-80 GAME fixture proves Color Layer RGB, not TileTexture).
- Packaged EXE shell icon is proven through the shell API (`tools/Verify-ShellIcon.ps1`, 0 differing pixels at 32×32 and 16×16 for the root and release copies); a cleared-cache Explorer/Alt+Tab screenshot is still not captured.
- Mouse-driven docking matrix on a real desktop (DPI/monitor changes, OS close button, disconnected-monitor geometry) beyond headless `t82_dock_matrix`.
- Cold/warm progressive Wire is now measured on the RTX 3060 at 512²/1024²/2048² (`app/tests/t82_wire_bench.gd`, `docs/EVIDENCE.md` T-82 section): request `0.14/0.51/2.88 ms`, first visible `8.1/14.2/16.6 ms`, cold p95 `8.05/9.75/11.48 ms`, steady wire-on p95 `2.61/2.55/9.12 ms`, all proposed targets HIT. A single 1118 ms first-activation outlier seen once did not reproduce and is recorded as an unexplained host outlier, not a wire cost.
- **T-82 is DONE locally (publication pending) and SRC-036 is closed with 55/55 clauses `VERIFIED`.** The final exact-source `RELEASE -WithGpu -IncludeGame -RequireGame` run on clean `d7c94f2` (package `d7c94f2-2b981653757d-clean`) returned **`VERDICT=READY_FOR_RELEASE` with 27/27 PASS** — including `build-integrity`, real `game-playtest` (`FF8080` at sample `102600`) and the first real `tile-texture-playtest` PASS (identical-build noise 0.05 % against a painted change of 46.74 %). The stricter four-run witness also passes (control 0.42 %, painted 0.02 %, signal 47.10 %). Remote publication is still `pending`.
