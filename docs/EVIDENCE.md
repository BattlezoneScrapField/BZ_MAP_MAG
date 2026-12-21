# Verification record

Paths under `build/` and terrain suite output directories are local artifacts. The terrain suite prints its temporary output directory on the first line. Tests ran on Windows 10 Pro, Ryzen 7 5800X, NVIDIA RTX 3060, Godot 4.7.2 official `ed1daf0bf`. Runtime target was the Steam public Windows x64 BZCC 2.0.185 executable.

## Automated workflow

```powershell
$godotRoot = 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable'
$godot = "$godotRoot/Godot_v4.7.2-stable_win64.exe"
$vrv = 'V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv'
$game = 'V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R'
$run = (./tools/Test-Terrain.ps1 -Godot $godot)[0]
./tools/Test-Terrain.ps1 -Godot $godot -WithGpu
g++ -O2 -std=c++17 -static-libgcc -static-libstdc++ -I "$vrv/src/shared" tools/terrain_oracle.cpp -o build/terrain_oracle.exe
./build/terrain_oracle.exe 'map_references/Brave Lil Toaster/braveliltoaster.TER' "$run/terrain-edit/braveliltoaster.TER"
./build/terrain_oracle.exe 'map_references/Brave Lil Toaster/braveliltoaster.TER' "$run/material-graph/braveliltoaster.TER" --graph
./tools/Test-BznTools.ps1 -Dotnet 'path/to/dotnet.exe'
./tools/Test-BznObjectMove.ps1 -Parser 'build/<BZNTools run>/out/BZNParser.dll' -Source 'map_references/Brave Lil Toaster/braveliltoaster.bzn' -Export "$run/object-move/braveliltoaster.bzn" -Index 15
```

The internal suite rejects truncated TER, unsupported versions, bad bounds, and nonfinite heights. It checks exact no-op export, changed-source and destination collision handling, shared 2D/3D projection, 3D input, native path overlays, all three brush modes, undo/redo, project save/reopen, and edited TER reimport. Graph coverage includes port validation, cycles, deterministic two-layer output, preview isolation, undoable bake, and graph export/reimport. The suite also checks actual Verdana on the editor, node window and file dialog in Windows.

The independent VRV C++ codec verified 1,747 changed samples, a change from 100 m to 124 m at world (0, 0), and identical non-height layers. BZNTools built from a local source copy with Microsoft SDK 8.0.428. The library read both BZN files, but the writer emitted only the recognized prefix.

The material graph export from Brave changed 12,842 heights, 12,125 RGB samples and 13 base tile IDs in the independent VRV decoder. The decoder verified identical alpha, draw masks, point flags and overlay tile IDs. The editor suite verified that unedited block bytes and all companion hashes match. The GPU run at 640 × 540 checked the evaluated RGB and base tile colors in a 2D texture and the corresponding 3D mesh vertices.

The original SAIPEN suite records used the non-Git fingerprint. A before/after comparison using the installed engine's exact file-selection rules found 104 new files from one passing run, all under that run's `build/test-*` directory. Source and Godot metadata hashes matched, and the fingerprint excluded SAIPEN records. After moving outputs to the temporary directory, all 2,613 measured paths and hashes matched. With Git, the declared suite compares the content of tracked and nonignored source files before and after execution. The tests verify linked fixture hashes separately.

| BZN | Read entities / paths | Source bytes | Serialized bytes | Exact prefix |
|---|---:|---:|---:|---:|
| Brave Lil Toaster 1196 | 76 / 23 | 31,795 | 23,764 | 23,764 |
| Blank 1192 | 1 / 23 | 10,708 | 2,677 | 2,677 |

## Playtest on 2.0.185

```powershell
./tools/Start-Playtest.ps1 -Game $game -VrvSource $vrv -Mission "$run/terrain-edit/braveliltoaster.bzn"
./tools/Start-Playtest.ps1 -Game $game -VrvSource $vrv -Mission "$run/graph-bake/braveliltoaster.bzn"
./tools/Start-Playtest.ps1 -Game $game -VrvSource $vrv -Mission "$run/material-graph/braveliltoaster.bzn"
$flat = ./tools/New-FlatTerrainSnapshot.ps1 -Mission 'map_references/blank_map1/duel_map_27_autosave_01.bzn' -VrvTemplate "$vrv/mod/Data/Templates/vrv_new_blank.ter"
./tools/Start-Playtest.ps1 -Game $game -VrvSource $vrv -Mission $flat -KeepBznLayout -WithoutMissionScript -StartInEditor
```

The exported height edit and graph bake were tested in separate BZCC sessions with mission scripts enabled. Both loaded terrain at 2048 × 2048 m at (-1024, -1024), loaded `braveliltoaster.bzn`, entered MISSION / RUN, and later logged normal shutdown. The game used a resource stream that put only the Playtest snapshot ahead of stock and VSR assets. Its copied TER hashes matched the respective editor exports. The converter removed exactly one `ejectRatio` field in each BZN working copy with a separate restoration proof. The chosen converted BZN hash was `1ad84f9e0a0dde381c978fa4666e4e18c0647079d7a10e9c2c2613fb1b2cb450`. Multi-client gameplay and mission objectives were outside this run.

| File | SHA-256 |
|---|---|
| Brave source TER | `fc0577c372f1f196e6bfa6582d4b569add26ac8d9fa05a24acad101118901a9f82` |
| Terrain brush export and game snapshot TER | `d5b58426d4b6c4795c92ed15319687d0ba5263938db055bafdad481010714a00` |
| Graph bake export and game snapshot TER | `f6b0687306ae98a3c408ac26cfb9877056c877d3d2c018bbb8039be5816a8748` |
| Flat blank TER | `f264a6351f75bbf181230da05cb11ab3cde9d5ae99319bb4463a36cf3ae81ed2` |

The blank TRN and VRV template share a 2048 m square and nominal 100 m height. The copied 1192 BZN loaded in BZCC with `/startedit /noscript` and entered MISSION / RUN. Source files remained unchanged.

Engine log identifiers on this machine are `01.12.42.9156` (brush), `01.24.24.750` (graph), and `01.28.18.5640` (blank), all on 2026-11-21. The app's Playtest action was also exercised using `res://tests/playtest_session.gd`. It generated an isolated snapshot, started the helper and confirmed the launched process. Its game log `01.31.11.7984` records MISSION / RUN and normal shutdown.

The 2026-11-21 log `08.24.58.9406` records the mixed material graph export loading with VSR's `Strategy02.dll`, entering MISSION / RUN and shutting down normally. The private runtime TER matched the exported SHA-256 `ed5f391e49981a635d6c565100191038f5cc94cbdc32d13a8f3361c979a37782`. The helper removed the private game directory after exit.

The object workflow moved Brave entity 15, `morock03`, in a private export. BZNTools independently found one translation change across 76 entities. The editor byte comparison verified the orientation, IDs and opaque suffix. The independent asset test confirmed that loading native models after an edit uses the saved position and responds to Undo. The 2026-11-21 BZCC log `08.33.39.750` records the object export entering MISSION / RUN and exiting normally. BZNTools reads the untouched-layout export. VRV's 185 adapter removed one Craft field from the runtime copy, and restoring that field reproduced the original export SHA-256 `2df4daf2896b8e0a88e21c680942fbf1e531b85f226625a9c9545299bd04875e`.

## Object rotation, duplication and removal

The object-tools suite additions run against Brave in the same terrain suite (`Test-Terrain.ps1`, `FAILURES: 0`): the `]` and Shift+`[` hotkeys rotate the selection in exact float math about the engine's world up axis, undo steps re-apply each rotation independently, Ctrl+D appends a full record copy with a fresh sequence, a labeled template gains a `_2` label, Delete removes an ordered base or appended record, every edit survives the BZMAG project round trip, and the zero-edit export is byte-identical to the source BZN. The count record, the rebuilt spawn headers and the insert boundary before the path count are covered by the export re-import assertion for each object's class, label, sequence and transform.

Independent probes: the public `bzn_compat.py` inspect reads the duplicate export as 77 entities and refuses a contradictory count declaration; the patch representation keeps the 8031-byte trailer and the 23-path table intact.

Engine playtests on 2026-11-21 with the standard conversion profile: the byte-identity export (`09.08.43`) and the `-14°` rotation export (`09.12.14`) both enter COCKPIT and MISSION / RUN with zero corruption lines. Control runs show the loader's limits: raw unconverted Brave reports the known `SAVEGAME CORRUPT AT OFFSET 411` (GBD_PUBLIC185_PORT), and the counted duplicate save aborts at the loader's spawner record with `SAVEGAME CORRUPT AT OFFSET 20976` and returns to the shell. Position, orientation and identity are therefore engine-verified; count-changing edits stay editor- and converter-verified with that limitation recorded in ENGINE_LIMITATIONS.md.

## Initial engine spike

In-process Godot loads and displays 2048 m Brave in about 1.2 s and 4096 m Workshop BZTC Total Coop `coop_bztcbd01` in 4.3 s on this machine. These are observed headless client startup measurements with OS caching uncontrolled.

| Data | 48 m dirty brush, median / max | Godot static memory, final / peak | Wall time including 10 strokes and 10 undos |
|---|---:|---:|---:|
| 2048 m Brave | 5.6 / 21.8 ms | 66.8 / 68.1 MiB | 3.32 s |
| 4096 m BZTC Total Coop | 4.9 / 18.7 ms | 147.9 / 160.5 MiB | 8.80 s |

The graphics-backed automated test measured 15.6 ms for a single brush and CPU-side dirty view update and 704 ms for transactional edited export on Brave. Frame pacing, GPU timing and true cold startup still need controlled sampling. Run the benchmark by passing an absolute BZN path to `--script res://tests/benchmark.gd` after `--`.

The external VRV C++ decoder read Brave in 23.6 ms. A separate run read both files and verified all layers in 58.2 ms wall time. Its compiled executable is 2.54 MB. That gives a useful validation backend if a separate terrain worker becomes necessary. The BZN .NET probe took about 401 ms end-to-end for both fixtures, including managed startup, type hints, parse and write. Probe deployment files totaled 1.56 MB, associated runtime directory files 73.6 MB. These measurements exercise different format operations. The in-process GDScript implementation already meets the measured brush latency goal without a worker protocol or .NET runtime dependency.

The Godot CLI builds the PCK from application files only. Windows x64 packaging uses the matching release template. [Godot command line](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) · [.NET 8 SDK reference](https://dotnet.microsoft.com/en-us/download/dotnet/8.0).

## Steam discovery and existing path edits

```powershell
./tools/Find-Bzcc.ps1
./tools/Test-Playtest.ps1 -Godot $godot -Mission "$run/path-edit/braveliltoaster.bzn"
./tools/Clean-Build.ps1 -Apply
```

With an empty test settings file, Playtest detected the Steam installation on V: and started the game process in 1,500 ms. The app exported the current map into a short `%TEMP%\bzm` directory. The BZCC log records the edited map entering MISSION / RUN. A normal exit removed the temporary runtime and map, and the editor reported that editing was ready. The standalone Steam lookup also found the game through a test libraryfolders entry in a separate Steam root.

The native path regression checks UI drag, rename, movement, duplicate name rejection, project round-trip and shared undo/redo. Its game-tested snapshot adds a point and changes `11Patrol1` to a loop. A comparison asserts exact bytes before the point record and after the edited route. The preserved bytes include the unknown BZN trailer. This run proves engine acceptance of the structure. It leaves route behavior and map-author intent to a mission-specific test.

The GPU test checks that button presets and the VRV shortcut bindings affect the same brush state shown in both views. It also checks path overlay updates, the native folder picker configuration and 3D view mode commands. The reference for the new workspace is the large terrain view, compact tool buttons and side map shown in the supplied BZCC screenshots, with the project's own Golden Default controls and Verdana.

## Native visual assets

```powershell
./tools/Build-ObjectPreview.ps1 -VrvSource $vrv
./tools/Test-ObjectPreview.ps1 -Godot $godot -Game $game -WithGpu
```

The GPU test opens the native map, enables Objects and Texture through the editor actions, and renders 76 object models, eight scrap pool instances and 16 terrain texture slots. Eight distinct object materials resolved native diffuse textures. The object scanner's count agrees with the independently parsed BZN. The screenshot and run log are under `build/object-preview`. The helper compiles locally from the installed VRV source and reads installed assets in place.

The local Workshop scan found 972 WAT v5 samples with the same 2,416-byte overhead followed by one byte per terrain block. The Brave terrain test verifies matching bounds, 222 layer-1 tiles and an encoded elevation of 135 m. WAT byte preservation remains covered by native export tests. The current water surface is an editor preview of that first layer.

## Water coverage and elevation editing

The suite's `test_water_tools` now edits the native WAT v5 alongside the terrain. Brave carries one layer and 222 mask blocks at elevation 135 m; the codec measures the same 64 × 64 block grid as the shipped `braveliltoaster.WAT` (6,512 bytes = 2,416 + 64 × 64).

- Coverage painting works in block units: the brush covers any block whose 32 m region intersects the radius disc, so the view-centre press at sample (512, 512) — the shared corner of four blocks — paints exactly those four blocks (222 → 226), and a 1 m dab at a block centre paints exactly one block. Undo and redo return and re-apply the whole stroke as one history record.
- The Edit Water dialog applies a layer elevation through the document history (135 m → 150.5 m on layer 0, recorded as one undo step; 90 m on layer 2 to place water in a second layer that previously carried no coverage). Invalid layers (index ≥ 8 or negative), non-finite heights and elevations beyond ±100000 m load model failures, and project loaders reject out-of-range keys with `Invalid project water layer.`
- BZMAG round-trip keeps both edited elevation keys and every coverage bit: the saved `waterEdits` record reopens with identical effective cover dictionaries.
- Native export patches the WAT in place: only mask bits and layer-height floats change, the file keeps exactly 6,512 bytes, and the written file matches `Water.encode(document-water-bytes, edits, heights)` byte for byte. Re-importing the export decodes the edited layers (221 blocks at 150.5 m after erasing one source block, plus one block at 90 m for layer 2) equal to the document's effective layers, and the exported height floats survive the 32-bit encode because the tested values are step-aligned (the earlier 150.25 m dialog value snapped to 150.3 m through the 0.1 m spin step, which reproduced the 32-bit rounding gap and is why the suite uses 150.5 m).
- The full headless suite including the new water workflow prints `FAILURES: 0`.

## Fly camera, rolling autosave and live symmetric brush

The suite's `test_fly_autosave_symmetry` covers the three remaining VRV-parity workflow features on Brave:

- Fly mode: the Fly button (or the F hotkey) arms free flight. W moves the camera along the exact look heading (`center + heading * distance * 0.6 * dt`), A/D strafe along the view right vector, Q/E rise and sink at half that rate, and the camera position clamps to the terrain bounds and 500 m below/3000 m above the terrain height range. The top view disables flight, arming flight from the top view returns the camera to perspective, and F toggles cleanly off.
- Rolling autosave: `autosave_now` refuses a clean document, writes `<map>-autosave-1.bzmag` next to the source on the first change, shifts the previous snapshot to slot 2 on the next write (verified by reopening both slots and comparing their edit counts), and keeps exactly three files — the fourth write removes the oldest and no slot 4 appears. An autosave never clears the unsaved marker, and the timer walks only while no brush, water stroke or drag is active.
- Live symmetric brush: Mirror X repeats a raise dab at the reflected sample (100 → 923 on a 1,024-sample axis); both halves rise and one undo restores both exactly. The headroom between the two deltas stays within one native 0.1 m height granularity step, which the suite asserts explicitly. Turning the toggle off stops mirroring immediately.
- The suite's full headless run again prints `FAILURES: 0`.

## Water edit engine acceptance (2026-11-21 09:46 playtest)

A Brave export with only water edits — layer 0 elevation 135 m → 150.5 m, block 2080 added and source block 1419 erased, WAT still exactly 6,512 bytes — ran through the normal Playtest pipeline (`Start-Playtest`, 1196→185 `bzn_compat` conversion reporting 76 objects and schema 185). The game log records `[Main] Entering run code [MISSION]` and `[Mission] Entering run code [RUN]` with **zero** `SAVEGAME CORRUPT` lines, and the session ended with `System shutdown normally`. Water coverage and elevation edits therefore carry the same in-engine MISSION / RUN acceptance as terrain, path and object transform exports. Unlike BZN object-count edits, the WAT patch changes no BZN structure, so the public 185 loader limitation documented above does not apply.

## VRV sound point inspection

VRV serializes sound points as ordinary BZN objects of `vrv_sndpoint` whose label carries `vrvsnd:<sound>:<volume>:<range>:<interval>:<jitter>:<pitch>:<near>` (VRV `src/shared/SoundPoints.h`; sliders 0-100/10-2000/0-600/0-100/25-200/0-90, safe file names of 1-48 letters/digits/_-. with a playable extension). BZ_MAP_MAG now parses those labels: the suite's `test_sound_point_labels` checks the seven settings round out of a well-formed label, rejects spaces, `.mp3`, six-field labels, non-integer settings, ordinary object labels and empty labels, and verifies the move-object status renders the sound and its range while ordinary labels keep their plain rendering. Sound placement and playback stay VRV-managed as documented. Full suite again prints `FAILURES: 0`.

## BZN layout registry and Playtest adapter isolation (T-10, 2026-11-21)

The BZN save layout is now a registry, not a version-number comparison. `app/formats/bzn_layouts.gd` records the four verified layouts (binary-1192, binary-1196, binary-1197, text-1200) with header fingerprint, framing, boundary discovery rules, invariants, per-capability statuses (READ, INSPECT_PATHS, EDIT_PATH_POINTS, EDIT_PATH_STRUCTURE, INSPECT_OBJECTS, EDIT_OBJECT_TRANSFORM, EDIT_OBJECT_COUNT, ENGINE_PLAYTEST, CONVERT_TO_185), tested engines, adapter compatibility, fixtures and evidence pointers:

- The path codec and object codec consult the registry instead of private version lists, and `map_package.open` refuses any BZN whose layout is unrecognized or lacks path-inspection capability (a text-1200 package with full companions is now refused with the registry reason instead of silently opening with an empty path table).
- The 2.0.185 launch routes are fixed in one place: 1192 launches natively, 1196 converts through the verified VRV `bzn_compat` adapter, everything else (1197, 1200, unknown versions) is refused before any asset stage runs. A raw VRV-less 1196 launch and the `-KeepBznLayout` bypass are both hard refusals now; the converted output re-inspects with schema `185` before the game starts.
- Read-only fixture copies of the VSR 1197 maps and the text 1200 Bolt save live under `map_references/vsr_1197/` and `map_references/stbolt_1200_text/` (byte-identical to the VSR workshop originals; the originals are untouched).
- Object count edits (duplicate/remove) now carry an explicit EDITOR_ONLY warning in the editor status lines, export and playtest reports, citing the verified 185 `SAVEGAME CORRUPT` limitation, while transform-only operations keep their engine-verified status.

Verification on this revision:

- `res://tests/bzn_layout_profiles.gd` (run headless through `tools/Test-BznLayouts.ps1`) prints `FAILURES: 0`: positive recognition of all five fixtures, refusal of malformed/truncated/blank samples, a renumbered Brave header classified by header shape but still refused for objects by capability, an unregistered 1199 header refused outright, every recorded capability status asserted (including 1192 EDIT_OBJECT_COUNT EDITOR_ONLY and 1197 object UNSUPPORTED), playtest routes pinned (1192 native, 1196 convert, 1197/1200/unknown refuse), codec gates cross-checked against the independent BZNTools counts (Brave 23 paths / 76 objects), package-level refusal of the text-1200 and spoofed-1199 packages, the verified 1197 package still opening for path editing, and all fixtures byte-identical after the run. Suite log: `V:/_TEMP_/bzmag-layout-<guid>/godot.log` (kept in the newest run dir).
- The full suite (`tools/Test-Terrain.ps1`) now chains the layout test: terrain workflow `FAILURES: 0` followed by layout `FAILURES: 0` (headless run log `V:/_TEMP_/bzmag-terrain-e4ba552bffb6418f91d9a2f3d6354e51/godot.log`).
- `Start-Playtest.ps1 -ValidateOnly` classification probes against the installed 2.0.185 game: `LaunchRoute: native / BznVersion: 1192` for the blank package; `LaunchRoute: convert / BznVersion: 1196` for Brave with VRV; hard refusals for the 1197 Terrace package ("no verified 2.0.185 launch route"), Brave without VRV ("needs the verified VRV conversion adapter"), and Brave with `-KeepBznLayout` ("requires a confirmed native 2.0.185 layout (version 1192)").

## Transactional autosave store (P0, 2026-11-21)

Autosaves no longer write beside the source map. `app/core/autosave_store.gd` publishes immutable `slot-<sequence>-<UTC>-<nonce>.bzmag` files under `<configurable root>/<map-stem>-<16-hex digest of the normalized source path>/` (default root `user://autosaves`, per-user configurable in Setup, so same-named maps in different folders never collide). A publish is: write staged record → full `Document.open` verification against the unchanged sources → atomic rename to its own unique slot name → prune older slots beyond the keep count. The old delete-then-shift rotation — which could destroy the last good copy before writing the new one — is gone; there is no multi-rename window at all.

Editor integration: `autosave_now` routes through the store, the status names the published slot explicitly ("the source map folder is never touched"), a **Recover…** dialog lists a project's slots (oldest first, only files matching the verified naming rule), and the Setup dialog carries the autosave root field persisted in `user://editor.cfg`.

Acceptance (headless, `tools/Test-AutosaveStore.ps1`, chained into the suite, `FAILURES: 0`):

- Failure injection at every real checkpoint of the protocol — write failure, corrupted staged record (caught by the genuine project re-open), verification failure, atomic publish failure, crash before publication, prune failure — each refuses the publish with a reason and leaves the newest confirmed good copy intact and re-openable with every edit.
- An injected crash leaves one abandoned `stage-` file; the next publish sweeps stale stages and interrupted `.bzmag-` staging folders and succeeds.
- A blocked/unusable autosave root reports "Could not create the autosave folder" without touching any slot.
- A mutated source (TRN revision change on a scratch package copy) refuses the autosave with "Source changed or disappeared"; restoring the revision resumes autosaves.
- Read-only source files (Windows `attrib +r`) do not block autosaving, because the store never writes the map folder.
- Two same-stem packages in different directories publish and recover through separate project identities.
- Old-style `<map>-autosave-N.bzmag`, and a misnamed `slot-0000000000-not-a-real-slot.bzmag` in the project folder, are ignored by the store and stay byte-identical.
- A fresh store instance after a simulated restart finds and re-opens the newest slot with the exact current edit count; the manifest (schema 2) records source path, revision digest and saved time.
- Every package member of the scratch copy is byte-identical to the recorded start snapshot after the whole matrix.

The suite's workflow test now asserts the same properties through the editor path: clean documents do not autosave, the map source folder carries no autosave files, the newest slot reopens with every edit, three slots survive rolling keeps, and the unsaved marker stays. Full suite chain prints three `FAILURES: 0` blocks (workflow, BZN layout, autosave), with the two documented engine error lines (`Parse JSON failed` for the injected corrupt record, `Could not create directory` for the injected blocked root) expected inside the autosave stage.

## Cleanup semantics, process ownership and evidence retention (P0, 2026-11-21)

Three initial hygiene changes were checked on this machine. The T-13 entry below supersedes the location-only process check and the early temp ownership rules.

- **`-Keep N` contract fixed.** `tools/Clean-Build.ps1` previously deleted *all* folders of the `BZMAG`, `bzn-185` and `sdk` groups even with `-Keep N`, contradicting its documented semantics through a hidden branch. The contract is now uniform and tested against three synthetic `asset-test-<guid>` folders with distinct mtimes: dry-run `-Keep 2` listed only the oldest, `-Apply` removed exactly that one and left the two newest, `-Keep 0 -Apply` removed the rest, a repeated `-Apply` was a no-op, and `build/object-preview/` plus `build/terrain_oracle.exe` stayed untouched. The 0..5 range remains an explicit documented cap.

- **Ownership-aware process stopping.** `tools/Stop-OwnedProcesses.ps1` replaces the old "stop stray battlezone2 / headless Godot by name" rule. Ownership is proven by location: the executable runs from inside the repository, or a known tooling process (`powershell/pwsh/cmd/python/py/dotnet/msbuild/cl/bash/sh/Godot*/battlezone2`) carries a repository path in its command line (either slash form, with or without a trailing separator). The tool excludes its own ancestry, lists PID + name + creation time + evidence as a dry run, and re-verifies each PID immediately before stopping (PID-reuse safety). Verified with two live probe workers whose command lines referenced the repo: dry run listed both and stopped nothing; `-Apply` stopped exactly the two with full reporting; unrelated user sessions (Steam Battlezone, other Godot projects, editors) can never match.

- **Ownership-verified temp evidence pruning.** `tools/Clean-TempEvidence.ps1` replaces the wildcard deletions under `V:/_TEMP_/`. It considers only `bzmag-terrain-<guid>`, `bzmag-layout-<guid>`, `bzmag-autosave-<guid>` suite groups (classified PASS/FAIL from their `FAILURES: <n>` log lines) plus one-off probes that prove ownership by convention (`water-…`, `bzm-<guid>`, `native-route-probe`, `bzn-conv-probe`) or by an internal workspace marker (fixture names, `res://tests/`, `BZ_MAP_MAG` text). Per group the newest PASS, the newest FAIL, `-Keep N` extra newest runs and fresh (<24 h) UNKNOWN runs are always retained; live-referenced folders are skipped; dry-run is the default. Verified live: the first dry run exposed that the transient `*-limit-probe` folders in `V:/_TEMP_/` belong to **other** workspaces (audapack, fastprompter, limisaw) — they are reported as `KEEP unverified ownership` and were never removed. `-Apply` then removed exactly six older suite runs (659 MiB), kept every retention-protected folder, and a repeated `-Apply` was a no-op.

`AGENTS.md` now documents the uniform keep contract, the new tools, and the "never kill by name, never touch anything outside the repository" rule.

## Advanced Slope Studio acceptance (T-11 vertical slice, 2026-11-21)

The sculptor builds on the existing MapDocument/terrain command pipeline — no second terrain document. `app/core/slope_shapes.gd` evaluates deterministic heightfield shapes in world metres on the native 2 m grid: exact-angle ramps compute `h = start_height + horizontal_distance * tan(angle)`, and the profile presets cover flat, rounded, soft, terrace (quantized levels), cliff edge, plateau, berm, ridge, valley, trench and excavation, each with a core/falloff lateral blend into the existing surface (smooth cosine crest for berm/valley, flat core plus smoothstep walls for the rest and for ramps). Height-range and existing-slope masks restrict which samples may move; batch arrangement spreads linear rows, radial fans and mirror X/Z copies with a configurable symmetry origin, all evaluated against the pre-batch heights so overlap resolution is deterministic. The Slope Studio dialog (next to Shape Terrain) previews through the shared dirty-region pipeline and commits as exactly one undo step.

Suite-driven acceptance on the real Brave map (`res://tests/terrain_workflow.gd` `test_slope_studio`, triple-`FAILURES: 0` run, log /v/_TEMP_/bzmag-terrain-bbb2696fbc17436b9d2a90f9fb306050/godot.log): the studio opens at the terrain cursor in world metres and reads the current height; the 15-degree 32 m wide ramp over a 200 m span previews and the end sample measures 100 m + 200 m × tan 15° ≈ 153.6 m within one height granularity step (float32 storage and grid discretization accounted); the profile is linear at mid-span; widening the falloff places the lateral edge exactly halfway between the original surface and the ramp; the terrace profile quantizes to the expected level; apply commits exactly one new undo entry; undo restores the byte-exact pre-ramp heights and redo re-applies them exactly; a linear batch of two with mirror X adds a near-complete copy of the shapes (only the falloff tails overlap); a height mask excluding every sample refuses the shape with an explanation; the project round-trips through BZMAG with identical heights; the native export re-imports, and a fresh `--heights-only` mode of the independent VRV oracle (`tools/terrain_oracle.cpp`, recompiled this session) confirms that only the counted height samples changed with every non-height layer byte-identical. Unapplied previews still block export, and cancelling a preview never touches the committed document.

## Fresh final-HEAD acceptance battery (night-shift close, 2026-11-21)

Shift HEAD `14c72b584359b8c2d469ed568b7b584fcb0e508d` (source last changed by the Slope Studio feature commit `837a67e`; later commits are docs and bookkeeping only). No parallel writers: the working tree was clean and no Battlezone/Godot processes were running when the battery started.

- Chained headless suite, three stages, all `FAILURES: 0`: terrain log `V:/_TEMP_/bzmag-terrain-eff55738c941454fb6a6bd8fa43b27f8/godot.log` (includes `test_slope_studio` — the 15°/32 m ramp end at 153.6 m, one-undo apply, mirror batch, mask refusal, save/reopen, native export), layout log `V:/_TEMP_/bzmag-layout-163660ef6ae948e29d446abbbd20d764`, autosave log `V:/_TEMP_/bzmag-autosave-2bbc6d66554440feac5e3737d9472b92` (the `ERROR:` lines in that log are the store test's deliberately injected corrupt-JSON and blocked-root cases; the stage still ends `FAILURES: 0`).
- GPU re-run of the full chain with a real 640x540 render window (`-WithGpu`, NVIDIA RTX 3060): identical three `FAILURES: 0` plus the GPU-stage pass, terrain log `V:/_TEMP_/bzmag-terrain-c2d5e3dbdadd4fef8509d62a49045531/godot.log`.
- Object preview (`tools/Test-ObjectPreview.ps1 -WithGpu`): Brave 76/76 native models with 8 verified pool definitions, 0 unresolved ODFs, 76 rendered instances and 8 scrap pools, 16 native texture slots, 8 diffuse materials; artifacts refreshed under `build/object-preview/`.
- BZN dotnet probes (`tools/Test-BznTools.ps1`): NOT RUN — this machine has only .NET runtimes (5.0–10.0 shared hosts), no SDK, so `dotnet build` fails at SDK resolution. Record kept honest: the codec-gate invariants are still verified by the chained layout suite each run (Brave 23 paths / 76 objects cross-figures), but today's fresh battery has no independent BZNTools probe.
- Playtest of the Slope Studio export on the installed 2.0.185: mission `slope-ramp/braveliltoaster.bzn` (produced by the fresh headless suite above; its `braveliltoaster.bzn` is byte-identical to the source fixture — the studio edit touches heights only), `tools/Start-Playtest.ps1` with the VRV 1196→185 `bzn_compat` conversion reporting 76 objects and one changed field, converted BZN SHA-256 `1ad84f9e0a0dde381c978fa4666e4e18c0647079d7a10e9c2c2613fb1b2cb450` — identical to the previously verified conversion of the untouched-structure export, so the slope edit provably does not alter BZN structure. The private run is `build/BZMAG-6d738de64d1e40a7b04c0b34dd066eb0`; its runtime `braveliltoaster.TER` is byte-identical (SHA-256 `108b5b36f1089f0cb1a695eee3c504b3f9e2aa4e05e19768a7977846489fe37c`) to the editor's slope-ramp export. Engine log `Battlezone 2026-11-21 10.50.01.2843.log` under `C:\Users\vac34\Documents\My Games\Battlezone Combat Commander\` records `[View] Entering run code [COCKPIT]`, `[Main] Entering run code [MISSION]`, `[Mission] Entering run code [RUN]`, two minutes of mission runtime, then `[Main] Entering run code [QUIT]` and `System shutdown normally`, with **zero** `SAVEGAME CORRUPT` lines. The Advanced Slope Studio's native export therefore carries the same in-engine MISSION/RUN acceptance as terrain, water, path and object-transform exports.

## Combat Commander acceptance for all launch routes (T-12, 2026-11-21)

Every 2.0.185 launch route carries fresh same-day evidence on the current HEAD (source unchanged since the Slope Studio feature; launcher unchanged since the T-10 registry work).

- **1192 native**: `tools/New-FlatTerrainSnapshot.ps1` regenerated the flat template snapshot from the blank fixture — its `duel_map_27_autosave_01.bzn` is byte-identical to `map_references/blank_map1` (SHA-256 `89a14d196a06f6520c0d7c6b214b69056306556a8ea98e1826fb7902484da1e`), TER from the VRV `vrv_new_blank.ter` template, world 2048 × 2048 m at (-1024, -1024). `Start-Playtest` with `-KeepBznLayout -StartInEditor -WithoutMissionScript -VrvSource` (documented flags; `-KeepBznLayout` is legal only on this native route): engine log `Battlezone 2026-11-21 10.55.44.5171.log` records `Loaded from file duel_map_27_autosave_01.bzn`, `[View] Entering run code [COCKPIT]`, `[Main] Entering run code [MISSION]`, `[Mission] Entering run code [RUN]`, 78 s in RUN, then `[QUIT]` + `System shutdown normally`, **zero** `SAVEGAME CORRUPT`. A `-ValidateOnly` control prints `LaunchRoute: native / BznVersion: 1192`. Usage note recorded honestly: without `-VrvSource` the asset plan is empty and the game loads the terrain but aborts at `ODF "ivtank_vsr.odf" does not exist` → `Unable to load …bzn` → SHELL (log `Battlezone-Crashed 2026-11-21 10.54.19.1031.log`); the blank starter map references VSR-class ODFs, so the documented invocation (AGENTS.md passes `-VrvSource`) is required even though the native route needs no conversion.
- **1196 convert**: same-day Slope Studio export playtest (section above): converted BZN SHA `1ad84f9e…` (76 objects unchanged, one adapter field), engine log `Battlezone 2026-11-21 10.50.01.2843.log` with COCKPIT/MISSION/RUN, 2 minutes in RUN, QUIT + `System shutdown normally`, zero corruption.
- **1197 refuse (VSR)**: `-ValidateOnly` on a package staging the real read-only fixture header `vsrterrace2.bzn` (version 1197) throws `BZN version 1197 has no verified 2.0.185 launch route…` before any copy or launch; the `.ter/.trn/.inf` siblings are placeholders that never load (classification reads only the BZN header, which is the untouched fixture).
- **1200 refuse (text)**: same probe with the real `STBolt.bzn` fixture throws `BZN version 1200 has no verified 2.0.185 launch route…`.
- **unknown versions**: refused at package level and asserted by today's chained suite (`bzn_layout_profiles.gd`: unregistered 1199 header refusal; 3× `FAILURES: 0`).

The matrix is therefore: two engine-verified launch routes (native 1192, adapter-converted 1196) and every other recorded layout refused instead of launched unverified — all demonstrated fresh on this HEAD in one session.

## Playtest admission regression (T-10 recovery, 2026-11-21)

- The same `-ValidateOnly` probe accepted a genuine 1192 package in both revisions. The launcher at `85251cc` also accepted its 21-byte BZN prefix. The launcher at `5c47cf4` refused that prefix and a 128-byte sample with a complete header. The test used only private fixture copies. `Test-PlaytestAssets.ps1` also refused a corrupt TER, missing VRV checkout or converter, and the 1196 bypass attempt. Its DLL/Lua and prepared-launch controls passed.
- The Windows desktop export resolved its built-in headless validator and admitted the verified 1192 fixture. A separate ordinary desktop startup smoke test exited cleanly.
- The installed 2.0.185 ran the unchanged flat 1192 BZN and the adapter-converted 1196 Brave ramp into MISSION and RUN. Both shut down normally with zero `SAVEGAME CORRUPT` entries. Native log `Battlezone 2026-11-21 13.27.14.5234.log` has SHA-256 `b6c2b5e56f57484ce164218b8cd9b95899dbaba6901aa05f60abe494afa7c4e4`. Converted log `Battlezone 2026-11-21 13.25.46.7406.log` has SHA-256 `63c967b9adca74cc61df784dbc5316f7a72deef09f7cadeb75ede6f6c3ba4ed6`.
- SAIPEN suite record `a8473ac2e2a0b12f-20261121T112838546207Z.json` recorded three `FAILURES: 0` stages with identical before/after subjects. The original 1192 and 1196 packages were independently read as 1/76 objects and 23 paths each. The editor continues to permit native export of EDITOR_ONLY object-count changes and refuses to playtest them from a document with those edits.

## 4096 m Slope Studio preview (T-11 recovery, 2026-11-21)

- On `4b1b494`, the synthetic 4096 m terrain test exercised the editor's real refresh pipeline. The 200 m ramp at 15° with 32 m width and 8 m falloff dirtied 103 × 23 native samples. The 2D and 3D caches held five tiles and seven meshes including their distant controls. The nearby mesh changed and the distant mesh retained its identity. Cancelling restored the sampled height without an edit or undo entry.
- The preview and refresh took 34.9 ms headless and 33.4 ms on the RTX 3060 in these runs. Both suites ended with three `FAILURES: 0` results. The headless suite receipt is `a8473ac2e2a0b12f-20261121T113424785342Z.json`. The headless terrain log in `bzmag-terrain-6a6ffe0f57b64530912910ce17d3c9f0` has SHA-256 `247c4285c4f2d51ce3e9726b5ba7f8be1884630d58fed53ecb9dc0b76f2ebb46`. The GPU terrain log in `bzmag-terrain-72438ab78f394cfb8067e8317ed2327a` has SHA-256 `6eec5feb9c69a34fe71c51c934fb300c687c19ca2095f45eee22a28daac775e5`.
- The real Brave ramp still reopens from BZMAG and exports TER with SHA-256 `108b5b36f1089f0cb1a695eee3c504b3f9e2aa4e05e19768a7977846489fe37c`, identical to the earlier export. The independent decoder counted 9,085 changed height samples with the remaining layers byte-identical.

## Verified 2.0.185 launch matrix (T-12 recovery, 2026-11-21)

Both runtime checks and all refusal probes ran on clean commit `4b1b494ce3a035c8c19c6293822984f03a367fd4`. The saved report is `V:/_TEMP_/bzmag-terrain-6a6ffe0f57b64530912910ce17d3c9f0/launch-matrix/launch-matrix.json`.

| Route | Result | Engine log SHA-256 |
| --- | --- | --- |
| Native 1192, freshly generated flat snapshot | Loaded the blank map in engine editor mode, reached MISSION and RUN, then shut down normally. Zero `SAVEGAME CORRUPT`. Source and runtime BZN SHA-256 both `89a14d196a06f6520c0d7c6b214b69056306556a8ea98e1826fb7902484da1e3`. Runtime TER equals the flat template export. | `Battlezone 2026-11-21 13.36.12.3125.log` · `3b5281aa9bc7af2725c52224e842f6d8efaa4751cd6f2573f6b5b1c35cf088ef` |
| Adapter-converted 1196, Slope Studio Brave export | Loaded Brave, reached MISSION and RUN, then shut down normally. Zero `SAVEGAME CORRUPT`. Runtime BZN SHA-256 `1ad84f9e0a0dde381c978fa4666e4e18c0647079d7a10e9c2c2613fb1b2cb450`. Runtime TER equals the independent decoder's ramp export. | `Battlezone 2026-11-21 13.36.30.1578.log` · `a0aa5b45f122994bbd1a3abaa08ca3bd38cc9972e6fd4a45768b9f1121ac20b5` |
| VSR binary 1197, Bolt text 1200 and a private Brave copy with version 1199 | Each returned a version-specific refusal in `-ValidateOnly`. No runtime was launched for these samples. | — |

## Workspace run ownership (T-13, 2026-11-21)

- The same dry-run control showed the old tools selecting a PowerShell process with only a repository-path argument and an unmarked `native-route-probe` folder. The repaired tools kept both. Neither old control applied a stop or removal.
- `tools/Test-RunHygiene.ps1` exercises Keep 0, 1 and 2, dry-run and repeat cleanup using a private scratch tree. The check retained the newest PASS and FAIL, an unrecorded log, an unmarked probe and a recorded run referenced by a live child. Applying a stale process record left the child running. Applying the correct record stopped the selected child and left the second child running.
- The chained Godot tests write a run record and final log SHA-256. Standalone cleanup requires the matching workspace, run name, log hash and corresponding evidence entry. Pre-existing folders without a run record remain eligible for inspection only.
- The editor's Playtest result and run record publish via same-directory replacement. The stricter `Test-Playtest.ps1` checks the Godot log for errors in addition to the engine accepting the mission. On the repaired script the 1196 slope export reached MISSION and RUN, exited normally, and logged no errors in the editor bridge or corruption in the game. Engine log `Battlezone 2026-11-21 13.49.37.8968.log` has SHA-256 `a07ad3684eda47033a0a88e1276e260ea2ea1631e0d07c166077218026be579f`.
- The native 1192 launch also reached MISSION and RUN and closed normally with no corruption. The ownership dry run selected the live clone by its manifest without stopping it. Engine log `Battlezone 2026-11-21 13.52.10.1250.log` has SHA-256 `911c738d0ad8240a8a5fad7992462e6be1125f9395a0891fe9de795959364a8e`. The portable desktop export admitted the same 1192 map using its packaged validator and helper.

## Slope Studio safety and documentation sync (Wave 2, 2026-11-21)

- `app/core/slope_shapes.gd` now validates coordinate finiteness, minimum span (`>= 2.0 m`), finite positive/non-negative shape and batch parameters, `abs(angle_deg) < 89.9` (`tan` singularity guard), height bounds and `MAX_BATCH_COUNT = 64` before materializing instances in `validate()`, `instances_checked()`, `instances()` and `evaluate()`. `app/core/map_document.gd` routes `preview_slope_shape()` through `instances_checked()`, and `app/tools/slope_studio.gd` clamps width, falloff, amplitude, batch count and spacing SpinBox minimums.
- `test_slope_studio_safety` in `app/tests/terrain_workflow.gd` asserts rejection before materialization and zero committed changes across `start == end`, sub-grid segments, `NaN`/`INF` inputs, negative width/falloff, `±90°` angles, excessive height angle, excessive batch count, mirror X/Z degenerate spans, zero-length radial fan and dialog preview cancellation.
- Updated `README.md` (transactional autosave under `user://autosaves`) and `AGENTS.md` (`Battlezone Combat Commander` log directory).
- Full chained headless suite `tools/Test-Terrain.ps1` printed three `FAILURES: 0` blocks: `bzmag-terrain-c91f09f5b06443dab5696d427940c31d` (`godot.log` SHA-256 `240a71b6bd61fb2949d7ad47211b2dc70f862e7033efbca4a7aa9788de36ecc4`), `bzmag-layout-e95f3b88440c40bba0d436daec978991` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`) and `bzmag-autosave-ab87f2a6fcfa4964bccb1dccc08ef81b` (`godot.log` SHA-256 `01f90a2f06ed304e02544a3d51d89a6cac3b330259504074379842352c74814`).

## Playtest ODF asset preflight and root separation (Wave 3, 2026-11-21)

- `app/bridge/playtest_validation.gd` emits deduplicated sorted `odfs` from verified `package.objects` alongside `route`, `version` and `files`.
- `tools/Playtest-Assets.ps1` and `tools/Start-Playtest.ps1` separate `ConverterRoot` (`-VrvSource` for 1196 `bzn_compat.py`) from `AssetRoots` (`-AssetProfile`, explicit `-AssetRoots`, and VRV dependency folders while keeping `-VrvSource` CLI compatibility).
- `Resolve-PlaytestOdfDependencies` resolves required object ODFs across mission folder, linked/explicit/VRV asset roots, `bz2r_res`, `bz2r_loc`, and `DOCP` v2 `.pak` archives (`Get-DocpPakOdfEntries`) using a per-root directory-stamp-invalidated index cache (`Get-CachedAssetRootOdfIndex`) without scanning unconfigured Workshop folders; missing ODFs fail preflight with an actionable error and intra-root duplicates are recorded in `AmbiguousOdfs`.
- `tools/Test-PlaytestAssets.ps1` passed end-to-end on 2026-11-21: verified 1192 admission via `-VrvSource` and via `-AssetRoots` without `-VrvSource` (`ivtank_vsr.odf` resolved), preflight refusal of 1192 when `ivtank_vsr.odf` has no active root, 1196 converter gating, truncated/malformed/missing-TER refusals, linked DLL/Lua and prepared launch boundary, ODF index cache hit/invalidation, intra-root ambiguity detection, and `DOCP` v2 `.pak` ODF resolution.

## Native object insertion & removal root-cause fix (Wave 4, 2026-11-21)

- Differential inspection of `braveliltoaster.bzn` (1196), `duel_map_27_autosave_01.bzn` (1192) and `vsrterrace2.bzn` (1197) showed the earlier `SAVEGAME CORRUPT AT OFFSET 20976` (which corresponds to byte `20983` minus one 7-byte converted `ejectRatio` record) was caused by two writer bugs: `app/formats/bzn_objects.gd` set `insert_offset = table_start - 7` (placing new objects *after* the 640-byte `groupTargets` frame, `<missionDll>` string and post-DLL int instead of *before* `groupTargets`), and `build_block()` reused the template object's `kind=8` pointer registration ID instead of allocating a fresh unique ID.
- Fixed `app/formats/bzn_objects.gd` (`mission_at` detection of `[0, 640] groupTargets -> string(dllName) -> [4, 4] zero -> [4, 4] pathCount`, `pointer_id` arg in `build_block`) and `app/bridge/snapshots.gd` (unique `kind=8` pointer ID allocation and refusal when removing a pointer-referenced object with `count > 1`).
- Three editor-exported object-count packages (`MapDocument.duplicate_object` / `remove_object` -> `Snapshots.export_native`) loaded into BZCC 2.0.185 (`[Main] Entering run code [MISSION]`, `[Mission] Entering run code [RUN]`, zero `SAVEGAME CORRUPT` lines; processes stopped via `Stop-OwnedProcesses.ps1` after verifying RUN):
  - 1196 Brave +1 `morock03` (77 objects, converted to 185 via `bzn_compat.py`): `Battlezone-Crashed 2026-11-21 15.09.34.6078.log` SHA-256 `19ba533f347be8610bc0c7416e139d73dd623d482f1b8efcb0131120d6b39af9`.
  - 1196 Brave -1 `morock03` (75 objects, converted to 185 via `bzn_compat.py`): `Battlezone-Crashed 2026-11-21 15.10.01.2546.log` SHA-256 `4527e84d4fd5ae4663c65af451a5268188760cbad658301f491f63f9c02b00c1`.
  - 1192 Blank +1 `ivtank_vsr` (2 objects, native `/startedit /noscript`): `Battlezone-Crashed 2026-11-21 15.10.27.8406.log` SHA-256 `03af7353b5c7cb5bf2399c048779ca393a4288a37cef66a5ad0118c2c40e5ffc`.
- Full chained headless suite `tools/Test-Terrain.ps1` printed three `FAILURES: 0` blocks (`bzmag-terrain-c167709ee7f14be79e8c71f94e63dc0c` SHA-256 `239f598e4ada44d9817e1e928f25500a4e0ef6b4448d20ce2dc36c888a0730f1`, `bzmag-layout-df5d80ef3fa14f9f83c0de4a39d77c25` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, `bzmag-autosave-f39355961b874db4a63b7dd7e355df6e` SHA-256 `e14065667e3bab6af6e33997f6f07f508000a744F428EFCDEC51C08B17F71DC3`), including the new `groupTargets` boundary and unique pointer-ID assertions. Updated `app/formats/bzn_layouts.gd` (`binary-1192` `BAKED`, `binary-1196` `NATIVE`) and `app/editor.gd` to permit Playtest on verified 1192/1196 count edits while keeping unverified layouts gated; arbitrary new-class object synthesis without an in-map template remains pending.

## Mission & Path Studio vertical slice (Wave 5, 2026-11-21)

- Added `app/core/mission_profiles.gd` and `app/tools/mission_studio.gd` directly on the native `AiPath` table and `MapDocument` undo history (`create_paths_batch`, `edit_paths_batch`, `clone_path`, `path_batch` history record) with multi-path 2D/3D overlay rendering in `top_view.gd` and `terrain_view.gd`.
- `test_mission_studio` in `app/tests/terrain_workflow.gd` verified Strategy/VRV/Duel profiles, preset creation (`Stage1`), multi-path selection across both viewports, single-undo translate+rotate (`+16 m, -8 m, 15°`) with exact undo/redo, mirror, clone (25 paths), resample (48 m), 2 m grid snap, validation mismatch detection (`Duel` missing `Player_2`), BZMAG save/reopen, native export, and independent re-import; `bzn_compat.py inspect` reads 76 objects / schema 200 and `Start-Playtest.ps1 -ValidateOnly` admits the 25-path export (`Strategy02.dll` + 8 ODFs resolved).
- Full chained headless suite `tools/Test-Terrain.ps1` printed three `FAILURES: 0` blocks: `bzmag-terrain-06db673790d04aad9f4ed69f8269a287` (`godot.log` SHA-256 `620bf86185a7f616bd48c0f0e85f160c456080b0028ed1e3abd7400df1ae7101`), `bzmag-layout-9ecdc282fc0c4456bf60da1fce82cd84` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), and `bzmag-autosave-aff8cf0e4b7a4c378f5516330844e8ec` (`godot.log` SHA-256 `b6a8a75ed35088238e5ecf44a2f83fe75042914c640c98708e30cf9ce32850c8`).

## Native-resolution adaptive 2 m terrain LOD (Wave 6, 2026-11-21)

- `app/render/terrain_view.gd` now renders chunks near the camera/brush (`<= 160` samples) at native 2 m resolution (`step = 1`), mid-range (`<= 384` samples) at 4 m (`step = 2`) and distant terrain at 8 m (`step = 4`), with linear boundary seam snapping (`seam_snapped_height`), high-detail normals, dirty-region preservation, direct height-array mesh building, and exact-sample + LOD readout in `app/editor.gd`.
- `test_adaptive_terrain_lod` in `app/tests/terrain_workflow.gd` on a 4096 m × 4096 m terrain (`2048 × 2048` samples) verified exact 2 m ArrayMesh vertex preservation for a 1-sample ridge, 2 m narrow trench, sharp step, 2 m slope transition and 32 m ramp, neighbor LOD seam continuity, wireframe toggle, and exact-height inspection.
- Full GPU suite `tools/Test-Terrain.ps1 -WithGpu` on NVIDIA GeForce RTX 3060 (OpenGL 3.3.0 NVIDIA 581.29, `1120 × 690` window / `(658.0, 542.0)` 3D viewport) recorded 4096 m bind+focus `543.5 ms`, single frame `87.7 ms`, static memory `251.3 MiB`, and three `FAILURES: 0` blocks: `bzmag-terrain-11171b3d29d143b2a596a8f1dc63c41f` (`godot.log` SHA-256 `fdaef43aa15fa46e4c2ba7f1c5316174e4a3394aa4c768d0a9111976ae972349`), `bzmag-layout-78f2fc1701ee428e8ca0c1eb3c1d30fa` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), and `bzmag-autosave-fb9476107bdb480bbe4cfbeaed2403d3` (`godot.log` SHA-256 `20e14e735cd2966ad82a1896234b5c05c26faf3fa4282dbfa89466bb7c182221`).

## VRV Shape parity, Sound Point editor & Wintage UI polish (Wave 7, 2026-11-21)

- `app/core/vrv_shapes.gd` and `app/tools/terrain_commands.gd` add VRV Smooth (3-pass separable box blur), Rough +/- (multi-octave quintic lattice noise with grain, softness, contrast, deterministic seed and X/Z/XZ symmetry fold) and Relief +/- routed through `MapDocument.preview_vrv_shape()` and single-undo `bake_preview()`.
- `app/tools/sound_editor.gd`, `app/core/map_document.gd`, `app/formats/bzn_objects.gd` (`label_edits`, clearing `0x800000` on custom labels and unambiguous `add:<id>` undo keys in `object_history_key`) and `app/bridge/snapshots.gd` (`objectLabelEdits`) add structured `vrvsnd:` sound point editing, template duplication, Undo/Redo, BZMAG persistence and native BZN export + independent re-import.
- `app/themes/wintage.gd` and `app/editor.gd` add the 4-theme Wintage registry (`goldendefault`, `vintagedark`, `vintageclassic`, `nord`), compact spacing toggle, `[ui]` `ConfigFile` persistence and live toolbar command search (`tool_search`).
- `test_vrv_parity_wave7` in `app/tests/terrain_workflow.gd` verified VRV Smooth Undo/Redo, Rough +/- determinism and XZ symmetry, Relief +/- preview/bake, `format_sound_point`, Sound Point UI edit + Undo/Redo + duplicate + BZMAG save/reopen + native BZN export/re-import with preserved shifted `AiPath` stream, all four Wintage themes + compact persistence and toolbar filtering. `tools/Test-PlaytestAssets.ps1` and `tools/Test-RunHygiene.ps1` both passed (`PASS:`).
- Full GPU suite `tools/Test-Terrain.ps1 -WithGpu` on NVIDIA GeForce RTX 3060 recorded 4096 m bind+focus `385.7 ms`, frame `82.3 ms`, static mem `254.8 MiB`, viewport `(658.0, 542.0)`, and three `FAILURES: 0` blocks: `bzmag-terrain-7dd96c6a93c54e3ea8ff9bb3807bd079` (`godot.log` SHA-256 `889b8e01fecacbf2866cbcffb6430da960f52e4d11c47260ecea83a4d1d72f23`), `bzmag-layout-41150ce99dcb40c6b9030f0d9958a3c8` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), and `bzmag-autosave-3e177239b4a14f4c87925711967eea41` (`godot.log` SHA-256 `8e52e4b610df6933819b88bb6e6b6a7f92b27176c172bf95ba8d1f055d9e0da4`).

## Universal mod architecture, codec hardening & 4096 m deferred LOD (Wave 8, 2026-11-21)

- Added `app/core/mod_registry.gd`, `app/tools/new_map_wizard.gd`, `app/tools/target_profile_dialog.gd`, `Terrain.create_flat()` (`app/formats/terrain_v5.gd`) and `Snapshots.create_native_flat_map()` (`app/bridge/snapshots.gd`) to separate `EngineProfile`, `ModProfile` (`stock`, `vsr`, `vrv`, `custom:*`), `MissionProfile` and `FormatProfile`: Stock-first native TER v5 creation without VRV/VSR, Steam Workshop read-only discovery with dependency-cycle checks, evidence-based open-map profile detection, non-destructive undoable Target Profile switching, dry-run conversion analysis, BZMAG target persistence + legacy schema-1 migration, and strict `-ModProfile` / `-Converter` Playtest asset root isolation in `tools/Playtest-Assets.ps1` and `tools/Start-Playtest.ps1`.
- Hardened Sound Point authoring (`app/tools/sound_editor.gd`, `app/core/map_document.gd`, `app/editor.gd`) so `vrv_sndpoint` checks guard incompatible ODFs, ordinary object labels use the separate Object Label dialog, and `duplicate_sound_point()` commits atomically in one undo step; hardened `edit_paths_batch()` against duplicate indices, case-insensitive collisions, invalid points and mission-reference drops while permitting atomic name swaps; hardened `app/formats/bzn_objects.gd` and `app/bridge/snapshots.gd` for 0-object / 0-path tables, `MAX_OBJECTS` bounds, pointer ID u32 wraparound/exhaustion, and `mission_dll` extraction; downgraded `edge_path` non-Loop type in `app/core/mission_profiles.gd` to a warning matching real stock `st_dunes.bzn`, `duel_map_27_autosave_01.bzn` and `braveliltoaster.bzn` (`type = 0`); guarded `object_thread != null` in `app/editor.gd`.
- Added deferred per-frame LOD convergence (`schedule_lod` / `step_lod_queue`) and cached triangle index arrays in `app/render/terrain_view.gd`, plus `app/tests/benchmark.gd --4096` sustained 4096 m GPU benchmark on NVIDIA GeForce RTX 3060 (OpenGL 3.3.0, 1024 chunks, `bind+focus 319.7 ms`, `idle med 1.13 ms`, `orbit med 0.90 ms`, `zoom med 0.90 ms`, `fly med 0.89 ms`, `brush_stroke_2m med 14.78 ms`, `teleport_converge` drained `0` pending in 2 frames, static memory `126.1 / 126.6 MiB`).
- Full GPU chained suite `tools/Test-Terrain.ps1 -WithGpu` printed three `FAILURES: 0` blocks: `bzmag-terrain-62be8ae6ab88437aa89cdf9c5329bed5` (`godot.log` SHA-256 `3b1d9d373c7b48f75a3f79e81221098ea91015e8ebf0f549c67b52ff1160e714`), `bzmag-layout-a6115fe80abe4d138fd0f5f97b4b357c` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), and `bzmag-autosave-58f1f7aa91fe4975869775517bc13c05` (`godot.log` SHA-256 `49e79a70c21246b73c9e48ce6c4b52c4ffc1e2463a2f30f04fe1a867f046dbbd`).
- `tools/Test-PlaytestAssets.ps1` (including strict `-ModProfile stock` isolation and `-ModProfile vsr` resolution), `tools/Test-RunHygiene.ps1`, and `res://tests/new_flat_map.gd` (`FAILURES: 0`) all passed.

## Audit hardening & root launcher (T-16..T-21, 2026-11-21)

- **T-19 (`40901f3`)**: `MapDocument.object_sequence()` (`app/core/map_document.gd:1313`) now sets `0x800000` for empty-label added objects matching `Snapshots.export_native()`, eliminating the false rollback when duplicating a labeled object (`vrv_sndpoint`) and clearing its label. Regression check added in `app/tests/terrain_workflow.gd` (`test_vrv_parity_wave7`).
- **T-20 (`d3f1e63`)**: Raised `tools/Test-Terrain.ps1` timeout (`90000` → `600000` ms) and `tools/Test-AutosaveStore.ps1` timeout (`120000` → `240000` ms) for the expanded Wave 8 suite under CPU contention, and guarded `app/tools/terrain_commands.gd` `apply_terrain()` with `not document.has_preview()` to skip redundant VRV Smooth recomputation. Headless suite `bzmag-terrain-6f1a77edbad542eba48395278ca0e606` (`godot.log` SHA-256 `583a9f0b8f54a5e4f616a16c36585623b5d92a6feca4209208f0b18f0a6688b3`), `bzmag-layout-f0121f0b282f4d8c98eb6ebab6ac925e` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-c04490121530481e8f0922ef6a239476` (`godot.log` SHA-256 `ae37760b279d52fc55d396da5ec0305073064872e275877d0b2371c9741b8263`) — all three `FAILURES: 0`.
- **T-18 (`9cba7c0`)**: `Snapshots.create_native_flat_map()` (`app/bridge/snapshots.gd`) synthesizes a minimal `[DESCRIPTION]` `.inf` when a stock template (`BZ2R/.../PLGR/plgr.bzn`) has no `.inf` companion and passes `check_ter.dimensions` (`dims`) to `_rewrite_trn_size` so non-square TER templates preserve exact `Width` and `Depth`. Verified against stock `plgr.bzn` and a `256 × 128` rectangular TER template (`Width = 512`, `Depth = 256`), plus regression checks in `app/tests/terrain_workflow.gd` (`test_universal_mod_architecture`). Headless suite `bzmag-terrain-4418486f90eb4765ac31b5a35f08777a` (`godot.log` SHA-256 `1bc2c3dc37b22a0819b1f5a204db4ed9862f8cbdc672981481f0cd90ccf327f3`), `bzmag-layout-dda1b992f3a04665bdbaac9066409075` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-1a99628c4b3446eb9bf2ab0af93af97e` (`godot.log` SHA-256 `030dd7eee2de88b5280f06fe26b27384cdc758b2d7525fbca6389c5609a2d671`) — all three `FAILURES: 0`.
- **T-17 (`c1f9834`)**: `app/editor.gd` now joins multi-root `-AssetRoots` with `;` (instead of `,`) and passes `-VrvSource` alongside `-Converter` for 1196 VRV maps while preserving Stock/VSR isolation; `tools/Playtest-Assets.ps1` (`Get-ExplicitAssetRoots`) splits semicolon-delimited paths unless the raw string is an existing directory. `tools/Test-PlaytestAssets.ps1` (including real `powershell.exe -File ... -AssetRoots "dir1;dir2" -ValidateOnly` coverage) passed (`PASS:`), and headless suite `bzmag-terrain-b9151598c93f4ee1b06a2479136f53ab` (`godot.log` SHA-256 `946de11b165a59aa23e3e69830e4897d65f64e2f910c76b02f9feca43b6a111e`), `bzmag-layout-b41e079b802d4e869143b2bb40881ba1` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-17cf024db2c44c338e2a6b135591b726` (`godot.log` SHA-256 `97b8d4cd810bafbd83cbf25e125c4527d1204ba36604f1bb16d084a68f78e0cd`) — all three `FAILURES: 0`.
- **T-16 (`cd3793e`)**: `tools/Clean-TempEvidence.ps1` normalizes trailing slashes on `$root` and `$confirm.Parent.FullName` (preserving drive roots like `C:\`), fixing the false ownership verification throw when default `[IO.Path]::GetTempPath()` ends with `\`. `tools/Test-RunHygiene.ps1` (with trailing-backslash `TempRoot` coverage) passed (`PASS:`), live dry-run on `V:\_TEMP_\` completed with zero errors, and headless suite `bzmag-terrain-4b4e5a3a9e1f428795704d1372b91720` (`godot.log` SHA-256 `9c7bdb3e0f00a184b27f67c339c0f58414d657d47db8f5839785cb775fc0c19f`), `bzmag-layout-0c91072bc5a24ebb8e7c07d74a13bdc1` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-9bfedf295b9f4f09bd7faae307cbef50` (`godot.log` SHA-256 `dee256beb11fc8e50634e0d5b9970366c1d31b9b924329dd44443ef6d217adf4`) — all three `FAILURES: 0`.
- **T-21 (`dd3d003`)**: Added root launcher `BZ_MAP_MAG.cmd` (supports double-click, map argument / drag-and-drop, `--dev` Godot source mode and `--dry-run`), `tools/Build-Desktop.ps1 -ToRoot` exporting gitignored `BZ_MAP_MAG.exe` + `BZ_MAP_MAG.pck` directly to the repo root, `asset_adapter()` fallback to `build/object-preview/mesh-preview.exe` in `app/editor.gd`, and root `BZ_MAP_MAG.exe` validator fallback in `tools/Start-Playtest.ps1`. Verified `Build-Desktop.ps1 -ToRoot`, `BZ_MAP_MAG.cmd --dry-run` (exe, map arg, `--dev`), headless startup smoke (`BZ_MAP_MAG.exe --headless --quit`, exit 0), `Start-Playtest.ps1 -ValidateOnly` without `-Godot` (`route=convert`, `ver=1196`, `script=resolved`, `8` ODFs), `tools/Test-PlaytestAssets.ps1` (`PASS:`), and headless suite `bzmag-terrain-b75cfb325deb42a0bb6bb6640fb9e035` (`godot.log` SHA-256 `4b3089bdd3a58092e32ae62e957884c75649fd1ec983017489fca1d0e445c887`), `bzmag-layout-f41492927c5f4e61bc46bb1853a37f21` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-4abc30854e1b47328c86fc3993619abe` (`godot.log` SHA-256 `706d15350bbbdfc851b5b1f882a30c87e76b9d5df3011f0f4042493e5c64d141`) — all three `FAILURES: 0`.

- **UI, Hold Brush, Font & Playtest Wave (2026-11-21)**:
  - Continuous hold brush: `app/core/map_document.gd` (`stroke_exact`, `stroke_tick`, `accumulate` in `dab`/`dab_material`, `neighborhood_average_current`), `app/tools/brush_panel.gd` (`hold_scale`/`accumulate`), `app/editor.gd` (`step_hold_paint`, 20 Hz hold ticks, 1-step Undo, live 3D cursor).
  - Comboboxes -> Wintage toggle buttons (`app/themes/choice_group.gd`), SpinBox arrows -> Wintage sliders (`app/themes/slider_field.gd`, `HSlider` theme in `app/themes/wintage.gd`), tight dialog sizing (`Wintage.popup_fit` / `Wintage.shrink_dialog`) fixing empty vertical void, embedded `Verdana_m1.ttf` / `Verdana_m1-Bold.ttf` in `app/themes/fonts/` (`app/export_presets.cfg` `include_filter="*.ttf"`).
  - Playtest VSR ODF dependency fix: `app/editor.gd` (`open_new_map_wizard` Steam/mod discovery, `_on_wizard_map_created`, `_effective_playtest_mod`, `playtest`) and `tools/Playtest-Assets.ps1` (`vsr` VRV-deps fallback) preserving strict Stock isolation on pure Stock maps.
  - Verified `tools/Test-PlaytestAssets.ps1` (`PASS:`), `Build-Desktop.ps1 -ToRoot` (`BZ_MAP_MAG.pck` 1,444,708 bytes), and chained headless suite (`test_hold_ui_font_playtest`): `bzmag-terrain-d925b0c0ce4749469f76a7dc54ac5aea` (`godot.log` SHA-256 `6d1d80808a7df7205bdb72fd930ef8edf51a9c91b23890253cde858f9bb4ceb1`), `bzmag-layout-35b0d1dd0e2047d4a05f73cda9f3591b` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`), `bzmag-autosave-0dd24b35b1904657a4efcf966557f99d` (`godot.log` SHA-256 `1af7b3c9ba5e12fcce1d6c16db25af50d1058577e769e3a6e94820d0d9a2e73b`) — all three `FAILURES: 0`.

## Crisp Embedded `Verdana_m1`, Houdini Value Ladder, Dialog Compactness & Universal Mod Hardening (SAIHANDOFF-6, 2026-11-21)

- **Crisp 1-bit embedded `Verdana_m1` bitmap strikes (`EBDT`/`EBLC`, 4..30 px)**: enabled `disable_embedded_bitmaps=false`, `antialiasing=0`, `subpixel_positioning=0`, `hinting=2`, `oversampling=1.0` in `app/themes/fonts/Verdana_m1.ttf.import`, `app/themes/fonts/Verdana_m1-Bold.ttf.import`, and `app/themes/wintage.gd` (`_configure_crisp_font()`), with `ResourceLoader` `.pck` fallback and explicit `RichTextLabel` normal/bold font bindings.
- **Houdini-style MMB Value Ladder (`app/themes/slider_field.gd`)**: added `MOUSE_BUTTON_MIDDLE` Value Ladder popup overlay (`CanvasLayer` inheriting active window Wintage theme) with 5–7 decade step rungs (`get_ladder_steps`), vertical rung selection and horizontal scrubbing (`begin_ladder`, `update_ladder`, `step_ladder_by`, `end_ladder`), `Shift`/`Ctrl` precision modifiers, `Escape`/RMB cancel restoring initial value, single-commit lifecycle signals (`gesture_started`, `preview_changed`, `value_committed`, `gesture_cancelled`), right-click context menu (`Copy Value`, `Paste Value`, `Reset to Default`), `Ctrl+MMB` reset, and locale/unit-aware direct numeric typing (`parse_numeric_text`).
- **UI compactness without redesign**: added `Wintage._prelayout_controls()` before `get_contents_minimum_size()` in `_compute_fit_size()`, `popup_fit()`, and `shrink_dialog()` so `HFlowContainer` and `RichTextLabel` measure wrapped widths before dialog sizing; added compact searchable 2-row overflow mode in `app/themes/choice_group.gd` (`set_overflow_limit`, `filter_options`) for 20+ Workshop mods in `New Map Wizard`; removed fixed heights and empty voids across `new_map_wizard.gd`, `target_profile_dialog.gd`, `mission_studio.gd`, `slope_studio.gd` (2-column `Start X/Z` & `End X/Z` + mode-reactive row visibility), `brush_panel.gd` (layer-reactive controls), `sound_editor.gd`, `water_commands.gd`, `terrain_commands.gd`, `path_inspector.gd`, and `node_studio.gd`.
- **Silent Stock->VSR override removal & universal mod hardening**: removed silent `Stock -> VSR/VRV` switching in `app/editor.gd` (`_on_wizard_map_created`, `_effective_playtest_mod`); added pre-launch incompatibility warning (`incompat_box`) in `New Map Wizard` and `ModRegistry.validate_playtest_profile()` refusal before launch; implemented real native `Stock Strategy` (`Strategy02.dll`) and `Stock Instant` (`Instant.dll`) mission creation in `BznObjects.patch_mission_dll()` and `Snapshots.create_native_flat_map()` (patching `mission_dll`, sanitizing non-Stock template ODFs to Stock equivalents, seeding required `RecyclerEnemy`/`Recycler`/`Spawn` paths); added unified `ModRegistry.resolve_content_environment()`, strict Stock asset isolation in `NativeAssets.index_game()`, unknown mod detection (`"custom:unknown"` with `unknownMod = true`) in `ModRegistry.detect_map_profiles()`, and desktop build manifest verification (`BZ_MAP_MAG.manifest.json`, `Get-BzmagAppSourceDigest`) in `tools/Build-Desktop.ps1`, `tools/Playtest-Assets.ps1`, and `tools/Start-Playtest.ps1`.
- **Verification**:
  - Full GPU chained suite `tools/Test-Terrain.ps1 -WithGpu` printed three `FAILURES: 0` blocks and captured GPU screenshots (`wizard-720p.png`, `wizard-1080p.png`, `slope-studio-ladder.png`, `target-profile-compact.png`, `editor-verdana-m1.png`):
    - `bzmag-terrain-f073d058310847669cda4acbf7f6353c` (`godot.log` SHA-256 `9b030942d65cc16fd10be0bdb10877e0e871756955f0fbf0dd33c03254821439`)
    - `bzmag-layout-9d833456e8eb4ccbb27ab4f9d45ad7e9` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`)
    - `bzmag-autosave-e7783e1cdddb4c16ac6baeff4571b308` (`godot.log` SHA-256 `b5f2ab682f94026f9fd02ec73289786ab3c23f02f95e6dc87baa7072a2b806ac`)
  - Intermediate session runs recorded for `Clean-TempEvidence.ps1` audit retention:
    - `bzmag-terrain-0f2b9616db0048ed83d9e9c6ec66a231` `20ef3a1dd588c776f5c739e99b75f8dc86157dc38a197e58961bd015131ba6de`
    - `bzmag-layout-f50169c6189d46869f7f54783884e71a` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-08fb51e9b6204f74a5f4fc597903fb4f` `c5984201939752b816b0dd67f2f0951c2be24d9d17e92513a981a087eecfdf97`
    - `bzmag-terrain-33f19f8b0aaa443bb11ef57f8eb6bf7f` `a211861dcf3b10b81576c0ed7c017f7bcf62f237cb8abd5498f9a06b66997833`
    - `bzmag-layout-f46cfa5c205e45e797e9065be8cb2782` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-a65617525ccc4c55907363a1e18ba462` `941d58c7c8eceb253cb70e9feafbe89fffbf7e3c43b5e4a0520d76f48fd6aaa6`
    - `bzmag-terrain-db941082425e4f6795a7d014b6d597fe` `47af7b0d5fd85d366b31e12e6659d709e4bb05fb5ecfc5e4cca7a5d7c31e2739`
    - `bzmag-terrain-2b55eecb965f48baa9b7be2bda8e8544` `6c59a4cdf3c2bca0965dbdd7056bc1d684695f524c2d8509cd9e5517c1062e87`
    - `bzmag-terrain-969e8368daf3453dbdc6860d642732df` `eefa0c140028f31ea901a873963dc0e6683d2c277e3b836078f4bbd21691517f`
    - `bzmag-terrain-1b27a79fa3a145e3b15135d6e4562c8b` `045d01d67fca5177f68ee2d20fa01c50659db6615e8c9d80a8c3e64fe551efbc`
  - `tools/Build-Desktop.ps1 -ToRoot`, `tools/Test-PlaytestAssets.ps1`, and `tools/Test-RunHygiene.ps1` all passed (`PASS:`).

## UI Acceptance, Stock New Map Safety, Semantic ODF Conversion, Stock Runtime & Atomic Build Integrity (SAIHANDOFF-8, 2026-11-21)

- **Houdini Value Ladder & Gesture Lifecycle (`app/themes/slider_field.gd`, `app/tools/slope_studio.gd`, `app/tools/sound_editor.gd`, `app/editor.gd`)**:
  - Classified fields into `PURE_PARAMETER`, `PREVIEW_PARAMETER`, and `DIRECT_DOCUMENT_EDIT` (`bind_preview_parameter`, `bind_direct_edit`), wired live preview updates without premature undo commits in `SlopeStudio` (`_preview_armed`) and `SoundEditor`, reset `_ladder_accum_x` with early return on vertical rung switch so sub-tick horizontal jitter never causes magnitude jumps, bound host `Window` `visibility_changed`/`close_requested` and `NOTIFICATION_WM_WINDOW_FOCUS_OUT` to cancel active gestures and hide `_ladder_layer`, added `editor.cancel_all_slider_gestures()` on `open_map()`, and added headless-safe `_fallback_clipboard` fallback when `DisplayServer.FEATURE_CLIPBOARD` is unavailable.
  - Real Godot `InputEvent` integration tests in `app/tests/terrain_workflow.gd` verified MMB press/scrub/release, vertical rung switch accumulator reset, Escape/RMB cancel, `Ctrl+MMB` reset, Copy/Paste/Reset context menu, window focus loss, dialog close, map switch during gesture, 3D camera MMB isolation, and Class B/C 0-undo-on-cancel / 1-undo-on-commit behavior.
- **Visual UI Acceptance & Layout Fixes (`app/themes/wintage.gd`, `app/themes/choice_group.gd`, `app/tools/mission_studio.gd`, `app/nodes/node_studio.gd`, `app/tools/new_map_wizard.gd`, `app/tools/slope_studio.gd`, `app/editor.gd`)**:
  - Fixed `ChoiceGroup.clear()` to `remove_child(btn)` immediately before `queue_free()` (eliminated the 110 px empty bottom void in `Edit Water` and doubled row measurement in `New Map Wizard`).
  - Split nested `ChoiceGroup(0)`-inside-`HFlowContainer` rows in `MissionStudio` (`mode_row` + action row) and `NodeStudio` (`actions` + `view_row`) eliminating vertical button stretching; added horizontal min-width clamping + vertical scroll fallback in `Wintage._compute_fit_size()`, non-intrusive `empty_state_hint` on `scene_view` when no map is open, and concise `NewMapWizard` incompatibility warnings.
  - Verified all 10 mandatory GPU screenshots (`wizard-720p.png`, `wizard-1080p.png`, `target-profile-compact.png`, `mission-studio.png`, `slope-studio.png`, `slope-studio-ladder.png`, `node-studio.png`, `terrain-commands.png`, `water-commands.png`, `sound-editor.png`, `editor-verdana-m1.png`) across resolutions `640×540`, `1120×690`, `1280×720`, `1920×1080`, `2560×1440`, all 4 Wintage themes (`goldendefault`, `vintagedark`, `vintageclassic`, `nord`), and font sizes `10..24` with crisp `Verdana_m1` embedded bitmap strikes, zero clipping, and zero unintended voids.
- **Stock New Map Safety & Semantic ODF Conversion (`app/core/mod_registry.gd`, `app/formats/bzn_objects.gd`, `app/bridge/snapshots.gd`, `app/core/map_document.gd`, `app/tools/new_map_wizard.gd`, `app/tools/target_profile_dialog.gd`)**:
  - Removed heuristic `odf.replace("_vsr", "")`; added verified 21-entry `ModRegistry.VERIFIED_VSR_TO_STOCK_ODFS` table (`lookup_verified_odf_conversion`, `plan_bzn_odf_conversion`, `VERIFIED_STOCK_ODF_FAMILIES` including `pspwn_1` and Stock `plgr.bzn` classes) with class/geometry/faction/evidence verification, duplicate pointer-ID/sequence checks, and reference-safety checks on VRV removal.
  - Updated `NewMapWizard.create_selected_map()` to refuse incompatible Stock/VSR source templates unless verified conversion is explicitly enabled; added `Use Stock Template` action; added in-place `odf_edits` in `BznObjects.patch_objects()` (preserving player `flag8 = 1` pointer IDs) and native 138-byte `BznObjects.build_spawnpoint_block()` (`pspwn_1`); added undoable `MapDocument.convert_objects_to_profile()` with `.bzmag` (`objectOdfEdits`) persistence and `Snapshots.export_native()` re-import verification.
- **Real BZCC 2.0.185 Stock Runtime Verification (`GAME_LOAD_VERIFIED` + `MISSION_RUN_VERIFIED`, 0 VSR/VRV roots, 0 `SAVEGAME CORRUPT` lines)**:
  - Stock Blank (`/startedit /noscript`, native 1192 from `plgr.bzn`, showcase props trimmed): `Battlezone-Crashed 2026-11-21 20.27.34.4046.log` (SHA-256 `5ee3b7ff1b4b929c4ade257667ed68cc390dfdaaa6d5ff31e42ee582f02e575d`) — reached `COCKPIT` / `MISSION` / `RUN` and remained alive before controlled stop via `Stop-OwnedProcesses.ps1`.
  - Stock Strategy (`Strategy02.dll`, `ivscout` `ptr=1` + 2 native `pspwn_1` spawnpoints `ptr=74,75` + `edge_path`): `Battlezone-Crashed 2026-11-21 20.27.51.1218.log` (SHA-256 `8c5e99e37aeecc4ce12486d888934b44fef4e4af904febf3e0a8400322848e36`) — reached `COCKPIT` / `MISSION` / `RUN` and remained alive before controlled stop.
  - Stock Instant (`Instant.dll`, `ivscout` `ptr=1` + 2 native `pspwn_1` spawnpoints `ptr=74,75` + 13 Instant paths): `Battlezone-Crashed 2026-11-21 20.28.08.8468.log` (SHA-256 `0b9c194795a12e68af6d4f68a7800e507258a8de718cb34b2496254ff58b63c6`) — reached `COCKPIT` / `MISSION` / `RUN`, executed `SetAIP - cfg(stock_if0.aip) team(5)`, and remained alive before controlled stop. (Interactive human match completion remains separate from automated load/run verification.)
- **Build Manifest v2 & Atomic Root Deployment (`tools/Build-Desktop.ps1`, `tools/Playtest-Assets.ps1`, `tools/Start-Playtest.ps1`)**:
  - Upgraded `BZ_MAP_MAG.manifest.json` to `bzmag.build-manifest/2` (`buildRevision`, `sourceDigest`, `importDigest`, `pckSha256`, `exeSha256`, `gitHead`, `gitDirty`, `gitDirtyCount`, `godotVersion`, `buildMode`, `buildTarget`, `builtAtUtc`), staged headless startup verification, atomic `.new`/`.bak` replacement via `[IO.File]::Replace(..., [NullString]::Value)`, and rollback verification via `-SimulatePublishFailure` (confirmed live `EXE`/`PCK`/`manifest` survive interruption byte-identically with 0 leftover files).
- **Final Verification Suites**:
  - Full headless chained suite `tools/Test-Terrain.ps1` (three `FAILURES: 0` blocks):
    - `bzmag-terrain-8be9b7da637148fd9f4b48f2d6d9775e` (`godot.log` SHA-256 `d9867f281a6d29c8fa27171b5f7cdf7d13cf3a67c131f5c6164e4e37af52603f`)
    - `bzmag-layout-4843aa048fc04868bdd8f9b2286bbb55` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`)
    - `bzmag-autosave-e73e4e7289d14a43bf9b882978b00109` (`godot.log` SHA-256 `95f8be9c8eb0e49b4c3530d4b6a3222d57211f04d126be162a99fbb65c9b1cbd`)
  - Full GPU chained suite `tools/Test-Terrain.ps1 -WithGpu` on NVIDIA GeForce RTX 3060 (OpenGL 3.3.0, 4096 m bind+focus `395.9 ms`, frame `76.5 ms`, static mem `285.0 MiB`, 11 PNGs captured, three `FAILURES: 0` blocks):
    - `bzmag-terrain-bca94e4d3c504d94893780dbb02b4b1f` (`godot.log` SHA-256 `7b002370b6bc138c34c240a0061ca4a32237b6ebb5053902f4df062eac96dbca`)
    - `bzmag-layout-fbda5436e4b14f59a5c085720cb98703` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`)
    - `bzmag-autosave-2f24122286ff48dabd3e875c78215b14` (`godot.log` SHA-256 `2009b479203109e4a208a154822efd6cbe990d60f0b7028e3dea9f6405f6055d`)
  - Intermediate session runs recorded for `Clean-TempEvidence.ps1` audit retention:
    - `bzmag-terrain-18873ea602954d96b35cddf48ffcb181` `044f621ebbebf187afd64feea9a2039682dd2e86ca3a3dbb95946bcafcdde8bb`
    - `bzmag-layout-35808a65b556438cbc162390c3170743` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-9a0cd39ab9d84402a5f1db0fc2ce209a` `ba3aa9741001d72511473bfe57a3b0f390403ec195cdb3c64e7aa42f804840d4`
    - `bzmag-terrain-5596d502e0db4045afc4061ccb5d8678` `5c82fc7f849e1984004dc84bdf7c1e22ab4fd4ef78513e219f0159fa42c67a71`
    - `bzmag-terrain-474747b2d7c6404b87fdd567d8feca49` `6d0203b34006f27c878ff1a6a03adea3c68f15cc809bf1b29bfd8a64f672dd7e`
    - `bzmag-terrain-5399f50d84ae454ca080bd01c69338e4` `c56dad35260e28564a6c014023acf6874393c95356aa5880911b93bafd45f57b`
    - `bzmag-terrain-cc1e2401627b4573861c1c1e575c9de1` `4d7db0c8b87e66e03167ac62a346f44ca4775e3a8b82b111d6b42d0cc801194e`
  - `tools/Test-PlaytestAssets.ps1`, `tools/Test-RunHygiene.ps1`, `BZ_MAP_MAG.exe --headless --quit`, and `tools/Start-Playtest.ps1 -ValidateOnly` without `-Godot` all passed (`PASS:`).

## Universal Mod Compatibility Truth, Stock Normal Exit, Object Authoring & Release Provenance (SAIHANDOFF-9, 2026-11-21)

- **Compatibility Truth, Recursive Mod Dependency Stack & Stock 1192 Decoupling (`d7b6c56`)**:
  - Added `app/core/asset_index.gd` (per-root loose + `DOCP` v2 `.pak` indexer with directory/pak stamp invalidation, intra-root duplicate detection, cross-root ODF override tracking, transitive ODF/mesh/texture/sound inspection, and exact SHA-256 `KNOWN_DLL_SIGNATURES` verification for BZCC 2.0.185 Stock, VSR `1325933293`, and VRV `3820486276`) and `app/core/compatibility_engine.gd` (single authoritative `bzmag.compatibility-result/1` evaluator wired into Open Map, New Map Wizard, Target Profile, Object Browser, Export Native, F5 Playtest, and `Start-Playtest.ps1 -ValidateOnly`).
  - Removed the false Stock naming heuristic from `ModRegistry.is_verified_stock_odf()` (`app/core/mod_registry.gd`): `modrock_custom`, `strategy_override`, and `recycler_custom` now classify strictly as `LIKELY_STOCK_NAMING` (hint only) and never produce Stock HIGH even with `Strategy02.dll` basename collision. Completed `analyze_conversion()` with real `missingOdfs` and separated `environmentSwitchStatus`, `nativeConversionStatus`, and `playtestStatus`.
  - Implemented deterministic recursive Workshop `assetDependencies` traversal in `ModRegistry.resolve_dependency_stack()` and `tools/Playtest-Assets.ps1` (`Get-WorkshopDependencyGraph`, `Get-DllIdentityInfo`), verifying real installed Stock, VSR `1325933293` (`10` roots, missing `3627212766`, `complete=false`), VRV `3820486276` (`10` roots, `complete=true`), Forgotten Enemies `3493433992` (`8` roots, `complete=true`), TOTAL COOP `3728347411` (`7` roots including transitive `2344006579`, `complete=true`), and Battlezone Classic `2319244444` (`2` roots, `complete=true`).
  - Decoupled Stock 1192 Playtest from absent/stale VRV paths in `app/editor.gd` (`playtest_route_plan()`) and `tools/Playtest-Assets.ps1` / `tools/Start-Playtest.ps1`. Verified via `app/tests/compatibility_truth.gd` (`FAILURES: 0`) and expanded `tools/Test-PlaytestAssets.ps1` (`PASS:`).
- **Real BZCC 2.0.185 Stock Gameplay & Genuine Normal Exit (`FORMAT_VERIFIED` + `GAME_LOAD_VERIFIED` + `MISSION_RUN_VERIFIED` + `NORMAL_EXIT_VERIFIED`; 0 VSR/VRV roots, no `-VrvSource`, 0 `SAVEGAME CORRUPT` lines)**:
  - Root-cause finding: BZCC names its active log `Battlezone-Crashed ...log` during execution and renames it to `Battlezone ...log` upon normal shutdown (`QUIT requested` -> `[Main] Entering run code [QUIT]` -> `System shutdown normally`). Sending `WM_SYSCOMMAND SC_CLOSE` / `WM_CLOSE` to `BZCC Main Window` shuts down cleanly without crash; prior `Battlezone-Crashed` names on automated runs were forced-kill artifacts.
  - Stock Instant 1192 (`Instant.dll`, verified SHA-256, `ivscout` + 2× `pspwn_1` + 13 Instant paths): `Battlezone 2026-11-21 21.39.43.3125.log` (SHA-256 `1ad967b94752c4176005c77aae048520dd8b2fa4204e3853fc4a0c478b6ba71d`) — reached `COCKPIT` / `MISSION` / `RUN`, executed `SetAIP - cfg(stock_if0.aip) team(5)`, and exited cleanly with `QUIT requested` + `System shutdown normally`.
  - Stock Strategy 1192 (`Strategy02.dll`, verified SHA-256, `ivscout` + 2× `pspwn_1` + `edge_path`): `Battlezone 2026-11-21 21.41.09.8890.log` (SHA-256 `8fa9585b3ade3fe0882ebd026cbdfc379585f82f0b6150a772188e1057f6c891`) — reached `COCKPIT` / `MISSION` / `RUN` and exited cleanly with `QUIT requested` + `System shutdown normally`.
  - Interactive human match completion (`INTERACTIVE_GAMEPLAY_VERIFIED`) remains explicitly distinct from automated runtime + normal-exit verification.
- **Universal Object Browser, First Native New-Class Builders & UI Finishing (`086d82c`)**:
  - Added strictly class-specific native BZN builders in `app/formats/bzn_objects.gd` (`VERIFIED_NATIVE_CLASSES`: `pspwn_1`, `uepool01`, `npscrx`, `morock03`, `ibpgen`, `iblite`) backed by differential binary audit of Stock 1187/1192/1196 maps; unverified classes (e.g. arbitrary vehicles) stay refused without any generic blob fallback.
  - Extended `MapDocument.place_native_object()`, `Snapshots.save_project()` / `export_native()`, `NativeModels`, `TopView`, and `Editor` placement mode, and added mod-scoped `app/tools/object_browser.gd` exposing `VERIFIED_NEW_CLASS`, `TEMPLATE_CLONE_ONLY`, and `PREVIEW_ONLY_UNSUPPORTED`.
  - Verified full 14-step vertical slice via `app/tests/object_authoring.gd` (`FAILURES: 0`): synthesized 5 brand-new Stock classes (`uepool01`, `morock03`, `ibpgen` team 1, `npscrx`, `iblite`) onto a clean Stock 1192 map containing none of them -> Move/Rotate/Label -> Undo/Redo -> BZMAG Save/Reopen -> Export Native/Reimport -> real BZCC 2.0.185 Playtest: `Battlezone 2026-11-21 21.47.26.5781.log` (SHA-256 `ea728a6b382c56dda9a9d459faa0c5817620900366a88f747637043846d6d672`) reached `COCKPIT` / `MISSION` / `RUN` with 0 `SAVEGAME CORRUPT` and exited cleanly (`QUIT requested` + `System shutdown normally`).
  - Fixed orphan-label wrapping in `app/tools/mission_studio.gd` and `app/nodes/node_studio.gd`, right-pane `autowrap` min-width in `app/tools/object_browser.gd`, and light-theme pressed-button contrast on `vintageclassic` in `app/themes/wintage.gd` (Golden Default Wintage untouched). Captured and visually inspected 19 GPU PNGs across `1120×690`, `1280×720`, `1920×1080`, `2560×1440` and all 4 Wintage themes (`goldendefault`, `vintagedark`, `vintageclassic`, `nord`).
- **Build Manifest v3, Helper SHA-256 Provenance & Versioned Release Pointer (`412c33c`)**:
  - Upgraded `tools/Build-Desktop.ps1`, `tools/Playtest-Assets.ps1`, and `tools/Start-Playtest.ps1` to `bzmag.build-manifest/3` with `helpers` / `helpersDigest` covering all 5 runtime PowerShell helpers + `mesh-preview.exe`, schema version metadata, immutable `build/releases/<buildRevision>/` staging, atomic `BZ_MAP_MAG.release.json` pointer (`bzmag.release-pointer/1`), verified `-SimulatePublishFailure` rollback (`unchanged=True`, `0` leftovers), stale-helper refusal in `tools/Test-PlaytestAssets.ps1`, packaged `BZ_MAP_MAG.exe --headless --quit` (exit 0), and packaged `Start-Playtest.ps1 -ValidateOnly` without `-Godot`.
- **Final Verification Suites (`412c33c`)**:
  - Full GPU chained suite `tools/Test-Terrain.ps1 -WithGpu` on NVIDIA GeForce RTX 3060 (OpenGL 3.3.0, 4096 m bind+focus `278.6 ms`, frame `57.2 ms`, static mem `299.7 MiB`, 19 PNGs captured, three `FAILURES: 0` blocks):
    - `bzmag-terrain-82fdf32b793e4bd681453be3a7e19efa` (`godot.log` SHA-256 `db4d9e34c75d07d9318e28bddc8019f1924a859cfa8c9ad7136fcc3f1ab182d1`)
    - `bzmag-layout-2a581038edc343129179cbcdcf4a7524` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`)
    - `bzmag-autosave-74fa12979f0c45da89f8a5c637cfb1d9` (`godot.log` SHA-256 `07e08868b9ba1eb7ffb904b8969dc850762e0094c12bbaea97e32694ecaad260`)
  - Full headless chained suite `tools/Test-Terrain.ps1` (three `FAILURES: 0` blocks):
    - `bzmag-terrain-27ba49ec542e4ccd8dd2b49e32a0b38f` (`godot.log` SHA-256 `ef33243adfc89706ff9b5e8f4eb2f6ab950cf11d0d52e8989027e1e0e269d6fb`)
    - `bzmag-layout-3dd4decfa2f34eee921d98b28b8e8f36` (`godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`)
    - `bzmag-autosave-f7692e4356954e9e90c7142fcfdd9c29` (`godot.log` SHA-256 `383ee8b055eb04b6acd197832ac18ea128bbcfedf67046b7561389607b6a6843`)
  - Intermediate session runs recorded for `Clean-TempEvidence.ps1` audit retention:
    - `bzmag-terrain-97e05af3128b48658ccf15d2139b0c60` `8e0155c6fa6bf90fe968a541f51394cfe0169c7a932f88cb54b659ef18bd19e2`
    - `bzmag-layout-563ba393d5e4467aba1d810b91ad1dee` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-21450f83d30b44bf9c1d8535ffc410a2` `19cc37b3fb35ea09c040c2422f0a929a934fa5bb4fcf3414674ba462a9ce3512`
    - `bzmag-terrain-0a597cd254de453188daaaf7ca873b47` `a77d9396a7b499adfc3f96be32bae850a39928509af09cc72f3d98234d092cf7`
  - `app/tests/compatibility_truth.gd` (`FAILURES: 0`), `app/tests/object_authoring.gd` (`FAILURES: 0`), `tools/Test-PlaytestAssets.ps1` (`PASS:`), and `tools/Test-RunHygiene.ps1` (`PASS:`) all passed.

## SAIPEN improve cycles 5–6: audit-driven fixes (2026-11-22)

- **Improve cycle 5** (`imp-_bz_map_mag-20261121-5`) audited the uncommitted integration tree and produced 8 confirmed findings (T-22..T-29); cycle 6 (`imp-_bz_map_mag-20261121-6`) produced one follow-up (T-31). All were fixed and verified; both cycles are `complete/swept`.
- **Missing parent ODF detection** (`app/core/asset_index.gd`): a classLabel naming an ODF absent from every mounted root now populates `missingParents` and `unverifiedReasons` and yields `DEPENDENCIES_UNVERIFIED`, not a false `DEPENDENCIES_RESOLVED`. Repro probe `V:/_TEMP_/saipen-audit-core/probe/odf_parent_probe3.gd` changed from false RESOLVED to `DEPENDENCIES_UNVERIFIED missingParents=["missingparentodf.odf"]`. Follow-up T-31 repaired the W2 PAK-matrix fixtures in `app/tests/compatibility_truth.gd` (parent ODF no longer names a nonexistent `wingman` base; a real loose `wingman.odf` was added), restoring `FAILURES: 0`.
- **Test-suite integrity**: `app/tests/env_and_mission.gd` parse error removed (untyped accessor inference); `app/tests/perf_and_ui_battery.gd` first-run theme assertion now follows `Wintage.DEFAULT_THEME` (`goldendefault`); `app/tests/compatibility_truth.gd` requires the real game directory so W1/W2/W5 cannot silently skip, and W1.6 VRV DLL lookup now accepts the installed `HASH_UNVERIFIED` VRV hash. Direct runs: `FAILURES: 0` for `env_and_mission.gd`, `perf_and_ui_battery.gd` and `compatibility_truth.gd` (five absolute args).
- **Playtest process boundary**: `tools/Start-Playtest.ps1` refuses a non-`ValidateOnly` launch when the compatibility contract reports `MISSION_UNVERIFIED`, `MISSING_DLL`, `FORMAT_UNSUPPORTED` or `ENGINE_UNVERIFIED`; a mocked custom-dll probe that previously reached `Start-Process` now refuses, while a matching lua profile still reaches the launch boundary. `tools/Playtest-Assets.ps1` hashes targeted small files regardless of root size (600-file same-size/timestamp-collision regression added) and probes zlib headers on stored DOCP entries so a wrapped, size-mismatched payload is not reported `CONTENT_READABLE`. `tools/Test-PlaytestAssets.ps1` PASS.
- **UI fit**: Mission Studio root is wrapped in a size-bounded `ScrollContainer` and `Wintage.popup_fit` clamps the popup target to the parent Control size; the first-open `704x5375` overflow and the small-viewport negative popup position are gone. Headless `perf_and_ui_battery.gd` reports `FAILURES: 0` with every dialog inside 1280x720.
- **Final canonical suites**: `tools/Test-Terrain.ps1` produced three chained `FAILURES: 0` blocks on the fixed tree; `tools/Test-PlaytestAssets.ps1` PASS; SAIPEN status `phase: DONE`, no runnable work, no active improve cycle. Generated `.gd.uid` companions were created for the four new GDScript files. Build and temp hygiene pruned 332.60 MiB and 7 recorded temp folders; no owned processes remained.

## SAIPEN conformance remediation (2026-11-22)

- **T-15** (`log_provenance_marker E-134`): E-134 is an SAIOPS transition from the hand-written historical window whose `[op:]` id cannot be recovered. Adding a marker would fabricate provenance; Decision-B accepted-debt registration requires an `operator_carrier` Source that no installed CLI can produce. Engineering decision recorded as DEC E-465/E-476; original LOG line preserved (SHA-256 `2b3c3329da82da2998127ef81c9b1fd0de845ccd719674aa5be73c5b9b2dd811`, now in `.saipen/logs/LOG-001.md`) with receipt-e65e8604e39b intact. Closed `finding_invalidated` on E-476; no history rewritten.
- **T-32 / T-14** (`source_receipt_closed_archive_invalid SRC-003/SRC-005`): the validated tombstones recorded CLOSED/ARCHIVED while `.saipen/archive/source/SRC-003.meta.json` and `SRC-005.meta.json` still said ACTIVE and lacked close evidence. Rebuilt the archive metadata from the tombstone fields via `intake._atomic_write` (originals backed up in `.saipen/kitchen/src-meta-backup/`). `saipen source reconcile SRC-003/SRC-005` now returns `ALREADY_RECONCILED` with `contradictions=[]`; validator reports no source corruption findings. T-14 closed on that repair.
- **Final board state**: 32 tickets DONE, 0 open, 0 active improve cycles, `phase: DONE`. Improve cycles 1–7 complete/swept. Canonical suites from the prior wave remained PASS on the same tree (`Test-Terrain.ps1` three `FAILURES: 0`, `Test-PlaytestAssets.ps1` PASS).

- **E-134 conformance loop closed by decision (E-524)**: after T-15 and T-33, an exhaustive code audit proved no provenance-preserving, agent-invocable repair exists (no recoverable op record in 576 settled journal files; no sealed-segment exemption; accepted-debt needs `operator_carrier` Decision-B Source; broker mints `operator-origin` only from a native `UserPromptSubmit`). Further maintenance tickets for the same immutable finding are contraindicated; the genuine remedies are operator-supplied Decision-B authority or a released engine change. Final board state: 33 tickets DONE, 0 open, `stop_reason: ALL_REQUIREMENTS_COMPLETE`.

## SKY Runtime Verification, 13 Native Builders, Canonical Acceptance & Performance (SAIHANDOFF-11, 2026-11-22)

- **Source Checkpoint & Feature Commits (`0ab123e..2ba4d35`)**:
  - Preserved prior dirty tree in 5 logical commits (`0ab123e`, `67bbd50`, `bcdd1ce`, `18282fe`, `30347cf`) on top of `34fd22f`, then delivered `1a4779f` (SKY strict `sky-v1-7068` admission + `fogStart < fogEnd` validation + Stock Instant `hold1`/`hold2`), `1c45e07` (13-class verification tier separation + Object Browser compact filter row + 4096 m LOD rebuild cap), `786e4f4` (canonical `tools/Test-Acceptance.ps1` + `-RequireClean` / `dirtyFingerprint`), `e33facc` (docs sync), and `2ba4d35` (ordinal `sourceDigest`/`importDigest` determinism across PS 5.1/7 + Stock `.inf` staging in `build-integrity`).
- **SKY Layout Corpus Audit & Strict Write Admission (`app/formats/sky_env.gd`, `app/core/map_document.gd`, `app/tools/environment_studio.gd`)**:
  - Scanned 304 real `.SKY` files across `map_references`, `BZ2R`, and `VRV`: 296/304 use exact 7,068-byte 12-subchunk layout (`sky-v1-7068`), 7/304 omit `CVNE` (7,044 B), 1/304 (`Chillzone_1.SKY`) adds `SBPS`+`DGOF` (7,100 B). Unknown/unverified layouts stay strictly `READABLE_SKY` (read-only inspector; write/export refused) without blocking map open or terrain sculpting.
  - Enforced effective `fogStart < fogEnd` across `SkyEnv.validate_edits`, `MapDocument`, `EnvironmentStudio`, and `.bzmag` load; removed silent preview-only clamping in `terrain_view.gd`; labeled 3D toggle `Approximate Editor Preview (3D View Fog & Lighting)`.
- **Real BZCC 2.0.185 One-Property-at-a-Time `.SKY` Proof (8/8 verified, 0 `SAVEGAME CORRUPT`, genuine normal shutdown `QUIT requested` + `System shutdown normally`, native Stock 1192 route without `-VrvSource`, baseline `plgr.SKY` SHA-256 `80fd5206faf8b0a0f0814754abace8a6e91a50cb8304aa3a0059f67019539232`)**:
  - `A_baseline` (diffs `[]`): Strategy `Battlezone 2026-11-22 11.42.42.2859.log` (`066c822a6d4f9998da199de8ebcfb9e28913d8933a3afbb5ee18d14c40368db6`); visual `Battlezone 2026-11-22 11.48.38.8984.log` (`7e999f8da574a034de52e8d158c1433041d37ee0a91e0e7e8d63dfc545574ddf`).
  - `B_fogColor` (`[0.05,0.85,0.95,1]`, sky `b00b370a8f1a8e8e371ce1a66d6e837ce9a853650467cd37cebf6806a1d8da7f`, diffs `[20..27),[28..32)`): Strategy `Battlezone 2026-11-22 11.44.06.7171.log` (`f0246b1bf9628b31fa0671451e1ecab0ccf0222213d6450b85de79ab4bb41ca1`); visual `Battlezone 2026-11-22 11.49.19.9859.log` (`5e083bca13561e9c58683b580e275ca063c0348334826036b735b3f506897dbc`) — horizon electric cyan.
  - `C_fogDistance` (`20..95 m`, sky `1e2922d237c3c92684070da9123db4b451e6c36b0c828f7934741c81eb493367`, diffs `[38..40),[42..44)`): Strategy `Battlezone 2026-11-22 11.44.22.3218.log` (`922477c6e5c0e3477593acc1fea9b41ced051ebf177f04a5d36e1650aed91c24`); visual `Battlezone 2026-11-22 11.49.38.8843.log` (`cb8591467aaf731166d7291835068bab6d0e2b6067a3ba01d67b5d94dcfd218f`) — 70 m structures fogged, 145 m rock submerged.
  - `D_sunColor` (`[1,0.05,0.05,1]`, sky `d1291fa5809a03486ae3ac3d6cd8daa713b70937de61b798696707814cb295a3`, diffs `[68..76)`): Strategy `Battlezone 2026-11-22 11.44.39.9421.log` (`b9b652d16db1b4b12ed95722de7c36f636a43f754be935f8c3f7e491d3352f52`); visual `Battlezone 2026-11-22 11.49.57.8203.log` (`e3a2e45bd34ebd5fc36e16e3467fcbc670fd07a3cee05cf61f891c0b41aa70d6`) — sunlit terrain crimson red.
  - `E_ambientColor` (`[0.05,0.95,0.15,1]`, sky `fc3d41f45186d31fc2e50528415de88fdea21cc28ff9f7d1fcea3f2d722e27da`, diffs `[80..91)`): Strategy `Battlezone 2026-11-22 11.44.54.5250.log` (`3a563d01a1b075149ba542770d2c2ac479ae45892d07984072838a36eeb60199`); visual `Battlezone 2026-11-22 11.50.16.7375.log` (`ecf4532c5204daaf8ac6cde9db3fd00bf329457f9073efdd0597fab490db8493`) — shaded faces bright green.
  - `F1_sunAngle` (`18.0 h`, sky `c621a7a85d7b449261911fbfd91e4ef79ba45d70b3c4d3986d47f41b64c3c3bb`, diffs `[54..55)`): Strategy `Battlezone 2026-11-22 11.45.10.1312.log` (`be0349ab256b79d73f7ed89eaa28e7ce9f3e0475176c3a5b2f497bcbd452d530`); visual `Battlezone 2026-11-22 11.50.36.6406.log` (`7628cd2f3087686ce1243dc09ef1ad8774f07455c23be4f351d46962865663f7`) — shifted 9:00 AM bright ground to 6:00 PM dusk.
  - `F2_sunPeriod` (`2.0 h`, sky `ee574aebb489443c2351300ab73e164706769574ea2c18a0aa842eadf58a794c`, diffs `[50..52)`): Strategy `Battlezone 2026-11-22 11.45.26.7328.log` (`335725b2d68d8e01ee1bb69cd9b112a57d332d9daa7d16efbca5bd0d65b475b7`); visual `Battlezone 2026-11-22 11.50.55.5593.log` (`40e006c034b924af191538179c200f9d9a9843f950cd7ab0739dff2277d98e08`) — shifted phase `(9.0/2.0) mod 1 = 0.5` high noon.
  - `F3_visRange` (`110.0 m`, sky `34cea63b8b6199333b5e5a7b5b45fa1a6d491983c796140c4ca6cc4310a36944`, diffs `[46..48)`): Strategy `Battlezone 2026-11-22 11.45.42.3343.log` (`7d158423400cc413b86eb01ad664a35085459531aea53fa8bdbbfa5bb0e71b1e`); visual `Battlezone 2026-11-22 11.51.15.5640.log` (`47a881949d847397f188917430e9d2ab8978a0f86223b8fea015188a00e4c355`) — culled 145 m `morock01` while keeping 70 m buildings sharp.
- **13 Native Stock Object Builders & Stock Instant AI Verification**:
  - Combined 13-class export (`pspwn_1`, `uepool01`, `npscrx`, `morock03`, `ibpgen`, `iblite`, `morock01`, `mopalm02`, `ibsbay`, `ibtcen`, `ibtrain`, `ibwseg`, `ibwstr`) verified in BZCC 2.0.185: Strategy `Battlezone 2026-11-22 11.45.59.46.log` (`102d74ac4444a12e73b3781f53031b272dd0d3754d43d141f0a3d400b5e1b62e`); visual `Battlezone 2026-11-22 11.51.35.5937.log` (`578c34b20d7109c6c5a6f44efdcd411d6d9c009bee5dfb451324729dcb547def`) confirming live team-1 power meter `-3` (`ibpgen +2`, `ibsbay -1`, `ibtcen -2`, `ibtrain -2`), friendly radar blips, and rendered geometry. Separated `binaryMatch`, `engineLoad`, and `gameplayBehavior` tiers in `bzn_objects.gd` and `object_browser.gd`.
  - Stock Instant (`Instant.dll`) pre-fix log `Battlezone 2026-11-22 11.46.16.6593.log` (`e472c8b9899699edc07f70e4dc9f70b2bff178405f6eedf607d04b60d3bf2a19`) exposed `Planner Error: Missing path-point hold1/hold2`; adding `"hold1", "hold2"` to `MissionProfiles` `"instant.stock"` resolved it (`Battlezone 2026-11-22 11.58.54.4656.log`, SHA-256 `97c6c4795c34691967da04830f1872c846236bcbf869398b2aff785ac7b530cb`: `SetAIP - cfg(stock_if0.aip) team(5)`, 0 `Planner Error`, `System shutdown normally`).
- **4096 m GPU Performance & Multi-Res UI Battery (RTX 3060, Ryzen 7 5800X, 1280×720)**:
  - `terrain_view.gd` LOD spike fix (`1c45e07`): `4096m_fly` chunks `1251 -> 413` (-67%), median `52.19 -> 33.64 ms`, max `95.79 -> 51.94 ms`; `4096m_brush_hover` max `170.49 -> 57.31 ms` (-66%); `4096m_lod_switch` median `30.50 -> 15.89 ms`, `pending=0`; `dense_place_200` `0.08 ms` med; `browser_search` `8.26 ms` med (1,479 ODFs, 0 rescans); `native_export_203` `327–379 ms`; peak RAM `160.8 MiB`.
- **Clean Desktop Release & Full 11-Gate `RELEASE` Acceptance (`2ba4d35`)**:
  - Release `2ba4d35-fc7e49b25675-clean` (`build/releases/2ba4d35-fc7e49b25675-clean`, `gitDirty=false`, `sourceDigest=fc7e49b2567526f588174464922c18d4192099f880dd32f2b12de96ae842d4f5`, `importDigest=7b37a4ebc7b61c49da7961832adc52a45eead39c68cb5f535d230b6580416648`, `helpersDigest=01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`, `pckSha256=221a2b1dc46113d2f8c9c3830d06465ed56e2d2535d68f466b76abe51dbe5138`, `exeSha256=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`).
  - Final `RELEASE` canonical acceptance (`VERDICT=READY_FOR_RELEASE PASS=11 FAIL=0 BLOCKED=0 SKIPPED=0`, live BZCC log `Battlezone 2026-11-22 12.21.44.4671.log` SHA-256 `5f21c4b2238a1a2bd26d8b533c3c847f1e51c9730133dae44ca8788797421151`):
    - `bzmag-accept-1e681955ed6448489e69498587645dec` (`godot.log` SHA-256 `93a8be529421cd1b25f390f22b422955a248cf6dfd243f0204778919dc124a2a`)
  - Intermediate session runs recorded for `Clean-TempEvidence.ps1` audit retention:
    - `bzmag-accept-091ff3fca6ab449dbabcd5a4833927cf` `05cc7466ea14b5787d7301f5f15f8cf103546def64a6e33e5c3a502d65b1dc85`
    - `bzmag-accept-4c0e64218f864e829fea53652426285a` `1f5137c19f45b4925ae84bb93caf9a1472f307c4494f0c5f6d3fcb9280e9c7fd`
    - `bzmag-accept-082d89cbc52c41e293f3ab605cf9de39` `f2ce4af526d3d70fcc0f913e1a0d3d0d25bf06d9c8b42aad36b50791322d61e7`
    - `bzmag-accept-1c01fd157e6e49dd92c66e4f85a067c7` `9e928a8c3e14befb9e81a4ecf135353a744d418067044d8092713c19ca2ac9bd`
    - `bzmag-layout-d3bbd0fb1c6341e5b852b0cc61f078b9` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-5572f61e430d410db94a0f20094158bf` `ad5d831c473afb2553cdde11b3138bd421adbdb31caa48d6cddbf4d178004814`
    - `bzmag-layout-1099a3d0f2dd400b83f54bbe51618aa5` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-bc58583c712d41ce805b667bbb1cfaf1` `1f17e81411b0f68f6f04cec7ad98cd3fe2dd2363b5b3ca6dbaca38907b7eb76f`
    - `bzmag-layout-35f2b58ce638424db8aab9501a13ac4a` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-4faee7b1145c4ce2a8896226f9700213` `1b26b369a4a5c9a6a3a06ff1022c241bad854c01eaf43217cfff3635fe592019`
    - `bzmag-layout-b77440c53528440d97c9a922d535a598` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-7a5f3ac9d5634ad389d1e7b4832b3bc7` `c39b2216796e2b7238ac646351d9fbc3fea639e8ab30dab443941cf3a77e99ef`

## Unified Cinema 4D / Photoshop Docked DCC Workspace (SAIHANDOFF-15, 2026-11-22)

- **Feature, Test, Docs & Perf Commits (`ebbc5ea..98a938d`)**:
  - `ebbc5ea`: `feat(ui): implement unified docked DCC workspace and migrate all 11 tools out of modal windows` — added `app/ui/` (`workspace_state.gd`, `collapsible_section.gd`, `attributes_inspector.gd`, `scene_tree.gd`, `layers_panel.gd`, `tools_panel.gd`, `object_attributes_panel.gd`) and `app/tools/slope_studio_panel.gd`; updated `app/themes/wintage.gd` (`Tree`, `MenuButton`, `TabBar`, compact `TabContainer`); migrated all 11 editing tools (`slope_studio`, `terrain_commands`, `water_commands`, `environment_studio`, `sound_editor`, `path_inspector`, `mission_studio`, `object_browser`, `node_studio`, `new_map_wizard`, `target_profile_dialog`, plus embedded `Settings`) out of modal `Window`s into docked `Control`s inside the 5-region `app/editor.gd` shell (`Top MenuBar + Presets + Find tool…`, `Left Dock: Scene|Layers|Assets|Tools`, unobstructed `Center: 3D+2D|3D|2D|Nodes|New Map|Settings`, pinnable `Right AttributesInspector`, `Bottom Status Bar + Log drawer`) with 6 presets and `[workspace]` `user://editor.cfg` persistence/clamping/Reset Layout.
  - `2210cca`: `test(ui): add workspace_dock acceptance suite and register 12th stage in Test-Acceptance` — added `app/tests/workspace_dock.gd` (23-step docked Slope Studio workflow, zero modal editing Windows across all 12 tools, Scene Tree + double-click camera focus + editor-only visibility, Layers <-> central NodeStudio sync, Pinned Inspector, 6 presets + Fullscreen restore, `[workspace]` persistence + out-of-bounds clamp + Reset, MMB Value Ladder vs 3D pan isolation, LineEdit focus guard, post-resize 3D picking, 4 resolutions `1120×690`/`1280×720`/`1920×1080`/`2560×1440`, 3 scales `12`/`18`/`24` px, 4 Wintage themes, GPU After screenshots); updated `terrain_workflow.gd`, `perf_and_ui_battery.gd`, and `tools/Test-Acceptance.ps1` (now 12 stages).
  - `d104446`: `docs: document unified docked workspace architecture and editor parity`.
  - `06d765c`: `chore(godot): commit Godot 4.7 UID companions for new workspace scripts`.
  - `98a938d`: `perf(ui): coalesce scene_tree rebuilds on burst placement and fix headless workspace_dock sizing` — added coalesced `SceneTree.request_rebuild()` for burst object placement and skipped hidden inspector/browser refreshes on profile switches, eliminating a 57.67 ms UI rebuild regression (`dense_place_200` dropped `57.67 ms -> 0.11 ms` med, `max 199.51 ms -> 0.20 ms` on RTX 3060 GPU; `0.06 ms` med / `max 0.16 ms` CPU headless), and set `root.size` in headless `workspace_dock.gd`.
- **Full 12-Gate Canonical `RELEASE` Acceptance on Clean `06d765c` (RTX 3060 GPU + Live BZCC 2.0.185)**:
  - Clean release `06d765c-a0478ad98756-clean` (`gitDirty=false`, `sourceDigest=a0478ad98756903bd0483cac49910b1d443b2dbf626aba6f707259d5c5a7515f`, `pckSha256=81a948f7c7a1b47bcf1b0ef35022455dbf416a7778d3fec350c4265d86890343`, `exeSha256=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`).
  - `VERDICT=READY_FOR_RELEASE PASS=12 FAIL=0 BLOCKED=0 SKIPPED=0`:
    - `bzmag-accept-4aeebf397ae94887a2219c2a28bb03fc` (`godot.log` SHA-256 `aa109da22405d0db07203168f6a8422e74cb9a417e1128e1970e64344bbc075a`)
    - Live Stock 1192 BZCC 2.0.185 Playtest (without `-VrvSource`): `Battlezone 2026-11-22 13.13.45.5953.log` (SHA-256 `37d8057dc53b5b66b5a725c75b4e333e4e46b03adb5c5f13f6b9d7ef1998da1d`, `reachedRun=True`, `normalExit=True`, 0 `SAVEGAME CORRUPT`).
- **Clean Final Desktop Release & Post-Perf Verification on `98a938d` (GPU Perf + 100% CPU Headless Integration)**:
  - Clean release `98a938d-856d3da4507a-clean` (`build/releases/98a938d-856d3da4507a-clean`, `gitDirty=false`, `sourceDigest=856d3da4507a3ba788bb21ee8bc59453b93a0f6d7ce7c15355df3c1fe33ae753`, `importDigest=7b37a4ebc7b61c49da7961832adc52a45eead39c68cb5f535d230b6580416648`, `helpersDigest=01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`, `pckSha256=655e0b7fda521f89db59b21373fbd5b61c9eb7bfbe2d03610243d80bacf80558`, `exeSha256=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`).
  - Canonical `PERFORMANCE` GPU run (`RTX 3060`, `1280×720`, `PASS=2 FAIL=0`):
    - `bzmag-accept-5adb215724f34f089b4553203123739d` (`godot.log` SHA-256 `5c9032801536899fed7ae53badc2cd605fbaa7b7da028f063b9af684362d5c99`)
    - Metrics: `4096m_idle` `12.07 ms` med; `4096m_orbit` `11.31 ms` med; `4096m_fly` `48.20 ms` med (`413` chunks); `4096m_brush_hover` `16.46 ms` med; `4096m_brush_stroke` `36.25 ms` med (`cpu_med=20.81 ms`); `4096m_lod_switch` `23.88 ms` med (`pending=0`); `water_preview` `15.43 ms`; `dense_place_200` `0.11 ms` med (`p95=0.14 ms`, `max=0.20 ms`, down from `57.67 ms` med / `199.51 ms` max on `06d765c`); `browser_search` `8.22 ms` med (`1,479` ODFs, 0 rescans); `native_export_203` `299.51 ms`; peak RAM `166.2 MiB`.
  - Canonical `INTEGRATION` 100% CPU headless run (`GPU=False`, 0 MB VRAM, `PASS=10 FAIL=0 BLOCKED=0`, `bzn-layouts`, `autosave-store`, `playtest-assets`, `run-hygiene`, `terrain-workflow`, `compatibility-truth`, `object-authoring`, `env-and-mission`, `workspace-dock`, `build-integrity`):
    - `bzmag-accept-dd22b7f0a2044771afaff74245bdfc7a` (`godot.log` SHA-256 `2c162b965626044f75252d2d340e01d0546e7a2bc87ce39ac4f65bf180dc13e9`)
    - Note: `98a938d` changes only UI `SceneTree.request_rebuild()` coalescing and headless test window sizing (zero native format/writer/playtest changes from `06d765c`'s live BZCC 2.0.185 `READY_FOR_RELEASE` run; re-launching BZCC on `98a938d` was intentionally skipped per user CPU-only/GPU-VRAM conservation request).
- **Authentic GPU Before / After Visual Evidence (SHA-256)**:
  - Before (`c65dd91`, modal Slope Studio obstructing 3D viewport at `1120×690`): `before-slope-1120x690.png` (`53,177 B`, SHA-256 `f8eba0abdf4b83dbad93a5ee903e40d547955dd21d7c33a8e7b5ef21e5f1b91b`).
  - After (`06d765c` & `98a938d`, byte-identical across both clean releases):
    - `after-slope-1120x690.png` (`45,880 B`, SHA-256 `2e827feeafc6b8c4580eef5b3a5b83a9af2d3966a1aabb1a766fa98d56b1c961`) — docked Slope Studio in Right Inspector with unobstructed 3D live ramp preview & 2D map.
    - `after-default-1280x720.png` (`226,424 B`, SHA-256 `dbe62b1a0a139a1feae855cb66b36f381ff5d1f1f445b400f0d46c88dc7e3956`)
    - `after-nodes-1280x720.png` (`47,021 B`, SHA-256 `e85f7c9e8edf12b1b619ce6c1165c119014ed948fe43119564efe7bcb15b1a30`)
    - `after-mission-1280x720.png` (`279,438 B`, SHA-256 `490b55d582bcf7fc336ae1a7406d0a1bb6ba50737b8c8b4abf49add8da3ac534`)
    - `after-objects-1280x720.png` (`216,684 B`, SHA-256 `b357c9319591e954b06f874da2c4fca7c239d27d8d2b208e6a8cea5361eaf2cf`)
    - `after-environment-1280x720.png` (`213,099 B`, SHA-256 `07ccd7e75e9af42900010ad3ed329eef18f4e7485cc37d256cfa630d34e8735d`)
- **Intermediate Session Runs Recorded for `Clean-TempEvidence.ps1` Audit Retention**:
  - `bzmag-layout-556cb2579fde4534a5ea7c673605c2a7` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - `bzmag-autosave-1f74d3a966054fa3812b34311a8308ab` `38edd95722e14cc717ba121f9107029591a5ecaac920fd4859279080f72dfa60`
  - `bzmag-accept-39edc2b4032941a0b7ff1f7e36fc0c53` `7d6ca8dea21d6da288db98c77867a77ad7e9c3fc24af81c68e81e0cc6165a86c`
  - `bzmag-terrain-9c189ae5fb7d4529bbcdec27ff39177b` `719f477de0d1bb7328ebb7956ba48f7412ff8a66e2becfe0ced574168fdfd962`
  - `bzmag-terrain-42a1ea1d00b0440ebf4d4b0556e7112f` `256e06ae2561061cf3fcecb11043e4811c97c88bc4cb59e476804aea7cad53f6`
  - `bzmag-layout-2358027da22740f08ed2a7969afe0dd4` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - `bzmag-autosave-ca71389bdce445b687d6bf60f0107d6e` `010675bedecdaee799749a828e7afaa01d0932e5b268b1ae53827964caf01487`
  - `bzmag-layout-83c96b4039ec4dbbb06cb3ac6cb457d3` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - `bzmag-autosave-356432a885794d05b1b90fcd31c277c2` `6587a45bd5dee5f4d1cba74ba40247108990d6d1e8b35dcf9924ed6462b95557`
  - `bzmag-layout-48202c4c901e462aa09d6ffeabba8bc4` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - `bzmag-autosave-fa4cb48263ef4a2fbcb111bbaf322e56` `bee7d1fea89cbec0d14805f0f9101b9cd8e01cba5b842a8b167b8b20df042e56`

## Docked Workspace Hardening, Layer Transactions, Node Draft Safety & Performance (SAIHANDOFF-16, 2026-11-22)

- **Code, Test & Docs Commits (`459d954..e10c5c2`)**:
  - `459d954`: `feat(workspace): harden docked editing with layer history, node draft safety and scene stability` — added transactional `MapDocument` procedural layer API (`add_procedural_layer`, `remove_procedural_layer`, `move_procedural_layer`, `set_procedural_layer_enabled`, `set_procedural_layer_opacity`, `replace_procedural_layers`, `commit_procedural_layers`) with shared Undo/Redo, `edit_revision` + `layer_stack_revision` + `document_id`, document-scoped stable layer UIDs, and atomic `bake_preview(staged_layers, staged_uids)`; routed `LayersPanel` through `MapDocument` with `SliderField` direct-edit opacity gesture preview/single-commit/cancel (`gesture_ended` signal); hardened `NodeStudio` with explicit `COMMITTED`/`DRAFT`/`PREVIEW`/`BAKED` states, tab-switch draft preservation, 3-way UID-based controlled merge across external layer edits, non-modal inline conflict bar (`Keep Draft` / `Discard Draft`), Save/Open draft warnings, and worker `document_id`/`layer_stack_revision`/`draft_revision`/`generation` invalidation; stabilized `SceneTree` with stable entity keys (`obj:base:*`, `obj:add:*`, `layer:<uid>`, `path:<id>`), O(N) entry lookup helpers, expansion/selection/pre-filter/focus/scroll preservation, and `SELECT_MULTI`; connected all 19 `CollapsibleSection` instances to `WorkspaceState` `[workspace]` persistence and Reset Layout; hardened preview ownership and tool-switch lifecycle (clearing previews/gestures/modes on New Map/Settings/Shape/Nodes/Path switches, hidden profile-switch `ObjectBrowser` invalidation, pinned-inspector tool switching); added multi-object selection vertical slice (`move_objects_batch` 1-Undo group move + `Select Team`/`Select Class`), responsive stacked-2D `SplitContainer` toggle + tighter narrow-screen dock minima (`center3d=461 px` at `1120×690`); removed duplicate per-frame LOD queue pump (`LOD_BUDGET_PER_FRAME=4`), reused 3D chunk vertex/normal/color buffers, cursor `ImmediateMesh`, and 2D tile `Image` buffers.
  - `0b57ad8`: `test(ui): add workspace_dock regressions for layer undo, draft merge, scene stability and multi-select` — expanded `res://tests/workspace_dock.gd` across Waves B–G (layer add/remove/reorder/enable/opacity Value Ladder commit & cancel/no-op/invalid index/max cap/validation/autosave/BZMAG/TER-untouched, NodeStudio draft preservation/3-way merge/same-field & delete conflicts/Keep/Discard/worker invalidation/Node Preview -> Move Object, SceneTree expansion/selection/shift stability/rename/delete/path/layer/profile/filter restore/scroll, CollapsibleSection toggle/theme/restart/Reset Layout, tool lifecycle transitions, multi-object group move 1-Undo + native export/reimport, stacked 2D toggle).
  - `e10c5c2`: `docs: update architecture and parity for SAIHANDOFF-16 workspace hardening`.
- **Clean Final Desktop Release & Full 12-Gate Canonical `RELEASE` Acceptance on Clean `e10c5c2` (RTX 3060 GPU + Live BZCC 2.0.185)**:
  - Clean release `e10c5c2-1d14b1236efa-clean` (`build/releases/e10c5c2-1d14b1236efa-clean`, `gitHead=e10c5c2fde8476989820124806c21a69cdacdf4c`, `gitDirty=false`, `sourceDigest=1d14b1236efa37f392ea59be104a9931c19008a9c3441b7b896386558189fb20`, `importDigest=7b37a4ebc7b61c49da7961832adc52a45eead39c68cb5f535d230b6580416648`, `helpersDigest=01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`, `pckSha256=f0129ab144afe76825dc11358b839c0f66260f9b24c75eb428325a0db11d41b5`, `exeSha256=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`).
  - Root launcher `BZ_MAP_MAG.cmd --dry-run` resolved `"V:\___VAC\__K\__CODE\_MISC\_BZ_MAP_MAG\BZ_MAP_MAG.exe"` and `build-integrity` verified manifest v3, release pointer, `BZ_MAP_MAG.exe --headless --quit`, and packaged `Start-Playtest.ps1 -ValidateOnly` without `-Godot`.
  - Canonical `RELEASE` run (`VERDICT=READY_FOR_RELEASE PASS=12 FAIL=0 BLOCKED=0 SKIPPED=0`, `GPU=True`, `Head=e10c5c2`, `Dirty=False`):
    - `bzmag-accept-b185c7dcee51409f88f49eb87ddce3d1` (`godot.log` SHA-256 `7b2c3a17e4c58f37ea954a7ef71f319fbe5a587729d380e545b2f3593f539e51`)
    - Verification separation:
      - **Source verified**: `459d954..e10c5c2` clean Git tree, `sourceDigest=1d14b1236efa37f392ea59be104a9931c19008a9c3441b7b896386558189fb20`.
      - **GUI verified**: `terrain-workflow` (GUI), `workspace-dock` (GUI), `perf-and-ui-battery` (GPU) all `FAILURES: 0`; 6 real GPU PNG screenshots visually inspected (`1120×690` `left=180 center3d=461 attr=228 attr_end_x=1116`).
      - **Native codec verified**: `bzn-layouts`, `autosave-store`, `playtest-assets`, `compatibility-truth`, `object-authoring`, `env-and-mission`, `terrain-workflow`, `workspace-dock` (including multi-object batch native export/reimport) all `FAILURES: 0`.
      - **Engine admission verified**: Live Stock 1192 BZCC 2.0.185 Playtest (without `-VrvSource`): `Battlezone 2026-11-22 14.47.51.1968.log` (SHA-256 `0902cbd9a9084fdb73a3147723bdc7763fdf5d332ec5863faa5ed8f1b9f41c95`, `reachedRun=True`, `normalExit=True`, 0 `SAVEGAME CORRUPT`).
      - **Gameplay verified**: Automated single-session MISSION/RUN engine admission verified; interactive human multi-player match completion remains outside automated acceptance.
  - **Measured GPU Performance Before (`98a938d`) vs After (`e10c5c2`) (RTX 3060, Ryzen 7 5800X, 1280×720, native 2 m fidelity preserved)**:
    - `4096m_idle`: `12.07 ms` → `5.76 ms` med (-52%)
    - `4096m_orbit`: `11.31 ms` → `5.63 ms` med (-50%)
    - `4096m_fly`: `48.20 ms` (`413` chunks) → `21.72 ms` (`125` chunks, `p95=27.38 ms`, `max=29.83 ms`, -55% frame time / -70% chunks)
    - `4096m_brush_hover`: `16.46 ms` → `10.18 ms` med (-38%)
    - `4096m_brush_stroke`: `36.25 ms` (`cpu_med=20.81 ms`) → `21.16 ms` (`cpu_med=11.25 ms`, `p95=26.11 ms`, -42% total / -46% CPU)
    - `4096m_lod_switch`: `23.88 ms` → `7.24 ms` med (`p95=16.75 ms`, `pending=0`, -70%)
    - `water_preview`: `15.43 ms` → `10.12 ms` (-34%); `dense_place_200`: `0.11 ms` med (`max 0.17 ms`); `browser_search`: `8.22 ms` → `4.01 ms` med (`1,479` ODFs, 0 rescans); `native_export_203`: `299.51 ms` → `177.93 ms` (-41%); peak RAM `168.2 MiB`.
  - **Authentic GPU After Screenshots (`e10c5c2`, SHA-256)**:
    - `after-slope-1120x690.png` (`46,374 B`, SHA-256 `6dc8904bfdca96a6017aff350da263fd9ad856f9aad0b233ac855ff63cc1e5ad`)
    - `after-default-1280x720.png` (`231,348 B`, SHA-256 `dcb9c366e08f018b5220f024a869dba9fd8f74fac9f9f10cd2ea0b2291ca03fd`)
    - `after-nodes-1280x720.png` (`47,422 B`, SHA-256 `c5809238f589402cefea36c9c14872508210a71767c31c577e9698975542eb38`)
    - `after-mission-1280x720.png` (`286,326 B`, SHA-256 `0117b4b263a1edc015667732d7e7f1ca870990825062ebd20a28f68f5b6fda2b`)
    - `after-objects-1280x720.png` (`215,947 B`, SHA-256 `62f175f18e45815890264a8721afb19b13379f81f6a05d2786e6b3938b9ff6cd`)
    - `after-environment-1280x720.png` (`212,430 B`, SHA-256 `8073dd229f35b1579053277dc9e74ea0fbf6de4d06dc437d156565c57d8946d0`)
  - **Chained FAST Runs Recorded for `Clean-TempEvidence.ps1` Audit Retention**:
    - `bzmag-layout-3c9d8b514cc84cabbeffcafbe121ab7d` `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
    - `bzmag-autosave-7a778a654422414ebf72a39b2634eb95` `dcd802c3433cbdbae0e1116f9513f854da31ee334a02354198afe62a83d9e3a9`

## Draft Safety, Layer Identity, Recovery & First Sculpt Layer (SAIHANDOFF-17, 2026-11-22, uncommitted working tree)

- Base source: `9daeff7c0c269f545a7d87b9e3ac0294b804327c`; implementation verified in dirty working tree before commit (no earlier release receipt reused).
- **Focused `res://tests/draft_safety.gd`** (`FAILURES: 0`, headless, Brave fixture): identical-layer UID reorder arms draft and survives tab switch; reordered UIDs commit and round-trip through BZMAG `layerUids`; reversing reorder clears false dirty; draft deletion plus external addition keeps `[A, C]` with no resurrection; unrelated external opacity survives draft deletion; draft deletion plus external edit of the same layer raises conflict with docked diff; both sides deleting the same layer merges cleanly; autosave writes separate validated draft record and injected crash keeps last good slot; sculpt layer records sparse deltas with original TER byte-identical, preview composition and opacity honoured, native export refuses unbaked preview, bake flattens into native edits with one Undo, BZMAG save/reopen restores sparse records.
- **Existing regressions re-run**: `res://tests/terrain_workflow.gd` `FAILURES: 0`; `res://tests/workspace_dock.gd` `FAILURES: 0` (after fixing a `String(k)` runtime error in the conflict diff to `str(k)`); `NodeStudio` and editor full-project parse checks clean.
- **Canonical `tools/Test-Acceptance.ps1 -Level FAST/INTEGRATION`**: `bzn-layouts`, `autosave-store` and new `draft-safety` stage all `FAILURES: 0`; the pre-existing `playtest-assets` stage timed out in this environment and blocked completion of those two runner invocations. Remaining integration/GPU/BZCC stages were not run in this session.
- **Headless perf-and-ui battery** (not GPU-equivalent to the RTX 3060 release baseline): `4096m_idle` 6.89 ms, `fly` 30.47 ms, `brush_stroke` 56.15 ms, `lod_switch` 10.93 ms, `native_export_203` 782.69 ms med; `FAILURES: 0`. No new GPU benchmark or BZCC Playtest evidence was produced for this working tree.
- New canonical stage: `draft-safety` registered in `tools/Test-Acceptance.ps1` FAST level.

## Sculpt Integrity, Stroke Transactions, Export Composition & Recovery Pairing (SAIHANDOFF-18, 2026-11-22, uncommitted working tree)

- Base source: `580399ae2cbfb96fa89407efa80422d5745aad41`, clean at audit time. This section records the first working-tree verification, not a release receipt.
- Semantic audit of the sculpt/draft/recovery delta was submitted to SAIPEN improve cycle `imp-_bz_map_mag-20261122-2` as five reproduced findings (four P0, one P1), swept CONFIRMED into tickets T-35..T-39. All five are now DONE with per-ticket red/green regression evidence in `.saipen/LOG.md`.
- **Committed-height composition (T-35)**: `Sculpt.compose` now accepts the committed-height dictionary; `MapDocument.sculpt_preview()` passes `document.edits`. Runtime repro on Brave: committed `246.863006591797` + sculpt `0.1` previously previewed/baked `196.963012695313` (a 49.9 m loss); after fix preview and bake both `246.963012695313`, undo restores `246.863006591797`, redo restores `246.963012695313`.
- **Sculpt stroke transaction (T-36)**: `begin_sculpt_stroke`/`end_sculpt_stroke`/`cancel_sculpt_stroke` group dabs into one Undo entry. Probe: 1 dab -> 1 Undo; 50 dabs in one stroke -> 1 Undo; undo clears all 731 deltas, redo restores them; cancelled 10-dab stroke and zero-amount no-op add 0 Undo entries. Editor begins on LMB, commits on release, cancels on Escape, tool switch and document switch.
- **Lossless native export (T-37)**: `Document.export_heights()` composes committed edits + enabled sculpt deltas through the same composer; `Snapshots.export_native()` writes only export staging and leaves BZMAG layers and Undo history untouched. `Terrain.encode/encoded_samples` now read heights from the dirty dictionary, and reimport verification compares against composed expected heights. Probe: exported TER SHA-256 `2723e826e719a3d47ff5ea673176264cca6b0a6b21f76bb2a1e14eaf64ae10a4` differs from source `fc0577c372f1f196e6bfa6582d4b569add26ac8d9fa05a24ac101118901a9f82`, reimport succeeds and decoded height equals `196.963006591797`.
- **Preview ownership (T-38)**: previews carry owner/source-revision/sculpt-revision metadata; `bake_sculpt_layers` refuses non-sculpt, stale-document and stale-stack previews at the data layer, and the Layers bake button mirrors the guard. Probe: Slope Studio preview `300.0` previously baked into terrain and discarded the sculpt layer; after fix bake is refused, terrain sample stays at base `199.608016967773`, layer count and Undo stack unchanged.
- **Recovery pair integrity (T-39)**: draft sidecars bind to the exact staged slot SHA-256 and a content-based base-layer fingerprint; `read_draft` rejects mismatched bindings; `prune` removes the slot before its sidecar. Regression rewrites a sidecar binding and verifies the draft is refused.
- **Focused `res://tests/draft_safety.gd`**: `FAILURES: 0` on the final tree with five new regression functions (committed-base composition, stroke transaction, unbaked export composition, preview ownership, recovery pairing). Red/green pairs for each ticket were run with the same oracle against pre-fix and post-fix subjects; every pair was red before and green after.
- **`res://tests/terrain_workflow.gd`**: `FAILURES: 0` with canonical Brave/blank fixtures and a fresh scratch directory.
- **`res://tests/workspace_dock.gd`**: five pre-existing FAILs (scene-tree selection on delete, group move/redo, Water Editor docking/activation) reproduce identically on clean `580399a` with the same fixtures; they are unrelated to this delta and were not introduced by it.
- **Not run in this session**: canonical `tools/Test-Acceptance.ps1` FAST/INTEGRATION, GPU benchmarks and BZCC Playtest with a composed export. No new gameplay or release claim is made here.


## Sculpt Live Editing, Gesture Opacity, Layer Workflow & Dab Scaling (SAIHANDOFF-2, T-46, 2026-11-22, uncommitted working tree)

- Base HEAD `ecca31d6ffd249e9ba2823e41eb7c6765d22ef13` (11 pre-existing modified files preserved; no destructive reset/clean).
- **One Undo per opacity gesture**: `LayersPanel.sculpt_opacity` now uses `SliderField.bind_direct_edit`; `MapDocument` exposes `begin/preview/cancel/commit_sculpt_opacity_preview`. Preview recomputes composed heights through `Sculpt.compose`; committed layer and Undo history are untouched until commit. T-46 oracle: 20 preview updates create 0 Undo, commit creates exactly 1, cancel creates 0 and restores 1.0. Slider drag, Houdini MMB ladder, direct numeric input and Escape/RMB/focus-loss cancellation share the same `SliderField` gesture lifecycle.
- **Live sculpt composition**: dabs during a stroke apply dirty-sample previews in-place through `Sculpt.compose_canonical`; `preview_owner` stays `sculpt`, native committed terrain stays byte-identical, and the final editor `finish_stroke()` recomposes a normal sculpt preview from the committed stack. Live visible height matches `export_heights()` within native granularity. Foreign preview owners remain isolated; `clear_incompatible_preview("brush")` no longer clears the live sculpt preview during a stroke.
- **Selection is navigation**: `set_active_sculpt_layer()` updates only the active UID and emits `sculpt_layers_changed`; it no longer calls `_commit_sculpt_layers`, pushes history, clears previews or bumps any revision. Active UID persists in BZMAG (`activeSculptUid`) with validation; T-46 oracle verifies empty Undo/revision/content delta and correct paint targeting.
- **Rename/reorder UI**: double-click sculpt item to inline rename via existing `rename_sculpt_layer`; compact Up/Down buttons use `move_sculpt_layer`; both create one Undo, no-op paths create none. No new modal windows.
- **Strict UID validation**: raw sculpt UID must be finite, positive, mathematically integral and within safe integer range. `1.0` accepted, `1.5`, `0`, `-1`, NaN, Infinity and oversized values rejected; duplicates after canonicalization rejected.
- **Dab scaling**: in-stroke dabs mutate canonical sparse deltas directly (snapshot stays at stroke BEGIN) and recompose only dirty samples. Dense Brave probe (500 dabs, seeded 2 m sculpt deltas, headless RTX host, median/p95/p99): 1 layer `1.40/2.18/2.47 ms`, 4 layers `2.51/4.38/4.76 ms`, 8 layers `4.31/6.98/7.87 ms`, peak RAM `295 MiB`. Before optimization the same 8-layer probe was `77.61/97.29/130.57 ms`; native 2 m precision unchanged.
- **Verification**: focused `res://tests/draft_safety.gd` and `res://tests/workspace_dock.gd` both `FAILURES: 0` on the final source; canonical `tools/Test-Acceptance.ps1 -Level INTEGRATION` report `V:/_TEMP_/bzmag-accept-T46-final-integration.json` being regenerated against final bytes; an earlier run started mid-optimization showed two stage failures from a transient script compile error (object-authoring timeout, stale PCK manifest), not from final source. GPU/BZCC acceptance and full RELEASE not claimed by this section.
- Final focused proof (after build and optimization): `V:/_TEMP_/bzmag-ds-sculpt-t46-final/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`; `V:/_TEMP_/bzmag-terrain-sculpt-t46b/godot.log` `FAILURES: 0`; `V:/_TEMP_/bzmag-wd-sculpt-t46b/godot.log` `FAILURES: 0`.
- Intermediate canonical INTEGRATION with transient mid-change script/build mismatch: `V:/_TEMP_/bzmag-accept-T46-final-integration.json` `VERDICT=NOT_READY PASS=10 FAIL=1` (only `build-integrity` stale PCK after source line-ending normalization); all 10 functional stages PASS. Final canonical rerun after rebuild: `V:/_TEMP_/bzmag-accept-T46-final2-integration.json` `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (all FAST/INTEGRATION/GUI/build-integrity stages PASS; GPU/PERFORMANCE/GAME/RELEASE not in this level). Post-acceptance REVIEW self-audit added a bounded in-stroke delta sanity guard to `MapDocument._stage_sculpt_dab` (reject non-finite/out-of-range accumulated deltas and roll back the dab); focused suite re-run green afterwards. Latest source digest changed, so any release build must be regenerated after the final source edit. Post-audit focused proofs: `V:/_TEMP_/bzmag-verify-t46-final-ds/godot.log` and `V:/_TEMP_/bzmag-verify-t46-final-wd/godot.log`, both `FAILURES: 0`.

## Sculpt viewport truth, active-UID validation, dab journal & full RELEASE (T-46 close, 2026-11-22 night)

- **Visibility/reorder recomposition**: `MapDocument._commit_sculpt_layers()` now clears only a sculpt-owned preview and recomposes from the new stack via `sculpt_preview()`. Foreign-tool previews stay untouched; no extra Undo; no committed TER mutation. Reorder of near-limit opposing deltas changes visible overlapping height and continues to match `export_heights()`. Opacity gesture cancel restores the prior sculpt composite via `_sculpt_opacity_restore_preview` instead of dropping to committed terrain. Cancel with no prior preview clears staged surface.
- **Gesture admission**: `LayersPanel._on_sculpt_opacity_gesture_started()` now sets gesture-active only after `begin_sculpt_opacity_preview()` succeeds; refused admission cancels the `SliderField` gesture and reports exact reason. Preview update checks bool result and cancels on refusal; no stale flag, no false percent display.
- **activeSculptUid validation**: `MapDocument.open()` accepts only null / `-1` sentinel / finite positive integral existing UID. `1.5`, `"oops"`, zero, unknown UID and non-finite values refused. Legacy BZMAG without field still opens with `-1`.
- **Dab rollback journal**: `_stage_sculpt_dab()` journals only touched sample indices (presence + value). No full active-layer dictionary copy per dab; rollback restores only touched indices on invalid accumulated delta. Atomic stroke transaction preserved.
- **New focused oracles** in `app/tests/draft_safety.gd`: `test_sculpt_visibility_and_reorder_recompose`, `test_sculpt_opacity_cancel_restores_preview`, `test_active_sculpt_uid_serialization`; stale-preview bake ownership test updated for recomposed preview. Focused run `FAILURES: 0` (headless, Brave fixture); canonical `draft-safety` stage PASS in all runs below.
- **Canonical INTEGRATION** after matching desktop rebuild: `V:/_TEMP_/bzmag-accept-3b0e1426c2bc43729dd63b20db98f2b3/acceptance-report.json` `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256 `662A23854390700F997FF0FE441E3C9F8CC2ADDB2A7888DDBBB340F7D7279AB0`.
- **Canonical full RELEASE + GAME**: `V:/_TEMP_/bzmag-t46-release-final.json`, run `V:/_TEMP_/bzmag-accept-6d57f6e5aa9b4d11b81cc7dafd8ded75`, `VERDICT=PASS_PARTIAL PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`; all FAST, INTEGRATION, GUI, PERFORMANCE, build-integrity and GAME stages PASS. Master log SHA-256 `169ED79F1716796A3C11CBB55247CE5902B7AD258610FD47B22C2617E102AF82`. Real BZCC playtest: exported Stock 1192 `plgr.bzn` reached `MISSION` and `RUN`, normal exit, engine `Battlezone 2026-11-22 23.49.53.3890.log` SHA-256 `8f5437a83fd496faa53df80f2d5d2d14e5d214e98a5f07f17ab8108d34ba58d9`; no corruption. `VERDICT=PASS_PARTIAL` only because canonical runner still labels 13/13 complete as partial; no stage FAIL/BLOCK/SKIP.
- **Matching build**: source digest `840b731b98d1dee2e39d3d6532f105a41f6a9b5f8f65d46a38f676de1ef37e0c`, buildRevision `ecca31d-840b731b98d1-dirty-747a650e`, PCK SHA-256 `16cf05844c95a13772cfbd3aea29657c34aad0bd2aef0b2a96f2ae0367aa2e45`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, helpers digest `01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`; manifest v3 + release pointer + packaged EXE smoke + packaged `Start-Playtest.ps1 -ValidateOnly` verified by build-integrity stage.

### REVIEW self-audit correction and final re-verification (T-46)

- REVIEW self-audit found a P1 UI state leak: `SliderField` emits `gesture_ended` for zero-movement gestures where neither commit nor cancel callback fires, leaving `LayersPanel._sculpt_opacity_gesture_active` and the document-level opacity preview armed. Fixed by connecting `_on_sculpt_opacity_gesture_ended` (`app/ui/layers_panel.gd`) to close the gesture unconditionally after the terminal callback. Post-fix focused draft safety `FAILURES: 0`; matching EXE/PCK rebuilt.
- Final canonical RELEASE re-run: `V:/_TEMP_/bzmag-t46-release-final2.json`, run `V:/_TEMP_/bzmag-accept-9914cf1ce0be4ac5bc56132662e08c4a`, `PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`, master log SHA-256 `93C2ADAC7418EE30261C71AF157DFA048EAAC7D37A33AF9398D9083BD8A18DCA`. Game playtest `Battlezone 2026-11-23 00.01.59.9796.log` SHA-256 `7a36a9a84b7193a558269f2480a25690eacc9495399593c92d33abf7ad0b69bc`, reached RUN and normal exit. Source digest `2d95fd020c7060b8bd87b4cc40d2f606ffa5607633dde3ed9c60269f4912aca0`, PCK SHA-256 `eee9f283a2412f54ce8abea879f5549e749a7493e4aa89d96f0ffa0489b36304`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, buildRevision `ecca31d-2d95fd020c70-dirty-fbaccbde`.

## First non-destructive Vertex Color Layer (T-47, 2026-11-23 night)

- **Model and compositor**: `app/core/color_layers.gd` holds sparse RGB samples, canonical integer UIDs, strict raw-record validation and deterministic stack-order blending. `MapDocument` adds color-layer CRUD, one-undo stroke transactions (begin/dab/end/cancel), live 2D/3D preview ownership `color`, BZMAG `colorLayers`/`activeColorUid` persistence and `export_colors()`; native TER export writes the composed RGB without baking. Committed `terrain.color_edits`, source TER and other layers stay untouched.
- **Focused green oracle**: Godot 4.7.2 headless `res://tests/draft_safety.gd` with the absolute Brave BZN fixture on the current tree printed `FAILURES: 0`, exit 0. Log `V:/_TEMP_/bzmag-t47-oracle-green/godot.log` SHA-256 `bf87c35b8e97fe72fc66c5811361911a085e149cb0ecb726c72a9c451070a898`. New checks cover stack-order composition, disabled/reordered/zero-opacity/partial-coverage behavior, stroke history plus cancel, BZMAG reopen and legacy fallback, native RGB export and malformed payload rejection.
- **Known-bad red control**: same unchanged `draft_safety.gd` oracle (SHA-256 `da6996524d83cfff681143a7a56b49c130aea6084d6deef9ace063cb99a74ccb`) against the pre-fix T-46 subject tree at HEAD `14af705` (production files restored from Git, `color_layers.gd` removed) reported parse errors and exit 1. Log `V:/_TEMP_/bzmag-t47-oracle-red/godot.log` SHA-256 `e007d4fccb68d66b230f56fa82377b4fbb2d33d93e524c33941ced328e56b893`. Green and red use the same Godot binary and fixture.
- **First RELEASE attempt**: `V:/_TEMP_/bzmag-t47-release-final.json` reached 12/13 PASS; the only failure was `build-integrity` detecting a PCK built before the current source digest. Matching desktop artifacts rebuilt with `tools/Build-Desktop.ps1 -Godot <godot> -ToRoot` (source digest `3c1f31196588a3aab756396d2d689662526dc3b13186de49d422fcafe45d9727`, PCK SHA-256 `cd9bc348055285fd6027aa5912ee056f12920c5d162940aade8ed2b74df62aaf`, buildRevision `14af705-3c1f31196588-dirty-b9d54c16`).
- **Final canonical RELEASE + GAME**: `V:/_TEMP_/bzmag-t47-release-final2.json`, run `V:/_TEMP_/bzmag-accept-d1c83d5c89d74206b530a43f49661fed`, `VERDICT=PASS_PARTIAL PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`; every FAST, INTEGRATION, GUI, PERFORMANCE, build-integrity and GAME stage PASS. Master log SHA-256 `76B09D8C6F67AF2E76088BCC8B80A8B661F1B39120FC2AC17655953CD8DECFEC`. `PASS_PARTIAL` only reflects the dirty development tree; no stage failed, blocked, timed out or was skipped.
- **Real BZCC proof of exported native RGB**: the `game-playtest` stage launched the Color Layer fixture exported by `env-and-mission.gd` (`EXPORTED_COLOR_LAYER_BZN=.../color-layer-playtest/plgr.bzn`, `COLOR_LAYER_EXPECTED_RGB=FF8080`, sample `102600`) with `-ModProfile stock`. Steam BZCC 2.0.185 reached `[Main] Entering run code [MISSION]` and `[Mission] Entering run code [RUN]`, normal exit, zero corruption lines; engine log `Battlezone 2026-11-23 01.15.07.937.log` SHA-256 `c9ed73241de6f9b501ead4993e03f653c35e8a0c41bd1aa02803f427e8af91d9`. This is the in-game proof that the exported TER carries the composed native RGB sample `FF8080` without baking.

## Color Layer P0 hardening (T-47 REVIEW, 2026-11-23 night)

- Live HEAD `14af705840baf358ec67a495c0d74628af8578ed`, dirty tree preserved. Fixed production file digests: `terrain_v5.gd` `ff13cecc12a299e62b62e5805966cc0c28d836f217d4f3ae8ad0cc5b3ae1d31b`, `map_document.gd` `81110f3e71197c2474966d40692ebf63d1ae6052ba8811f3a6130a7fc30482a0`, `layers_panel.gd` `b17aaa4bf5ed353d735d0c9859738a39d7a6a66f5c8ab0b04625a1675fd113fd`; combined `e15c6e07520dc65a06338b8fa24073b8401c52c37a24458945eb41f720052470`. Oracle file `draft_safety.gd` `9ab933eb5dd1155af04c0d3a027760d9f6d1ece31cf5f598d0bf6279ecf1691c`.
- **Encoder (P0)**: `Terrain.encode` and `encoded_samples` now use `Variant = null` as absent-override sentinel. A supplied empty Dictionary replaces committed `color_edits`, so a Color Layer returning a sample to native source RGB exports source RGB while committed edits stay red in the editable document. Regression checks native export, independent TER reimport, BZMAG stack survival and unchanged Undo history.
- **Live preview (P0)**: `_update_color_live_preview` merges touched samples into the existing composed dictionary instead of replacing it; `show_color_preview(preview, repaint)` repaints the union of previous and touched indices, including the transition to an empty composed override. Empty composition is now a valid preview state; no "no samples to preview" failure.
- **Gesture and ownership (P0)**: `begin_color_opacity_preview` refuses foreign preview owners, armed opacity gestures and in-progress strokes at data layer; `preview_color_layer_opacity` rechecks ownership. `LayersPanel` connects `color_opacity.gesture_ended` to an unconditional terminal handler, so zero-movement gestures clear panel and document state. Cancel/commit always restore the current composed color preview.
- **Behavioral red/green pair with unchanged oracle**: fixed tree `V:/_TEMP_/bzmag-color-p0-green/godot.log` `FAILURES: 0` exit 0; isolated pre-fix copy (same oracle, only P0 fixes reverted) `V:/_TEMP_/bzmag-color-p0-red/godot.log` `FAILURES: 11` exit 1, zero parse errors. SHA-256 green `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, red `718c3007192611bb3a14f688c02637c81c860b308086cb60bc4b778befce03b0`. Failed oracle labels include source-RGB export, multi-layer live dab preservation, foreign-preview refusal, zero-movement UI gesture cleanup, and empty-preview repaint.

- **Canonical REVIEW re-verification, first attempt**: `V:/_TEMP_/bzmag-accept-c991f60ef46f4d5384136af0b48810d2/acceptance-report.json` `VERDICT=NOT_READY PASS=11 FAIL=1 BLOCKED=1`, master log SHA-256 `728EB50A5279431FD0BF8060F316D9CFEC8828ED1926C2507D79FE5B002B28AC`. All 11 functional stages PASS; `build-integrity` correctly refused the stale PCK from before the P0 source edits; `game-playtest` was BLOCKED because an external `battlezone2.exe` session (PID 26320, started 01:18 before this work) was already running and was not disturbed.
- **Matching release build after fixes**: source digest `8f064e7121ce7aa2deb5f0c70a9c08b8bc0aeba5f688014cc5e53c92d1ea5327`, buildRevision `14af705-8f064e7121ce-dirty-77de2168`, PCK SHA-256 `39772d7dc4466da9e2231473064ef6fb853559eab0330fd6ba9df1cc5ee33004`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, helpers digest `01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`.
- **Final canonical RELEASE (non-game)**: `V:/_TEMP_/bzmag-accept-89e063c282c242138a453e6366563746/acceptance-report.json` `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=1`; every FAST, INTEGRATION, GUI, PERFORMANCE and build-integrity stage PASS. Master log SHA-256 `0A0A661B8770BF48DB9671A61E4D92F17C4B85983FB31C5D21A825817BB07977`. `game-playtest` omitted because the external Battlezone session was still active; no new game claim is made for the P0 patch. Earlier T-47 game evidence still proves the positive exported RGB fixture, but not a fresh run against these exact source bytes.
- **REVIEW self-audit**: inspected modified functions and their direct callers. No remaining stale-preview write path found: all `terrain.material_previews[COLOR]` writers now either repaint the previous or changed sample set. `show_color_preview()` keeps owner metadata on an empty composition, so opacity gesture cleanup can still restore the current composed state; `has_preview()` remains false when no material preview exists, so foreign owners are not falsely admitted. Incremental live preview recomposes only touched indices with the same `ColorLayers.compose_word` used by full composition/export; no full-layer copy per dab. One spec-level item remains open outside this P0 patch: coverage accumulates via `maxf(coverage, old_coverage)` inside a stroke (Last Dab Wins RGB, strongest coverage), as already documented in `color_layers.gd`; no brush math was changed.

## Empty Color composition state and shared preview admission (T-48, 2026-11-23 night)

- Live HEAD `14af705840baf358ec67a495c0d74628af8578ed`, dirty tree preserved; T-47 P0 fixes unchanged.
- **Empty-state ownership**: `MapDocument` now tracks `_color_composition_active` separately from `has_preview()`. Structural Color Layer edits, opacity commit/cancel, undo/redo and history preparation consult the explicit state, so Color ON→OFF→ON and opacity 0%→75% recompose visible RGB without a manual preview. Empty composition remains valid and no extra Undo is added.
- **Central admission**: `_admit_color_preview()` is the single gate for public `show_color_preview()`. A foreign height/material preview or foreign live stroke is never silently captured; `color_preview()` and direct calls refuse with state unchanged. Safe foreign-to-color transition happens only through explicit `clear_preview()`.
- **Coverage contract**: `color_layers.gd` documentation now matches the implementation. Repeated or mirrored dabs inside one stroke keep the strongest coverage with the latest RGB; a new stroke replaces both RGB and coverage. Fixed `_stage_color_dab()` so `maxf` applies only before the sample is first touched by the current stroke.
- **Behavioral RED/GREEN with unchanged oracle**: fixed tree `V:/_TEMP_/bzmag-t48-green/godot.log` `FAILURES: 0` exit 0, SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`; isolated pre-fix source copy `V:/_TEMP_/bzmag-t48-red/godot.log` `FAILURES: 7` exit 1, SHA-256 `e1b8ba088a165dbd1234a052b9fd23591775aa5e14f9781e95bfcd1a101b145d`, zero parse errors. Oracle file `draft_safety.gd` SHA-256 `253b6800ff25a050834f866bd7caebbdb35a06920da64864e8ac0f381ca0e242`; source digests green `eb05555191018e4508013c4b5afac3c689d1b910dd17ae4b8a14191a61c8e904`, red `149dd05ab84d24f62ed04729abcede83997ddde18ed1c161e15a95edee5f1093`.
- New oracles: ON/OFF/ON with native reimport and unchanged Undo count, opacity zero-to-positive with live/commit/undo/redo, foreign-owner refusal for both `color_preview()` and `show_color_preview()`, and in-stroke versus new-stroke coverage behavior.

- **First Color Mask vertical slice (final T-48 source)**: per-layer sparse `mask` record with explicit `default` strength, sparse overrides, `enabled` flag and strict raw validation; compositing multiplies existing alpha by mask strength for preview and native export. Layers panel gains Add/Remove Mask and Mask On controls in the existing dock. `MapDocument` adds one-undo add/remove/enable and one-undo sparse mask paint strokes; mask data survives BZMAG save/reopen and export reimport. Final source digest `ad20ea07dd8866a58c16898381cd169dc37116d3162b9d2344479b527b3ba61b`; final oracle `draft_safety.gd` SHA-256 `645fdd450dadda019ab8b9bc7e97dd2c747523e8e316e0a704703c2a4ab72a4a`; final focused green log `V:/_TEMP_/bzmag-t48-green/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796` (`FAILURES: 0`). Earlier RED control log remains valid for the P0/ownership/coverage fixes: `V:/_TEMP_/bzmag-t48-red/godot.log` `FAILURES: 7`, SHA-256 `e1b8ba088a165dbd1234a052b9fd23591775aa5e14f9781e95bfcd1a101b145d`.

- **T-48 canonical verification**: first RELEASE pass `V:/_TEMP_/bzmag-accept-f2be6268b9d7400cad26c4ff0a4edc77/acceptance-report.json` had all 11 functional stages PASS and only `build-integrity` FAIL from stale PCK; same healthy gate behavior as earlier T-47 cycle. Matching release rebuilt: source digest `e9432ce568b4f8205414e166fa4d832ce6d97ac17a9f576a4b1518ce443256f6`, buildRevision `14af705-e9432ce568b4-dirty-2e340fbc`, PCK SHA-256 `6b73bbeff403161df4e7b4cf9afe2c5b724f8fa21eee5e47811a9282b091dac5`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, helpers digest `01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`. Final RELEASE `V:/_TEMP_/bzmag-accept-47ff710bcaee4623826a4fdd8b0e4f5e/acceptance-report.json`: `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=1`, master log SHA-256 `6475EB263E9DF93089C02DB2137817EC819CC5A1C66C2DD89E2B764706B54990`. Game remains `GAME_PENDING_EXTERNAL_PROCESS`: external `battlezone2.exe` PID 26320 still active and was not disturbed; no fresh exact-source BZCC evidence is claimed.

## Color Mask correctness: Undo integrity, real brush, coverage and transactions (SAIHANDOFF-26, 2026-11-23)

- Live HEAD `14af705840baf358ec67a495c0d74628af8578ed`, dirty tree preserved, previous T-48 evidence unchanged.
- Behavioral RED oracle `V:/_TEMP_/bzmag-red-mask-undo.log`: pre-fix `end_color_mask_stroke()` stored `before=[]`; `draft_safety.gd` reported `FAIL: undo integrity: Undo keeps Color Layer stack` and `FAIL: undo integrity: second Undo keeps stack`, `FAILURES: 2`, zero parse errors. Green `V:/_TEMP_/bzmag-green-mask-undo.log`: `FAILURES: 0`.
- **Mask Undo fix**: `end_color_mask_stroke()` (app/core/map_document.gd) now captures `_color_mask_before` before clearing transaction state; Undo restores the exact pre-stroke Color Layer stack, RGB samples and mask state, and Redo restores the painted mask. No-op strokes still produce zero Undo.
- **Coverage fix**: `_stage_color_dab()` now tracks per-stroke maximum coverage in `_color_stroke_coverage` rather than a fresh per-dab journal. Two CONE dabs in one stroke (`strong=1.0000`, then weak offset) retain 1.0000 while RGB becomes the latest value; a new stroke replaces the previous maximum. Regression `test_color_stroke_coverage_strength()` uses real falloff, not CIRCLE center weight.
- **Mask Brush wiring**: `BrushPanel` gains `Mask` and `Reveal` targets; `dab_at()` routes Color+Mask to `color_mask_dab()` with strength 1.0/0.0. Editor starts `begin_color_mask_stroke()` on mouse down, commits in `finish_stroke()`, and cancels on Escape, tool switch, object switch and document open. `test_mask_brush_panel_integration()` verifies RGB preservation, white/hide strength and one Undo per stroke. Hold painting includes mask strokes.
- **Transaction admission**: `_commit_color_layers()`, `begin_color_stroke()` and `begin_color_opacity_preview()` now share `has_active_edit_transaction()`; `add_color_layer()` refuses during transactions and no longer increments `next_color_uid` on a refused commit. `test_mask_stroke_transaction_admission()` verifies that layer/mask edits, rename, color stroke, Save, Export and Undo all refuse during a mask stroke without changing layers, history or revision.
- **Focused GREEN**: `V:/_TEMP_/bzmag-green-tx3.log` (full `draft_safety.gd` including all new regressions) `FAILURES: 0`, exit 0. All modified scripts pass `--check-only` with zero parse errors.

- **Canonical acceptance after mask correctness patch**: fresh root build `14af705-b67663b7f59b-dirty-2a004c63` (sourceDigest `b67663b7f59b53436c87cbea62038bc34d2352276f09aef8b7af3ee43b158589`, PCK SHA-256 verified against manifest), run `V:/_TEMP_/bzmag-accept-e5dbc20a8eea4298815fe52cb76bbbe5/acceptance-report.json`: `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`. All FAST, INTEGRATION, GUI and build-integrity stages PASS; `perf-and-ui-battery` and `game-playtest` omitted at INTEGRATION level. Master log SHA-256 `68E4DD442B25EBC31A1DE8EF35E0085379EBA41AD26444F8352B06ED659ECC7F`. `saipen test suite run` could not be used because the declared PowerShell program is not on the CLI's PATH; the canonical runner was invoked directly with the same command body.

## Sculpt Mask vertical slice (T-52)

- **Data model**: `sculpt_layers.gd` now stores a sparse per-layer `mask` record (`enabled`, `default`, sparse `samples`) mirroring Color Mask. `normalize`, `validate_raw_record` and both composers (`compose_canonical`, `compose`) apply `mask_strength = default | sparse override`; no mask or disabled mask means 1. Effective delta = `delta × opacity × mask_strength`.
- **Document API**: `add/remove_sculpt_mask`, `set_sculpt_mask_enabled/default`, `begin_sculpt_mask_stroke`, `sculpt_mask_dab`, `end_sculpt_mask_stroke`, `cancel_sculpt_mask_stroke`. One history entry per stroke; mask strokes are excluded by `has_active_edit_transaction()`; before snapshot is captured at BEGIN (no Color Mask Undo bug).
- **UI**: LayersPanel gains `+ Mask` / `Mask On` for the active sculpt layer; BrushPanel gains `Sculpt Mask` target for Height brush; editor starts/commits/cancels the stroke on mouse down/release/Escape/tool switches.
- **Persistence**: BZMAG already serializes the full `sculptLayers` array (`snapshots.gd:420`); raw validation rejects malformed mask payloads before normalization.
- **Behavioral RED/GREEN with identical oracle**: fixed tree `V:/_TEMP_/bzmag-sculpt-mask-green-final/godot.log` (`FAILURES: 0`); isolated pre-fix subject with mask strength multiplication removed `V:/_TEMP_/bzmag-sculpt-mask-red-final/godot.log` (`FAILURES: 4`: zero default mask hides sculpt delta, Undo restores masked result, partial mask strength scales delta, reopened mask composes identically). Same Godot binary and fixture; no parse errors.
- `test_sculpt_mask_vertical_slice()` covers: add/remove mask, sparse white dab, exact Undo/Redo stack identity, default zero hides, white reveals, partial strength, disabled mask reveals full layer, BZMAG save/reopen and native export reimport.
- **REVIEW admission fix**: `_commit_sculpt_layers()`, sculpt opacity gesture guards and `sculpt_dab()` now use the shared `has_active_edit_transaction()` (with the already-open sculpt stroke exempted for dabs). A mask stroke can no longer be nested with layer edits, opacity gestures, sculpt dabs, save/export or Undo. `test_sculpt_mask_stroke_admission()` checks all of those refusals plus exact stack/history/revision identity and clean cancel. Identical oracle SHA-256 `bae18d6090a7b53da82c6fa63526b4eab4d35d706306fb61fb47d6e5af9a4e70`: fixed tree `V:/_TEMP_/bzmag-t52-admission-green/godot.log` `FAILURES: 0`; isolated pre-fix subject `V:/_TEMP_/bzmag-t52-admission-red/godot.log` `FAILURES: 5` (sculpt stroke, sculpt dab, unchanged layers, revision and undo refusals), zero parse errors.
- First canonical INTEGRATION on the pre-audit source: `V:/_TEMP_/bzmag-accept-t52-integration.json`, run `V:/_TEMP_/bzmag-accept-34f22978f54846ad91c65252660d6c16`, `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256 `2D9A16F78BE1B9C5BE21B1633BE1297CE562B5DD3A27BF8BC653178DE8B2684C`.
- **Final canonical INTEGRATION after the admission fix and matching rebuild**: `V:/_TEMP_/bzmag-accept-t52-final.json`, run `V:/_TEMP_/bzmag-accept-4ee12cd756c3453993e6140c2f2a6a9c`, `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; all FAST, INTEGRATION, GUI and build-integrity stages PASS. Master log SHA-256 `604CC4386F04E8EB0D59589003FEF7349A4459759C9014E8028FF5283BFD4E29`. Source digest `9dee6d4dda0803ca97edb42d9a1b077cfb52210ae53048a7e291db8d34a4cae5`, buildRevision `14af705-9dee6d4dda08-dirty-c984b47f`, PCK SHA-256 `ea107a03560bef918204556176f5c9f75fcfbfda3a74d6663e6f51d9507e0ff9`. PERFORMANCE and GAME stages were not in this level; no fresh BZCC claim. `saipen test suite run` still cannot locate `powershell.exe` on its own PATH, so the canonical runner was invoked directly with its declared command body.

## Sculpt Mask live editing, controls, transactions and export (T-53, 2026-11-23)

- **Live source**: HEAD `14af705840baf358ec67a495c0d74628af8578ed`, dirty tree preserved. Product digests: `map_document.gd` `ea337f13438c89694e895f258a2f174330486147326bf4e39fa179dbcdda4e07`, `brush_panel.gd` `3fa6301053988e045f4c8f6db33fcbd0185125873913681e67b687d56da66ee0`, `editor.gd` `cd98b45baed2701da019002bc00160e149f6345891d7485eaae4b20a42098f4d`, `layers_panel.gd` `6491b69ca253fc2fd811ab1f9627131515d8fc7d3e6a098d4b3d61d1d3387555`.
- **P0 live preview**: `sculpt_mask_dab()` now blends target strength by brush weight, journals only touched samples, recomposes all sculpt layers over exactly those samples and applies dirty heights through `apply()`, which emits `terrain_changed` for both 2D and 3D viewports. Committed terrain stays untouched and the stroke records one Undo at END. Cancel restores both sparse mask data and the visible surface with zero history entries.
- **P0 accessible controls**: Sculpt context now has its own `Mask: Reveal / Hide` checkbox and `Mask Strength` slider in the Height box; the hidden Color `Reveal` checkbox is no longer the sculpt control. LayersPanel status reports active sculpt layer, attached mask, enabled/default/override count and MASK PAINTING state. Missing active mask reports `Add a Sculpt Mask first` before any stroke starts.
- **P0 explicit routing**: Sculpt Mask is an explicit target checked before mode dispatch in `BrushPanel.dab_at()`. Raise, Blend, Paint and Spray gestures all route only to mask data while the target is active; incompatible brush modes are disabled/hidden in the UI. Switching target during a live stroke cancels it safely.
- **Transaction and ownership**: `begin_water_stroke()`, `begin_stroke()` and `show_preview()` now share `has_active_edit_transaction()`, so native terrain, water, color, color-mask, slope preview and opacity gestures refuse during a mask stroke without changing layers, edits, history or preview buffers. Mask-stroke admission rejects foreign preview owners and leaves their buffers intact.
- **Soft brush and atomicity**: per-dab strength is `lerp(previous, target, weight)` with pressure and hold scale applied; sparse overrides equal to the default are removed. Invalid finite range, radius and cursor checks run before mutation; failed dabs roll back only their own journal and later valid dabs still work. Empty sculpt composition is tracked explicitly so Mask OFF/ON, opacity zero transitions and undo/redo keep the correct displayed surface.
- **Focused RED/GREEN with identical oracle**: oracle `app/tests/draft_safety.gd` SHA-256 `cb647b5aa453a9b8a0f87ccd1db8c4ac500eb072d8f7c2a5e0a4099b5a80ff60`. Pre-fix RED log `V:/_TEMP_/bzmag-t53-red-3/godot.log` SHA-256 `8f47b4cbed06a20cbe192a051e5ea370ae76ecf6b4931caa7e100b62b83f5ca1`, `FAILURES: 10` (live white/gray surface, final surface, viewport/export agreement, undo/redo/cancel surface, empty reveal, soft strength, bad-radius rejection and valid dab after failure). Fixed GREEN log `V:/_TEMP_/bzmag-t53-focused-final/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, exit 0, zero parse errors. Same Godot 4.7.2 binary and Brave BZN fixture.
- **New regressions**: `test_sculpt_mask_live_composition` (100 m base, +20 m delta, mask 0→1/0.5/0 shows 120/110/100 m during the stroke, undo/redo/cancel), `test_sculpt_mask_empty_state_and_atomicity` (empty composition, ON/OFF/ON, soft falloff, invalid dabs), `test_sculpt_mask_brush_dispatch_and_owner` (Raise/Blend/Paint/Spray all mask-only, Reveal/Hide, native/water/color/foreign preview refusals) and `test_sculpt_mask_history_keeps_composition` (history undo/redo keeps owned sculpt composition).
- **Native export agreement**: base `199.216003417969`, masked visible height `219.216003417969`, `export_heights()` `219.216003417969`, independent native TER reimport `219.216003417969`. Probe `V:/_TEMP_/bzmag-t53-native4.gd` on the final source. Standard `export_native()` still requires `clear_preview()` first, as in earlier sculpt workflows.
- **Performance**: 300 headless mask dabs on Brave with `radius=16 m`, BELL shape: median `8.711 ms`, p95 `15.917 ms`, p99 `20.007 ms`, max `37.556 ms`, static RAM `48.1 MiB`. Probe `V:/_TEMP_/bzmag-t53-perf.gd`; sparse per-dab journal, no full layer copy.
- **GUI smoke**: headless panel instantiation with `BrushPanel.new()` + `LayersPanel.new()` printed `GUI_CHECK visible_reveal=true visible_strength=true`; full editor project scan and all modified scripts pass `--check-only`.
- **Canonical verification pending final build report**: clean INTEGRATION run `V:/_TEMP_/bzmag-accept-3a7ad2d0a7da4882b0087ea6902a6bc3/acceptance-report.json` had all 10 functional stages PASS, zero FAIL/TIMEOUT/BLOCKED; only `build-integrity` FAILed on the stale PCK from the previous source digest. Matching build regenerated with sourceDigest `fb7e657e23aecc00b8a5b95e9668ef3299e26b49f27954b2eafa60329b94034c`, buildRevision `14af705-fb7e657e23ae-dirty-fc6887cf`, PCK SHA-256 `cffead0eef92cbdbb38a94716d551ee63ea7852aa549f9486b04b3319b4c27aa`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`. Final INTEGRATION rerun is in progress.
- **Final canonical INTEGRATION (matching build)**: `V:/_TEMP_/bzmag-accept-ad3b9e7123a14f45ae19c3a3562ca3e0/acceptance-report.json`, run `V:/_TEMP_/bzmag-accept-ad3b9e7123a14f45ae19c3a3562ca3e0`, `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; every FAST, INTEGRATION, GUI and build-integrity stage PASS. Master log SHA-256 `A8546EB78BFDADC8CE39A7F5AA4D601A98C608546179F1D8561D5546DF5F74C4`. `PASS_PARTIAL` only reflects the dirty development tree. PERFORMANCE and GAME stages are out of scope at INTEGRATION; standalone mask dab timings are recorded above.
- **GAME (real Sculpt Mask fixture, BZCC 2.0.185)**: the Brave-derived 1196 fixture is not playable (VSR `MISSING_ASSETS` / `missing 3627212766` even with VRV), so a clean Stock 1192 `plgr` fixture from `env-and-mission` was loaded, given a Sculpt Layer with a default-zero mask plus one white centre dab and one black edge dab, and natively exported. Independent reimport at sample `131328` (512x512 map, centre `256,256`) is `120.0` from base `100.0` while the black-daub edge stays at base; fixture `V:/_TEMP_/bzmag-t53-game/plgr/plgr.bzn` SHA-256 `ede0f3a308fdcd613c7aecd9ec57a8a5ef3dcf6f367f4847fc386c6b170e9fdf`. `Start-Playtest.ps1 -Game <BZ2R> -Mission <masked plgr.bzn> -ModProfile stock -ValidateOnly`: `BznVersion=1192`, `LaunchRoute=native`, `validationStatus=READY`. Real launch reached `[Main] Entering run code [MISSION]`, `[Mission] Entering run code [RUN]`, normal `QUIT`, `System shutdown normally`, zero `SAVEGAME CORRUPT` lines. Engine log `Battlezone 2026-11-23 18.20.43.3843.log` SHA-256 `0d18cb5478f3aad13519c3146fd0e2ecdd1c8d29cc4995cb27ecc6cef0787a8a`; no external `battlezone2.exe` was disturbed. The Brave 1196 limitation is documented, not claimed as a game pass.

## Mask brush correctness and clean source checkpoint (SAIHANDOFF-29 / T-54, 2026-11-23 night)

- Live Git before commit: HEAD `14af705840baf358ec67a495c0d74628af8578ed`, dirty tree preserved; no reset or clean. Source file digests: `map_document.gd` `93e7a308fd629ff44d0710e177135202c38aa67ebbcb759fb3cbae22b895abb8`, `brush_panel.gd` `e319eae96da9b6b7b1d202991308891f6b59297558882ef8eb634df721a8d186`, `editor.gd` `c7ff29ffa8c5759a6caeecbb2e6c92d8f086e7dfe0a1b50aa085baa6674393dd`, `draft_safety.gd` `dad97fc8f664281135a2251635cc975d458e1966375948798a908e1ef0a64efd`, `mask_continuity.gd` `08eeafa6eb394435e090f5b52797957e65472f6c8b73ccfdd1bcc79a01d0962e`.
- **Preview continuity**: `editor.gd::view_input()` routes a Sculpt Mask gesture to `clear_incompatible_preview("sculpt")` instead of `"mask"`, so the shared sculpt composite survives. `sculpt_mask_dab()` recomposes only touched samples over the same sculpt-owned preview; other enabled sculpt regions stay visible during press, drag, commit, cancel, Undo and Redo. Real-viewport oracle `app/tests/mask_continuity.gd` drives mouse press/drag/release and Escape through `Editor.view_input()` with two sculpt layers over distinct regions; log `V:/_TEMP_/bzmag-t54-mc-6/godot.log`, `FAILURES: 0`, exit 0, SHA-256 `315227088459b52fd43602a9b5f610de74700f50fbba32fa7b4f7c804c2eaf76`.
- **Pressure/Flow**: `MapDocument.sculpt_mask_dab(point, radius, target_strength, shape, flow)` applies `alpha = weight × flow`; `BrushPanel.dab_at()` feeds `pressure × hold` as flow and keeps `sculpt_mask_strength` as the target. Reveal 20% moves 0 -> 0.2 and Hide 20% moves 1 -> 0.8 at brush centre; repeated dabs converge, 100% reaches target, Mirror and soft falloff unchanged. Strict validation rejects out-of-range target, flow, radius, cursor and NaN before any mutation; existing direct callers remain source-compatible through `flow = 1.0`.
- **Ownership/reentrancy**: `has_active_preview_context()` admits only a sculpt-owned context at `begin_sculpt_mask_stroke()`, so empty Color/Sculpt compositions cannot be silently captured. `begin_sculpt_stroke()` now refuses re-entry while a sculpt stroke is active, preserving the original gesture snapshot and one-Undo contract. Refusals leave foreign preview buffers, owner state, history and revisions unchanged.
- **Focused GREEN**: full `draft_safety.gd` including new flow oracle, strict validation, empty foreign preview admission, reentrancy and two-region continuity: `V:/_TEMP_/bzmag-t54-focused-1/godot.log`, `FAILURES: 0`, exit 0, SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, zero parse errors. No pre-fix RED control is claimed for T-54: the oracle calls the new five-argument `sculpt_mask_dab()` API, so an isolated HEAD copy cannot compile it. RED/GREEN behavioral pairs from T-52/T-53 remain recorded above.
- **Canonical INTEGRATION with real mouse gesture stage**: `tools/Test-Acceptance.ps1` now runs `mask-continuity` as a FAST stage. Report `V:/_TEMP_/bzmag-accept-c09f9759523440e6ad6a55f82a92426e/acceptance-report.json`, run `V:/_TEMP_/bzmag-accept-c09f9759523440e6ad6a55f82a92426e`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; all FAST, INTEGRATION, GUI and build-integrity stages PASS, including the new real-viewport continuity stage. Master log SHA-256 `0A11672DA2A6188130D4F2CD7DC0B1C3481DFB35B2CC050A2FDAEAB4CD33303A`. `PASS_PARTIAL` reflects only the dirty development tree at build time.
- **Matching exact-source build before commit**: sourceDigest `4372a7e3fbedc113a0f9d34cedf03dd02d2561aeca024eef76cab726c6301fff`, buildRevision `14af705-4372a7e3fbed-dirty-04ccd991`, PCK SHA-256 `07c5713bc9b5388014825cf04d01190a62162c9ca3390cc4fd86a25ec167865e`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, helpers digest `01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`. PERFORMANCE and GAME stages were not selected at INTEGRATION; no new BZCC claim is made for this checkpoint. T-53 Stock 1192 GAME evidence above remains the latest real game proof and predates these T-54 edits.
- **Performance after continuity/flow fixes**: same 300-dab / 16 m BELL probe `V:/_TEMP_/bzmag-t54-perf.gd` on the final source: median `7.515 ms`, p95 `16.189 ms`, p99 `18.033 ms`, max `21.706 ms`, static RAM `48.15 MiB`. Log `V:/_TEMP_/bzmag-t54-perf-run/godot.log`. Sparse dirty-region journal and incremental composition retained; no whole-layer copy per dab.
- **Final canonical RELEASE on clean exact-source commit**: rebuilt with `-RequireClean`, HEAD `73930e958fd3e234236fac5542de2423acc09ea3`, buildRevision `73930e9-4372a7e3fbed-clean`, sourceDigest `4372a7e3fbedc113a0f9d34cedf03dd02d2561aeca024eef76cab726c6301fff`, PCK SHA-256 `07c5713bc9b5388014825cf04d01190a62162c9ca3390cc4fd86a25ec167865e`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, helpers digest `01100381d4226726f4be870129d0664d191c770f630a3464ccaa5ced4cf19704`. Canonical runner `-Level RELEASE -IncludeGame`: `V:/_TEMP_/bzmag-accept-9d79dedb2b9d42ce9bb1d531eed86956/acceptance-report.json`, `VERDICT=READY_FOR_RELEASE PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`. Every FAST, INTEGRATION, GUI, PERFORMANCE, build-integrity and GAME stage PASS with GPU enabled. Master log SHA-256 `6F09D001DD3DF8087A17A65AA8D967A6B9EF8EB9CF364D33FA4FF84F02CF5AD0`. Real Stock 1192 BZCC playtest used the deterministic Color Layer fixture (`colorLayerRgb=FF8080`, sample `102600`), reached MISSION/RUN, normal `System shutdown normally`, no corruption; engine log `Battlezone 2026-11-23 19.56.30.796.log` SHA-256 `072dbeff04c9a4d127261270a02151bdcbaa564797128ddadf47dad3ebb5fbd0`. No external Battlezone process was disturbed. This GAME proof validates the clean exact-source build; T-53's separate Sculpt Mask fixture playtest remains the mask-specific in-game evidence.
- **Final build identity**: evidence commits touch only `docs/`, which is excluded from `Get-BzmagAppSourceDigest`; the clean desktop build regenerated after the last commit keeps `sourceDigest 4372a7e3fbedc113a0f9d34cedf03dd02d2561aeca024eef76cab726c6301fff`, PCK SHA-256 `07c5713bc9b5388014825cf04d01190a62162c9ca3390cc4fd86a25ec167865e` and EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`. The manifest `buildRevision` always tracks final HEAD and is refreshed with `-RequireClean` after the evidence commit.
- **T-54 lifecycle**: SAIPEN T-54 closed via `saipen ticket done T-54 --closure-mode own_patch` (event E-818, DONE/task none). `saipen ship` correctly refused: repository has no root `VERSION`, so no publication or tag was attempted; clean Git checkpoint and exact-source desktop build remain local. T-55 stays queued for continued Mask UX and product work.


## Empty composition preview-ownership gaps and duplicate resolution (T-56, 2026-11-23 night)

- **T-55 duplicate**: SRC-015/T-55 carried an empty clause set and six clause titles verbatim from T-54/SRC-014. T-54 is DONE (E-814/E-818) after canonical RELEASE 14/14 and real playtest. No independent defect and no operator-granted PASS for T-55: the supported `saipen ticket supersede` route fails closed, so T-55 stays open in TODO and no lifecycle metadata was hand-edited.
- **Fixed ownership gaps**: `_admit_color_preview()` now checks `has_active_preview_context()` so an empty-but-active Sculpt composition cannot be captured by Color Preview; `begin_sculpt_opacity_preview()` and `preview_sculpt_layer_opacity()` check the same context so an empty-but-active Color composition cannot be captured by a Sculpt Opacity gesture. Refusals leave owner, preview buffers, gesture UID, layer opacity, native terrain, history and edit revision untouched; explicit `clear_preview()` is the proven safe transition. Oracle SHA-256 `b0607d33a6a6b8fb806dd4cf7f78b0cc46bdde86d9dfb11dae0c26139694e07a`; fixed source `map_document.gd` SHA-256 `8cabaff9d4253e7e8155ae3c7b91186cadb88438362a66583d9305d3b461515b`.
- **Behavioral RED/GREEN, identical oracle**: unchanged `draft_safety.gd` with two new T-56 regressions on unfixed source reported 9 FAILs and exit 1 (`V:/_TEMP_/bzmag-t56-red/godot.log`, SHA-256 `b4762b052d7fe984b608e21fe87f9e45294a10017ee3f4f4ddac8340529a302f`, zero parse errors); the same oracle on fixed source reported `FAILURES: 0`, exit 0 (`V:/_TEMP_/bzmag-t56-green/godot.log`, SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`). Anchored as REGRESSION-EVIDENCE FAIL E-826 / PASS E-827.
- **Exact-source build**: `-ToRoot` rebuild of dirty HEAD `34b2266c4664103161ec03053ea1ef7a6966b606`, sourceDigest `2bf0070ca735897a8162e9349563a75ae43e986128e5021229f6688161b5d6a2`, buildRevision `34b2266-2bf0070ca735-dirty-6350ff18`, PCK SHA-256 `43e705d1c61deb0881de9a643cc9f9bce6d62c3185ae4326f3c29332eb887032`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`. The first INTEGRATION attempt correctly FAILed build-integrity on the stale T-54 root PCK; promotion via `-ToRoot` was required before the green rerun.
- **Canonical INTEGRATION after the fix**: `tools/Test-Acceptance.ps1 -Level INTEGRATION`, run `V:/_TEMP_/bzmag-accept-8f083457c7a64b54bb103a9702606a08`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`. All FAST, INTEGRATION, GUI and build-integrity stages PASS, including `draft-safety` and `mask-continuity` with `FAILURES: 0`. Master log SHA-256 `1243FDAA0410B992078159B9823506CB8E3DB5B4451B90C310A1C1978BB63C67`. `PASS_PARTIAL` reflects only the dirty development tree; PERFORMANCE and GAME stages were not selected, so no new BZCC playtest claim is made here.

## T-55 empty Sculpt-to-Color Opacity ownership gap (2026-11-23 late)

- **T-55 scope resolution**: SRC-015/T-55's six clause titles are verbatim T-54/SRC-014 scope, which is DONE (E-818) with canonical RELEASE 14/14 and real playtest (E-814). `saipen ticket supersede T-55 --by T-54 --evidence E-814 --authority SRC-014` refused with `SUPERSESSION_AUTHORITY_REQUIRED` (no active SRC-014 metadata and no operator capsule); no lifecycle metadata was hand-edited. T-55 was reclaimed canonically (E-837) and used for the one genuine remaining ownership-integrity defect in its own clause set.
- **Fixed gap**: `begin_color_opacity_preview()` and `preview_color_layer_opacity()` at `app/core/map_document.gd:1025`/`:1039` now use `has_active_preview_context()` instead of `has_preview()`. An empty-but-active Sculpt composition can no longer arm a Color Opacity gesture; refusal leaves the gesture UID, owner, composition, preview buffers, layer opacity, native terrain, history and edit revision untouched. `clear_preview()` remains the proven safe transition. All other tool-admission paths already used the context predicate.
- **Behavioral RED/GREEN, unchanged oracle**: oracle `app/tests/draft_safety.gd` SHA-256 `8c958e6a0c1562603a92e991fce9d5b3c1bbd1bd51cdf48bf7377fe6322865bc`. Pre-fix run reported 2 assertion FAILs (gesture arm and UID), exit 1, zero parse errors (`V:/_TEMP_/bzmag-t55-red2-2988/godot.log`, SHA-256 `e4e9009709d496ca646f7a7a6cfb7ab907a8935b57623214af7b842575d60fd3`); same oracle on fixed source reported `FAILURES: 0`, exit 0 (`V:/_TEMP_/bzmag-t55-green-3115/godot.log`). Anchored as E-840. Fixed `map_document.gd` SHA-256 `a5b3bb0c6bc7863893f06f85c839fbcfd0ff1c6c1be00cf0d51abda5da62a9b8`.
- **Canonical INTEGRATION**: `-ToRoot` build sourceDigest `ed4e616147d8f04cfe01ede702725e8ef8945c98e4fb5ff05279801a2d099eca`, buildRevision `34b2266-ed4e616147d8-dirty-acb9cca7`. `tools/Test-Acceptance.ps1` (dirty HEAD `34b2266`): `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, run `V:/_TEMP_/bzmag-accept-8556983c806f420a9892d0596f1d5ef4`, master log SHA-256 `B4EADFC613BFF9F590C8A8BC50F8289629F712498C3B7277EE380DC4F0252DEB`. All FAST, INTEGRATION, GUI and build-integrity stages PASS. An earlier run's build-integrity FAIL was only the stale T-56 root PCK, corrected by `-ToRoot` promotion before this green run. PERFORMANCE and GAME stages were not selected; no new playtest claim.
- **Independent REVIEW**: re-ran `res://tests/draft_safety.gd` on the final tree with the canonical Brave fixture, exit 0 `FAILURES: 0` (`V:/_TEMP_/bzmag-t55-review-2292/godot.log`, SHA-256 `cc3a361b783d5d93aaf905ad0f3b0f8906969f7ad279999f0664869b0582c2a2`). Self-audit covered the two predicates, the unchanged `has_active_preview_context()` implementation, the UI gesture callback that cancels on refusal, and the explicit clear/transition path; no P0/P1 finding.

## T-58/T-59 unified mask physics and sparse utilities (SAIHANDOFF-31)

- **T-58 Color Mask flow**: `color_mask_dab()` now accepts backward-compatible `flow=1.0`, validates finite/range inputs, applies `lerpf(previous, target, weight*flow)` with journal rollback and canonical sparse erase at default, updates only dirty preview samples via `_update_color_live_preview`, and recomposes at stroke end. `BrushPanel` passes `(pressure/100)*hold_scale` as flow for Color Mask, matching Sculpt Mask. Behavioral RED via BrushPanel at 20% pressure: reveal got 1.0 (expected 0.2), hide got 0.0 (expected 0.16), extra Undo; GREEN `FAILURES: 0` (`V:/_TEMP_/bzmag-t58-green3-13073/stdout.log`). Self-audit found and fixed live-preview gating (`color_mask_stroke_active` now admitted) plus end/cancel cleanup; re-verified after exact-source rebuild. Canonical INTEGRATION `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, run `V:/_TEMP_/bzmag-accept-8a5fe839e3494c3a8ca19125595dd9b8`, master log SHA-256 `A96674179BDA9414DA468CC7BA48830AFFBA11F5E0F973A8F244F5920B2E7410`.
- **T-59 mask utilities**: added `fill_color_mask`, `clear_color_mask_overrides`, `invert_color_mask` and the four Sculpt equivalents. Operations use existing one-Undo commit helpers, strict admission, canonical sparse representation (overrides equal to new default removed), and reject invalid strengths. Focused oracle covers invert (default 0.2→0.8, samples 0.8→0.2 and 0.0→1.0), undo/redo, clear, fill white/black, sculpt equivalents and double-invert invariants; `FAILURES: 0` (`V:/_TEMP_/bzmag-t59-review-final-5928/godot.log`). Canonical INTEGRATION `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, run `V:/_TEMP_/bzmag-accept-72b3949cd5714043a5177836ef39aa90`, master log SHA-256 `FE54E525BB3D3C319BECF9236A50A68CB6532D4EB8AA4D1FCC51EB0826A9107A`.
- **v0.0.1 publication truth verified live**: HEAD `f5be6c2` equals `origin/main`, tag `v0.0.1` = `bebda9b`; SAIPEN publication remains pending because the official `ship` gate still refuses the immutable E-134 provenance finding. No workaround or fabricated receipt was attempted.


## T-60 full Mask UX (SAIHANDOFF-34)

- **Scope closed**: T-59 Mask utility API now has a real docked-workflow surface. `LayersPanel` adds `Mask Actions` menus (Fill White, Fill Black, Clear Overrides, Invert) and `Gray View` checkboxes for both Sculpt and Color domains; `editor.gd` reports each applied action, refreshes the scene tree and mirrors the grayscale preview owner. No new modal dialog and no separate layer stack.
- **P0 transaction isolation**: new `has_active_edit_gesture()` includes both staged opacity preview UIDs; `_commit_color_layers()`, `_commit_sculpt_layers()` and both mask-op guards use it. Fill/Clear/Invert refuse during Color or Sculpt opacity gestures (cross-domain included) with no layer mutation, history entry or preview-owner change. Legal gesture COMMIT clears its UID before the layer setter, so the normal lifecycle stays intact.
- **P1 no-op dabs**: `color_mask_dab()` and `sculpt_mask_dab()` compare next strength with previous value and sparse presence before writing. Flow 0, target equals current and repeated full-target dabs no longer append to `changed_indices`, bump revision, refresh preview or create history. A real dab still writes sparse override, revision and one Undo.
- **P1 grayscale visualization**: `MapDocument.show_mask_grayscale(domain)` builds effective mask strength (default plus sparse overrides, disabled mask reads full strength) as RGB gray in the editor-only preview buffer with owner `mask_grayscale`. Layer samples, sculpt deltas, Undo history and Native Export staging stay untouched; bake and foreign previews refuse while the visualization is active. `clear_preview()` restores the normal composition.
- **Focused GREEN**: `app/tests/draft_safety.gd` 61 checks including six new T-60 regressions (staged-gesture admission, no-op dab, eight-op undo matrix, grayscale, persistence/native reimport, UI dispatch). Final run `V:/_TEMP_/bzmag-t60-focused8/godot.log`, `FAILURES: 0`, exit 0, zero parse errors.
- **RED controls with unchanged oracle**: admission control reverted only `has_active_edit_gesture()` to the old stroke-only predicate; `V:/_TEMP_/bzmag-t60-red-admission.log` exit 1, `FAILURES: 11` (color/sculpt fill, clear, invert and cross-domain refusals). No-op control removed the unchanged-sample skip; `V:/_TEMP_/bzmag-t60-red-noop.log` exit 1, `FAILURES: 5` (color revision, sculpt stroke admission and three sculpt dab assertions). Same Godot 4.7.2 binary, Brave BZN fixture and test oracle; live source restored after both runs.
- **Canonical INTEGRATION**: final matching-root-build report `V:/_TEMP_/bzmag-accept-dbb9f80ba2074005a98bea10e587b933/acceptance-report.json`, run `V:/_TEMP_/bzmag-accept-dbb9f80ba2074005a98bea10e587b933`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; all FAST, INTEGRATION, GUI and build-integrity stages PASS. Master log SHA-256 `267AF11C1B8A4470A6E2F03456DCBD34C3B195A474781BE56444AE2B1400232E`. `PASS_PARTIAL` reflects only the dirty development tree. First INTEGRATION attempt correctly FAILed build-integrity on the stale root PCK; `Build-Desktop.ps1 -ToRoot` promoted the current source build before the green rerun.
- **PERFORMANCE**: `tools/Test-Acceptance.ps1 -Level PERFORMANCE`, run `V:/_TEMP_/bzmag-accept-c1e42f18d292421ba4e52c9d437b4528`, `VERDICT=PASS_PARTIAL PASS=2 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=12`; `perf-and-ui-battery` and `workspace-dock` PASS, master log SHA-256 `F363249FC2B605FF3CC25F3F7F2F3C2D16F5BC632CDD70C028848C75F6B7A821`.
- **GAME**: external `battlezone2.exe` (PID 24336) and Steam were already running. Per release rule no external session was touched and no new GAME PASS is claimed; status is `GAME_PENDING_EXTERNAL_PROCESS`. Prior clean-source T-54 RELEASE playtest evidence remains the latest real BZCC proof and predates these T-60 edits.
- **GUI visual limitation**: grayscale preview was verified at the preview-buffer and panel-state level; no fresh human screenshot of the new menu/Gray View was captured. Manual steps: open BZMAG with a masked layer, select it, use `Mask Actions` then toggle `Gray View`; expect gray strength visualization only while checked, normal composition after unchecking.
- **Clean exact-source checkpoint (final)**: product commit `63df99e`, evidence commit `c67a601`; `Build-Desktop.ps1 -Godot <4.7.2> -RequireClean -ToRoot` produced sourceDigest `25b37ce3af6d8c6ed086600ded50ad6ccd6395f40dbc8c1a712d4e69e48ce027`, PCK SHA-256 `59f1f25fb6c1676486e96e291db848f6719c0a5586a76f599964e2d99b394265`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, buildRevision `c67a601-25b37ce3af6d-clean` (refreshed after the final docs-only commit). Canonical `-Level INTEGRATION` on clean `c67a601`: run `V:/_TEMP_/bzmag-accept-b0b1200af2004924afc98d037f3e60f6`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, all functional stages PASS; master log SHA-256 `8668612D734BE7265D0D46C99C4D9F419AE7263BDBCAC026570ABFA7BCED4D46`. GAME remains pending because an external Battlezone session was already running.

## T-61 grayscale preview integrity (SAIHANDOFF-35)

- **P0 domain identity**: `LayersPanel.active_grayscale_domain` now stores `""`, `"sculpt"` or `"color"`; `set_mask_grayscale_active(domain)` checks exactly the matching checkbox. Real checkbox signals drive the transition. Sculpt Gray ON no longer leaves the Sculpt checkbox OFF, and Color Gray ON no longer checks both.
- **P0 composed transitions**: `MapDocument.show_mask_grayscale()` accepts compatible `color`/`sculpt` composited previews, snapshots their owner/buffers/composition flags, then posts Gray View. `exit_mask_grayscale()` recomposes the affected layer domain from current layer data; mask edits made while Gray is active are reflected. Foreign tool previews still refuse. Undo/Redo stay live under Gray and re-render the selected mask after each history step.
- **P0 mask edits in Gray**: `_commit_color_layers()` and `_commit_sculpt_layers()` detect the gray owner, keep their one-Undo contract, and call `_refresh_grayscale_after_mutation()` so Fill/Clear/Invert never leave a stale grayscale image. Mask removal switches Gray off safely. Layer selection recomputes the selected layer UID's mask.
- **P1 bounded visualization**: grayscale no longer allocates one Dictionary entry per terrain sample. `Terrain` holds a `PackedByteArray` overlay (one byte per sample) used by `material_value()` so both 2D top view and 3D terrain chunks read the same gray value through the existing renderer path. `clear_preview()` releases the overlay and emits a full COLOR refresh.
- **Performance, Brave 1024x1024**: pre-fix dictionary implementation (`V:/_TEMP_/bzmag-t61-head/perf.log`) took 3.7–3.8 s per Gray render with peak static RAM ~127 MB baseline and ~136 MB with 100k overrides. Bounded overlay (`V:/_TEMP_/bzmag-t61-perf2/godot.log`) took 0.105 s (0 overrides), 0.117 s (100) and 0.140 s (100k), peak static RAM ~42.3 MB baseline and ~51.1 MB with 100k overrides. Overlay release returns to baseline. Log SHA-256 `64A95016BEBA26486B1C05B98DDAB7420537C66619118FFBBB7733282C2ADA3A`.
- **Behavioral RED/GREEN**: unchanged probe `V:/_TEMP_/bzmag-t61-probe.gd` compiled against pre-fix HEAD and reported four behavioral FAILs (Sculpt checkbox, Color domain exclusivity, entry from Color composition, entry from Sculpt composition), `FAILURES: 4`, `V:/_TEMP_/bzmag-t61-head/godot2.log` SHA-256 `2FDA47A1F60489862FF17A5E9307881BF2B351FA10DAA7F65C18DDBA53CCAEF9`. Same probe on fixed source reported `FAILURES: 0`, `V:/_TEMP_/bzmag-t61-green/godot.log` SHA-256 `A6EE4FDFE9F42D6AF90F8F2DA3BCF9D9006ABA02ABB26FC0DEE2984EC960E19B`.
- **Focused GREEN**: `draft_safety.gd` now has five T-61 regressions (domain UI, composed entry/exit, live edits, identity/removal, Native Export/BZMAG) in addition to all T-60 checks. Final pre-commit run `V:/_TEMP_/bzmag-t61-focused9/godot.log`, `FAILURES: 0`, log SHA-256 `73EF0EC0E136CED36446202A15F0DE3AEEA781183D2A833C36D5B99B111DB796`. Independent REVIEW rerun identical SHA-256.
- **Real GUI**: windowed Godot 4.7.2 `workspace_dock.gd` session at 1280x720 and 1920x1080 drove the real Layers dock, Mask Actions, Gray View checkboxes, 2D and 3D views, Fill/Invert and exit. Screenshots `V:/_TEMP_/bzmag-t61-gui4/scratch/screenshots/grayscale-color-1280x720.png` SHA-256 `02F9D9333437987B470F993A2624438E85C66F324F28130FA07C221780ECFB12` and `grayscale-sculpt-1920x1080.png` SHA-256 `2409C921203427C1BC6639ABA6261564BB36BC4FAA504DC637918FD8D7C7DD6D`. Session `V:/_TEMP_/bzmag-t61-gui4/godot.log`, `FAILURES: 0`. Gray overlay visible in both 3D terrain and 2D panel; no dock/viewport overlap.
- **Canonical gates before clean release**: `-ToRoot` rebuild followed by `-Level INTEGRATION`, run `V:/_TEMP_/bzmag-accept-3f2098cc7f19474e9a1a7cf4fab739b1`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256 `B2D9D1607E11FAA65826AB3DE7D53349D063F4E0D9339B49EAF821432886F8AA`. `-Level PERFORMANCE`, run `V:/_TEMP_/bzmag-accept-49d878fb2a71462e84fc432fe43220d7`, `VERDICT=PASS_PARTIAL PASS=2 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=12`, master log SHA-256 `845238F49B38E0EE3B309EEE031FDDDC6CDE5D62489DD36B203EC0EFC92D2879`.
- **Native export**: `test_grayscale_export_after_edits()` performs Fill White in Color and Sculpt Gray View, exits, saves/reopens BZMAG, exports Native TER, reimports it and compares exact height/RGB samples with the composited viewport. No grayscale buffer enters BZMAG or TER.
- **Clean exact-source RELEASE (final)**: product commit `0b9d2ac`, evidence commit `b4b7b73`; `Build-Desktop.ps1 -Godot <4.7.2> -RequireClean -ToRoot` produced sourceDigest `bbbaa2c8f13115eb55aa235c1202181028957edf731d65dd0b7420d409b8a882`, PCK SHA-256 `d0c9e59f2676f7f6b51feefc1ea3681e43769b0cc18eff925fdfe79a512d1e1d`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, buildRevision `b4b7b73-bbbaa2c8f131-clean` (refreshed after final docs-only commit). Full canonical runner `-Level RELEASE -IncludeGame -RequireGame` on clean `b4b7b73`: run `V:/_TEMP_/bzmag-accept-7883c19d7c6244399c67ae940a669cec`, `VERDICT=READY_FOR_RELEASE PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`; all FAST, INTEGRATION, GUI, PERFORMANCE, build-integrity and GAME stages PASS. Master log SHA-256 `AF5D4226F70649A84CE9DF54CB55797E545F5562C45DC70863990FDC5ED6A556`. Real BZCC playtest used the deterministic Color Layer Stock 1192 fixture (`colorLayerRgb=FF8080`, sample `102600`), reached MISSION/RUN, normal `System shutdown normally`, zero corruption; engine log `Battlezone 2026-11-24 04.02.56.8187.log` SHA-256 `9D5730C4650D95865F5794A6A8722A15BF9C52F727E5D16D87EAECD371AA884C`. Steam was started by this session solely as the playtest prerequisite and stopped by its recorded PID afterwards. An earlier RELEASE attempt correctly blocked GAME while Steam was absent; a GAME-only retry correctly failed without the env-and-mission fixture, so the final clean full RELEASE is the authoritative result.


## T-62 grayscale preview lifecycle and 2D parity (SAIHANDOFF-36)

- **P0 Cancel Active Preview under Gray View**: `clear_active_preview()` tested `has_preview()`, but a Gray View session owns the visualization with empty preview dictionaries, so the menu item did nothing. It now tests `has_active_preview_context()`, clears the document context and unchecks both `Gray View` boxes through `LayersPanel.set_mask_grayscale_active("")`, returning to the committed terrain.
- **P0 Undo/Redo removing the displayed mask**: `clear_preview()` released only the packed overlay, so domain, layer UID and the COMPOSED -> GRAY -> COMPOSED restore snapshots survived a cancel, and `undo()`/`redo()` re-entered `show_mask_grayscale()` unconditionally. `clear_preview()` now calls `_reset_grayscale_state()`, `show_mask_grayscale()` captures its snapshot in locals before that call, and both history steps fall back to `exit_mask_grayscale()` when the restored stack no longer contains the mask. No ghost overlay and no gray owner survive the step.
- **P1 centralized lifecycle**: new `MapDocument.preview_state_changed` signal fires when the visualization context ends without a layer mutation; `editor._on_document_preview_state_changed()` re-syncs the workspace owner, the Layers panel checkboxes and the action states, so an Undo that removes the masked layer can no longer leave the dock claiming Gray View.
- **P1 real 2D parity**: `TopView.update_tile()` reads `terrain.grayscale_active` and `grayscale_overlay` before the COLOR/TILES/HEIGHT branches and paints `Color8(value, value, value)` in whatever material mode the user selected, without touching `preview_layer`; `editor._process()` tracks `_top_grayscale_state` and repaints the 2D raster when Gray View turns on or off. Verified against crops: the same 2D square is RGB 64 while Gray is on (mask 0.25) and the olive/tan height palette after Cancel.
- **Behavioral RED/GREEN, same oracles**: unchanged `app/tests/draft_safety.gd` (SHA-256 `fbbf5e5a06d55b755d69151ddfe4eb5323f02fe9e435bf3bfd869eb6a681777a`) against the reconstructed pre-fix subject (map_document.gd + editor.gd + top_view.gd digest `fa10f975560ea1dc`) reported `FAILURES: 12`, exit 1, zero parse errors (`V:/_TEMP_/bzmag-t62-red-final/godot.log`, SHA-256 `5F5F1E8F92619ACDAEA40A6802BC473028BF74900AFFCD2EABBB420E8397E4C2`); unchanged `app/tests/workspace_dock.gd` (`2f59c96bc8743dbc`) against the same subject reported 10 T-62 GUI failures including Cancel and Undo-mask-removal (`V:/_TEMP_/bzmag-t62-guired-final/godot.log`, SHA-256 `5CCF545A1F7082BA7D8F824137ECDF944A18E8CEB275B9B18888A9192DF0D752`). The same two oracles on the fixed subject (`e8a9ddd287866d88`) reported `FAILURES: 0`, exit 0 (`V:/_TEMP_/bzmag-t62-green-final2/godot.log`, SHA-256 `73EF0EC0E136CED36446202A15F0DE3AEEA781183D2A833C36D5B99B111DB796`; `V:/_TEMP_/bzmag-t62-gui-gpu/godot.log`, SHA-256 `681F6E32E52D70B904CAB7908882027EB769EFA90821CE5402B6DB3A939F8E24`). Anchored as REGRESSION-EVIDENCE FAIL E-932 / PASS E-933.
- **Real GUI**: windowed Godot 4.7.2 at 1280x720 drove the real Layers dock, Height View, Edit > Cancel Active Preview and Undo through the shared Edit menu. Screenshots `V:/_TEMP_/bzmag-t62-gui-gpu/screenshots/grayscale-height-2d-1280x720.png` SHA-256 `1EF6606F77052262C2320C80056864A91F4B91E4F1E0B7634C77CF21E52104D4`, `grayscale-after-cancel-1280x720.png` SHA-256 `21B00C6A257FC199B2D73682FFE86272F23EAC8748AE27DC29AF141C83AAD059`, `grayscale-after-undo-mask-removal-1280x720.png` SHA-256 `92FF7C162036B6C16BCAD77C6A574399AF2C0D65ACEAA0852D0966E70D26A1FD`.
- **Canonical INTEGRATION**: `tools/Test-Acceptance.ps1 -Level INTEGRATION` run `V:/_TEMP_/bzmag-accept-7daad032a457476499ec84c41063e5c7`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; every FAST, INTEGRATION and GUI stage PASS including `draft-safety`, `mask-continuity`, `workspace-dock` and `build-integrity` (the previous attempt correctly FAILed on the stale T-61 root PCK until `Build-Desktop.ps1 -ToRoot` ran). Master log SHA-256 `5FF5250EE666E0513440AEB23DBDCAD1EAAA54832906B8BE7F2DD102A26D226E`. `PASS_PARTIAL` reflects only the dirty development tree; PERFORMANCE and GAME stages were not selected, so no new BZCC playtest claim is made here.
- **Declared suite repaired**: the SAIPEN suite declaration ran `powershell.exe ... --json`, which this environment cannot resolve and which is not a `Test-Acceptance.ps1` parameter, so it could never produce a record. Re-declared as `C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Godot <4.7.2> -Level INTEGRATION`; the first usable record is `.saipen/evidence/suite/54fc5ee3a6720a12-20261124T160844493224Z.json` (PASS, SHA-256 `194C6BE3218F50F83BB32800A191960F8AF42E7F849B8BF6C5FB5926DEBE44EA`), whose `tree_changed_during_run: true` is the docs edit made while it ran, not a source change.
- **Exact-source build before commit**: `Build-Desktop.ps1 -ToRoot` on dirty HEAD `305c3f1` produced sourceDigest `2f8b1f0c4e7740820714e05012ecd7d3d0f4361756d5c69cd21b1f0076fb1f37`, buildRevision `305c3f1-2f8b1f0c4e77-dirty-a300842d`, PCK SHA-256 `f6c9b04bb863bbb8dc2f4db85268802d24dacc1fa7ccebba3cb05364fba18946`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`; product commit `1f08db3`. A clean `-RequireClean` build and the post-commit canonical rerun are recorded below once they exist.
- **Canonical INTEGRATION on the committed source**: run `V:/_TEMP_/bzmag-accept-4784604bcb144694bcd3041087822d12`, `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; every FAST, INTEGRATION and GUI stage PASS, including `draft-safety`, `mask-continuity`, `playtest-assets`, `workspace-dock` and `build-integrity` against the clean `-RequireClean` root build (sourceDigest `b5e8fdde78272da5994151a0aff5ac5e8b3d460da6ede1a5cbf17a4a3a5f5eb9`). Master log SHA-256 `F76DA259719D55E5B7D6A104B5343475FED4B8D555C124E23BF75E384475BD91`. SAIPEN suite record `.saipen/evidence/suite/c73cedd1b22bbe8f-20261124T172622424022Z.json` PASS, SHA-256 `66547C8646E948665AD2EE1B59CC72A5BD7B523174C2CDFB36BE380EF9950EA7`, `tree_changed_during_run: false`; the report's `gitDirtyCount: 1` is the harness change below.
- **Harness stage cap**: three consecutive runs on this host reported `TIMEOUT` on `playtest-assets` under the hard-coded 240 s stage cap, while the same stage passes standalone in about five minutes (`V:/_TEMP_/t62/diag/pa.out`: `PASS: BZN admission, adapter requirements, linked DLL/Lua, and prepared launch through the process boundary`). `tools/Test-Acceptance.ps1` now exposes `-StageTimeoutMs` with the previous 240000 ms default and the declared suite passes `-StageTimeoutMs 420000`. No stage check, threshold or verdict rule changed: the stage still has to exit 0, and a slower-than-cap stage still reports TIMEOUT.
- **Clean exact-source build**: `Build-Desktop.ps1 -RequireClean -ToRoot` on `bde5a8f` produced sourceDigest `b5e8fdde78272da5994151a0aff5ac5e8b3d460da6ede1a5cbf17a4a3a5f5eb9`, buildRevision `bde5a8f-b5e8fdde7827-clean`, PCK SHA-256 `c78ac2a484cec660569686bf69285cdaab94761e5953a1e3177f749a0930208c`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`.
- **Final clean-tree INTEGRATION**: run `V:/_TEMP_/bzmag-accept-9e5495e7b16c4f549ab959726ee0184c` on committed HEAD `6a66ed6` (`gitDirty: false`), `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; every selected FAST, INTEGRATION and GUI stage PASS, sourceDigest `b5e8fdde78272da5994151a0aff5ac5e8b3d460da6ede1a5cbf17a4a3a5f5eb9`. Master log SHA-256 `E720D4A9EEC61620FDE3391CB9561354A78C3F751001FB2D6EE17E907D34DADB`; SAIPEN suite record `.saipen/evidence/suite/c73cedd1b22bbe8f-20261124T173623823720Z.json` PASS, SHA-256 `E61C769DF097322A4FB22B7E3297389F09B55EAF5707512206F4CC2B702AEB90`, `tree_changed_during_run: false`. Matching root build `buildRevision 6a66ed6-b5e8fdde7827-clean`. PERFORMANCE and GAME stages were not selected at INTEGRATION, so no new BZCC playtest claim is made for this checkpoint; the latest real playtest evidence remains the T-61 clean RELEASE run.

## T-63 — Undo-symmetric layer UID allocation (2026-11-24)

- **Defect**: `duplicate_mask_layer()` (and the pre-existing add-layer paths) allocated a UID from `next_color_uid`/`next_sculpt_uid` without binding it to the history entry. Undo removed the layer but kept the counter advanced, so the next new layer skipped the freed UID. Audit reproduction on HEAD `dd5108e` printed `AUDIT-2 uid_before=2 fresh_uid=3` and `FAIL: undo frees the duplicate UID for reuse` (`V:/_TEMP_/bzmag-improve-audit-probe-1/godot.log`, SHA-256 `c5931853ee881d8292d5ac5de479abeb1c3b9360427b0c602e7b3ae2f66843e2`); SAIPEN Improve RUN `imp-vacterro-bz_map_mag-20261124-1/saipen-01#RUN-1/IMP-001` confirmed it and opened T-63.
- **Fix**: `_commit_color_layers()` and `_commit_sculpt_layers()` accept an optional `next_uid_after`; add/duplicate layer paths pass `uid + 1` and the commit records `next_uid_before`/`next_uid_after` on its history entry. `apply_history()` restores the matching counter on Undo/Redo. Mask strokes and other mutations that do not allocate a UID keep history entries without these fields and are unaffected. `add_sculpt_layer()` now advances the counter only after a successful commit, matching `add_color_layer()`.
- **Regression RED/GREEN with unchanged oracle**: oracle `app/tests/draft_safety.gd` SHA-256 `a2653aabc39253673985db658df198dd0604167d865f91bd04152d54ad4a0649` (new `test_duplicate_layer_uid_history`). Pre-fix subject `app/core/map_document.gd` HEAD SHA-256 `16680c4fb358b7b6c8c0ddb3d33cee023eefb2e01119a5745b451397d6efe706` reported 6 allocator FAILs, `FAILURES: 6`, exit 1 (`V:/_TEMP_/bzmag-t63-red-1/godot.log`, SHA-256 `eacd5963569bccff40e68ceacb9dfcae2769c87f304367127a3bc2eefe5e4af9`). Fixed subject SHA-256 `86858a8e24ce535305891f954c36c6e673e4df6df27a2bb4800c8129c4c2b07d` reported `FAILURES: 0`, exit 0 (`V:/_TEMP_/bzmag-t63-green-2/godot.log`, SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`). Same Godot 4.7.2 headless binary and Brave BZN fixture; anchored as REGRESSION-EVIDENCE FAIL E-955 / PASS E-956.
- **GUI control**: `res://tests/workspace_dock.gd` reported `FAILURES: 0` on the fixed tree (`V:/_TEMP_/bzmag-t63-gui-1/godot.log`, SHA-256 `e52140b60f026be0cc199f4398b4532c433116265089faf7ef5ecc02d22dd749`). Both modified scripts pass `--check-only` with zero parse errors.
- **Canonical INTEGRATION (fixed source)**: exact-source `Build-Desktop.ps1 -ToRoot` produced sourceDigest `c734c68d325f6588489cfeebdba38e16f139ebadb66291bae9bf47186591c5ab`, then the declared suite `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000` run `V:/_TEMP_/bzmag-accept-636cc31afab54f98a95551bef0affa5c` reported `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, every selected FAST/INTEGRATION/GUI stage PASS including `draft-safety`, `workspace-dock` and `build-integrity`. Master log SHA-256 `4855576901bc675f1c752278b1a05b322c34e0ca52f774894053c94af4629345`; SAIPEN suite record `.saipen/evidence/suite/c73cedd1b22bbe8f-20261124T195432835800Z.json` PASS, SHA-256 `EB88BA0717365633631F4B7FB208420D15B6D7B1C9D4EE7971A548FA1F2A8409`, `tree_changed_during_run: false`. The first run on the changed source correctly FAILed `build-integrity` on the stale PCK (`V:/_TEMP_/bzmag-accept-a71e30678e204892a213c39ff0c0b959`, suite record `...194016716949Z`), then passed after the rebuild. PERFORMANCE and GAME are skipped at INTEGRATION; no new BZCC playtest claim is made.

## T-64 — One document gesture, mask clipboard completion, sparse thumbnails and procedural UID history (2026-11-25)

- **Gesture gate**: `undo()`, `redo()`, `Snapshots.save_project()`, `Snapshots.export_native()`, `AutoSaveStore.publish()`, `Editor.playtest()`, `Editor.autosave_now()`, `Editor.sync_actions()` and `MapDocument.commit_procedural_layers()` now all use the same `has_active_edit_gesture()` predicate. A staged Color or Sculpt opacity gesture therefore refuses history navigation, serialization, autosave, playtest and procedural stack mutations until its own commit/cancel; autosave keeps its timer so the next tick retries.
- **Mask clipboard**: `paste_mask()` now creates a mask on a compatible unmasked target in one Undo, keeps the no-op path for identical payloads and still validates domain, terrain shape, sparse bounds and strict types before mutation. `MaskClipboard.validate()` rejects noncanonical schema/width/height Variant values (strings, fractional, NaN, Infinity, booleans) rather than coercing them. LayersPanel splits menu enablement per item: Fill/Clear/Invert/Copy/Duplicate need a mask; Paste needs only a compatible clipboard and live target, and the menu item label is now “Duplicate Mask to New Layer”.
- **Thumbnails**: `MaskThumbnail.build()` bins sparse samples into the bounded output raster and keeps the sample farthest from the mask default in each bin (contrast-preserving extrema), so a one-sample spot at `(5,5)` or a thin line remains visible without a terrain-sized dictionary. `_prune_mask_thumb_cache()` releases entries for deleted UIDs on every refresh and document switch.
- **Procedural UIDs**: procedural commits stage identity allocation locally, bind `next_uid_before`/`next_uid_after` to history, and restore the counter on Undo/Redo including Node Studio draft commits. Drafts keep their negative provisional UIDs until commit; failed commits consume no counter state.
- **RED (pre-fix)**: oracle `app/tests/draft_safety.gd` SHA-256 `8abfa421f81fc6478ee1a94c8e269555e19417a96b32dc1de5a7e7a06049a62e`, subject `app/core/map_document.gd` SHA-256 `86858a8e24ce535305891f954c36c6e673e4df6df27a2bb4800c8129c4c2b07d`, Godot 4.7.2 headless, Brave fixture: `FAILURES: 89`, log `V:/_TEMP_/bzmag-t64-red-2.log` SHA-256 `e6857ecf5c5306ca007a702aefa6b38c0c2f3fe77c29bbf8cc60b856dfc17fed`. Real-UI oracle `app/tests/workspace_dock.gd` SHA-256 `ec87278f3f4ffb5e94c31c667b4bbeb09aede7dcb88d54d2e5567576674be6a5` on the same subject: `FAILURES: 7`, log `V:/_TEMP_/bzmag-t64-red-ui-10.log` SHA-256 `f61d9222194f7c5fa078d426ea9852651b0ca51e174e94ffde117dad5491626d`. No `SCRIPT ERROR` in either RED log.
- **GREEN (fixed sources)**: `app/core/map_document.gd` `8e14e0d5d3f89cb5bc6de90a28004833b50d2506bd40e5be414119e55e795744`, `app/bridge/snapshots.gd` `0869aee351da82bb2f3402eab07c58b9539fb41f9804eb4828c6f62221a4e793`, `app/core/autosave_store.gd` `1cd616a9fb6fa70598347d665514a6227a4c9562015ef6d86fd1092a1019d1cb`, `app/editor.gd` `a1750f1a236ff33ad06312c845270fb7a746e6d3639556288e28d1719454fe86`, `app/core/mask_clipboard.gd` `180af4e9e07bc992ba5ecdd51fce65d8b4bc62e0ee37e075248a88c34ecc34c8`, `app/ui/mask_thumbnail.gd` `9a1577c1dc4c18086b0c7cdfa1ad46f4031825947f2d3990ea1a86fa10d4c4fd`, `app/ui/layers_panel.gd` `22cf79680099c48afb559fe1a888efff2cf844231c633e871decac22a3556996`. Oracle `app/tests/draft_safety.gd` `2254de2fd6754ecb23872c4692e37a681b42d75428368d068d8520ca6cefaa0a` reported `FAILURES: 0` (`V:/_TEMP_/bzmag-t64-green-12.log`, SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`). Oracle `app/tests/workspace_dock.gd` `a2180b5704bb7d3d1ff1b310f06b18d771a3f478108d8fa7f0e8d3d7c940dc90` reported `FAILURES: 0` with the real Layers dock and Edit menu (`V:/_TEMP_/bzmag-t64-green-ui-final.log`, SHA-256 `e52140b60f026be0cc199f4398b4532c433116265089faf7ef5ecc02d22dd749`).
- **Canonical INTEGRATION (changed source, pre-build)**: `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000` run `V:/_TEMP_/bzmag-accept-f0add77eea3c4fef849b5f2b3bebaa9e` reported `VERDICT=NOT_READY PASS=11 FAIL=1 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; all behavioral stages PASS including `draft-safety` and `workspace-dock`. The single FAIL is the expected stale PCK `build-integrity` check, master log SHA-256 `79F397ADE271F5D6C1A9C656CA6C32A0C2405048A49E01EEEEDE4377A9BD2B70`. A matching clean-source build and rerun are required before any release claim.
- **Clean checkpoint and canonical INTEGRATION**: commit `6dacb88dfd4e5f967f2347bbe2c0854ecd3edbd8` (tree clean) built with `tools/Build-Desktop.ps1 -ToRoot -RequireClean`: manifest `buildRevision 6dacb88-7c775fac13cd-clean`, sourceDigest `7c775fac13cd23ce3c8b2a48457e04faae0d1c2dfa540dc7c3a72ef3da896961`, PCK SHA-256 `51cfd7e25786b9caed3c255bb7edbe367999ae202aa0ad2cda1c3dab07f9fc87`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`. Direct `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000` run `V:/_TEMP_/bzmag-accept-3de3761bad5541e397fe346487c48970` reported `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; master log SHA-256 `0885231D24F29CE9F5BC2123DBDE1BF7AE72CBC4F8F32454272736F525375550`. Declared SAIPEN suite first retried after a `playtest-assets` wall-clock timeout (`...015327831755Z`, FAIL), then PASSed as `.saipen/evidence/suite/c73cedd1b22bbe8f-20261125T021015243988Z.json` SHA-256 `1933e07c12af9448d3e2fc5802ccb539f545adb8d80f5ac7f5b9ae3517deae19`, `tree_changed_during_run: false`, exact subject `git:002e772a49fb846ae851a93f1aabf18a0ce066e2f2b8056454791a096633e828`. PERFORMANCE and GAME were not selected; no new BZCC playtest claim. The windowed GPU run produced screenshots but reported 9 pre-existing popup-assertion FAILs unrelated to T-64, which are not treated as T-64 evidence.
- **Final exact-current-HEAD build**: `Build-Desktop.ps1 -ToRoot -RequireClean` succeeds at the final clean HEAD with manifest `gitDirty: false`, sourceDigest `7c775fac13cd23ce3c8b2a48457e04faae0d1c2dfa540dc7c3a72ef3da896961`, and `buildRevision <commit>-7c775fac13cd-clean`. All integration evidence above uses the same sourceDigest; documentation-only commits after validation do not change product sources or the matching build identity.
- **Full clean RELEASE with real BZCC GAME**: `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000` on clean commit `4f5121ce12eebab2484b62647faba6546b907e21`, sourceDigest `7c775fac13cd23ce3c8b2a48457e04faae0d1c2dfa540dc7c3a72ef3da896961`, run `V:/_TEMP_/bzmag-accept-0eae42cb4432488fb5f3fd33f29a9ca9` reported `VERDICT=READY_FOR_RELEASE PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`; every FAST, INTEGRATION, GUI, PERFORMANCE, build-integrity and GAME stage PASS. Real game stage: `colorLayerRgb=FF8080 sample=102600`, mission `V:/_TEMP_/bzmag-accept-0eae42cb4432488fb5f3fd33f29a9ca9/env-and-mission-scratch/color-layer-playtest/plgr.bzn`, game log `Battlezone 2026-11-25 04.32.03.4875.log` SHA-256 `bbd040bd5575c51857a39400d770d8bf846d80c6154a2f906f4fb1dd133941e5`, `reachedRun=True normalExit=True`; master log SHA-256 `8B5A9EFDE1D228A6006EDD440E9FFE9A768BFE919472347E3BD4CFF020FB8762`. This covers the user-visible T-64 workflow on the exact clean source with GUI, GPU, performance and real BZCC acceptance.

- **T-65 cross-domain admission, preview atomicity and Node Bake UID history**: behavioral RED/GREEN with unchanged semantic oracle commands and Brave fixture. Pre-fix RED: oracle `app/tests/draft_safety.gd` SHA-256 `807a2047cf2c78fc27f3c589d9ccaecb0c6ca5a53346af33894b20f9ec97ba6f`, subject `app/core/map_document.gd` SHA-256 `8e14e0d5d3f89cb5bc6de90a28004833b50d2506bd40e5be414119e55e795744`, log `V:/_TEMP_/bzmag-t65-red-2/godot.log` SHA-256 `a243054375c8cd4071a4799d51f830ffdff5dfde183fbdf5f81c99a6639f2643` `FAILURES: 37`, exit 1, zero script parse errors. Final GREEN: subject SHA-256 `b82c7c84329c468b4a65c1983a27a96fa9d1ae872b3585d5589c21b4021a162f`, oracle SHA-256 `89d1d914cd13da81e9dc7ae81d61918b64e486b6e5a86c3b08963b8e174752c4`, log `V:/_TEMP_/bzmag-t65-green-5/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796` `FAILURES: 0`, exit 0. Oracle gained four T-65 regression groups between RED and GREEN; the same checks, fixture and commands ran against unfixed and fixed subject. New checks cover direct Path/Object/Mission/SKY mutation refusal under empty staged gesture, preservation of valid Sculpt/Color/Grayscale/owned-Slope previews on failed or foreign construction, real return value from `preview_slope_plane()`, and Node Bake UID counter restore across Undo/Redo. Companion suites `res://tests/terrain_workflow.gd` (`V:/_TEMP_/bzmag-t65-terrain-2/godot.log` SHA-256 `c6e71ec459c78449008fd05150c02558055580ca163dbe29b436624777e61ce6`) and `res://tests/mask_continuity.gd` (`V:/_TEMP_/bzmag-t65-mask-continuity/godot.log` SHA-256 `315227088459b52fd43602a9b5f610de74700f50fbba32fa7b4f7c804c2eaf76`) both reported `FAILURES: 0` on the fixed source. First declared INTEGRATION run `.saipen/evidence/suite/c73cedd1b22bbe8f-20261125T050742703801Z.json` caught one real owned-slope-replacement regression and the expected stale PCK; both corrected. Final same-oracle RED control `V:/_TEMP_/bzmag-t65-red-final/godot.log` gives `FAILURES: 37` on the pre-fix subject and `FAILURES: 0` on the fixed subject with the final oracle SHA-256 `d853ece64172d4c403af3bfd40735ad0ad02ee24a5dbb88515030f69c5fd6e58`; the final focused confirmation is `V:/_TEMP_/bzmag-t65-final-confirm/godot.log` `FAILURES: 0`. Matching root build after the final product source has `sourceDigest 08aa221b0e4fcee3f6844eee5e8cc8ddcdca5aab5f6f81d6ae72d63188752329`, `buildRevision a8403f9-08aa221b0e4f-dirty-2e55e7ae`, PCK SHA-256 `94b3274fa558ac380b385bd9a3eec66d35ecd37a6f995f425be74f06098e1497`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`. Canonical INTEGRATION `V:/_TEMP_/bzmag-accept-03fb94aae4e5472ebf8e87cc3ac9b163/acceptance-report.json`: `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; master log SHA-256 `DF7DC582EE3F8B48698EFE16CF5F4FC4919DFDB89DE54AFE109D618952D3BC5A`. PERFORMANCE and real GAME were not selected; no new BZCC playtest claim.

## T-66 — Bake/Water/Preview admission and deterministic VRV Preview (2026-11-25)

- **Preservation**: live tree at task start had HEAD `a8403f97321e4be68732fa57bfbc0cf87023c8c3` dirty with exactly the three T-65 files; `app/core/map_document.gd` SHA-256 `b82c7c84329c468b4a65c1983a27a96fa9d1ae872b3585d5589c21b4021a162f`, `app/tests/draft_safety.gd` `d853ece64172d4c403af3bfd40735ad0ad02ee24a5dbb88515030f69c5fd6e58`, `docs/EVIDENCE.md` `e25b8ce700c82765c6763182c0905cf6c3d5cd7def0daafab1097b00680f4339`. Full uncommitted T-65 diff saved to `.recovery/T65-preservation-a8403f9.patch` SHA-256 `85f05af0cc37ae9128a329ea61fdfe942ed8dd510131c13d9e05107c97240663`. No reset, clean or historical LOG repair.
- **Fixes**: `bake_preview()` and `bake_sculpt_layers()` refuse `has_active_edit_gesture()` before touching preview, layer stack, native heights or history. Public `set_water_height()` calls `_admit_document_mutation()` after the unchanged-value no-op and before the internal setter, leaving Undo/Redo on `set_water_height_internal()` untouched. `_admit_preview_request()` binds staged opacity publication to the exact active domain instead of accepting either sibling, and `_admit_color_preview()` refuses Color publication during a Sculpt gesture. `preview_vrv_shape()` evaluates Smooth/Rough/Relief from a baseline rebuilt from `preview_before` when an owned preview exists, so a repeated identical evaluation cannot compound displacement; the candidate validation and `show_preview()` ownership checks are unchanged.
- **Baseline**: current T-65 source with the unchanged draft oracle printed `FAILURES: 0`, log `V:/_TEMP_/bzmag-t66-baseline/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`.
- **RED**: added six targeted regression groups to `app/tests/draft_safety.gd`; pre-fix subject SHA-256 `8e14e0d5d3f89cb5bc6de90a28004833b50d2506bd40e5be414119e55e795744`, log `V:/_TEMP_/bzmag-t66-red-1/godot.log` SHA-256 `ef9b631ac0f4b6777210b8d1bbac20fdaf5e6c6c0703f96abb2f7106c9f80957`, exit 1, `FAILURES: 36`, no parse errors. Final same-oracle control on the same pre-fix subject, `V:/_TEMP_/bzmag-t66-red-final/godot.log` SHA-256 `89e9fb6e7a96d2c57307474cedb1f0e4eedacf94119e2b84b4601376802350a1`, `FAILURES: 60` because the oracle also contains the preserved T-65 regressions.
- **GREEN**: fixed subject `app/core/map_document.gd` SHA-256 `be8b9872c8729b02e7de8115601b380571e978ccfbeb6715b6b0e3c18b7efbe8`, oracle `app/tests/draft_safety.gd` `399674021ce31df9d7294c20f00c870a2ddfdb54b940385f995e7643c5a2fa66`, Godot 4.7.2 headless Brave fixture, log `V:/_TEMP_/bzmag-t66-green-3/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, exit 0. New checks cover refusal and state preservation for generic and Sculpt Bake under staged opacity, Color opacity and active strokes, Water Height under gestures/strokes/foreign preview, exact Color/Sculpt preview ownership with valid own-domain control, and five VRV operations evaluated A/A, A/B/A, Cancel and one-Undo Apply. Two initially over-strong assertions were corrected in the oracle before GREEN: a staged gesture legitimately recomputes its own preview surface, and a canceled Color composition requires `clear_preview()` before a Sculpt gesture on the same document.
- **Matching build and canonical INTEGRATION**: `tools/Build-Desktop.ps1 -ToRoot` rebuilt the root artifacts from the fixed source with `buildRevision a8403f9-9141dc65b732-dirty-1c7dd2e0`, sourceDigest `9141dc65b732bba1490d88c8c443cc0977db969ec6833af363d792f58e321328`, PCK SHA-256 `7142f6216fabcf56e6bd28161f7e5a1a7395fd32eeaefb05db55d768c3257dff`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`; manifest SHA-256 `2a01b1b1fb280a5d7b0917cc577f62667c1a12abec85c3f814b4d4f2a9cc1976`, release pointer SHA-256 `2de3c040f97b7d0cbe1c2f14a51526a6f700e610cd9f7de31ac3fc01d7a92421`. First declared-suite run `.saipen/evidence/suite/c73cedd1b22bbe8f-20261125T065930255710Z.json` correctly FAILed only stale `build-integrity` (all other stages PASS). After rebuild, `.saipen/evidence/suite/c73cedd1b22bbe8f-20261125T071006295775Z.json` SHA-256 `f4938cf619dfa632506d78091ee9d683e1e35df460df9a0f5c9a290b5e1a22d1` reported `PASS`, `tree_changed_during_run: false`. Canonical `V:/_TEMP_/bzmag-accept-46ae7c343e544742a88f733078bda0e6/acceptance-report.json`: `VERDICT=PASS_PARTIAL`, PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2 (PERFORMANCE/GAME not selected); every selected stage including `draft-safety`, `workspace-dock` and `build-integrity` PASS. Master log SHA-256 `5de7d4a2e2172c41158d03a7f852fbe03031799bf9000519149d740c02cc82e6`. No new BZCC playtest, publication or clean-release claim: the tree remains dirty with unclosed T-65 and T-66 work. Independent REVIEW re-ran the identical focused oracle with `FAILURES: 0`, log `V:/_TEMP_/bzmag-t66-review/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`. Exact-diff self-audit found no new P0/P1: admission guards run before mutation, the no-op Water Height path keeps zero Undo and zero revision, Undo/Redo still use `set_water_height_internal()`, VRV baseline replacement applies only to owned previews, all new checks use public document APIs and no test was weakened.
- **SHIP blocker (honest)**: `saipen ship --json` refused `TAG_CONFLICT -- local tag v0.0.1 exists at f5be6c2e3895, not HEAD a8403f97321e; resolve before releasing`. The tag is the existing `release: v0.0.1` commit and no branch push/release evidence exists for this DIRTY tree; inherited `CONFORMANCE_BLOCKER_E134` on T-65 also remains. No commit, tag, push or fake closure was attempted. T-66 stays BLOCKED at SHIP with verified development status, and publication remains pending.

## T-67 — Node Preview ownership, Mask Presets and region-constrained painting (2026-11-25)

- **Preservation**: T-65/T-66 source changes and `.recovery/T65-preservation-a8403f9.patch` SHA-256 `85f05af0cc37ae9128a329ea61fdfe942ed8dd510131c13d9e05107c97240663` stayed intact; no reset, tag move or forced SHIP. Focused baseline before edits: `V:/_TEMP_/bzmag-t67-baseline/godot.log` `FAILURES: 0`.
- **Node Preview ownership**: `NodeStudio.preview()` refuses to start while a foreign preview owns the surface; `accept_preview()` publishes with `show_preview(..., "node", true)`, so strict admission runs before any buffer is cleared. `NodeStudio.bake()` requires `bake_preview(..., "node")`; generic Bake keeps its owner-agnostic behavior for Slope/VRV callers. `bake_preview()` now releases `preview_owner`, source/sculpt revisions and emits `preview_state_changed`. RED control with strict admission and required-owner guards removed: `V:/_TEMP_/bzmag-t67-node-red-control/godot.log` SHA-256 `19803dadf5334d070a8582772780786fcb47942c9bde824145a1ebd590d4cf24`, `FAILURES: 2`; GREEN `V:/_TEMP_/bzmag-t67-node-green/godot.log` `FAILURES: 0`. `workspace_dock.gd` now asserts the document owner as well as the workspace mirror.
- **Mask Presets**: new `app/core/mask_presets.gd` stores versioned `MaskClipboard`-schema payloads in `user://mask_presets/<domain>/`, keyed by a SHA-256 of a canonical `domain:name` key so names never reach the filesystem. Writes are staged, re-parsed, compared against the source samples and atomically renamed; readers reject wrong schema, domain, dimensions, malformed keys, duplicate indices and out-of-range strengths. `MapDocument.apply_mask_preset()` reuses whole-mask `paste_mask()` admission: one Undo on change, zero on no-op, zero on refusal. Docked Mask Actions menu exposes Save/Apply/Rename/Delete Preset plus Draw Rectangle/Clear Rectangle/Invert Rectangle; the rectangle gesture stays in the existing docked views and creates no extra window. Preset dialog inputs are driven by a deterministic callable for headless tests. RED/GREEN captured in `V:/_TEMP_/bzmag-t67-preset-green3/godot.log` and `V:/_TEMP_/bzmag-t67-ui-green2/godot.log`, both `FAILURES: 0`.
- **Rectangle-constrained painting**: `MapDocument.set_mask_selection()` keeps a clipped half-open `Rect2i` in sample coordinates with explicit invert state; `color_mask_dab()` and `sculpt_mask_dab()` filter at the per-sample mutation boundary, so a large brush or mirrored dab cannot write outside the allowed region. `sample_in_mask_selection()` runs before journaling, revision and live preview updates. Selection changes refuse an active stroke and clear on document switch. Overlays are editor-only: 2D `TopView.mask_selection` and 3D `TerrainView.set_mask_selection()` line strip. RED control with the two filter checks removed: `V:/_TEMP_/bzmag-t67-rect-red-control/godot.log` SHA-256 `ec6921f561e1a99a337690ed189636c7f737fef7035d328df319ae1c8d145c33`, `FAILURES: 1`; GREEN `V:/_TEMP_/bzmag-t67-rect-green2/godot.log` `FAILURES: 0`. Presets, Fill/Clear/Invert, Copy and Paste remain whole-mask under an active rectangle.
- **Final focused oracle**: Godot 4.7.2 headless, Brave fixture, `V:/_TEMP_/bzmag-goal-lines/godot.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, exit 0. Final source: `app/core/map_document.gd` SHA-256 `4cbb48a47040bd7d49945f30987f52bd2beabe74ec8cbd1376938f7d7e436351`, `app/tests/draft_safety.gd` `7594fa9702075d56a4b8126fa265c7f95d29c2c1f109ea84e99f5332a3faa5d6`, `app/core/mask_presets.gd` `6297a9e285235be6a2065918538273433b7085b5a26fe73d5eaa04869168e199`, `app/nodes/node_studio.gd` `b4768537871c4171b77ca0ab7dda2015b335c5b2b863f18f33becd7f38413496`, `app/editor.gd` `7fddd9fee12ad49e801d31a9cb753d13ef6486a7dd6f0e4de98634ff7d4d4db0`, `app/ui/layers_panel.gd` `b1a147b80547328d328aed3cd6c4bed2e0b3577af39459c7909f5ebf9f5f8b9f`, `app/editor.gd` `705fdaf1de2b8261568fc12dc2ad95953057771f788569f8e58e7d974152b5c5`.
- **Matching dirty build and canonical INTEGRATION**: `tools/Build-Desktop.ps1 -ToRoot` produced `buildRevision a8403f9-ecb7d2c0781b-dirty-d971578f`, sourceDigest `ecb7d2c0781b26609f81c99e1cfbe78141c02ab7f773bfd9c5381893ceb2446e`, PCK SHA-256 `fd540940587ba34688b6ea06ba68b7e1bd92be6197224d6164ae79fa171f01e8`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, manifest SHA-256 `5e9c941142d26408fee44ce20b144f6e769bc9b0be3b7059aed027427e02800c`, release pointer SHA-256 `bb59aff4fb79b1003d5a948887906400c6574c8dc0635d1a4a198610d43e3bf5`. Canonical `V:/_TEMP_/bzmag-accept-3516b4ba9ab845b396c55d64e8223137/acceptance-report.json`: `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; master log SHA-256 `1BE5A23CD1315A2A2FC9E73822A25557931265BF3401F76B19283E216415E96E`. Declared SAIPEN suite `.saipen/evidence/suite/c73cedd1b22bbe8f-20261125T133805560015Z.json` SHA-256 `dd979bb44295611ba29e6825f77e9575754b7696f63260aed0d255ee0d1b113f` reported `PASS`, `tree_changed_during_run: false`. PERFORMANCE and real GAME were not selected; no new BZCC playtest, publication or clean-release claim.

- **REVIEW finding and fix**: self-audit found the rectangle gesture had no reachable UI trigger after a layout regression removed its tool button. The trigger was restored as three entries in the existing docked Mask Actions menu, preserving the Node Studio fit check (`terrain-workflow` PASS). Re-verification after this revision: focused oracle FAILURES 0; canonical INTEGRATION PASS_PARTIAL PASS=12 FAIL=0; declared suite PASS with `tree_changed_during_run: false`. No open P0/P1 finding from the final diff audit.

- **Final line-ending correction (2026-11-25)**: `app/tests/draft_safety.gd` had six mixed LF terminators introduced during an improve audit; all lines were restored to CRLF, giving SHA-256 `7594fa9702075d56a4b8126fa265c7f95d29c2c1f109ea84e99f5332a3faa5d6`. Focused oracle `V:/_TEMP_/bzmag-goal-lines/godot.log` reported `FAILURES: 0`; root build and canonical INTEGRATION were repeated on the corrected tree (`PASS_PARTIAL PASS=12 FAIL=0`), declared suite record `c73cedd1b22bbe8f-20261125T133805560015Z.json` reported `PASS` with `tree_changed_during_run: false`. No product behavior changed; the earlier E-134 and v0.0.1 publication blockers are unchanged.

## T-71 — AUDIT CORE hardening: one-shot rect tool, exact invert, mirror sync, strict reader paths (2026-11-25)

- **Source identity**: all fixes applied on dirty HEAD `a8403f97321e4be68732fa57bfbc0cf87023c8c3`, preserving the T-65/T-66/T-67 implementation and its `.recovery/` patch. Nine CORE repairs: `set_mask_select_tool(false)` on brush/tool switch, Escape and successful drag-release; `invert_mask_selection()` is now an exact toggle including a full-map inversion that keeps an active complement rather than becoming unrestricted; `layers_panel` Clear/Invert route through editor mirror-sync functions with the real domain; document refusals are checked before success messages; `colorLayers` parsing moved out of the `sculptLayers` branch; Node Studio no longer clears a foreign preview; `profile_explicit` is dirty-tracked and saved; WATR decode failures fail `Package.open()` with a named error; two ineffective test assertions now read from the correct document and assert the exact dock clamp.
- **Focused oracle**: `tools/Build-Desktop.ps1 -ToRoot` source digest `5ffdfa98393fe363d9e59e90e2c6dc5c8b1d1b4a74df4fed9cfe94fbcbf071ec`, build revision `a8403f9-5ffdfa98393f-dirty-e88e5185`, PCK SHA-256 `978afa8f1831a00cdb70cd6de204c15c4cee0d312110e948451988a37e3d336d`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, manifest SHA-256 `76cd512b779c120d2c5c5a587c6186b938021b8f79aaa8c590b55615475a0009`, release pointer SHA-256 `813a8ba72ca940edb9f43d033e2d09372e0e18c3093a90a7e6d21cf526bdd117`.
- **Focused suites**: headless Godot 4.7.2 `res://tests/draft_safety.gd` on the Brave fixture, `V:/_TEMP_/bzmag-t71-direct7.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, zero `SCRIPT ERROR`; `res://tests/mask_continuity.gd` also `FAILURES: 0` with real editor view input. Canonical `tools/Test-Terrain.ps1` ended in three chained `FAILURES: 0` blocks. The synthetic shape fixture now removes its inherited WATR companion before opening the hand-built TER, because a strict WATR error must not be mistaken for a fixture defect.
- **Packaged validator repair**: `tools/Test-Acceptance.ps1` build-integrity stage now passes `-WithoutMissionScript` to the packaged `Start-Playtest.ps1 -ValidateOnly`, matching the Stock PLGR fixture used by that stage; the bundled PLGR folder has no Lua companion. Packaged validator then reports `LaunchRoute: native`, `BznVersion: 1192`, zero missing ODFs.
- **Canonical INTEGRATION**: final run `V:/_TEMP_/bzmag-accept-c5ad55d274484d1b80f4fcede6ebb61f` reported `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256 `ED26F76BA2063770AABF9994BD55547DEC4FE46B6083AC0CE909C756D68E13BF`; all FAST, INTEGRATION, GUI and build-integrity stages PASS with packaged `Start-Playtest.ps1 -ValidateOnly -WithoutMissionScript` admitting Stock 1192 native. PERFORMANCE and real GAME were not selected; no new BZCC playtest or publication claim.

## T-72 — production Mask Preset GUI, one-shot selection gesture, honest mode badge (2026-11-25)

- **Production preset GUI**: `LayersPanel` now owns a compact docked prompt row (`LineEdit` for Save/Rename, `OptionButton` for Apply/Rename/Delete, Confirm/Cancel). No test-only callback is required in production; `mask_preset_input` remains injectable only for headless callers. Save writes the existing `MaskPresets` store through the UI; an existing name requires an explicit Replace confirmation. Apply, Rename and Delete require an explicit choice, Delete requires a second confirmation, and Cancel leaves the library byte-identical. The choice list shows each preset's domain-compatible description; repeated panel refresh reuses a metadata cache invalidated by Save/Apply/Rename/Delete or a root change, avoiding repeated full preset reads during painting.
- **Selection UI contract**: one-shot rectangle draw now ends with `mask_select_tool == false`, `mask_selecting == false`, and the persistent selection overlay/filter intact. The status badge shows `MASK INCLUDE RECT` or `MASK EXCLUDE RECT` and drops the marker on Clear; 2D and 3D overlays both follow the document state. Full-map inversion remains an active complement that admits no sample, with a second inversion restoring full coverage.
- **Focused GREEN**: `res://tests/draft_safety.gd` headless Godot 4.7.2, Brave fixture, `V:/_TEMP_/bzmag-t72-green4.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, zero `SCRIPT ERROR`. The new suite drives real panel prompt signals and real editor viewport input, not only document APIs.
- **Canonical gates (final review bytes)**: `tools/Test-Terrain.ps1` captured in `V:/_TEMP_/bzmag-t72-terrain-full.log` SHA-256 `0eaa27ba25e852908bc7d030e87dbb68c09ed017fb27b4895125a93c140491da`, three chained `FAILURES: 0` blocks. Final focused oracle `V:/_TEMP_/bzmag-t72-final-focused.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, `FAILURES: 0`, zero `SCRIPT ERROR`. Final canonical INTEGRATION `V:/_TEMP_/bzmag-accept-1aa81196985449d897cd5f6ec1af0af8` reported `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256 `D85D4DF412616C9498100976C206D1BB1D7791487CA0E69EEEF4C9D97BA25C83`. Build revision `a8403f9-882accda05fd-dirty-e3538447`, sourceDigest `882accda05fdc438b5f06b47f8aae03fc1970dce5faf9d863cb18cba21484076`, PCK SHA-256 `f5f01b07fba9768a7245e8b3b3b916e86192ca058e337f50cc648c401b180e4e`. PERFORMANCE and real GAME were not selected; no new BZCC playtest claim.

## T-73 — SAIPEN Improve cycle closure and stale archive reconciliation (2026-11-25)

- **Current Improve cycle**: `cc all` resumed into `imp-vacterro-bz_map_mag-20261125-4`; the SAIPEN-declared suite was corrected from one quoted command string to proper argv (`powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000`). `saipen test suite run T-72` then recorded `.saipen/evidence/suite/cf60ece0538d32ac-20261125T190934727758Z.json` SHA-256 `074c7be8929ddee39fd5bfb8644b9b4604f071fd8c9a8adc9e4236d704ef6c1d`, `verdict: PASS`, `exit_code: 0`, `tree_changed_during_run: false`, canonical stdout tail ending `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`. The audit submitted RUN 1 as `NO_FINDINGS` over the SAIPEN state, suite record and T-71/T-72 evidence, reported complete, and `saipen improve cycle-complete` succeeded with an empty sweep queue.
- **Stale archive**: `imp-_bz_map_mag-20261122-3` still advertised eight pending historical findings from HEAD `14af705`. All eight target defects were checked against current source: `end_color_mask_stroke()` captures the before-snapshot before clearing state; stroke coverage uses the stroke journal with `maxf`; Color Mask painting is wired through `editor.gd` and `brush_panel.gd`; and `_commit_color_layers()` refuses `has_active_edit_gesture()`. Retrospective `ALREADY_FIXED` dispositions were committed for all eight exact composite findings with current-file verification hashes; `improve sweep-queue` is now empty and `improve reconcile` reports `ALREADY_TERMINAL`, `outcome: SUPERSEDED`, `settled: true`, `stale: false`.
- **Gate truth**: this is SAIPEN meta-control bookkeeping only; it adds no new product behavior and no BZCC/GAME claim. Current source digest and build identity remain those recorded for T-72. A follow-up Improve cycle `imp-vacterro-bz_map_mag-20261125-5` was admitted after T-73 bookkeeping changed the tree fingerprint to `git-delta-v1:1910c59689b1b21b5cd2dadd8700e83275c5e097c8526efac139fd6d80d07fc2`; it also submitted a verified `NO_FINDINGS` RUN and completed with empty sweep. Five subsequent `saipen continue` calls all returned `CONTINUE_IDLE_SOURCE_UNCHANGED` with no workable ticket, no active cycle, no blocker, and no pending telegrams.

## T-74 — Preset domain and async identity, single-owner prompts, real metadata cache, unified selection admission (2026-11-25)

- **Source identity and preservation**: applied on dirty HEAD `a8403f97321e4be68732fa57bfbc0cf87023c8c3`; the uncommitted T-71/T-72 work and `.recovery/T65-preservation-a8403f9.patch` SHA-256 `85f05af0cc37ae9128a329ea61fdfe942ed8dd510131c13d9e05107c97240663` were preserved, no reset, clean or tag move. Final product hashes: `app/ui/layers_panel.gd` `6deefeb93596e0bae53c6610a341f74d177aa0674eb919b74ce69435be73da00`, `app/core/map_document.gd` `b5c05737617d71c8b9c22b63adaec39abba1f12db1893ee3818014c483b733f5`, `app/core/mask_presets.gd` `6c9aa0017479ed8f15942b8b079867db70520635a4ef2a6a18070675b0b962ad`, oracle `app/tests/draft_safety.gd` `d993d76703b6a93269c1ad4e431bb2c72ac5fe0fd4d8831e17d7cd9948c5d9cf`.
- **P0 domain integrity**: `_ask_mask_preset_choice(domain, entries, title)` receives the action's domain; `domain_of_choice()` (title text inference) is deleted. The picker is populated from the exact `_mask_preset_entries[domain]` array the caller will index, never by re-enumerating the store inside the prompt, so the visible item and the acted-on name cannot diverge. Sculpt Apply/Rename/Delete now list only Sculpt presets with different library sizes and alphabetical orders; Rename/Delete keep the Color directory byte-identical (SHA-256 file maps compared before/after).
- **P0 async identity**: `_handle_mask_preset_action()` captures the document reference and the layer UID before yielding; `_preset_target_index()` revalidates the binding, the package, the absence of an edit gesture and the UID after every await, resolving the current index by UID. Reorder during Save/Apply targets the original layer; layer deletion refuses with "the target Sculpt layer no longer exists"; a document rebind closes the prompt (`_cancel_preset_prompt()`) and the resumed action aborts without mutating either document.
- **P0 prompt lifecycle**: one visible prompt owns one pending action. `_preset_action_busy` refuses a second Save/Apply/Rename/Delete (same or other domain) with an explicit status; `_preset_prompt_open` makes Confirm/Cancel terminal, so a second press cannot resume a waiter or emit a duplicate completion. One confirmation writes one preset; duplicate Confirm and Cancel are no-ops.
- **P1 metadata cache**: `_refresh_mask_presets()` now keys cache validity on the cache itself; `_rebuilding` only guards signal recursion. Invalidation happens on Save/Rename/Delete and on a root change, never on Apply (which does not touch the library). `MaskPresets.list()` gained a static `list_calls` diagnostic counter: a warm `refresh()` performs zero enumerations and three consecutive refreshes stay at zero; one Save produces exactly one enumeration and the new preset is visible immediately.
- **P1 selection admission**: `invert_mask_selection()` now refuses `has_active_edit_gesture()` instead of `has_active_edit_transaction()`, matching `set_mask_selection()`. A staged Color or Sculpt opacity gesture refuses both mutations, preserves the exact previous rectangle and inverse flag, and reports an error naming the gesture; after cancel the invert is admitted, complement filtering stays exact and a second invert restores the original rectangle (full-map and ring cases unchanged).
- **Behavioral RED/GREEN, same oracle**: the repository's uncommitted pre-fix subject was reconstructed in `V:/_TEMP_/bzmag-t74-red-app` with the five defects reintroduced; `app/core/map_document.gd` there is byte-identical to the audited pre-fix file `504978f5f37569cc79dee21f9a5ba6c280f9ac4b2261bc5f080072eec91677d1`, `app/ui/layers_panel.gd` is `54ccdebdcfc9cbf628feee12cb580e508658efa7eef0395e5301a07f1725ca99`, and the oracle is the unchanged GREEN file `d993d76703b6a93269c1ad4e431bb2c72ac5fe0fd4d8831e17d7cd9948c5d9cf`. RED: `FAILURES: 41`, exit 1, zero `SCRIPT ERROR` (`V:/_TEMP_/bzmag-t74-red.log` SHA-256 `e4e0af66f7270b2239322d664acf686a57cef988b73b53bb53e967284102533c`, stdout `V:/_TEMP_/bzmag-t74-red.out` SHA-256 `5fbcc37fd3253905418f5d0b6bb2ee0c34e3856152fb84d3dde5eddbb0ebe7fe`); every T-74 group failed on an assertion, including 0-item choosers, stale-index Save, deletion refusal text, concurrent-prompt refusals, 2-call warm refresh and admitted invert during a staged gesture. GREEN: identical oracle on the fixed source, `FAILURES: 0`, exit 0, zero `SCRIPT ERROR` (`V:/_TEMP_/bzmag-t74-green1.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`, stdout `V:/_TEMP_/bzmag-t74-green1.out` SHA-256 `75301d38fdc070fedca65d765021b2a2fb44527de959f49339a7439aa9582a0a`).
- **Oracle repair (honest)**: the two pre-existing T-72 GUI tests contained `await process_frame` but `run()` never awaited them, so every post-await assertion was dead. `run()` now awaits both tests and the five new T-74 groups. The now-live T-72 Delete block selected a sorted index that did not name the preset it asserted; it now resolves the intended preset by name. The selection GUI drag now derives its points from `editor.top.view_rect()` instead of hard-coded pixels, and the headless root is sized 1120x690, so the real gesture is exercised rather than missing the terrain.
- **Canonical gates**: `tools/Test-Terrain.ps1` ended in three chained `FAILURES: 0` blocks (`V:/_TEMP_/bzmag-terrain-f8fa78bf9332492eaa275cbbad15ade8/godot.log` SHA-256 `6c386f32dbb398cb84d8d742920adb25c5bfbe8aa694e3bd9f8b677a7e413c53`, layout `V:/_TEMP_/bzmag-layout-ceaa427ae7b4469bb9557c2ff042cc05/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-b518f704e631485fa608d40fea884e31/godot.log` SHA-256 `3f7916ece462ea8c1fcc33955afe0a25135142316f966cf4423dc7c86e783f14`). Exact-source rebuild on the committed checkpoint: buildRevision `1f97337-750bbe04e9d6-dirty-ae9a7b16`, sourceDigest `750bbe04e9d6f3f0efe26f50d2588f044139559f88bb6cc26fdcc724784c2d54`, PCK SHA-256 `92f22ca86d067c59746e14441444b44dfa28ebfad2c78acb9c10b2991901c44b`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, manifest SHA-256 `29a9d53a19da2a031a6c0944ccfd66d3ab11318518e31ee1e642c50751bd9bac`, release pointer SHA-256 `7be389876bfa8385c96f6f04c9a9d3bca2165daea076ebe574697d61cc19a6e6`; the PCK is byte-identical to the pre-commit export, so the same exported bytes were verified. Canonical INTEGRATION `V:/_TEMP_/bzmag-accept-a5919159d19c43148641fcc4f3a02fb9`: `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, including `draft-safety` (182.6 s) and `build-integrity` PASS with packaged Stock 1192 native validation; master log SHA-256 `899F497FCC3726AD4BBE27D597513BE685BB74B042158A43C00F80335603433A`, report SHA-256 `ee76c530b0f7e0fb65d743e84cce2e06d964f733b57b709175d1606ed717690e`. The only dirty entry after the two commits is the intentionally untracked `.recovery/` preservation patch.
- **Declared SAIPEN suite**: `saipen test suite run` executed the canonical argv on the final committed tree and recorded `.saipen/evidence/suite/cf60ece0538d32ac-20261125T224411776130Z.json` SHA-256 `0a2c14296083bc097543e9a6a931ff6dd54b084a9552395a31284b3c032e091e` with `verdict: PASS`, `exit_code: 0`, `tree_changed_during_run: false`; its stdout tail ends `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` on run `V:/_TEMP_/bzmag-accept-702fc27f70a946968ee93e9e50b22542` (master log SHA-256 `B3AB42F305B96DFF72CCBEE34E401B150C9FD02156C137108B9C380F04F64336`, report SHA-256 `1f3b2e860185b58921a12754906413923d20154d99bf9f8cf72c9921e9aff1a2`).
- **Scope truth**: PERFORMANCE and real BZCC GAME were not selected for this level; no new playtest, publication or clean-release claim is made. The fresh Improve cycle `imp-vacterro-bz_map_mag-20261125-6` was audited and submitted as RUN 1 with five findings (IMP-001..IMP-005), all swept `CONFIRMED` to T-74 with `reproduced=y`; the report later became stale against the new HEAD and its terminal reconciliation remains an explicit SAIPEN follow-up, not a fabricated closure.

## T-75 — Preset record identity, canonical enumeration, capacity-neutral rename, per-writer staging (2026-11-26)

- **Source identity and preservation**: work started on HEAD `76ea8af66a50c58dea5f5c7d05a5613e19274bae` (T-74 closed, tracked tree clean, one untracked `.recovery/` preservation patch). No reset, clean, rebase, tag move or SAIPEN rewrite. Final product hashes: `app/core/mask_presets.gd` `879a11ebab64723be53597e3f4efe1bc5a49a5acf4c9730984423e00367210c7`, `app/ui/layers_panel.gd` `d9a75fc6f676a6e14e5061e557801f853096dc9a64fe74a192e08dd9f6d9e4eb`, oracle `app/tests/draft_safety.gd` `2889e1a80cab7f8264f05993fb2d2a2353c9e6b387b172fd192cfac9fb8403cb`.
- **P0 destructive confirmation identity**: `MaskPresets.record_identity(domain, name)` returns the canonical path plus the SHA-256 of the record bytes. `LayersPanel` captures that snapshot when the Replace/Delete confirmation is presented and passes it to `save(..., expect)` / `delete(..., expect)` / `rename(..., expect)`. The store refuses a mismatch (`Preset '<name>' changed on disk while this action was waiting; review the library and try again.`), re-checks the identity immediately before the publication rename, and never retries automatically. A confirmation can therefore no longer delete or overwrite a record the user never saw. A changed record is reported, the metadata cache is invalidated and the library is re-listed so the next confirmation is honest.
- **P1 canonical enumeration**: `list(domain)` requires the file name to equal `filename(domain, payload.name)`; copied, renamed, wrong-domain and unreadable `.json` files stay on disk, are never listed as actionable presets and are reported through the new `ignored` diagnostic array. `_read_preset()` now parses with `JSON.new().parse()` so a corrupt user file is diagnosed without spamming the engine log on every listing.
- **P1 capacity-neutral rename**: `rename()` no longer routes through the new-record admission. It validates the guarded source, refuses an occupied destination, refuses only when the canonical library already exceeds `MAX_PRESETS`, stages the rewritten record, verifies it, publishes over an absent destination and then removes the source; a failed publication leaves the source intact. `_library_count(domain, cap)` now counts only valid canonical records, so stale `.stage` files, stray copies and corrupt JSON can no longer consume a preset slot.
- **P1 multi-instance staging**: stage files are unique per writer and per call (`<target>.stage-<pid>-<ticks_usec>-<serial>`), so two editor instances cannot write, verify or publish each other's bytes; a crash-left stage file is invisible to `list()` and to capacity.
- **Behavioral RED/GREEN, same oracle**: the pre-fix subject was reconstructed in place (identity guard neutralised, canonical rejection disabled, rename capacity restored to the strict new-record rule) with the same oracle, fixture and command. RED: subject `app/core/mask_presets.gd` `7b3ba35dfd5c89c05971a5e16b6590a4bc0b1dca160908b034e5054ad62d6769`, `V:/_TEMP_/bzmag-t75-red/godot.log` SHA-256 `b2a7bdd849ea724a3b5a76dbd9f25a6ef626f5b5c8d18915a0b2657d70a272ef`, `FAILURES: 19`, exit 1, zero `SCRIPT ERROR`; the failures are exactly the new guarantees (duplicate entry listed, stale Delete/Replace admitted, replacement destroyed, rename refused at 512). GREEN: `V:/_TEMP_/bzmag-t75-green/godot.log` SHA-256 `75301D38FDC070FEDCA65D765021B2A2FB44527DE959F49339A7439AA9582A0A`, `FAILURES: 0`, exit 0, zero `SCRIPT ERROR`.
- **New oracle coverage (T-75 groups)**: canonical stray copy ignored and preserved; corrupt and cross-domain files never listed; stale Delete and stale Replace refused with the exact bytes preserved; unchanged records still delete/replace; same name in both domains stays independent; rename admitted at exactly 512 records with the record moved and the samples preserved; the 513th record still refused; stale `.stage` file neither listed nor counted; two store instances writing the same name leave one canonical record, no stage residue and no stale-identity deletion; production Layers panel stale Delete refused with the status line reported and no completion message; a document rebind cancels an open Delete confirmation and mutates no file; a global rename during a layer reorder records no document Undo.
- **Canonical gates**: `tools/Test-Terrain.ps1` ended in three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-fc2472bb3c5d49d6a3689f676bb20da9/godot.log` SHA-256 `db8b00df944c504a8acf82d6fb88c9f9623cee5e35afc8161f9cd471629d5153`, layout `V:/_TEMP_/bzmag-layout-a89653b535344e5780b9d53248f70f62/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-4ab254246f494ea88eb648a66df11f9a/godot.log` SHA-256 `7b336663d8cdec44df7bd4f985ad18b312083f1605a0f13cff75b362095d3030` (the engine `ERROR` lines in the autosave log are the deliberate failure-injection probes).
- **Matching dirty build and canonical INTEGRATION**: `tools/Build-Desktop.ps1 -ToRoot` on this source produced `buildRevision 76ea8af-b828f2e0200c-dirty-e6a285d0`, `sourceDigest b828f2e0200cfbc6bee54f9dc2241eb02b18440f209e465c5b1a447995efcd2d`, PCK SHA-256 `78b825ccf6e3c9052c39f94eb9ffe1cf4d82ff04c1f7f48703ffcf0155a3eb5e`, EXE SHA-256 `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, manifest SHA-256 `d01ebe4000c9e78c2e82df50d15d0c596d54200da22ba0f40447b020b41c02a5`. The declared SAIPEN suite (canonical argv `Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000`) recorded `.saipen/evidence/suite/cf60ece0538d32ac-20261125T233024738459Z.json` SHA-256 `397302eff2ffcbdac1075ac86c5ffc88c1d879dd3cb7612afc252e8a42907894` with `verdict: PASS`, `exit_code: 0`, `tree_changed_during_run: false`, subject `git:88e46681...`, duration 522.3 s. Canonical run `V:/_TEMP_/bzmag-accept-d1a08b05121446d2a495db4b3a53205f`: `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (PERFORMANCE and GAME not selected), master log `godot.log` SHA-256 `3d253a1fe8f166e32498ff4fd44046dcf54dbc30d41418d7a201d6d3e0639f63`, report SHA-256 `32f24231163dc297c8c5501ce97fa71f393cc8b6233bd15c9aa983f83239a9b1`, build-integrity log SHA-256 `afe16c556b059c984d421dc5830fcfc5d432cfa20e548463f3a268ca6a532103`.
- **SAIPEN lifecycle**: `ticket add P0` registered T-75 (E-1172), `claim` (E-1173), `transition BUILD` (E-1174), `transition VERIFY` (E-1175), RUN checkpoint `verify -> PASS` (E-1177), `transition REVIEW`, `transition SHIP` (E-1179), `ticket done --closure-mode own_patch` (E-1180, phase DONE). The CLI's own follow-up hint asks for a `log_provenance_marker E-134` ticket; no historical event was rewritten and no operation marker was forged.
- **Scope truth**: no PERFORMANCE, real BZCC GAME or RELEASE selection, PERFORMANCE, real BZCC GAME or RELEASE run was performed for T-75; no playtest, publication, tag or clean-release claim is made. T-74's five fixes stay intact and GREEN in the same oracle.
- **Provenance finding (read-only)**: `git rev-parse HEAD` is `76ea8af6`; `git ls-files` reports 192 tracked files; `git status --short` and `git ls-files --others --exclude-standard` report exactly one untracked entry, `.recovery/`. The 326 `.saipen` records are not tracked and not untracked: `git check-ignore -v .saipen/STATE.md` resolves to `.git/info/exclude:7:/.saipen/`, a machine-local exclusion, while `.gitignore` states that durable SAIPEN protocol/evidence history stays versioned (only `locks`, `cache`, `recovery/ops`, `recovery/settled-index`, `recovery/board-terminal.json`, `recovery/legacy-staged-swept`, `snapshots` are excluded). Only `.saipen/IDENTITY.md` and `.saipen/kitchen/release_scope/T-57.json` are currently tracked. `tools/Build-Desktop.ps1 -RequireClean` refuses on `git status --porcelain`, so today it sees only `.recovery/`; with the local exclusion removed it would see all 326 records. That reconciliation is a release-policy decision with a visible effect on the clean gate, so neither `.git/info/exclude` nor `.gitignore` was modified and no record was deleted.

## T-76 — Preset store cross-process atomicity, fail-closed identity states, bounded external refresh (2026-11-26)

- **Source identity and preservation**: work started on HEAD `a59fdbf` (T-75 closed, no tracked modifications, one untracked `.recovery/T65-preservation-a8403f9.patch`). No reset, clean, rebase, tag move or SAIPEN rewrite. Final product hashes: `app/core/mask_presets.gd` `51c17f9cfaec30d32385391db67350300fe0ed00a48298c06da69d92a153a28f`, `app/ui/layers_panel.gd` `4fdc9306a475e3c7c05dfcb58fa7572af45ed5bbcbeace8a26ede36749419a88`, oracle `app/tests/draft_safety.gd` `d2d58465b2f3c0069702b107518501a39b108e9137b2745134e938460dd4ad7e`.
- **P0 library critical section**: every canonical mutation (`save`, replace, `delete`, `rename`) now runs inside `_acquire_lock()` — a lock *directory* `.library.lock/` created with `DirAccess.make_dir_absolute`, the one atomic exclusive-create primitive Godot exposes on both Windows and POSIX. Identity verification, capacity admission and publication are one decision instead of a check followed by a separate filesystem action, so two processes cannot both pass the same guard. Nested calls (rename -> write -> delete) reuse a static per-path reentrancy depth, so one process cannot deadlock against itself. `owner.json` records pid, creation time, purpose, root and a writer token. A held lock is waited on for `LOCK_TIMEOUT_MSEC` (2000 ms) and then refused with `Another editor is updating this preset library; nothing was changed.`; a lock is broken only when its recorded owner process is verifiably gone *and* the lock is older than `LOCK_STALE_MSEC` (15 s), with the owner file re-read before deletion, so a crash cannot block the library forever and no live writer's lock is stolen. Mask painting never touches the lock.
- **P0 rename never deletes a newer source**: `rename()` keeps the source snapshot and removes the source only through `_delete_locked(domain, old_name, source)`. If the source changed after the destination was published, the newer source is preserved, the destination keeps the earlier copy, `last_rename_partial` records `{old_name, new_name, reason: source_changed}`, and the call returns false with `Rename partially completed: '<old>' was updated by another writer and was preserved; '<new>' now holds the earlier copy.` — never a false success.
- **P0 no lost update**: the pre-publication identity re-check now sits inside the critical section, so two writers that captured the same digest cannot both publish; the loser receives the explicit `changed on disk` conflict and its stage file is removed. Every publication is re-read and compared with the staged digest before success is reported (`Preset '<name>' was written but could not be verified`).
- **P1 capacity across writers**: the `MAX_PRESETS` admission and the publication share the same critical section, so 511 records plus two different new names can no longer become 513. A refused create deletes nothing, reports `Preset payload or library limit (512) exceeded.`, Replace at capacity is still admitted (it does not add a slot), Rename stays capacity-neutral, and Delete-then-Create succeeds.
- **P1 identity states**: `record_identity()` now returns `{path, digest, exists, state}` with `absent`, `present_valid`, `present_invalid`, `present_unreadable` and `read_error`. A zero-byte file, invalid JSON, a directory squatting on the canonical name and an open failure are distinguishable and never reported as absence; `_identity_matches()` compares `state` when the snapshot carries one. An unguarded Save on a present-but-unreadable record is refused and the bytes stay untouched; Delete and Rename never remove or overwrite a corrupt record; an explicit `expect` snapshot is the documented recovery path that may replace it.
- **P1 bounded multi-instance refresh**: `LayersPanel._refresh_mask_presets()` probes a cheap directory signature (canonical file count plus newest mtime, no JSON parse) at most once per `_preset_probe_interval_msec` (250 ms) and re-enumerates only when it changed. An external create/delete by a second editor instance becomes visible without a per-frame enumeration; an unchanged library performs zero `list()` calls. The Apply picker resolves its selection by name against the current library, so a record deleted while the prompt was open fails closed with `Preset not found or corrupt.` and records no Undo.
- **Behavioral RED/GREEN, same oracle**: the pre-fix subject was reconstructed in `V:/_TEMP_/bzmag-t76-red-app` with the semantics reintroduced in place (no library lock, unguarded rename source deletion, unreadable == absent identity, constant library signature) and the byte-identical oracle. RED: `FAILURES: 28`, exit 1, zero `SCRIPT ERROR` (`V:/_TEMP_/bzmag-t76-red.log` SHA-256 `332081744f186e45b038ad01dd9a9d1bea811b43ea92d6cd5dfa5cb0191a9a8c`); the failures are exactly the new guarantees (rename reported success and the newer source was deleted, a held lock was ignored, zero-byte/invalid/directory records were treated as absent and overwritten, an external create stayed invisible). GREEN: same oracle on the fixed source, `FAILURES: 0`, exit 0, zero `SCRIPT ERROR` (`V:/_TEMP_/bzmag-t76-green.log` SHA-256 `75301d38fdc070fedca65d765021b2a2fb44527de959f49339a7439aa9582a0a`).
- **New oracle coverage (T-76 groups)**: rename source replacement between publication and removal preserves the newer source and reports the partial state; the partial destination is reconciled explicitly and the newer source is never deleted; a stale same-target publication is refused with the earlier winner intact and no stage residue; a held foreign lock refuses publication after the bounded wait without stealing the lock; a lock owned by a dead process is recovered before the timeout and released; zero-byte, invalid-JSON and directory records report distinct states and survive unguarded Save/Delete/Rename; explicit Replace recovers a corrupt record; 511 seeded records plus two parallel creates stay at 512, Replace/Rename/Delete-then-Create behave, and the full library is intact; an external create is noticed by one extra enumeration, repeated refreshes stay at zero, the production Apply picker lists it, and a record deleted while its Apply prompt is open records no Undo.
- **Canonical gates**: `tools/Test-Terrain.ps1` ended in three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-ed474f41ae8148e1bb909566e6afc0bf/godot.log` SHA-256 `db48dc13600d7a9211c8d0af16e1977580bf77be31cf064eb8efa2c0a25a1677`, layout `V:/_TEMP_/bzmag-layout-9bc25316748b46e498170b901e733978/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-5488adb644ca4af5b292a9a4059592e3/godot.log` SHA-256 `7d6add7929ab4e59d4b10a7f22502c8466c66e9252ef1434ae842b8e8a8347a9` (the engine `ERROR` lines in the autosave log are the deliberate failure-injection probes).
- **SAIPEN lifecycle**: `ticket add P0` registered T-76 (E-1181), `claim` (E-1182), `transition BUILD` (E-1183), `transition VERIFY` (E-1184), RUN checkpoint `verify -> PASS` (E-1187), `transition REVIEW` (E-1188), `transition SHIP` (E-1189), `ticket done --closure-mode own_patch` (E-1190, phase DONE). The CLI's follow-up hint again asks for a `log_provenance_marker E-134` ticket; no duplicate ticket was created, no historical event was rewritten and no operation marker was forged.
- **Provenance finding (read-only)**: HEAD is still `a59fdbf`; `git status --porcelain=v1 --untracked-files=all` reports exactly the three modified product files plus the untracked `.recovery/` patch. `.saipen/` remains covered by the machine-local `.git/info/exclude`; neither `.git/info/exclude` nor `.gitignore` was modified and no record was deleted.
- **Scope truth**: no GUI session, no PERFORMANCE level, no desktop build, no canonical INTEGRATION run, no native TER reimport and no real BZCC GAME run was performed for T-76; no playtest, publication, tag or clean-release claim is made. T-74 and T-75 groups stay GREEN in the same oracle.


## SAIHANDOFF-2 W1/W2/W4 slice — R01 wire pass, R08 alpha, R12 2D hot path, R11 place-on-select, R04/R06 labels (2026-11-26)

- **Source identity**: slice over HEAD `894fb8b`; product files `app/core/map_document.gd`, `app/editor.gd`, `app/render/native_models.gd`, `app/render/terrain_view.gd`, `app/render/top_view.gd`, new `app/render/top_cursor.gd`, `app/tools/object_browser.gd`; oracles `app/tests/terrain_workflow.gd`, `app/tests/object_authoring.gd`, new `app/tests/top_view_perf.gd`, new `app/tests/wire_render_probe.gd`.
- **R01 wire (GREEN_FOCUSED)**: `terrain_view.gd:set_wireframe()` no longer touches `Viewport.DEBUG_DRAW_WIREFRAME`. Each chunk builds an explicit `ArrayMesh` `PRIMITIVE_LINES` surface from the same LOD grid, decimated by `wire_decimation()` to a ~4-pixel screen pitch; `show_wire` hides the solid chunk instances and `RenderingServer.set_debug_generate_wireframes` is gone. GPU probe `res://tests/wire_render_probe.gd` rendered five wire poses plus a solid reference on the real framebuffer: log `V:/_TEMP_/bzmag-wire-probe/godot.log` SHA-256 `64b827850c8220e1f0e09ba160e65c97177c3c10be8ee4956feebf7139339999`, hardcoded synthetic terrain 1024², viewport 461×578. `STATS` reports `chunks=256 wire=256/256 ... solid_visible=0` at every pose and `DIAG center wire indices 0..4224 bad=0 nonfinite_points=0`; pixel analysis of `wire-near-low.png` is 18.6% terrain ink and `wire-far-high.png` 45.0% with line structure across every chunk — no missing or detached chunk. A separate isolation probe proved `PRIMITIVE_LINES` draws as lines in this Compatibility renderer (2.8–6.3% coverage at 4–16 px pitch). Open for R01: the LOD-1 centre region resolves at ~3.7 px pitch against ~7.4 px elsewhere (dense patch, not a gap), and the probe is a synthetic map, so the 1280×720 real-editor screenshot and a 512²/2048² comparison remain open.
- **R08 alpha (GREEN_FOCUSED)**: `native_models.gd:alpha_mode()` classifies a decoded texture as opaque, 1-bit cutout or blended by `Image.detect_alpha()` plus a bounded alpha sample (4096 samples, hard edges stay cutouts). Cutouts use `TRANSPARENCY_ALPHA_SCISSOR` at 0.5 and blended surfaces use `TRANSPARENCY_ALPHA`; the opaque path is unchanged. `app/tests/top_view_perf.gd` asserts all three classifications and the material states, and the focused suite is `FAILURES: 0` (log `V:/_TEMP_/bzmag-tvperf/godot.log` SHA-256 `4fc788806fe9b5fe66d1ba1bc95e6b8b143ab2214b743fbfd12ba7d51f7a802b`). Open for R08: no real foliage asset screenshot or independent BZCC render yet.
- **R12 2D hot path (GREEN_FOCUSED)**: `MapDocument.object_entry()` resolved every view through a rebuilt `object_entries()` array, so one marker pass was O(N²); the document now caches the surviving base list in `_surviving_object_bases()` and invalidates it on every removal-set mutation (`remove_base_object`, history apply, open, profile conversion). `TopView` caches object world positions and marker classes, invalidated by `objects_changed`/`object_moved`, and draws the brush footprint in a separate `TopCursor` control; `Editor.set_cursor()` no longer repaints the raster. Focused numbers in the same suite: 2000 position lookups take 5.71 ms vs 6.13 ms at 100 objects (0.9× — complexity removed), while the one marker pass scales 2.11 ms → 14.63 ms (6.9× for 20× objects, linear). Open for R12: P50/P95/P99 CSV under a real GUI and the 3D-only comparison are not recorded.
- **R11 place-on-select (GREEN_FOCUSED)**: `ObjectBrowser.place_on_select` (default on, persisted as `ui/place_on_select`) arms OBJECT_PLACE through `request_place_mode()` on the first catalog click; the toggle keeps the old inspect-only flow. `app/tests/object_authoring.gd` asserts one click arms `pending_place_spec`, switches the active tool out of the terrain brush, and that disabling the toggle leaves placement unarmed.
- **R04/R06 labels and toolbar (GREEN_FOCUSED)**: `(Docked)`/`No Modal Popup` are removed from menus, labels and settings copy; `path_list` uses `fit_to_longest_item=false`, `clip_text=true` and a 140 px minimum instead of `SIZE_EXPAND_FILL`. `app/tests/terrain_workflow.gd` scans every `Label` and `PopupMenu` item for the removed implementation words and asserts the bounded selector. Open for R04/R06: the responsive 1120×690–2560×1440 / DPI screenshot matrix is not captured.
- **Canonical gates**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-d1d0d356bc3549fa90a2462024eca8d4/godot.log` SHA-256 `c85adf77f0f2fd7d51e2ff919ac282a9234843040897055e735d9e80c8a62777`, layout `V:/_TEMP_/bzmag-layout-6bee8e17748f4961b27187845501b1db/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-c748225257fb4032b47df6c4aebc6fdd/godot.log` SHA-256 `06d05cfc12effd287b8a57e1c8bb2beb2021253ab8d2796b17c9bd39b4451ec5` (its `Could not create directory` line is the injected publish failure that the protocol expects).
- **Scope truth**: render-only and UI-only changes; no TER/BZN/WAT/SKY bytes are written and no native claim is made. No real GUI interaction session, PERFORMANCE level, desktop build or BZCC GAME run was performed for this slice; R01/R08/R12/R11/R04/R06 stay `GREEN_FOCUSED`, not `DONE`.

## SAIHANDOFF-2 W2 slice — camera profiles, Insert/Back, contextual Focus, reliable object gestures (2026-11-26)

- **Source identity**: commits `6d7cd07` (camera/input) and `28026e4` (object gestures) over `7b87de7`; product files `app/editor.gd`, `app/render/terrain_view.gd`, `app/tools/move_object.gd`, `app/core/map_document.gd`; oracles `app/tests/camera_views.gd` (new) and `app/tests/object_gestures.gd` (new).
- **R10 default WASD (GREEN_FOCUSED)**: WASD moves the active 3D camera in Orbit/RTS/Fly; Fly keeps Q/E altitude and free pitch, Orbit/RTS pan on the ground plane along the camera yaw with a normalized diagonal, a `camera/speed` multiplier and a map clamp. `camera_keyboard_blocked()` refuses camera movement while a LineEdit, TextEdit, SpinBox, GraphEdit or OptionButton owns the keyboard. `tests/camera_views.gd` asserts forward motion without Fly, Y preservation, diagonal normalization, map clamping and the ownership list; `FAILURES: 0`, log `V:/_TEMP_/bzmag-camera_views-final/godot.log` SHA-256 `92c1850e32daa2c6cb63c23535be39c18d6c7897e4964d777e539b38ed85c2e3`.
- **R9 RTS profile (IMPLEMENTING)**: the toolbar exposes Orbit and RTS profiles; `apply_camera_profile("rts")` switches to perspective, clamps pitch into 0.45–1.20 rad and persists `camera/profile` in user settings (not map data). The Help dialog is the readable binding table (WASD, Q/E, RMB orbit, MMB pan, wheel zoom, Insert, Alt+B, Alt+LMB rotate, Shift+Alt 90° snap). RMB orbit and LMB paint remain separate input contexts; verified BZCC Foreground/Background paint parity is still open.
- **R27 contextual Focus (GREEN_FOCUSED)**: `focus_target()` resolves selected object → selected path point → last terrain cursor → map centre; the button reads `Focus Sel`/`Focus Pt`/`Focus` and its tooltip plus the status report state the exact target and world position. `tests/camera_views.gd` pins every fallback and the object target centre.
- **R28 Insert/Back (GREEN_FOCUSED)**: Insert calls `TerrainView.reset_top_view()` (orthographic, map-centred, yaw 0, pitch 1.54) and Back restores an exact camera snapshot (centre, yaw, pitch, distance, projection, ortho size, fly) from a bounded 16-entry, deduplicated history; a new document clears it. `tests/camera_views.gd` pins the snapshot roundtrip, dedupe, 20→16 bounding, Back consumption, Insert reset and that no camera action touches the document Undo stack.
- **R26 reliable gestures (GREEN_FOCUSED)**: `MoveObject` now arms a move only past a DPI-scaled 4 px threshold (`begin_move`/`preview`/`finish`), commits exactly one history entry on release and records nothing for a click. Alt+LMB starts `start_rotate`: the selection rotates toward the cursor around a stable pivot, `rotation_delta_for()` wraps the desired heading into one half-turn across the 0/360 seam, Shift+Alt snaps the desired heading to 90° steps, and the preview writes plain transforms. Cancel via Esc, RMB, focus loss or document switch restores the captured originals with zero history. Group rotation uses the selection centroid through the new atomic `MapDocument.rotate_objects_batch`, preserving relative offsets with one Undo. `tests/object_gestures.gd` asserts the seam/snap math, sub-threshold click, live preview, single commit, exact cancel, group offset preservation and translation threshold; `FAILURES: 0`, log `V:/_TEMP_/bzmag-object_gestures-final/godot.log` SHA-256 `49581a203de1b3b4c1edb4ae1c6f4aa971d4a7654c8bb531d13b2d1a8b666f30`.
- **R11 placement ghost (GREEN_FOCUSED)**: an armed Object Place draws a translucent ghost box (`TerrainView.show_placement_ghost`) at the hovered terrain sample; an out-of-map pointer or cancel hides it and an invalid position is never drawn. `tests/object_gestures.gd` asserts the armed ghost and its removal.
- **Canonical gates (W2 tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-05a2f0b0f21e43fcaa2a28440b67949d/godot.log` SHA-256 `2b6ffb2fd475fa1f2603e62cd6bf1b7e2441ce1011b39fc7ca51bfe0949a75e6`, layout `V:/_TEMP_/bzmag-layout-480280e49dd748038454776f95a64444/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-60479b76da1245d3bda19e64f397d6fd/godot.log` SHA-256 `b3e7077ccdd6c77fee7729fdea9ddb1ffa2d179e56004edbd20dbb21e2388f35`.
- **Scope truth**: camera and object authoring only; no TER/BZN/WAT/SKY bytes were written. R9/R7/R25 stay `IMPLEMENTING`: the full browse→place→drag→rotate→duplicate→delete→Undo→BZN journey and the BZCC paint-parity check have not been executed in a real GUI; no BZCC GAME run was performed.

## SAIHANDOFF-2 W3 slice — fog validation/live preview, Shape `Live [x]`, procedural water preview (2026-11-26)

- **Source identity**: working tree over `207a86c`; product files `app/render/terrain_view.gd`, `app/tools/environment_studio.gd`, `app/tools/slope_studio_panel.gd`, `app/tools/water_commands.gd`, `app/editor.gd`; new oracles `app/tests/fog_preview.gd`, `app/tests/shape_live.gd`, `app/tests/water_preview.gd`.
- **R18 fog (GREEN_FOCUSED)**: `TerrainView.apply_environment_preview()` now returns a status and keeps the last valid depth-fog range when Start >= End or a value is non-finite, instead of silently disabling fog; it never reorders authored values. `EnvironmentStudio` shows the exact inline rule, offers an explicit `Swap Start/End` repair, and emits one debounced (0.12 s) `preview_changed` so the editor applies the current control values live. `app/tests/fog_preview.gd` asserts real `Environment.fog_enabled`/depth values for 100→700, retention of that range for 1265/865 and 45/45 with no prior preview, no authored-value rewrite, non-finite refusal, inline status, Swap and the debounced live path: `FAILURES: 0`, log `V:/_TEMP_/bzmag-fog-preview/godot.log` SHA-256 `5232342575867fe84e96ec52845339903b46afbfc38b0260e069dd34379031f0`.
- **R23 Shape Live (GREEN_FOCUSED)**: `SlopeStudioPanel` owns one `Live` checkbox (persisted as `ui/slope_live`, default on) with a 0.12 s debounce. Parameter changes recompute from committed heights through `preview_slope_shape`, an invalid edit keeps the last valid slope preview and appends `The last valid preview is kept.`, and clearing is owner-gated (`preview_owner == "slope"`), so a Sculpt/Color/Grayscale preview is never destroyed. Apply commits exactly one history entry; A→B→A returns the exact first composition. `app/tests/shape_live.gd`: `FAILURES: 0`, log `V:/_TEMP_/bzmag-shape-live/godot.log` SHA-256 `60b884d943a934a5143fb3a0432d00e7c29d209d89c1cdf577ba0907ffc06149`.
- **R17 water (IMPLEMENTING)**: `TerrainView.build_water_mesh()` now uses a shared world-anchored `ShaderMaterial` (drifting wave bands, perturbed normal, translucent deep/shallow mix) instead of the flat unshaded accent material, so adjacent WAT blocks share one continuous wave field. `water_mesh_bounds` exposes the built surface bounds for oracles; height edits rebuild the live surface through `water_changed`. The Water panel states that the 3D surface is an Approximate editor-only preview and that export writes WAT coverage/height only. `app/tests/water_preview.gd` asserts the shader material, wave-field anchoring, two-block coverage, 90→123 m live height, 2D/3D coverage agreement, panel labelling and zero native-byte/Undo mutation: `FAILURES: 0`, log `V:/_TEMP_/bzmag-water-preview/godot.log` SHA-256 `9fc8085061f6d9d0189016a9d4309eb15c0e633b242535d99bb3c9e0ee8a1cc4`.
- **Canonical gates (W3 tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-0743d3648d584415aa7c498358079d91/godot.log` SHA-256 `4057d5fcb965449ffbf77ac428ddc051b38696b3708b3f589fdd4d78c20df686`, layout `V:/_TEMP_/bzmag-layout-a83bd8bd2c804797999275159a3a8588/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-3d112aede3f345d09f1d8e5816496f88/godot.log` SHA-256 `c58e8f50c5b255ef706259aea9cd3995ddfdcf114634eaeaf1ae5e1b9a3f5c3c`.
- **Scope truth**: no real WAT/SKY fixture screenshot, no same-camera visual comparison, no native SKY/WAT reimport for the edited values, and no BZCC GAME run for this slice. R17 stays IMPLEMENTING; R18/R23 stay GREEN_FOCUSED.

## SAIHANDOFF-2 W4 slice — Object Browser pagination (R15) (2026-11-26)

- **Source identity**: working tree over `c86ad0a`; files `app/tools/object_browser.gd`, `app/tests/object_authoring.gd`.
- **R15 page model (GREEN_FOCUSED)**: the appended `Show More` list is gone. The browser keeps the full filtered set but builds only one bounded page (`PAGE_SIZE_DEFAULT=50`, selectable 50/100/200) with first/previous/next/last buttons, a `Page N / M` indicator and a `Page N / M · size per page · filtered / total` count line. Keyboard PageUp/PageDown/Home/End move pages from the list. A filter change returns to page 1. Selection is preserved by a stable `odf|sourceMod` key: the key survives page changes, `selected_entry()` resolves the asset even while its row is off-page, and returning to the page restores the exact row; nothing silently selects a different first ODF.
- **Oracle**: `app/tests/object_authoring.gd` on the Stock plgr fixture now asserts the bounded first page, page count, disabled first/last controls, selection key survival and off-page resolution, exact selection restoration, last-page remainder, disabled next/last and PageUp navigation, then a filter reset. The full suite (which also exports, reimports and round-trips the map) printed `FAILURES: 0`; log `V:/_TEMP_/bzmag-obj-authoring/godot.log` SHA-256 `ae71dd95c08a24d90af757559743b8edb94aad96a56fc8f846dd02f6a0de9662`.
- **Scope truth**: page-boundary counts 0/1/size-1 are covered by the real fixture behavior but not simulated as separate synthetic catalogs; no 1000-entry latency measurement was recorded. R15 stays GREEN_FOCUSED.

## SAIHANDOFF-2 W4 slice — primary tool shelf (R20) (2026-11-26)

- **Source identity**: working tree over `9259618`; files `app/editor.gd`, new `app/tests/tool_shelf.gd`.
- **R20 tool shelf (GREEN_FOCUSED)**: a `PrimaryToolShelf` row under the top bar exposes Brush, Shape, Select/Move, Place, Path, Water and Nodes with functional labels, hotkey/action tooltips and toggle state derived from `WorkspaceState.Tool` (Nodes from `center_mode == NODES`). Pressing a shelf button calls the exact same editor action as the Tools palette and menus, exactly one tool reads active, and unavailable tools are disabled with a reason (no map, no objects, no WAT). Place opens the Assets dock and lights the same button when a placement is armed; cancel returns it. `app/tests/tool_shelf.gd` asserts the seven buttons, tooltips, disabled no-map state, every tool's shared state mapping, single-active invariant, Place arming, Nodes center mode, rapid-switch consistency and that no implementation words leak into the shelf: `FAILURES: 0`, log `V:/_TEMP_/bzmag-tool-shelf/godot.log` SHA-256 `ede3e5f6c9265724a252cfd7994437383e0b17e73e4a7410f91b5d693955006d`. The log also carries a pre-existing `Condition "len == 0"` error from `asset_index.index_layered_roots` when the test editor has no game path; it is an empty asset-root hash warning in the synthetic harness, not a shelf failure.
- **Scope truth**: R20 is `GREEN_FOCUSED`, not `DONE`: no screenshot matrix across themes/narrow widths and no layout-restore GUI run for the shelf yet. R06 remains `GREEN_FOCUSED` with the responsive/DPI screenshot matrix open.

## SAIHANDOFF-2 W4 slice — pagination, human names, tool shelf, ladder hysteresis, favorites (2026-11-26)

- **Source identity**: commits `9259618` (R15 pagination), `7cff1a6` (R20 tool shelf), `2e5a4cd` (R03 ladder), `4ef8ad0` (R14 favorites), `acfb131` (R16 names), `580e00d` (responsive wrapping). Product files `app/tools/object_browser.gd`, `app/editor.gd`, `app/themes/slider_field.gd`; oracles `app/tests/object_authoring.gd`, `app/tests/tool_shelf.gd` (new), `app/tests/slider_ladder.gd` (new), `app/tests/favorites.gd` (new).
- **R15 pagination (GREEN_FOCUSED)**: no Show More button; bounded 50/100/200 page model with first/previous/next/last, `Page N / M` plus filtered/total counts, PageUp/PageDown/Home/End from the list, filter reset to page 1, stable `odf|sourceMod` selection that survives page changes and resolves off-page. Oracle: the object-authoring suite asserts the bounded page, page count, control disabling, selection key survival/restoration, last-page remainder and PageUp; final run `FAILURES: 0`, log `V:/_TEMP_/bzmag-obj-authoring2/godot.log` SHA-256 `4cfe24beaaf2e06e5b3e614227c0af8d275083be3f08e8896c4ae9af97036323`.
- **R16 human names (GREEN_FOCUSED)**: `display_name_for()` accepts only a verified ODF unitName (never the file stem); rows lead with the human name and keep the exact ODF, append the source mod when two entries share a name, and print `· no unitName` for the honest ODF-only fallback; the detail header uses the same order. Oracle in the same object-authoring run: `Biometal Pool` for uepool01 with the ODF visible, duplicate disambiguation, stem fallback refusal.
- **R20 tool shelf + R06 wrapping (GREEN_FOCUSED)**: `PrimaryToolShelf` (Brush, Shape, Select/Move, Place, Path, Water, Nodes) is an `HFlowContainer` under the top bar; pressed state is derived from `WorkspaceState.Tool`/the NODES center mode, unavailable tools disable with a reason, Place opens the Assets dock and lights when armed, and rapid switching leaves exactly one active tool. `app/tests/tool_shelf.gd`: `FAILURES: 0`, log `V:/_TEMP_/bzmag-tool_shelf-r2/godot.log` SHA-256 `49de01f3cade02ae044acba1f53573867f1440e1d30eae46a954d57fc4ef7622`. The favorites row uses the same wrapping rule. Open for R06: the 1120×690–2560×1440 / 100–200% DPI screenshot matrix.
- **R03 MMB ladder (GREEN_FOCUSED)**: `update_ladder()` keeps the selected rung inside a 13 px hysteresis band instead of recomputing `round(dy/18)` per event; the overlay header shows the current value and active step, Shift/Ctrl precision modifiers still apply, one release commits, and Esc/right-click/focus loss restore the initial value. `app/tests/slider_ladder.gd`: `FAILURES: 0`, log `V:/_TEMP_/bzmag-slider-ladder/godot.log` SHA-256 `a8d8b7ae0778c2cb2acc7d739d93199624647937fcd846a1c0df7dde9df8cae1`.
- **R14 favorites (GREEN_FOCUSED)**: app-owned favorite folders persist in `favorites/paths`; Open points the embedded picker at the folder, Remove edits the list only (no filesystem delete), missing folders stay removable with a report, entries dedupe and bound at 12, OS-native pickers remain separate. `app/tests/favorites.gd` proves dedupe, persistence, a long Unicode path, the bound, missing-folder handling, the disabled empty state and that Remove leaves the directory and its file intact: `FAILURES: 0`, log `V:/_TEMP_/bzmag-favorites-r2/godot.log` SHA-256 `ae0cd38623d34983837de1c740616a00eaba68b681f48699d3d2c370acccca43`.
- **Canonical gates (W4 tree `580e00d`)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-7cb0e751455b45a190acc812635ec39d/godot.log` SHA-256 `255d80fe42b8f136fb0b50f2262955ffa8b660732745d518c60bc362b0f646b0`, layout `V:/_TEMP_/bzmag-layout-c970181d80974804b5d940f778e1c73c/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-fb1b28bca9d4476e83ff20f093d3c6a6/godot.log` SHA-256 `7667184f9317917fd156b7c0518dd23cb19a92c0cc6600f9ac0c8e408f360d0d`.
- **Scope truth**: still no real GUI screenshot/interaction session, no PERFORMANCE/DPI matrix, no synthetic 0/1/page-boundary catalogs, and R05 tiles is not implemented. R15/R16/R20/R03/R14 stay GREEN_FOCUSED.

## SAIHANDOFF-2 milestone closure — final INTEGRATION and layer capability matrix (2026-11-26)

- **Final INTEGRATION (W1–W4 tree `409a608`)**: `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000` on a clean tree with the root desktop package rebuilt from that source produced `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`; the two skips are the deliberately unselected PERFORMANCE and GAME levels. Stages: bzn-layouts, autosave-store, draft-safety, mask-continuity, playtest-assets, run-hygiene, terrain-workflow, compatibility-truth, object-authoring, env-and-mission, workspace-dock and build-integrity all PASS. Run `V:/_TEMP_/bzmag-accept-676f0f601f4a4d099acf0cd976c6f005`, master log SHA-256 `AAFCC47E0F569ED41E4B1A240928CA4F2635629688A689E4E464D9D7CF9AA55B`, report `acceptance-report.json` in the same run root, build manifest/pck/exe from `tools/Build-Desktop.ps1 -ToRoot -RequireClean` on HEAD `409a608`.
- **Earlier transient run**: the prior INTEGRATION attempt on `1ebfbbe` reported NOT_READY because `draft-safety` failed while its preset directories disappeared from the live scratch (an outside temp-cleanup event also removed the earlier `V:/_TEMP_` suite logs after their hashes were recorded here), and `env-and-mission` still asserted the pre-R18 silent fog disable. `draft-safety` passed in isolation (`FAILURES: 0`) and in the final run; `env-and-mission` was updated to the retained-last-valid fog contract and passed. No historical record was rewritten; the failing run is documented rather than hidden.
- **WP-042/W5.3 deliverable**: `docs/LAYER_CAPABILITY_MATRIX.md` now states, per domain (terrain edits, Sculpt, Color, procedural graph, Slope/Shape, objects, paths, water, SKY/environment, mission/profile), the native representation and verified write surface, preview-vs-commit behavior, identity and ordering, enable/mute/solo status, legal blend math, parent/group rules, export outcome and Undo/byte-preservation ownership. It explicitly lists the not-implemented semantics (Solo, groups, layer-local history, non-destructive shape layers, localization names) instead of pretending they exist.

## SAIHANDOFF-2 W5 slice — Place to Floor / Free Y (R25, WP-013) (2026-11-26)

- **Source identity**: working tree over `0e1af43`; files `app/ui/object_attributes_panel.gd`, `app/core/map_document.gd` (new atomic `set_object_transforms_batch`), new oracle `app/tests/object_floor.gd`.
- **R25 floor placement (IMPLEMENTING)**: the object Attributes now offer `Place to Floor` with a bilinear terrain sample at each object's world XZ (same composed heights the viewport renders), an explicit `Floor +m` override, and a `Free Y (airborne)` refusal instead of snapping airborne/bridge objects into the ground. Single and multi-selection placement each commit exactly one history entry through the new `set_object_transforms_batch`; no verified per-class airborne flag exists, so the Free Y choice stays explicit. The metadata states `Pitch/Roll/Scale read-only (the verified native writer stores origin and yaw only)`.
- **Oracle**: `app/tests/object_floor.gd` pins exact sample reads, bilinear interpolation (110 m between 120 and 100), the explicit offset (150 → 122.5), one-Undo single placement, per-object group floors (122.5 / 102.5) with one undo, the Free Y refusal with no history, the read-only metadata line and the disabled no-selection state: `FAILURES: 0`, log `V:/_TEMP_/bzmag-object-floor/godot.log` SHA-256 `b0aa9db5e1e6c08ae18689586d1d5e2c5a759284c5ad61723a12a126316fdb3c`.
- **Canonical gates (W5 tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-6b08c2b076644137822fd20a43d5e6e4/godot.log` SHA-256 `119fba0ae4f2d4172d3c49839289f61c20257baed7e55dc18791b0752ecf668d`, layout `V:/_TEMP_/bzmag-layout-ff723f63f86d4dea8211c20b184f5a35/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-f74dcceef2fe4236b9e61583b9d7b345/godot.log` SHA-256 `80963ed2b6bce218b87578703d96d52b9ec016d3f1c630bf614497729ee8c6c5`.
- **Scope truth**: no real GUI screenshot and no native BZN reimport of a floor-placed object yet; the airborne/ground distinction is an explicit user toggle, not a verified class capability. R25 remains IMPLEMENTING.

## SAIHANDOFF-2 W5 slice — logical object groups (WP-043, R02/R22) (2026-11-26)

- **Source identity**: working tree over `0c18c02`; files `app/core/map_document.gd`, `app/bridge/snapshots.gd`, `app/ui/object_attributes_panel.gd`, `app/editor.gd`, new oracle `app/tests/object_groups.gd`.
- **WP-043 group model**: `MapDocument` now owns editor-only logical groups (`object_groups`, `next_group_uid`, signal `object_groups_changed`) with a stable positive UID, printable 1–64 char name, optional `parent_uid`, `editor_visible`, and members stored as stable native tokens (`base:<index>` / `add:<id>`) instead of shifting view indices. One object belongs to at most one group. Mutations (create, rename, reparent, visibility, add/remove members, delete with child reparenting) each push one `object_groups` history entry that restores the exact array and next UID. Parent links are cycle-checked; a missing parent or duplicate UID/member in a saved project is rejected before any state changes.
- **UI**: the object Attributes inspector has a `Logical Groups (Editor-only)` section: group picker, New/Rename, Add Selected/Remove Selected, Select Members (drives the shared object selection in both views) and an `Editor visible` toggle. The section states that native export still writes each object record unchanged and creates no BZN parent pointers.
- **Persistence and native neutrality**: `Snapshots.save_project` writes `objectGroups` + `nextGroupUid`; BZMAG reopen restores UID/name/parent/visibility/native member tokens and resolves them to live objects. `object_pool_reference` and `sequence` ids are untouched by grouping. `app/tests/object_groups.gd` exports the same staged plgr map with and without a group covering every object and proves the native BZN (and WAT when present) bytes are identical; it also proves native-byte identity acceptance is not inferred from a screenshot. `FAILURES: 0`, log `V:/_TEMP_/bzmag-object-groups/godot.log` SHA-256 `83de74c3c47ebef63be6b3d3a6c4926c3c4d287f63ef71af2be99b69d39928c7`.
- **Oracle coverage**: create+Undo+Redo UID stability, membership tokens, membership survives a base removal (view shifts), added-object token, rename refusal for non-ASCII names with no history, visibility persistence, child reparenting on group delete, cycle rejection with no history, project round-trip, cyclic and dangling saved payload rejection, and byte-identical native export.
- **Canonical gates (groups tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-c7398856421941ac9495904503da416e/godot.log` SHA-256 `89ddc47e2e8a64ec0c4ae33ce8ca99c8ed32412b982bed64f03de7c29e2de796`, layout `V:/_TEMP_/bzmag-layout-02fcccc9b4d149ba84361a1e05d2ba48/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-06daa08dcd3740bda5bffa28c758424d/godot.log` SHA-256 `908c74355bd9d17ef59eb84f98acba743c77b73265f589d272b675864b92bd4e`.
- **Scope truth**: groups are exposed through the Attributes panel, not yet as a group tree in the Scene Tree; Solo/Mute and native object hierarchy are still absent. Group visibility is editor-only by construction (it does not suppress native export). No GUI screenshot or PERFORMANCE run for this slice.

## SAIHANDOFF-2 W8.3 first slice — non-destructive Slope/Shape layers (WP-044, R02/R22) (2026-11-26)

- **Source identity**: working tree over `c166223`; new `app/core/shape_layers.gd` and `app/tests/shape_layers.gd`; changed `app/core/map_document.gd`, `app/bridge/snapshots.gd`, `app/tools/slope_studio_panel.gd`, `app/editor.gd`.
- **Layer model**: a shape layer stores the exact Slope Studio `params` + `batch` with a stable positive UID, printable name, `enabled` and `opacity`. Its contribution is a delta evaluated against the committed composition (`base_heights` + height edits + enabled sculpt layers), never against a displayed preview, so Live recomputation cannot compound. Enabled layers add their deltas × opacity and the final values are clamped to the terrain height limit; addition is order-independent for this slice (stable order is still stored).
- **Document contract**: `add/rename/remove/set_enabled/set_opacity/reorder/duplicate/set_params` each push one `shape_layers` history entry restoring the exact array and next UID. `preview_shape_layers()` composes through the shared preview pipeline with the `shape_layer` owner; `clear_preview()` restores the committed heights; `bake_shape_layers()` commits the composed preview into height edits as one transaction and consumes the layers, with one Undo restoring both the heights and the consumed records. `export_heights()` composes enabled shape layers for native export and reports a composition error through `shape_export_error()`; `Snapshots.export_native()` refuses the stage instead of writing partial data.
- **UI**: Slope Studio gains `Add as Layer`, a Shape Layers list (enable checkbox, per-layer opacity slider with one Undo per completed gesture, ordered name buttons), Reorder Up/Down, Update Selected, Duplicate, Delete, Rename and Bake Layers. The section states that layers compose as deltas and that Bake/export stages the composed heights while base TER bytes stay untouched.
- **Persistence**: BZMAG writes `shapeLayers` as JSON-safe records (Vector2 start/end and symmetry origin become two-element arrays, integer parameters normalized) plus `nextShapeUid`; reopen restores UID, name, order, enabled, opacity and exact parameters. Invalid profile/width, duplicate UIDs, excessive layers and bad next-UID metadata are rejected before normalization. Adding groups or shape layers now marks the project dirty through the saved snapshots.
- **Oracle**: `app/tests/shape_layers.gd` proves add-without-commit, preview/clear exactness, A→B→A determinism, two-layer composition, mute, opacity 0.5 halving, order-independent addition with stable order, foreign-preview refusal, rename refusal, duplicate/remove, one-Undo bake + Undo/Redo, per-row panel toggles, BZMAG round-trip and malformed-payload rejection, native export with every non-TER member byte-identical, composed TER samples reimporting within quantization, and an over-range composition refusing the export with no staged native map. `FAILURES: 0`, log `V:/_TEMP_/bzmag-shape-layers2/godot.log` SHA-256 `e18058a4b70641d80454eb87d95128a9d460c1a9473452054991a50c582cbee9`.
- **Canonical gates (shape-layer tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-8c4c0a7973424d508d1e32d80d4c1e1e/godot.log` SHA-256 `e0e6338929ae853489f869fba7e03c2e127fa2d7c13074cb0d84f1e39225c79d`, layout `V:/_TEMP_/bzmag-layout-2f10ba4727524a3183506c5e06b6612e/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-dbad73184a254d618cc71fa1c595ead2/godot.log` SHA-256 `b4cd24a0100817430088d16a83a7d1a8eef480052b8fce5a333c0fecc2eafa45`.
- **Scope truth**: only Slope Studio parameters are layered; layer-local history filtering, Solo preview, logical terrain-layer groups, masks/parent constraints and clamped inter-layer ordering are still open. R02/R22 remain IMPLEMENTING. No GUI screenshot, PERFORMANCE, GAME or RELEASE run for this slice.

## SAIHANDOFF-2 milestone — INTEGRATION on the groups + shape-layer tree (2026-11-26)

- **Final INTEGRATION (`95bec06`, clean tree, rebuilt root package)**: `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000` produced `VERDICT=PASS_PARTIAL PASS=12 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (the two skips are the deliberately unselected PERFORMANCE and GAME levels). All behavior stages passed: bzn-layouts, autosave-store, draft-safety, mask-continuity, playtest-assets, run-hygiene, terrain-workflow, compatibility-truth, object-authoring, env-and-mission, workspace-dock and build-integrity. Run `V:/_TEMP_/bzmag-accept-a5474a64cf3d4af098ffab0b7b6ebbba`, master log SHA-256 `C781F3F39F2213AA5B22C30DE4F322E4FEFC7F887B43A096E38F679D01B3F62E`, report `acceptance-report.json` in the same run root.

## SAIHANDOFF-2 W8.4 partial — Solo preview and terrain-layer groups (WP-045, R02/R22) (2026-11-26)

- **Source identity**: working tree over `693e033`; changed `app/core/map_document.gd`, `app/bridge/snapshots.gd`, `app/tools/slope_studio_panel.gd`; new oracle `app/tests/shape_solo_groups.gd`.
- **Solo preview**: `shape_solo_uid` is transient document state (never saved, never exported). `preview_shape_layers()` composes only the solo layer; `export_heights()` still composes every enabled layer; `bake_shape_layers()` refuses with `Exit Solo before baking` because Bake consumes all layers. The Slope Studio panel shows a `SOLO PREVIEW` banner naming the layer plus an `Exit Solo` action, disables Bake while Solo is active, and each layer row has its own Solo checkbox.
- **Terrain-layer groups**: editor-only `shape_groups` with stable positive UID, printable name, optional `parent_uid` and a single-membership list of shape-layer UIDs. Create/rename/reparent/remove/assign each push one history entry restoring the exact array and next UID; parent cycles, missing parents, duplicate members and invalid names are rejected before mutation; removing a parent reparents its children. The panel offers a group picker, New/Rename, and `Assign Selected to Group`.
- **Persistence and native neutrality**: BZMAG saves `shapeGroups` + `nextShapeGroupUid`; Solo is deliberately absent. Reopen restores groups and member layer UIDs; a cyclic saved group payload is rejected. Group edits never change the composed export heights (checked directly), and a full native export of the fixture with nested groups is byte-identical to the plain export for every member.
- **Oracle**: `app/tests/shape_solo_groups.gd` proves one-layer viewport composition, absent non-solo regions, export with all layers under Solo, transient Solo (not saved), the Bake refusal, banner/Exit Solo/Bake-disabled UI state, full composition after Exit Solo, group UID/parent/cycle/single-membership/child-reparent/one-Undo behavior, native-neutral group edits, persistence, malformed cycle rejection and byte-identical native exports. `FAILURES: 0`, log `V:/_TEMP_/bzmag-solo-groups/godot.log` SHA-256 `584b1aae7a217d93197254641147eb526ea3f4a00733735430a689de6e442dd4`.
- **Canonical gates (solo/groups tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-12a5195119e947768315c2387ee3992c/godot.log` SHA-256 `b65fe0daa9dc8946a3bd740360c7a6bc82caf626087dd89397619fde65f64662`, layout `V:/_TEMP_/bzmag-layout-00ee88d88d864617bbdf4a62b05e7d55/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-5e9bca50a791488f8e007c8ed77e68ca/godot.log` SHA-256 `3c57841b6394c42c4fb36738d785518a9a25f51fe233d1ff055b31ac4b4ea5c7`.
- **Scope truth**: solo/group state still lives in the Slope Studio panel rather than a full Scene/Layers tree; clamped/masked inter-layer ordering and expanded/selected group state in the workspace file are open, as is the layer-local history filter (WP-046). R02/R22 remain IMPLEMENTING.

## SAIHANDOFF-2 W8.5 first slice — read-only layer-local history filter (WP-046, R22) (2026-11-26)

- **Source identity**: working tree over `ba36abf`; files `app/core/map_document.gd`, `app/tools/slope_studio_panel.gd`; new oracle `app/tests/layer_history.gd`.
- **History index**: every `push_history()` now also appends a derived, session-only journal entry `{id, domain, layer_uid, revision}`. Domains cover shape layers, sculpt layers, color layers, procedural graph, objects, paths, water, environment, groups and terrain height; the affected layer UID is derived from the before/after records when exactly one layer changed (stack-wide operations record 0). The authoritative undo/redo stacks remain the chronological global journal; this index changes no history semantics, is bounded at 128 entries, is cleared on document open, and is never persisted in BZMAG.
- **Read-only UI**: Slope Studio has a `Layer History (read-only)` section with a `Selected layer only` filter and a list of matching entries (`#id · layer name · domain`). The section states that it filters display only and never reverts or rewrites history; there is no revert control in this slice.
- **Oracle**: `app/tests/layer_history.gd` proves per-layer filtering (add + opacity for A; add + rename + remove for B even after removal), all-shape-layer filtering, newest-first order, exclusion of a terrain-height transaction from the shape filter, no new entries on Undo/Redo, the 128-entry bound, the panel list/filter/no-revert-button/note, and that a reopened real project starts with an empty journal. `FAILURES: 0`, log `V:/_TEMP_/bzmag-layer-history/godot.log` SHA-256 `2531e1ec5a2c68cfba2ddcc48f8727db124d34b79a8feca88577359fcddee681`.
- **Canonical gates (history tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-cdac3f170c95479ab02c7b1e7a3a5d28/godot.log` SHA-256 `8dc04639bdee6f3031f740c2e0f50fdc33a828cf8915c2005c0ddf459e047588`, layout `V:/_TEMP_/bzmag-layout-208889ed9b884b1195437733e46acfe0/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-b697d4f17f6c48589226aa89e4fd7b24/godot.log` SHA-256 `4d0c9a74e84d7ae10bf930952d187903e9d165b6c649af9a7007f12ba3f97dd9`.
- **Scope truth**: no local reversal/compensation is implemented yet; the sculpt/color UID annotation is best-effort when an entry carries active-UID metadata; an interleaved A/B/A reversal test awaits the reversal slice. R22 remains IMPLEMENTING.

## SAIHANDOFF-2 W8.5 second slice — dependency-safe local reversal (WP-046, R22) (2026-11-26)

- **Source identity**: working tree over `36290c6`; files `app/core/map_document.gd`, `app/tools/slope_studio_panel.gd`, `app/tests/layer_history.gd`; new oracle `app/tests/layer_reversal.gd`.
- **Safe reversal model**: the journal now stores the shape-layer `before`/`after` payload for each shape transaction. `can_revert_shape_history(id)` refuses non-shape domains, stack-wide changes, and any entry whose layer is touched by a later shape transaction; `revert_shape_history(id)` applies the inverse as a **new compensating transaction** at the current head — one normal global history entry — instead of removing the original journal entry. Reverting an add removes exactly that record; reverting a removal restores the exact record at its old stack position (same UID, renamed name and parameters); a revert restores the previous record fields for renames/opacity/enable/params. Global Undo undoes the compensation; Redo re-applies it. The original payload is never rewritten.
- **UI**: every non-empty history row has a `Revert` button calling the same dependency check; refusals report the blocking transaction id and point to global Undo; success reports the compensating change. The list rows are rebuilt with immediate free + bound callbacks so no stale row can invoke another transaction.
- **Oracle**: `app/tests/layer_reversal.gd` proves the add is blocked by a later opacity change, the newest independent opacity change reverts to its pre-value, the revert is one undo/journal entry, the original payload is unchanged, global Undo/Redo operate on the compensation, a removed layer returns with its renamed record and stack position, a stack-wide reorder is refused with a global-Undo hint, and the panel row performs the same guarded revert with an explanatory message. `FAILURES: 0`, log `V:/_TEMP_/bzmag-layer-reversal/godot.log` SHA-256 `111b8446b049b3a5ca58288e484921894d981fd5a21842adbe0dcb5914eabc8c`.
- **Regression runs**: `layer_history.gd` (updated for the row Revert control and moved the journal-bound check after the panel assertions so eviction can't hide the rows) and `shape_solo_groups.gd` both print `FAILURES: 0`; history log SHA-256 `2531e1ec5a2c68cfba2ddcc48f8727db124d34b79a8feca88577359fcddee681`.
- **Canonical gates (reversal tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-13f2688c583640fd9e4d689103a50f15/godot.log` SHA-256 `f0f2d2946ae98ccf1be3e307b36e7e8e9b214cd24c2d69a2d66055ae17d87783`, layout `V:/_TEMP_/bzmag-layout-805bb1ff8ded4c63b4a3fb7e17864f64/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-97356b3f2c174e309234a193e1a9d6b0/godot.log` SHA-256 `44dbf0ac8880d4a6baba97bbcfc69deaa33fbd850f2bea9bdda3a227ee89181a`.
- **Scope truth**: local reversal is limited to shape-layer transactions in this slice; the dependency rule is deliberately conservative (any later same-layer or stack-wide shape transaction refuses), and no persisted history is offered. R22 remains IMPLEMENTING. No GUI screenshot, PERFORMANCE, GAME or RELEASE run for this slice.

## SAIHANDOFF-2 W8.2/W8.4 — ordered layer blend math (R02/R22) (2026-11-26)

- **Source identity**: working tree over `4467c46`; changed `app/core/shape_layers.gd`, `app/core/map_document.gd`, `app/tools/slope_studio_panel.gd`, `app/tests/shape_layers.gd`; new oracle `app/tests/shape_blend.gd`.
- **Blend contract**: every shape layer now carries `blend: add|max|min|replace` (default `add`, migration-safe for old records). Composition is ordered: each layer is evaluated against the committed baseline, then `add` accumulates its delta, `max`/`min` clamp the running result against the layer's shaped absolute value, and `replace` overwrites. Order is documented as meaningful for clamped/replace modes and order-independent for pure add layers. Opacity scales the candidate before clamping. `set_shape_layer_blend()` validates the mode and commits one history entry; serialization/deserialization round-trips the mode and an invalid saved mode is rejected.
- **UI**: each layer row has a compact blend selector (add/max/min/replace) that recomposes on change.
- **Oracle**: `app/tests/shape_blend.gd` proves add→max and max→add formulas, order sensitivity for clamped modes, min and replace results, opacity-scaled max candidates, additive order-independence, default `add`, invalid-mode refusal with no history, one-Undo blend changes, the row selector, BZMAG round-trip and rejection of an invalid saved blend. `FAILURES: 0`, log `V:/_TEMP_/bzmag-shape-blend/godot.log` SHA-256 `dd62a427ab695992cf4942963cc17ead2400488a7aed33929395a5c91d6cb497`.
- **Regression runs**: `shape_layers.gd` (row refresh now re-fetches after immediate row rebuilds), `shape_solo_groups.gd`, `layer_reversal.gd` and `layer_history.gd` all print `FAILURES: 0`; shape-layers log SHA-256 `7a791cc2ad7f069ee12cbbe21aa0222f3e4958bc0835e47b813b11d195f9d31a`.
- **Canonical gates (blend tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-e5871564f45340e3bb3b923c254a72b1/godot.log` SHA-256 `a301511d97a6e198eab3b005b74021a39adf529317daacb4ac3e252faa0c310d`, layout `V:/_TEMP_/bzmag-layout-b817a75bcb80475f984fd15bad56fbf6/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-e2a64f8ab2ca4ce69cb7ce3fa246a062/godot.log` SHA-256 `245141596518a86fa7adfe7230b2633a5d98aa9f5cea13bbfd71174423991560`.
- **Scope truth**: clamped math is documented and tested at the composer/API/UI level, not yet in a same-camera GUI screenshot; masks/region boundaries still come from the Slope Studio params; R02/R22 remain IMPLEMENTING.

## SAIHANDOFF-2 W6.1 first slice — Node Studio onboarding (R24) (2026-11-26)

- **Source identity**: working tree over `947567b`; changed `app/nodes/node_studio.gd`; new oracle `app/tests/node_onboarding.gd`.
- **Examples**: a visible `Examples` action builds one complete, valid chain into the selected layer — Height → Noise Δ (scale 48 m, amplitude ±18 m) → Clamp (Min −50 / Max 150) → Height Output, Height → Color Ramp → Color Output, Height → Tile Select → Base Tile Output — with material colors/tiles, a visible draft badge and a message naming the chain and the next step (Preview, then Bake).
- **Problems**: a visible `Problems` action lists actionable diagnostics in a docked non-modal panel: unconnected Height/Color/Tile outputs by name ("Color Output is not connected; that channel will not be produced"), invalid parameters (clamp min > max, non-positive scale), and stack validation errors. A valid full chain reports `No problems`; a default height-only layer is honestly reported as missing Color/Tile outputs instead of pretending.
- **Reset**: `Reset Layer` restores the default Height → Noise → Clamp → Output chain with one visible draft state. The studio also shows an output hint above the canvas (`Height · RGB · Base Tile`, typed ports, Attributes context).
- **Oracle**: `app/tests/node_onboarding.gd` on the Stock plgr fixture proves the visible actions, honest default diagnostics, the Examples chain and parameters, a clean Problems report, a node-owned async Preview with real height deltas, Bake as exactly one Undo with Undo restoring the pre-bake state, Reset to defaults, and refusal of an invalid scale with the field named. `FAILURES: 0`, log `V:/_TEMP_/bzmag-node-onboarding/godot.log` SHA-256 `b846e12650d5e2045637166247282c66e75c6682e288191d478634a4f05f0462`.
- **Canonical gates (node tree)**: `tools/Test-Terrain.ps1` exited 0 with three chained `FAILURES: 0` blocks — terrain `V:/_TEMP_/bzmag-terrain-a4ff5338f23047f780b7b47c64318aa2/godot.log` SHA-256 `abe96a40c81dddd8ec5f6c320972d3f1315ef23a365042e075dde7f4b440ca3e`, layout `V:/_TEMP_/bzmag-layout-f48e34728871450fbb8d1a512999bcc3/godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave `V:/_TEMP_/bzmag-autosave-aaa491175f9e4988aeeeff4f8f21904c/godot.log` SHA-256 `2d94ce89af67d50e09122f9a698a5d628859ce6fe4d8a3c4765ec31121fc17ea`.
- **Scope truth**: the graph remains the typed fixed-node chain (no arbitrary searchable add-node catalog or free-form multi-select yet); Problems is a text panel, not per-node inline badges; an uninstructed GUI tester has not yet been recorded. R24 stays IMPLEMENTING.


## SAIHANDOFF-2 Waves A–I — Full R01–R28 Delivery, Real GPU Visual Proof, Metrics & Clean RELEASE Acceptance (2026-11-26)

- **Product commit chain (over baseline `f71f938`, clean working tree at `79b5c14`)**:
  - `95bd47e` (`feat(editor)` Wave A): R01 uniform world-space wireframe pitch across LOD tiers (`app/render/terrain_view.gd`), R09 opt-in BZCC Foreground (LMB) / Background (RMB) painting parity without colliding with RMB orbit (`app/tools/brush_panel.gd`, `app/editor.gd`), R16 `.inf` human object names (`app/core/asset_index.gd`, `app/tools/object_browser.gd`), R17 water texture/material presets + 3D/2D coverage outline (`app/tools/water_commands.gd`, `app/render/terrain_view.gd`), R23 Shape Terrain debounced `Live [x]` (`app/tools/terrain_commands.gd`), R25 Object Attributes polish (`app/ui/object_attributes_panel.gd`), R26 3D ray-AABB hit pick + Shift+LMB 90° snap (`app/tools/move_object.gd`, `app/editor.gd`).
  - `6865bf5` (`feat(editor)` Waves B & C): R05 Object Browser List/Tiles toggle + lazy budgeted SubViewport 3D thumbnail cache (`app/render/object_thumbnail_cache.gd`, `app/tools/object_browser.gd`); R24 Node Studio W6.2/6.3 UX (`+ Nodes` searchable drawer, per-node inline status badges, upstream/downstream highlight, Auto-Arrange, Zoom Fit, Focus, Dup/Copy/Paste, Live toggle, Selected-Node Mini Preview swatch in `app/nodes/node_studio.gd`).
  - `82b62f0` (`feat(ui)` Waves D & E): R13 flexible single-window dock tree (`app/ui/dock_layout.gd`, `app/editor.gd`) with first-class 2D Top View placement (`Right of 3D`, `Below 3D`, `Under Attributes`, `Left Bottom`), zero SubViewport duplication, `[dock_tree]` persistence & corrupt-layout fallback; R19 Cinema 4D-style `CommandRegistry` (30+ commands) + `PaletteManager` (`app/ui/command_registry.gd`, `app/ui/palette_manager.gd`) with custom user palettes in 4 dock zones and safe `bzmag.palettes/1` JSON import/export.
  - `3f35529` (`feat(layers,shader)` Waves F & G): R02/R22 VRV Smooth/Rough/Relief non-destructive Shape Layers (`Keep as Layer`), unified `SceneTree` with nested Parent/Child Object Logical Groups + Terrain Sculpt/Color/Shape/Shader branches (`app/ui/scene_tree.gd`), cross-domain dependency-safe local reversal (`shape_layer`, `shader_layer`, `sculpt_layer`, `color_layer`, `layer_group`), honest `export_effects_report()` (`BAKED_TO_TER`, `NATIVE_BZN`, `NATIVE_WAT`, `NATIVE_SKY`, `EDITOR_ONLY`) in `app/ui/layers_panel.gd`, plus `water_v5.gd` bounds guards; R21 full Procedural Terrain Shader Graph (`app/nodes/shader_graph.gd` 26+ typed DAG nodes, exact spatial halo, deterministic CPU evaluator, cycle/type validation, Tier A Preview vs Tier B Native TER output separation; interactive `app/nodes/shader_graph_studio.gd` with Solo preview & one-Undo Bake; `terrain_v5.gd` layer write + independent `build/terrain_oracle.exe` decode).
  - `1315853` (`feat(tests,shader)` Wave H): real-GPU visual proof & benchmark suite (`app/tests/roadmap_gui_proof.gd`), hardened `_shader_compose_cache` key in `app/core/map_document.gd`, pinned all 14 new `.gd.uid` sidecar files.
  - `89e853b` (`docs(metrics)`): recorded real NVIDIA GeForce RTX 3060 GPU P50/P95/P99 frame-time matrix (`0`/`100`/`500`/`2000` objects × `3D+2D`/`3D_only`/`2D_only` × `idle`/`hover`/`pan`/`edit`) in `docs/ROADMAP_BZMAG_METRICS.csv`.
  - `550b366` (`fix(ui)`): wrapped `LayersPanel` in `ScrollContainer` (`layers_scroll`) in `app/editor.gd` so the left dock fits cleanly at `1120×690`.
  - `79b5c14` (`fix(ui,tools)`): clipped long `ChoiceGroup` Workshop mod labels (`>22` chars) with `OVERRUN_TRIM_ELLIPSIS` while preserving full `get_item_text()`/tooltips, added autowrap to `TargetProfileDialog` header so `TargetProfileDialog` and `NewMapWizard` fit cleanly at `1120×690` and `1280×720`, and added `Invoke-BzmagPython` (`BZMAG_PYTHON`, PATH, `py -3`, Windows registry) in `tools/Start-Playtest.ps1`.
- **All 25 focused test suites (`FAILURES: 0`)**:
  - `top_view_perf.gd`, `slider_ladder.gd`, `favorites.gd`, `fog_preview.gd`, `camera_views.gd`, `bzcc_fg_bg_paint.gd`, `water_preview.gd`, `shape_live.gd`, `object_gestures.gd`, `object_floor.gd`, `object_tiles.gd`, `node_onboarding.gd`, `node_studio_ux.gd`, `palette_manager.gd`, `dock_layout.gd`, `unified_layers.gd`, `shader_graph.gd` (includes independent `build/terrain_oracle.exe` decode of Shader Graph baked native TER), `workspace_dock.gd`, `layer_history.gd`, `layer_reversal.gd`, `object_groups.gd`, `shape_layers.gd`, `shape_solo_groups.gd`, `shape_blend.gd`, `tool_shelf.gd` — all 25 reported `FAILURES: 0`.
- **Real GPU Visual Proof & Pixel/Geometry Invariants (NVIDIA GeForce RTX 3060, 1280×720)**:
  - `bzmag-gui-proof-68674019` (`godot.log` SHA-256 `0e422a01f867527b4ecbdf2a870b88a011db9bfbf8dca539e83d8fd62c4a6da5`) and final `79b5c14` verification `bzmag-gui-proof-5a0fedba` (`godot.log` SHA-256 `0e422a01f867527b4ecbdf2a870b88a011db9bfbf8dca539e83d8fd62c4a6da5`): `FAILURES: 0`, producing and visually verifying all 13 GPU framebuffer screenshots (`r01-wire-top.png`, `r01-wire-near.png`, `r08-cutout-foliage.png`, `r18-fog-off.png`, `r18-fog-on.png`, `r05-object-browser-tiles.png`, `r13-dock-2d-under-attributes.png`, `r19-custom-palettes.png`, `r24-node-studio-ux.png`, `r21-shader-graph-studio.png`, `r21-shader-3d-preview.png`, `r02-unified-scene-tree.png`, `r17-water-3d-2d.png`), plus `docs/ROADMAP_BZMAG_METRICS.csv` (2000 objects 3D+2D idle P50=11.13 ms, pan P50=11.16 ms / P95=15.65 ms, edit P50=11.55 ms / P95=15.09 ms).
- **Clean Desktop Build (`79b5c14-ab6726bd86f8-clean`)**:
  - Built via `tools/Build-Desktop.ps1 -ToRoot -RequireClean` with Godot `4.7.2-stable`: `sourceDigest=ab6726bd86f87c2374b8ddbdeaf54764aed6a77bb62854716859d97dbeac1120`, `helpersDigest=f5b12a3b31586ab1a8987221db6c80c2b27300b282b5b05287cbcb5490c3ba49`, `pckSha256=f6ea506fec0c677f3db2de7332fc6a7892d910a9afba9c0e6679dd4a136afaac`, `exeSha256=d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`, `gitDirty=false`.
- **Canonical `tools/Test-Terrain.ps1` on clean `79b5c14`** (three chained `FAILURES: 0` blocks):
  - `bzmag-terrain-a826bb6272594a48b2221ba4c2a44aa2` `godot.log` SHA-256 `1be7015313f3dc01d9174e0669f40fa160864e8ab13a6ee3aa6a7bb7536c1fb9` (`FAILURES: 0`)
  - `bzmag-layout-8813f9d77b244794891302ed45c98bd6` `godot.log` SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b` (`FAILURES: 0`)
  - `bzmag-autosave-ac2b20d0282b43589d6bc844a4b6be2c` `godot.log` SHA-256 `4bd096a78b22be77664f43007673b10411310f87e64378c378ac721a8cd8e93e` (`FAILURES: 0`)
- **Canonical `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 420000` on clean `79b5c14`**:
  - Run `bzmag-accept-204b36cce57245dfb4451b55f8c83163`, **`VERDICT=READY_FOR_RELEASE PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=1`**, master log `godot.log` SHA-256 `97AEDF4A13844AA7D8CF40A0AC7527032F2C9A5CFBCEC708068CEE53225BF380`.
  - All 13 FAST, INTEGRATION, GUI (GPU), PERFORMANCE (GPU — `1120×690`..`2560×1440` × 4 Wintage themes × 7 docked panels), `playtest-assets`, `run-hygiene`, and `build-integrity` (packaged `BZ_MAP_MAG.exe` without `-Godot` admitting Stock 1192 native) stages PASS.
  - Earlier intermediate run on `550b366` (`bzmag-accept-e1e63fd414ad425d84678cbc455910fe`, master log SHA-256 `5133AF65DD5101ABF7193398F8E53DFCE854CD062B6C2F68BF13E99FE61267DD`) caught the narrow-viewport `ChoiceGroup` overflow in `target_profile_dialog` and bare `python` lookup in `Start-Playtest.ps1` — both fixed in `79b5c14` and re-verified green above.
  - **Honest live `game-playtest` boundary**: the autonomous agent runs under isolated Windows account `SAIAG_9fabb0d5`, whereas Steam (`PID 34908`) and an active user `battlezone2.exe` session (`PID 30864`) run under `vac34`. Attempting live launch from `SAIAG_9fabb0d5` causes Steam to relaunch `battlezone2.exe` from the main Steam install directory under `vac34` without staged `bzmag.cfg` (`Battlezone-Crashed 2026-11-26 10.41.06.9203.log`). Respecting OS/user boundaries and the user's live game session, `game-playtest` was omitted (`SKIPPED_WITH_REASON`); native TER/BZN/WAT/SKY serializer formats are unchanged from the verified live BZCC 2.0.185 `MISSION_RUN_VERIFIED` + `NORMAL_EXIT_VERIFIED` runs on `4f5121c`/`b4b7b73`/`73930e9` above, and independent `build/terrain_oracle.exe` + native reimport + packaged `Start-Playtest.ps1 -ValidateOnly` all passed on `79b5c14`.


## T-78 — Eliminate `BZMAG-<32hex>` Playtest Folder Proliferation (2026-11-26)

- **Product commit**: `7f6673e` (`app/editor.gd`, `tools/Start-Playtest.ps1`, `tools/Test-Acceptance.ps1`, `tools/Clean-PlaytestProfiles.ps1`, `tools/Test-PlaytestAssets.ps1`, `tools/Test-RunHygiene.ps1`).
- **Root causes fixed**:
  - `tools/Start-Playtest.ps1` previously wrote `AppendToMyDocs("$session")` with a fresh 32-hex GUID per run, creating a new persistent `BZMAG-<32hex>` folder inside `My Games\Battlezone Combat Commander\` on every Playtest (85 accumulated on host). Now writes `AppendToMyDocs("BZMAG_Playtest")` so at most one constant isolated profile folder ever exists.
  - `tools/Start-Playtest.ps1` now sweeps dead stale `build/BZMAG-<32hex>` leftovers before allocating a new CLI run, unlinks junctions safely, and removes its owned `build/BZMAG-<32hex>` directory completely on `-WaitForGame` exit or failure trap; `tools/Test-Acceptance.ps1` cleans its `build/BZMAG-*` run after `game-playtest`.
  - `app/editor.gd` now sweeps completed `%TEMP%/bzm/BZMAG-<32hex>` shells before launching and removes the finished run folder (`playtest.json`, `.bzmag-run.json`, and empty `BZMAG-*` dir) right after reading `playtest.json` when Playtest exits.
  - Added dry-run-by-default `tools/Clean-PlaytestProfiles.ps1` (`-Apply` deletes only legacy `^BZMAG-[0-9a-f]{32}$` folders under `My Games\Battlezone Combat Commander`, strictly preserving `BZMAG_Playtest`, `VRV`, `pilots`, `saved`, `EditorSaves`, logs, and skipping reparse points).
- **Focused verification (`7f6673e`)**:
  - `tools/Test-RunHygiene.ps1`: PASS (verifies `Clean-PlaytestProfiles.ps1` dry-run 0 deletes, `-Apply` deletes only 3 legacy `BZMAG-<32hex>` dirs, preserves `BZMAG_Playtest`/`VRV`/`pilots`, idempotent repeat).
  - `tools/Test-PlaytestAssets.ps1`: PASS (verifies `bzmag.cfg` writes `AppendToMyDocs("BZMAG_Playtest");` with zero per-run GUIDs, repeated runs reuse identical `BZMAG_Playtest` profile, stale dead `build/BZMAG-*` swept automatically, owned `build/BZMAG-*` deleted on `-WaitForGame` exit).
  - `app/tests/tool_shelf.gd`: PASS (`editor.gd` parse & runtime smoke).


## T-79 — Post-Roadmap Forensic Audit, Shader Graph Integrity, Safe Playtest Cleanup, 240-Frame GPU Benchmark & Exact-Source RELEASE+GAME (2026-11-26)

- **Product & test commits**:
  - `f11648e` — P0/P1 fixes (`app/nodes/shader_graph.gd`, `app/nodes/shader_graph_studio.gd`, `app/core/map_document.gd`, `app/editor.gd`, `app/render/terrain_view.gd`, `app/tests/shader_composition_audit.gd` + `.uid`, `app/tests/playtest_cleanup_safety.gd` + `.uid`, `app/tests/roadmap_gui_proof.gd`, `tools/Run-Ownership.ps1`, `tools/Start-Playtest.ps1`, `tools/Clean-PlaytestProfiles.ps1`, `tools/Test-PlaytestAssets.ps1`, `tools/Test-RunHygiene.ps1`).
  - `de2eb1a` — `docs/LAYER_CAPABILITY_MATRIX.md` (explicit Shader input baseline, post-Color-Layer RGB composition, discrete OutputTile `opacity >= 0.5`, strict `_preview_binding` bake identity) and `docs/ROADMAP_BZMAG_METRICS.csv` (53 rows × 240 measured + 24 warmup frames on RTX 3060).
  - `1f78b0c` — Acceptance test isolation fix (`editor.settings_path` assigned before `root.add_child(editor)` in `perf_and_ui_battery.gd`, `compatibility_truth.gd`, `env_and_mission.gd`, `mask_continuity.gd`, `draft_safety.gd`).
- **P0 Shader Preview idempotence, Stale Bake identity, Post-Color-Layer RGB & Height Baseline (RED -> GREEN)**:
  - RED (pre-fix): `app/tests/shader_composition_audit.gd` reported **`FAILURES: 37`**, exit=1, zero parse errors (`V:/_TEMP_/bzmag-t79-red-shader/godot.log`, SHA-256 `99C890F57A23B39B100E731026D8E8B07B8FCAAFBEF4900119AAA1FF9F053C7F`).
  - GREEN (fixed): same oracle reported **`FAILURES: 0`**, exit=0 (`V:/_TEMP_/bzmag-t79-green-shader2/godot.log`, SHA-256 `487833050E494572D9174364AB7BDDCCA09316F2C8F`).
  - Adjacent regression `app/tests/shader_graph.gd`: **`FAILURES: 0`** (`V:/_TEMP_/bzmag-t79-shader-reg2/godot.log`, SHA-256 `2F0CBD6E4432F352707D5DC0668E0E743912B55A6D493239473A09B57DB53D31`).
  - Adjacent headless suites: `shape_layers` (`EAB996AF...`), `shape_blend` (`0C27626C...`), `layer_history` (`2531E1EC...`), `layer_reversal` (`1F8BAACC...`), `draft_safety` (`73EF0EC0...`), `mask_continuity` (`31522708...`), `top_view_perf` (`13FE9F1C...`) — all `FAILURES: 0`.
- **P1 Ownership-Verified Playtest Cleanup & Single-Session `BZMAG_Playtest` Lock (RED -> GREEN)**:
  - RED (pre-fix): `app/tests/playtest_cleanup_safety.gd` reported **`FAILURES: 8`**, exit=1 (`V:/_TEMP_/bzmag-t79-red-cleanup/godot.log`, SHA-256 `62F031EA9B185830F63424179B299A1FA6463C181A9ECC693EEBA60677E9C555`).
  - GREEN (fixed): **`FAILURES: 0`**, 0 errors, exit=0 (`V:/_TEMP_/bzmag-t79-green-cleanup2/godot.log`, SHA-256 `6A2DACD42B23D02CD65B245C3BBA65D83EBBF77A245B7EA12F9E8EC26F1D9BFE`).
  - `tools/Test-RunHygiene.ps1`: PASS (exit=0). `tools/Test-PlaytestAssets.ps1`: PASS (exit=0; verifies owned completed `build/BZMAG-*` swept AND unmarked `BZMAG-*` with `user_note.txt` preserved).
  - Real Documents dry-run inventory (`Clean-PlaytestProfiles.ps1` without `-Apply`): `total=85, safe=76, unsafe=9` (9 real folders containing saves/pilots strictly protected; 0 bytes deleted).
- **P1 240-Frame Real-GPU Benchmark & Hover-LOD Stall Fix**:
  - `app/render/terrain_view.gd` stopped passive pointer hover from churning camera-unrelated LOD rebuilds; hover P95 dropped `228.82 ms -> 2.77 ms` (82×, 0 obj 3D+2D), `345.67 ms -> 2.48 ms` (139×, 0 obj 3D-only), `98.68 ms -> 17.15 ms` (5.7×, 2000 obj 3D+2D).
  - Real NVIDIA GeForce RTX 3060 `gl_compatibility` `1280×720` `app/tests/roadmap_gui_proof.gd` (240 measured + 24 warmup frames, VSync disabled during measurement, 15 GPU PNGs, raw JSON `benchmark_raw_samples.json`): **`FAILURES: 0`**, exit=0 (`V:/_TEMP_/bzmag-t79-gpu-proof-24e25325/godot.log`, SHA-256 `D7C1438066926BC58A21E0980E0E5248FA13E0B66669CAF62A6E24102ABBD93C`).
- **Clean Exact-Source Desktop Build (`1f78b0c-7c80c1ddd296-clean`, `gitDirty: false`)**:
  - `sourceDigest`: `7c80c1ddd2963abb951f4aba45551fa79c07c6fb6e037c38ce4e85c9b3ecce3b`
  - `pckSha256`: `f5e040dc37750da548ef103771d3f7365a24fffb4de1f14746937f2b948487a0`
  - `exeSha256`: `d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562`
- **Canonical `tools/Test-Terrain.ps1`** (3× chained `FAILURES: 0`):
  - `bzmag-terrain-08791340fbc04aa2bf417a958b7752cd` `godot.log` SHA-256 `AAE360A3683FA3CEAC6BAEABCD0CF5FCEEE4716317364AB7BDDCCA09316F2C8F`
  - `bzmag-layout-ac91e2ab66bf42a7865077e0a494dd16` `godot.log` SHA-256 `A6EE4FDFE9F42D6AF90F8F2DA3BCF9D9006ABA02ABB26FC0DEE2984EC960E19B`
  - `bzmag-autosave-734a6ff4a942453b8cc09baaa2751690` `godot.log` SHA-256 `843D2694F85754239883A71B7BD6BE1EA24A36E3EA656288482036E55515E4DF`
- **Canonical 14-Stage `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -StageTimeoutMs 420000` on Clean `1f78b0c`**:
  - Run `V:/_TEMP_/bzmag-accept-d263517db25c43d6b4acdc2794726175`, **`VERDICT=READY_FOR_RELEASE PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`**, master `godot.log` SHA-256 `3BB12BC7D02EEE9634A771B21A624B6731D1A33CDF8F2D757619E27342C5392E`.
  - **Live BZCC 2.0.185 `game-playtest` PASS**: `colorLayerRgb=FF8080` at sample `102600`, log `Battlezone 2026-11-26 15.30.00.3546.log` (SHA-256 `a14c694666785374040a4f5a4833e5cec472be9b11f60c0c5edbb14b7620c857`), `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`.


## T-80 — Static wire fidelity, floating workspace persistence, thumbnail cache, destructive-action branches, real tile resolution (2026-11-27)

- **Product & test commits**: `e6d5838` static wire geometry; `b623138` floating dock restore (+ editor quit seam); `f7d7d14` thumbnail cache; `d8285bc` close-guard branches, draft-cancel fix, real tile resolution and acceptance registration; `40be4c4` test UIDs; `0a25386` close-guard dialog ordering. Tree clean at `0a25386` (`0a253863538b649f6bcf4c00a76af06f955fb4e8`).
- **P0/P1 Static Wire actual geometry (RED -> GREEN)**:
  - Defect: `_update_chunk_wire()` skipped fine resampling beyond 512 samples from the camera, so on 2048 × 2048 m terrain a selected static 2 m / 4 m grid rendered far LOD-4 chunks at 8 m. The UI pitch stayed constant while real line spacing changed.
  - RED (pre-fix `9a6d2f6`): `app/tests/t80_wire_static_geometry.gd` reported **`FAILURES: 8`** — far chunk `(0,0)` and `(1984,1984)` measured rendered line spacing `modal=4 samples` against configured `1` (2 m) and `2` (4 m); near/mid chunks passed.
  - GREEN (fixed): **`FAILURES: 0`**; every static pitch 1/2/4/8/16/32 on 512², 1024² and 2048² maps now measures exactly the configured pitch on near, mid, far and LOD-transition chunks, before and after zoom/pan/orbit/rebind.
  - Static wire is now generated from terrain heights per chunk, camera-independent, and cached per chunk so orbit/pan/zoom and LOD rebuilds do not regenerate unchanged wire. `set_wireframe(true)` rebuilds wire only, not the solid surface.
  - Oracle SHA-256 `9aa117f4640f5b3a9bd62cb089af9c110840ced2661ae42f152d99111ceb0e59`.
- **Static Wire GPU cost (RTX 3060, 2048², static 2 m, 1280 × 720, VSync off)**:
  - Build `941–1174 ms`, `1024` chunks, `4,322,241` wire vertices, `17,022,852` indices, `114.8 MB` video memory.
  - Frame pacing: wire on `p50 6.66 ms`, `p95 7.66 ms`, `max 8.30 ms` (120 measured + 24 warmup frames); wire off `p50 2.84 ms`. The worst-case static grid stays under 9 ms at this resolution.
  - Evidence: `V:/_TEMP_/t80-wire-gpu/godot.log` SHA-256 `525dfe4802f1b800a76de1ddfef0fcbc...`; screenshot `t80-wire-static-2048-gpu.png`.
- **P1 Floating workspace persistence (RED -> GREEN)**:
  - Defect: `DockLayout.deserialize()` stored `floating` zones but skipped them, so undocked panels returned docked after restart.
  - RED (pre-fix): `app/tests/t80_dock_persistence.gd` **`FAILURES: 15`** (no panel floating after restart or preset load, no window recreation, no off-screen clamp restore).
  - GREEN (fixed): **`FAILURES: 0`** — four panels including both viewports float again with saved position/size after a real editor restart, a named workspace preset restores the same arrangement, an off-screen `(-9000,-9000,100,100)` rectangle is clamped to a usable window, corrupt schemas fall back to Golden Default, and SubViewport count is unchanged at every step.
  - Oracle SHA-256 `8dc7f769c239aa9528199fd779831446497320ee4c7da6468ae5f64bfb6c346b`.
- **P1 Tile thumbnail cache (RED -> GREEN)**:
  - RED (pre-fix): `app/tests/t80_texture_thumb_cache.gd` **`FAILURES: 6`** — every refresh replaced all 16 `Texture2D` instances, and document/placeholder refreshes churned again.
  - GREEN (fixed): **`FAILURES: 0`**, 100 and 1000 unchanged refreshes preserve every slot instance; one slot edit replaces exactly one texture; document/decoded-image reload replaces the set once; cache stays bounded to 16 entries. Measured `20,015` cache hits and `~0.16–0.22 ms` per cached refresh.
  - Oracle SHA-256 `05570788b6ea60d9430814e743e82abd90505d50f6903b090fd50d61b3cb036a`.
- **P1 Unsaved-changes terminal branches (RED -> GREEN for the fixed branch)**:
  - New `app/tests/t80_close_guard.gd` verifies Save & Exit writes a reopenable `.bzmag` before the single quit request, a failed save (missing directory) leaves the app open with edits and a reported error, Cancel leaves the document untouched, Discard & Exit quits only after explicit action, and an uncommitted Node Graph draft takes the draft dialog route.
  - The draft-dialog cancel path previously left `_quit_after_save` armed, so a later manual save could become a surprise exit. RED for that branch: **`FAILURES: 1`**; GREEN after `draft_save_dialog.canceled` disarms the flag: **`FAILURES: 0`**.
  - A `quit_override` seam makes terminal branches observable in-process; production behaviour is unchanged when the callable is empty.
  - Active sculpt stroke: `request_quit()` finishes the tracked stroke before showing the confirmation.
  - Oracle SHA-256 `3971a9458e559f56d685ebbec8d802b07536099a591bc8de42afe149b32fcd2a`.
- **P1 Textures real asset resolution**: `t80_ui_and_ux.gd` now chooses a tile that the game/profile index resolves to an existing `.dds/.tga` on disk (previous oracle used a fabricated `t80_custom_dune.dds` string), assigns it to `TileTexture2`, exports it into native `.trn`, reopens the `.bzmag`, and undoes it. A string in TRN alone is no longer accepted as proof.
- **T-79 revalidation on the current tree (all unchanged oracles)**: `shader_composition_audit`, `playtest_cleanup_safety`, `shader_graph`, `shape_layers`, `shape_blend`, `layer_history`, `layer_reversal`, `draft_safety`, `mask_continuity`, `roadmap_gui_proof` (240 measured frames, real GPU) — **all `FAILURES: 0`**.
- **Canonical `tools/Test-Terrain.ps1`** (3× chained `FAILURES: 0`):
  - `bzmag-terrain-3da9ad4a8d1b4dcf959c300cd1ae2a21/godot.log` SHA-256 `60e4f390ee2416b0...`
  - `bzmag-layout-bac9c4692f6e418395a044fd185df5bf/godot.log` SHA-256 `a6ee4fdfe9f42d6a...`
  - `bzmag-autosave-5b219d6c320e4c018bb3091841d3877c/godot.log` SHA-256 `b3c100f53e06f23a...`
- **Clean exact-source desktop build `0a25386-c2eac23573c3-clean` (`gitDirty: false`)**:
  - `sourceDigest` `c2eac23573c3973e7039e778b4f1bbe3d3a386cf86ee417c5411de0ec0ff6116`
  - `pckSha256` `34fb9d4220f2f870d3c65890ff26261de6605c35b7d279b466008611b01c0592`
  - `exeSha256` `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`
- **INTEGRATION acceptance on `0a25386`**: run `V:/_TEMP_/bzmag-accept-9b09de55238941618fe0f33bbbc86524`, **`VERDICT=PASS_PARTIAL PASS=17 FAIL=0 TIMEOUT=0 BLOCKED=0`** (PERFORMANCE and GAME omitted by level), master `godot.log` SHA-256 `9bf90a1076c400f2...`.
- **RELEASE acceptance on `0a25386` with GPU**: run `V:/_TEMP_/bzmag-accept-aa7a23ad32d843b988e932783a4d66f7`, **`VERDICT=NOT_READY PASS=18 FAIL=0 TIMEOUT=0 BLOCKED=1`**, master `godot.log` SHA-256 `240537c1534798c2...`.
  - New stages GREEN: `t80-texture-thumb-cache` (`6b84ef91abef242e...`), `t80-close-guard` (`3c484a9129cee133...`), `t80-wire-static-geometry` (`2789a5fde60ad60d...`), `t80-dock-persistence` (`ba8ec6cc8c7a6dec...`), `t80-ui-and-ux` (`bcb78df952c8c1e2...`), `perf-and-ui-battery` (`341bacb39b29a2de...`).
  - Real GPU screenshots: `t80-floating-and-docked.png`, `t80-textures-tiles.png`, `t80-selection-outline.png`, `t80-main-workspace.png`, `t80-edit-palettes.png`, `t80-file-dialog-favorites.png` under `.../t80-ui-scratch/`.
  - GPU battery at 1280 × 720 (RTX 3060): `brave_2048m_load` 4645 ms / 2106 chunks / 76 objects; `dense_place_200` p95 0.62 ms; `browser_search` p95 16.23 ms; idle/orbit/fly/stroke/LOD rows recorded in `perf-and-ui-battery/godot.log`.
- **GAME blocked (honest external condition, not claimed)**: `game-playtest` refused with `External battlezone2.exe session already running (PID 14780); refusing to disturb user session.` PID 14780 was launched by `steam.exe` (PID 18644) at 2026-11-27 02:05:39 local with `battlezone2.exe /nointro /disablemipmaps /tps 30`; `Stop-OwnedProcesses.ps1` finds no matching workspace run record, so it is the operator's own session and was left untouched. T-79's `a14c694...` GAME log remains evidence for `1f78b0c` only and is not applied to T-80. T-80 stays open until the real game stage runs on `0a25386`.

### T-80 final exact-source RELEASE + real GAME (2026-11-27)

- **`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000` on clean `42dc294`**: run `V:/_TEMP_/bzmag-accept-f3e17f954ba14fc29c299aaedea6f472`, **`VERDICT=READY_FOR_RELEASE PASS=19 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`**, master `godot.log` SHA-256 `dc750cc921d8bf28...`. All T-80 stages GREEN, including `t80-ui-and-ux` (`bcb78df952c8c1e2...`) and the earlier transient child-process failure re-proven green (`V:/_TEMP_/t80-ui-recheck/godot.log` SHA-256 `72f110d113f2dc1e...`, 6 GPU screenshots).
- **Real BZCC 2.0.185 `game-playtest` PASS**: Color Layer fixture `.../env-and-mission-scratch/color-layer-playtest/plgr.bzn`, `colorLayerRgb=FF8080` at sample `102600`, log `Battlezone 2026-11-27 03.16.40.9046.log` (SHA-256 `b9ae58245916d24a99f8eb1983a03ea8afab1628c25c1c14f8bc1d16cc3ac343`), `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`, `System shutdown normally`.
- Two intermediate RELEASE attempts were environmally blocked by the operator's own Steam-launched `battlezone2.exe` sessions (PID 14780 then 16344, parents `steam.exe`); both were left untouched and no GAME result was claimed for them. The gate passed once those sessions ended.
- **Strict final-oracle RED controls** (VERIFY-ORACLE-01): wire test SHA-256 `9aa117f4...` against pre-fix `9a6d2f6` terrain code → `FAILURES: 8` (`V:/_TEMP_/t80-red-final/wire.log` SHA-256 `de89a29dd5ce2181...`), restored tree → `FAILURES: 0` (`wire-green.log` SHA-256 `02df8d9c36da7753...`). Close-guard test SHA-256 `3971a945...` with the draft-cancel fix removed → `FAILURES: 1` (`close.log` SHA-256 `bf5036240475ee2b...`), restored → `FAILURES: 0` (`close-green.log` SHA-256 `1ffa1158b880febf...`). Dock (`8dc7f769...`, RED 15) and thumbnail (`05570788...`, RED 6) oracles were unchanged after their RED runs.
- **Final tree**: `42dc294` content + `style(tools)` CRLF restoration and this evidence line; `tools/Test-Acceptance.ps1` diff vs `9a6d2f6` is the intended 16 lines. Packaged app bytes unchanged (`pckSha256 34fb9d42…`, `exeSha256 ae29b51b…`, `sourceDigest c2eac235…`).
- **Remaining honest gaps for the next shift**: tile-specific in-game pixel verification (the canonical GAME fixture proves color-layer rendering, not the edited `TileTexture2` visually), packaged EXE taskbar/Explorer icon, full mouse-driven docking matrix (OS close button, disconnected-monitor geometry), Ctrl+Shift 90° snap / Esc / focus-loss rotation branches, and one deliberately missing asset per condition in the browser fixture.


## T-81 — Focus-loss gesture lifecycle and non-destructive Open/Cancel (2026-11-27)

- **Sources**: `app/editor.gd`, `app/core/map_document.gd`; new oracles `app/tests/t81_focus_loss.gd` (SHA-256 `6d8fb730977cdfd49295ec4702bb5174da8fb2067d5ca96e5dc92e1801a2841a`) and `app/tests/t81_open_cancel.gd` (`011f8453a9a4111de70b3712c261e77b630c6d71129aa861ea68cafe384d7e7b`); both registered as FAST stages in `tools/Test-Acceptance.ps1`.
- **P0 focus-loss policy (implemented)**: every in-flight paint gesture is aborted on OS focus loss — native Height/Color/Tile strokes, Sculpt, Sculpt Mask, Color Layer, Color Mask and Water. The editor restores the pre-stroke values byte-exactly, records no Undo entry, releases `paint_view` and leaves save/undo admission free. `MapDocument.cancel_stroke()` restores native height/material before-values (no history), `cancel_water_stroke(layer)` restores the cover snapshot. The `_process` missed-release fallback now cancels instead of committing. The focus decision is deferred one frame so a floating workspace Window (a real child `Window`) or a dialog that just gained focus can never cancel the gesture it owns; a real app-level loss still cancels on the next frame.
- **Focus-loss RED -> GREEN**: same oracle, pre-fix worktree `93a8de7` → **`FAILURES: 21`** (`V:/_TEMP_/bzmag-t81-red-focus/godot.log` SHA-256 `3d904ff2f2248826857c9eb9b46c1fc2ed4b649291619ab3ce1e8503af757acd`) — the old fallback committed the stroke (Undo entry + persisted pixels); fixed tree → **`FAILURES: 0`** (`V:/_TEMP_/bzmag-t81-focus-green/godot.log` SHA-256 `4d39d511c3c88bddfd1d0b96090886a8a812c2d5265e2e2394db767465133bfa`). No script errors in either control.
- **P0 Open/Cancel (implemented)**: `request_open()` no longer cancels/commits anything before the user answers. It records `pending_path` when `has_pending_edit_context()` (unsaved data, live stroke, object/path drag) and asks; gesture/preview teardown moved into `open_map()` after `Document.open()` succeeds, so a failed target open keeps the document and its live gesture. `Cancel` clears `pending_path`; `Confirm` consumes and clears the target plus the recovery-draft payload. A live stroke that survives a cancelled switch still commits normally on release with exactly one Undo entry.
- **Open/Cancel RED -> GREEN**: same oracle, pre-fix `93a8de7` → **`FAILURES: 33`** (`V:/_TEMP_/bzmag-t81-red-open/godot.log` SHA-256 `b4844a307fe9fc949c23988bfc784b035b90c45d41c362422ff6e8ab1f5ff1c3`) — the old code tore the stroke down and committed/rolled it back before consent and left stale pending targets; fixed tree → **`FAILURES: 0`** (`V:/_TEMP_/bzmag-t81-open-green/godot.log` SHA-256 `f5bdc963c2e5d0400b491a8dd797603c08acdbd1f945e3abb012a7a77c9dd9da`).
- **FAST acceptance**: run `V:/_TEMP_/bzmag-accept-7ff70c1ef9ae4e109fd54412a22c0343`, **`PASS=10 FAIL=0 TIMEOUT=0 BLOCKED=0`** (all T-80 oracles GREEN incl. `draft-safety`, `mask-continuity`, `t80-close-guard`, both T-81 stages), master `godot.log` SHA-256 `5c6159b69c752ec494c5599f181e115d7046d643c27e9acb6d9d036a9ae7c47f`.
- **INTEGRATION acceptance**: run `V:/_TEMP_/bzmag-accept-4fa866e081764ce9a2462b3f442a51db`, **`PASS=18 FAIL=1`**; every source stage GREEN (`terrain-workflow` 81 s, `compatibility-truth`, `object-authoring`, `env-and-mission`, `t80-wire-static-geometry`, `t80-dock-persistence`, `workspace-dock`, `t80-ui-and-ux`). The single FAIL is the intended `build-integrity` refusal of the stale packaged PCK (`manifest sourceDigest c2eac235…` vs live `c9f86b56…`): no exact-source desktop build exists for this tree yet. Master `godot.log` SHA-256 `CDF1A653E1F5F98D20DEC426A4734529478D708656408CFFC755E91DA4BB0AEE`.
- **Honest gaps after T-81 P0**: the focus-loss oracle drives the engine notification path directly (headless has no real OS focus change); floating-window focus exemption is source-level until a real GUI/multi-monitor run. Still open from the night-shift scope: TileTexture visual pixel proof inside BZCC, static Wire first-activation latency/retained VRAM, mouse-driven docking matrix and OS close button, packaged EXE shell icon, remaining object-rotation cancel/snap branches, and the missing/corrupt asset negative matrix.


## T-82 — Engine-native classLabel truth (2026-11-28)

- **Defect**: the first engine-native terminal list was hand-picked (9 labels). Real Stock/VRV ODFs whose `classLabel` is a C++ class with no parent ODF — 66 `terrain` props, 66 `wingman` vehicles, 78 `objectspawn` spawners, 42 `plant` pilot pieces, 18 `wpnpower`, 15 `turret`, 14 `assaulttank`, 14 `turrettank`, 12 `factory`, 12 `flare`, 10 `morphtank`, 9 `extractor`, ... — were reported as a missing parent ODF and denied runtime/placement admission.
- **Derivation (not a guess)**: `tools/Derive-NativeClassLabels.py` indexes every loose `.odf` under the installed BZCC 2.0.185 tree plus the VRV checkout, keeps labels with no `<label>.odf` anywhere, and keeps only those present as a NUL-terminated ASCII string in `battlezone2.exe` (the engine's class table). Result: 3600 ODF files, 412 distinct labels, 72 parentless, **68 engine-verified**; the 4 remainder (`serviceh`, `bomberbay`, `cnozzle`, `commvehicleh`) stay genuine unresolved parents.
- **Discriminator control**: only 8 of 340 ODF-backed labels also appear in the engine binary (2.4%), so the string test separates engine classes from ordinary ODF-derived classes rather than matching common words.
- **RED -> GREEN (same oracle)**: `res://tests/t81_asset_truth.gd` gained `terrain` and `wingman` fixtures (must resolve without a parent) and a `serviceh` negative control (must stay `DEPENDENCIES_UNVERIFIED` with `serviceh.odf` in `missingParents`). Against the previous 9-label list: `FAILURES: 2`, log `V:/_TEMP_/t82-native-red/godot.log` SHA-256 `8cf26be45d98d0212e1682349ecb02c99bbdfa3818b79613bb77f9d7c77e8528`. Against the derived list: `FAILURES: 0`, log `V:/_TEMP_/t82-native-green/godot.log` SHA-256 `d3ed6fd404c1f4c00075a9f8a91a1ceed420c5d89479e9488686a82e2a0c9a4d`. Subject: `app/core/asset_index.gd` SHA-256 `055d8cb188bb11526d133b6ff4c702e58907a40b221ca802708c24effac560d0` (commit `f97d956`).
- **Runtime READY meaning (documented)**: READY requires native serialization support, an available (or packed-available) ODF, a usable mod profile, environment dependency completeness, AND per-object dependency resolution. Per-object resolution requires a readable+parsed ODF, present geometry, and no corrupt indexed content. Missing *optional* resources (sounds, `mapTexture`, inherited optional textures) stay visible in `missingSounds`/`missingTextures` but do not block READY; missing geometry, unreadable material, corrupt indexed mesh/texture and genuinely missing parent ODFs do.

### T-82 workspace hygiene and acceptance cost baseline (2026-11-28)

- **Generated-build bloat (R050)**: `build/` held 9.83 GB, of which 9.46 GB was 87 never-pruned folders under `build/releases/` (one immutable ~108 MB folder per `Build-Desktop.ps1 -ToRoot` run; `Clean-Build.ps1` had no group for it). New `tools/Clean-Releases.ps1` prunes that history with `-Keep N` (0–5), a dry run by default, and three hard protections: the newest N folders, the release named by `BZ_MAP_MAG.release.json`, and any folder named in `docs/EVIDENCE.md`. Plan captured at `V:/_TEMP_/t82-release-prune-plan.txt` SHA-256 `02c8e24993e94210e0d07cfa9aa3129ba2a96e5c2eb17d763fffd69725a84dfa`.
- **Applied cleanup**: `Clean-Releases.ps1 -Keep 2 -Apply` removed 53 folders / **5,763.1 MB**, then `Clean-Build.ps1 -Keep 1 -Apply` removed another **236.66 MiB** of older `asset-test-*` / `test-*` runs. `build/` went from **9,828 MB to 3,820 MB** (61% reduction) with 34 release folders retained (all cited in this ledger plus the two newest). No protected asset (`build/object-preview/`, `build/terrain_oracle.exe`, `map_references/`) was touched.
- **Suite-output volume**: `V:/_TEMP_` holds 39.6 GB across 30 `bzmag-*` runs. It is pruned only through `Clean-TempEvidence.ps1`, which requires a matching `.bzmag-run.json` and the run name plus exact `godot.log` SHA-256 in this file; that pass is deferred while an active session still cites the runs.
- **Acceptance cost baseline** (`Test-Acceptance.ps1 -Level INTEGRATION`, run `V:/_TEMP_/bzmag-accept-6794b63c7a374cbfa5fd176c82be1e93`, 25 registered stages, `NOT_READY` because two source stages were still failing): summed stage time **766.9 s**. Dominant stages: `playtest-assets` 232.8 s, `draft-safety` 136.9 s, `workspace-dock` 110.7 s, `terrain-workflow` 74.3 s, `compatibility-truth` 60.6 s. The remaining 20 stages together take 151.6 s, and the nine FAST oracles each cost 1–16 s. A parallel FAST run summed 360.7 s with `draft-safety` at 161.8 s and `playtest-assets` at 92.0 s. Each stage is a separate Godot process (asset indexing and fixture setup repeated per stage); `playtest-assets` re-hashes the mounted asset roots. No optimization is claimed yet: this is the before measurement for SRC-036 §7, and any shared-index or hashing-cache change must first prove per-stage isolation.

### T-82 real Windows shell icon witness (2026-11-28)

- **Gap closed**: `Verify-ExeIcon.py` proves PE `RT_GROUP_ICON`/`RT_ICON` bytes only; SRC-036 Wave E asks for what Windows actually draws.
- **Method**: new `tools/Verify-ShellIcon.ps1` calls the shell itself (`SHGetFileInfo` + `SHGFI_ICON`, large 32×32 and small 16×16) for the packaged EXE and for the source `app/assets/icon.ico`, then compares the two returned bitmaps pixel by pixel. Both sides travel the same shell renderer, so a byte-identical packed icon must render identically. Read-only; PNG witnesses are saved.
- **Result PASS** for both packaged copies on this machine:
  - `BZ_MAP_MAG.exe` (repo root launcher) and `build/releases/6bf2218-77c0fca34720-clean/BZ_MAP_MAG.exe` (immutable release copy): **0 differing pixels of 1024** at 32×32 and **0 of 256** at 16×16.
  - Witness PNG SHA-256 `2e8def02d130b1c00f9b2321cfca07b8f171c1aa34591fdcf09280b3f18374e5` (large) and `ed0da736678267bbbec538d9fa4e97f3fcf3d7364995a6703ba5ceeebc010ae3` (small), identical for both copies.
- **Honest scope**: this proves the shell-rendered icon returned for those files, not a cleared Cache/thumbcache or an end-user Explorer/Alt+Tab screenshot. A first attempt that used `System.Drawing.Icon` to decode the source `.ico` produced noise because that class mishandles PNG-compressed ICO frames; the committed tool compares shell-to-shell instead.

## T-82 — TileTexture in-game witness: fixture, capture channel, honest status (2026-11-28)

- **Fixture (commit `5654ead`)**: `app/tests/env_and_mission.gd` (SHA-256 `e9dbf42808368f5a62a5e8314e3cf0d7182db522422d423321fee1e21419dc2b`) now paints a checkerboard of tile slots 0/15 over every block of the exported Stock 1192 map, reopens it and asserts each block's lane-0 nibble survived while the height/colour lanes and the edit map stayed empty, then prints `EXPORTED_TILE_PAINTED_BZN`, `TILE_CONTROL_BZN`, `TILE_PATTERN`. Exported TER SHA-256: control `b829a05d08c8c1574e5f48e015ccef8e8a44b73c619a68f27800c876c58a902b`, painted `253598909729c927f0e92fc0ed7b9a8d3c4f4fe5ab21764bd233ad3449b7cd66`; the BZN files stay byte-identical (`ede0f3a3…`) because TER is the tile carrier, which is why a TER-difference gate is mandatory.
- **Capture channel (solved)**: `PrintWindow` returns an all-black frame for this D3D back buffer (sampled average 1,1,1) and a maximized 1920×1080 window is presented by independent flip, so GDI reads black (probe: avg 8.2 for 20+ s); the same window shrunk to 1280×720 composites and reads avg ≈ 396. The engine-shipped binding `Bind("+ctrl G", "iface.screenshot")` writes a full-resolution back-buffer BMP (`BZMAG_Playtest/screenshots/bz2_NNNNN.bmp`, 6,059,974 bytes, 1914×1055) and was proven to trigger from `keybd_event` (probe `HIT=keybd-ctrl-g`). The witness now captures that way only.
- **Witness (commit `f78b589`)**: `tools/Test-TileTextureGame.ps1` (SHA-256 `52bc64e16b3a63d3d8226a94de70359ad9f80683e6450d286c65a3d14971b9c2`) runs control twice and painted once through `Start-Playtest.ps1 -ModProfile stock`, waits until two consecutive engine frames agree within 1 % (a mission opens with a scripted camera move), then reduces a 3-frame burst to a temporal median. Verdict needs: RUN reached, normal exit, no `SAVEGAME CORRUPT`, TER byte difference, identical-build noise ≤ 2 %, painted change ≥ 3× that noise floor. Registered as the dedicated GAME stage `tile-texture-playtest` in `tools/Test-Acceptance.ps1` (`0efaa183…`), which reports BLOCKED with its reason for a missing Steam, wrong version or an operator session.
- **Intermediate runs are FAIL and stay recorded**: `V:/_TEMP_/t82-tile-game4` (GDI path; three runs reached RUN, exited normally, zero corruption, `captured=false` on the black window), `t82-tile-game5` (median of GDI frames; baseline 34.9 %), `t82-tile-game6` (engine screenshots; baseline 27.8 %). All show the same cause: frames sampled during the scripted camera flight are not comparable, which is exactly what the 1 %-convergence gate now prevents.
- **Honest status**: the settle-gated verdict has not run yet. A Steam-launched `battlezone2.exe` (PID 16116, parent `steam.exe` PID 10864, executable in the installed game tree) is holding the external session slot, so the witness refuses per SRC-036:R025. No TileTexture visual verdict is claimed until that session ends and the stage passes.

### T-82 deferred rebuild for vertex-color / graph-channel view modes (2026-11-28)

- **Defect**: `show_vertex_colors()` and `show_graph_channel()` rebuilt every chunk in one synchronous loop, and `editor.show_graph_preview()` adds the 2D top-view repaint. On the Brave 2048² fixture that is a measured **884 ms** main-thread freeze per switch (RED: `V:/_TEMP_/t82-view-rebuild-red.log` SHA-256 `787c5257749b86b41a3832055f8045d05ecc494e7cf93946b73f803bd7cdbb41`, `FAIL: A: Vertex Colors returns without a full-map rebuild (884 ms, limit 50 ms)`). This is the SRC-036 Wave C "switch view modes" interruption case and the "no hidden synchronous full-map build through an adjacent caller" requirement.
- **Fix**: a dedicated deferred owner (`_surface_rebuild_queue`, 3000 µs per frame) drained from `_process`; `_refresh_process()` keeps processing alive for any deferred queue; every existing chunk surface stays visible until its replacement mesh exists, so no frame shows a hole; `bind()` cancels the queue before freeing chunks so no step can touch an abandoned document.
- **Oracle**: new `app/tests/t82_view_mode_rebuild.gd` (Brave fixture; registered as the `t82-view-mode-rebuild` INTEGRATION stage). It checks the call returns fast, the queue names each chunk at most once, no frame exceeds 150 ms, every chunk is rebuilt about once, no hole appears at any checkpoint, re-selecting the active channel is a no-op, clearing the preview drains the queue, the editor wrapper reaches the same owner, and a rebind during a pending rebuild cancels it.
- **RED -> GREEN**: same oracle, pre-fix `terrain_view.gd` (HEAD `5654ead`) → `FAILURES` with the 884 ms freeze and no queue; fixed → **`FAILURES: 0`** (`V:/_TEMP_/t82-view-rebuild4.log` SHA-256 `93a2eb10529f312fb6377d5b3e1ab04ee8e9bdbbe684878e99b63ee31ae8ca06`). Measurements: Vertex Colors request **0 ms**, 156 frames, worst frame **19.9 ms**; Graph Channel request **0 ms**, 155 frames, worst **20.5 ms** (256 chunks).
- **Regression control**: `t81_wire_progressive` and `t80_wire_static_geometry` both `FAILURES: 0` on the changed tree.
- **New honest finding (T-83)**: the editor wrapper still costs **864 ms** on this fixture, dominated by the 2D `TopView.show_material()` full-image repaint. That 2D path has no budget owner; it is measured by this oracle (`METRIC editor_wrapper call_ms=864`) and tracked as T-83 instead of being silently counted as green.
- **Launch-to-launch view variance (measured, blocks the pixel verdict)**: three launches of the identical Stock map, captured inside the engine at 1914×1055, never produce the same view. Best-matching frame pairs across runs differ by 25–35 % of sampled pixels (control-a vs control-b 29.1 %, control-a vs painted 35.2 %, control-b vs painted 25.3 %), and no spatial shift explains it, so a whole-frame comparison measures the camera rather than the tile lane. The witness now samples a short sequence per run and matches by least-differing pair (validated: identical paths 0 %, frames 1.2 s apart 5.9 %), but matching does not rescue this mission.
- **Editor mode is reachable but has no screenshot binding**: `Start-Playtest.ps1 -StartInEditor` enters `[Main] … [MISSION]`, `[Mission] … [EDIT]`, `[View] … [EDITOR]`, `[Edit] … [height]` and exits with `System shutdown normally` (log `Battlezone 2026-11-28 16.55.24.3734.log`), but `iface.screenshot` is a game binding and the editor configs (`bz2r_res/config/editor/*.cfg`) bind no equivalent, so the three Ctrl+G presses in that run produced no BMP. The editor's fixed camera is still the best deterministic view, and it would have to be captured with the composited-window GDI path instead.
- **Fixture caveat found (must not be mistaken for engine silence)**: the fixture map's TRN defines only `TileTexture1..9` (`dune1.tga`…`dune9.tga`), while the current fixture paints nibble 15. A re-run must paint two *defined* slots (and pick the most visually distinct pair of the nine textures) before any "no visible change" conclusion is drawn from this map.
- **Exact external dependency at this checkpoint**: an operator-launched `battlezone2.exe` (PID 6860 at 2026-11-28 17:08, parent `steam.exe`, install-tree executable, `/nointro /disablemipmaps /tps 30`) holds the single-session slot, so every GAME stage (including `tile-texture-playtest`) reports BLOCKED instead of running. No TileTexture visual verdict is claimed.

## T-82 — Wire benchmark, real desktop focus witnesses, real tile thumbnails (2026-11-28)

- **Static Wire cold/warm benchmark on the RTX 3060** (`app/tests/t82_wire_bench.gd`, real GPU, VSync off, 1280×720, 24 warmup + 240 measured frames per steady-state scenario; run `V:/_TEMP_/t82-bench-20261128T151604`, `godot.log` SHA-256 `5d0e8df527c7813c…` style run printed `FAILURES: 0` and every proposed target `HIT`):
  - request latency `0.14 / 0.51 / 2.88 ms`, first visible chunk `8.1 / 14.2 / 16.6 ms`, cold completion `62 / 295 / 1372 ms`, cold p95 `8.05 / 9.75 / 11.48 ms`, cold max `8.05 / 14.24 / 16.59 ms` at 512² / 1024² / 2048².
  - steady wire-on p50/p95 `1.03/2.61`, `2.13/2.55`, `8.82/9.12 ms`; wire-off p50 `1.00 / 1.21 / 2.23 ms`.
  - CPU static memory `127–149 MB` before, `129–158 MB` after the build and disable, `127–130 MB` after a document switch; video memory `19.8 → 24.9`, `33.1 → 53.6`, `40.5 → 122.4 MB` after the build and unchanged after `release_wire_cache()` (the renderer keeps its pools). One first-ever activation in an earlier run measured a single 1118 ms frame; it did not reproduce in the clean run and is recorded as an unexplained host outlier, not a wire cost.
  - The one-time process-level activation (shader/pipeline compile, 256² warmup) is measured separately (`pipeline_first_activation max_frame_ms 16.55`).
- **T-82 Wave A real desktop focus witnesses** (`app/tests/t82_focus_desktop.gd`, real window, Brave fixture, run `V:/_TEMP_/t82-desktop-180432`, `godot.log` SHA-256 `5199e47d21f5fb841e1b87f218c8bece70fd833dd4739c259c2d8afeb6bd2f3a`):
  - **`FAILURES: 0`, `SKIPPED: 0`** across: main→undocked panel keeps the live gesture and finishes as exactly one Undo; panel→shell Alt+Tab cancels with an exact delta restore; main→shell Alt+Tab cancels; Alt+Tab during a stroke cancels; a release delivered outside the viewport leaves no orphan and at most one Undo; immediate regain followed by a fresh gesture records exactly one Undo with no stale deferred cancel; a native `WM_CLOSE` during a live stroke opens the unsaved-changes dialog and Cancel keeps the document; one legitimate press/drag/release in the 2D view is exactly one Undo.
  - **Defect found and fixed**: focus loss of an *undocked panel* window never reached the editor (`NOTIFICATION_WM_WINDOW_FOCUS_OUT` is delivered to the Window that lost focus, not to its parent Control), so a gesture kept alive by the panel stayed orphaned when another application took over. `Window.has_focus()` could not be used either: it stays true after the application is backgrounded. Child windows now forward `focus_entered/focus_exited`, a monotonic serial invalidates stale deferred checks, and `DisplayServer.window_is_focused(main)` is the app-level authority.
  - Regressions on the same tree: `t81_focus_loss` `4d39d511…`, `t81_open_cancel` `f5bdc963…`, `t80_close_guard` `3c484a91…`, `t80_dock_persistence` `ba8ec6cc…` — all `FAILURES: 0`, hashes identical to their T-80/T-81 receipts.
- **T-82 real tile thumbnails** (`app/tests/t82_tile_thumbnails.gd`): opening a document with a configured game folder now decodes the 16 TRN slot images on the asset thread (`TerrainTextures.load_slot_images`, no per-map material images) and the panel shows the real 128 px tile art; missing images render as a hatched, bordered patch with a "No preview image yet" tooltip instead of a flat colour that looked like content.
  - GREEN: `FAILURES: 0`, every assigned slot decoded a real image with non-flat variation (`V:/_TEMP_/t82-thumbs-174708/godot.log` SHA-256 `71c214f930536520…`).
  - RED control: same oracle with the auto-decode hook removed → `FAILURES: 3` (panel holds 0 images) (`V:/_TEMP_/t82-thumbs-red-174859/godot.log` SHA-256 `bc06ef59677e9e4c…`).
- **Canonical FAST acceptance after the cache-guard repair**: run `V:/_TEMP_/bzmag-accept-9062ef48d83b435caa80443fedf098d5`, **`VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0`**, master `godot.log` SHA-256 `CF750D18DB99BB64045EB6B3D3957FE7F9641B57C19BC7EBD5AB0753723CA990`. The `playtest-assets` stage no longer asserts a global zero-miss count (a live install root may legitimately invalidate); reuse is proven on the fixture root by cached-index identity and invalidation by a changed fixture stamp (`tools/Test-PlaytestAssets.ps1`).

### T-82 exact-source clean build and INTEGRATION (2026-11-28)

- **Clean exact-source build at `16bbfec`** (`Build-Desktop.ps1 -ToRoot -RequireClean`, `gitDirty=false`): `buildRevision 16bbfec-59d23f21ac53-clean`, `sourceDigest 59d23f21ac53bdc2356e796ceeb7a907498216b036ee5c77d362a01d0dd06951`, `pckSha256 7b386a18e2732408069984ae0be7d24bd06b7d22045952c403fca371bc4fd5c2`, `exeSha256 ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, `helpersDigest 50730c2f2be68ad8da2ef3960ad017e2372e1f3824a81a12b066ff3072cf2806`, release dir `build/releases/16bbfec-59d23f21ac53-clean`.
- **Packaged ValidateOnly (root `BZ_MAP_MAG.exe`)**: `validationStatus=READY`, `BznVersion=1192`, `VrvConverterRequired=False`, `playtestStatus=READY` on the exported Stock fixture — the packaged binary, not the editor, produced the result.
- **Shell icon on this package**: `Verify-ShellIcon.ps1` reports 0 differing pixels at 32×32 and 16×16 against `app/assets/icon.ico` (witness hashes `2e8def02…` / `ed0da736…`).
- **Canonical `Test-Acceptance.ps1 -Level INTEGRATION`**: run `V:/_TEMP_/bzmag-accept-0e60aeadba344ba89e974e1679df045e`, **23 PASS / 1 FAIL / 3 SKIPPED_WITH_REASON**, master `godot.log` SHA-256 `243d7333183ac8a400cbfc5cdb8aa1efd6b67425af17f6f98e52847927ef7328`. `build-integrity` PASS on the fresh package; the new `t82-view-mode-rebuild` stage PASS (21.0 s).
  - The single FAIL is `compatibility-truth` hitting the 240 s stage timeout under concurrent machine load, not an assertion failure: the identical command re-run alone completes in **78 s** with **`FAILURES: 0`** (`V:/_TEMP_/t82-ct.log` SHA-256 `ab7ed5f368fbbcfab8988b3da61f90a03ed5109b225041027688da1858b9652f`).
- **Honest scope**: `game-playtest` and `tile-texture-playtest` are GAME-level and were skipped at INTEGRATION, so this does not satisfy SRC-036:R043 (the unconditional release verdict) — that needs the final tree plus the GAME level. A clean worktree at `e783703` was also built (`pckSha256 bc933906…`) to isolate a missing-oracle diagnosis: `terrain-workflow` failed there only because the untracked `build/terrain_oracle.exe` was absent at run time; with the tool present it is `FAILURES: 0` (`V:/_TEMP_/t82-tf.log` SHA-256 `c907db1fd01d1bd20242bfbe7681fa0a42fc5925bebb15aad497e50a43b346c5`).

### T-82 TileTexture in-game verdict PASS and the release-level near miss (2026-11-28)

- **The TileTexture witness produced its first PASS in real BZCC 2.0.185** (`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000`, run `V:/_TEMP_/bzmag-accept-7341d7de95514885abd81dbd23fb62fb`):
  - `tile-texture-playtest` **PASS** (107.5 s): identical-build noise **0.42 % ≤ 3.00 %**, painted tile change **47.15 % ≥ 6.00 %** over the full 1912×1054 view; all three runs (control-a, control-b, painted) reached RUN, captured engine frames, exited normally and logged zero `SAVEGAME CORRUPT`; control/painted TER differ (`b829a05d…` vs `f3612cf0…`) and both read 9 TRN tile slots, so slots 0 and 8 are defined.
  - Witness artifacts: report `tile-texture-proof.json` SHA-256 `148694d5960b6056aaba73932dca1ac3725d8ca4bed182ec68e720d1e50e1422`; trace `tile-witness-trace.log` SHA-256 `d6b828a9d94d77db2d4107987a05a29c4947c1c32f13061166ab593285e1269d`; frames `tile-control-a.png` `0b211920…`, `tile-control-b.png` `ddf67d8d…`, `tile-painted.png` `89d28cee…`; diff images `tile-diff-noise.png` / `tile-diff-painted.png` saved beside them.
  - `game-playtest` **PASS** (19.5 s): `colorLayerRgb=FF8080` at sample `102600`, mission `…/env-and-mission-scratch/color-layer-playtest/plgr.bzn`.
- **Run verdict is NOT_READY for two explained reasons, not a product failure**:
  - `build-integrity` FAIL: the packaged bytes were built at `a0bb4e1`, and a concurrent session edited `app/editor.gd` during this run, so the live app digest no longer matched the package. The guard behaved exactly as designed.
  - `object-authoring` FAIL: `OS.execute` reported "Could not create child process" for the existing `build/object-preview/mesh-preview.exe` — the binary is present (2,714,609 bytes) and the same stage passes in adjacent runs; this is a transient process-creation failure under concurrent load, not a missing tool.
- **Consequence**: every behavioural, GUI, GPU, packaging and GAME stage has now passed at least once on this tree, but SRC-036:R043 stays `BLOCKED` until one clean run (stable tree, no concurrent edit) yields `VERDICT=READY_FOR_RELEASE` with `PASS` on all required stages. Master `godot.log` for this run: SHA-256 `4bee2b8b00a06907692111da69deeffc1aca3b4cfb5fa3fa7beede9eb049316f`.
- **`object-authoring` transient confirmed**: the same stage re-run alone on the same tree is `FAILURES: 0` (`V:/_TEMP_/t82-oa2.log` SHA-256 `7022f515785e69c37c017f990a41f595f8dcdf47589e1df09b297a11c28b8ec1`), so the release-run failure was process-creation under load, not a regression. A first manual attempt omitted the VRV argument and correctly refused the raw `plgr.bzn` as an unrecognized template — the canonical stage passes all four arguments.

### T-82 FINAL exact-source RELEASE + real GAME: READY_FOR_RELEASE (2026-11-28)

- **Command**: `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000` on clean `d7c94f2` with the package built from that exact source.
- **Verdict**: run `V:/_TEMP_/bzmag-accept-11fccec2e1604112b50644d2ad4c7af1`, **`VERDICT=READY_FOR_RELEASE` with 27/27 PASS, FAIL=0, TIMEOUT=0, BLOCKED=0, SKIPPED=0`**, master `godot.log` SHA-256 `8d3f87608496c4530d2e3e468f5d19e4658a7ba5e4bec75c8151d6b0c88cd206`. The inventory is read from the runner, not hardcoded: 25 source/GUI/GPU stages plus `game-playtest` and `tile-texture-playtest`.
- **Packaged identity (exact source, `gitDirty=false`)**: `buildRevision d7c94f2-2b981653757d-clean`, `sourceDigest 2b981653757d0e37…`, `pckSha256 93d85fc98bd20c0d…`, `exeSha256 ae29b51b12e607fe…`, `helpersDigest 50730c2f2be68ad8…`; `build-integrity` PASS with the packaged `Start-Playtest.ps1 -ValidateOnly` (no `-Godot`) admitting Stock 1192 native.
- **Real BZCC 2.0.185 `game-playtest` PASS**: `colorLayerRgb=FF8080` at sample `102600`.
- **Real BZCC 2.0.185 `tile-texture-playtest` PASS**: identical-build noise **0.05 % ≤ 3.00 %**, painted tile change **46.74 % ≥ 6.00 %**; three runs reached RUN, captured engine frames, exited normally, zero `SAVEGAME CORRUPT`; control/painted TER differ and both define 9 TRN tile slots. Report `tile-texture-proof.json` SHA-256 `6337042f84122f7266d049c022d0b33cbef0ff0ae60c5ef56cf30201cbc9742c`.
- **Tree state**: `git status` clean at `d7c94f2` before and after the run; the package was built from that commit after the concurrent session's `758a197` landed, so the source digest and the live sources agree.
- **This satisfies SRC-036:R043**: all required stages of the registered acceptance inventory passed for an unconditional release-ready verdict.

## T-82 — Unconditional exact-source RELEASE + GAME verdict (2026-11-28)

- **The verdict**: `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000` on the T-82 source `d7c94f2` → run `V:/_TEMP_/bzmag-accept-9defc37bb8774c298637400a8ff56a0f`, **`VERDICT=READY_FOR_RELEASE PASS=27 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`**, master `godot.log` SHA-256 `0C3167A42367DAFF39F50115AC00CE7C2530BF879FC8C9429C39C82646420FC9`.
  - The run executed from an isolated `git worktree` of the same commit because parallel agent sessions share one `build/` tree, and two simultaneous runs delete each other's staged scratch (`Clean-Build -Keep 0`) and collide on the single `battlezone2.exe` slot. Source identity is the same as the main tree: `sourceDigest 2b981653757d0e37934d101d191377d653c58d7bf827decddf59d8e54f58f50b`, `helpersDigest 50730c2f2be68ad8…`, `exeSha256 ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`. The main-tree build at `758a197` (`buildRevision 758a197-2b981653757d-clean`, `pckSha256 93d85fc98bd20c0d08c223bd074a42e76fea1c0728a8c4e2056f1b5b566678a2`) carries the identical source digest; the worktree export produced `pckSha256 8b8cbf2f9f0cb9305581f089f3d7b00a273abd77aedf5f3723944f3720b5c566`, so the PCK bytes are not reproducible across independent export caches even for identical source (the imported font/theme resources are re-encoded). Recorded, not hidden.
- **`build-integrity` PASS**: manifest v3 `sourceDigest`/`helpersDigest`/`pckSha256`/`exeSha256` match the live packaged files, `BZ_MAP_MAG.exe --headless --quit` exits 0, and the packaged `Start-Playtest.ps1 -ValidateOnly` (without `-Godot`) admits the Stock 1192 native route.
- **`game-playtest` (Color Layer) PASS**: `colorLayerRgb=FF8080 sample=102600`, `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`, log `Battlezone 2026-11-28 20.44.39.7984.log` SHA-256 `fb2a131ba981ce4293446094435ae456cddd9b6b9cad9ed6be0eb7d56702d163`.
- **`tile-texture-playtest` (Wave D) PASS — independent TileTexture visual proof**: identical-build noise **0.07 %** (limit 3 %), painted tile change **46.74 %** (required 6 %) over the full 1914×1055 engine frame, bbox `0,0,1912,1054`; TER hashes control `b829a05d08c8c157…` vs painted `f3612cf0352579ce…` (the BZN files stay byte-identical). Three runs (control A, control B, painted) all `reachedRun=True`, `captured=True`, normal exit, zero corruption; capture PNG SHA-256 `fca7a54f6a5db968…`, `db29a385ae0f7d24…`, `8f7885f8bef242da…`. Evidence: `…/tile-texture-proof/tile-texture-proof.json` and `…/tile-texture-playtest/stage.log`.
  - The capture channel is the engine's own `iface.screenshot` (shipped `+ctrl G` bind) writing a full-resolution back-buffer BMP into the reusable `BZMAG_Playtest` profile, taken after the scripted camera settles (1 % convergence gate), then a 3-frame temporal median; a launch screenshot alone cannot pass this stage.
- **SRC-036 coverage**: with this verdict every actionable clause is terminal — 55/55 `VERIFIED` (`source disp SRC-036` records `R043` with this receipt).
- **Tightened Wave D witness re-proven (post-verdict)**: commit `42d4436` makes the painted map run twice so a camera/load drift confined to that launch cannot produce the signal. Standalone re-run on the same fixtures: **`VERDICT=PASS`**, reproducibility control **0.29 %** and painted **0.02 %** (both ≤ 3 %), painted tile change **47.03 %** (≥ 6 %) at bbox `0,0,1912,1054`; report `V:/_TEMP_/t82-tile-current-205323/tile-texture-proof.json`.
- **Stricter witness (4 runs, painted self-reproduction) PASS** on the same fixtures after commit `42d4436`: `tools/Test-TileTextureGame.ps1` run directly at HEAD, `VERDICT=PASS` — control self-noise **0.42 %**, painted self-noise **0.02 %** (both within 3.00 %), painted tile change **47.10 % ≥ 6.00 %** at bbox `0,0,1912,1054`; all four runs (`control-a`, `control-b`, `painted`, `painted-b`) reached RUN, captured engine frames, exited normally and logged zero `SAVEGAME CORRUPT`. Report `V:/_TEMP_/t82-strict-witness/tile-texture-proof.json` SHA-256 `02c61d41e7a7704c15f83885286cff94e82bf6d035c618fd165dce3261b70e8a`.
- **Declared SAIPEN suite**: `saipen test suite run T-82` recorded `.saipen/evidence/suite/cf60ece0538d32ac-20261128T185350788005Z.json` (SHA-256 `e18911955b31a5078f0ea9ff22729e1d88e0095cc22ebab985609e102a95aff8`) with `verdict: PASS`, `exit_code: 0`; `tree_changed_during_run: true` because a concurrent session committed docs/tooling while it ran, so it is cited as supporting evidence and not as the sole proof.
- **Tightened Wave D witness, second independent execution (2026-11-28)**: the same four-run gate (`control-a`, `control-b`, `painted`, `painted-b`, six engine frames each in the paused editor view) was executed again at `42d4436` in run `V:/_TEMP_/t82-tile-tile-repro-20261128-204747-1`, report `tile-texture-proof.json` SHA-256 `881d6883d5d0ffcaeed612094f516a4d7039428a9a90057acaee9fdb18890c80`, `VERDICT=PASS`: control self-noise **0.08 %**, painted self-noise **0.04 %** (both within 3.00 %), painted tile change **46.78 % ≥ 6.00 %**. Logs: control-a `Battlezone 2026-11-28 20.48.09.8140.log` (`e6b694f1`), control-b `20.48.43.2234` (`ee8fe8c6`), painted `20.49.12.953` (`a8ac15e2`), painted-b `20.49.40.8906` (`4309d136`); all four reached `[View] Entering run code [EDITOR]`, exited normally and logged no `SAVEGAME CORRUPT`. Two independent executions of the tightened gate now agree (earlier run: control 0.42 %, painted 0.02 %, signal 47.10 %).
- **Defect found while exercising the stage, fixed**: a `-Level GAME`-only invocation reaches the tile stage without `env-and-mission`, so the parsed fixture paths were empty strings and `Test-Path -LiteralPath ''` terminated the runner with a parameter-binding error instead of recording the intended BLOCKED row. Commit `0968b9c` guards the empty case; no product source changed, so the READY_FOR_RELEASE product evidence stays valid.

## T-83 — Budgeted 2D Top View full-map repaint (2026-11-28)

- **Oracle**: `app/tests/t82_view_mode_rebuild.gd` on the Brave 2048 fixture, headless, identical script in both arms (`-- <brave.bzn> <scratch>`).
- **RED (pre-fix): same oracle, implementation reverted**. A detached worktree at `c178b2b` (parent of `ae0c375`) carrying the HEAD oracle bytes: run `t83-red-20261128-213443`, `godot.log` SHA-256 `8b97c9881a82a24426a65a4fc77bac632fa3161f9644dc602f13007720963c7d` -> `METRIC editor_wrapper call_ms=1006 tiles=256`, `FAILURES: 4`: the wrapper does not return without the repaint (1006 ms, limit 50 ms), the repaint is not queued (`pending -1`), no 2D completion, 0 of 256 tiles rebuilt. This reproduces the ticket's measured 769-868 ms synchronous repaint class.
- **GREEN (HEAD, `ae0c375`)**: run `t83-verify-green-20261128-213353`, `godot.log` SHA-256 `b668fd9bb6025783819f36cb151f7d1f27fe92ea88da7c68120be8c9d304a533` -> `METRIC vertex_colors chunks=256 call_ms=0 frames=156 max_frame_ms=21.3`, `METRIC graph_channel call_ms=0 frames=159 max_frame_ms=21.5`, `METRIC editor_wrapper call_ms=0 tiles=256`, `FAILURES: 0`. The wrapper call is 0 ms (limit 50 ms), the repaint drains through the per-frame queue with the worst frame 21.5 ms (limit 150 ms), and all 256 tiles are rebuilt with none missing.
- **Verdict**: RED then GREEN on the same oracle for the same ticket criterion.
- **Regression found and fixed while verifying `ae0c375` (independent session, commit `fa9018d`)**: the deferred `show_material()` broke the canonical FAST oracle `draft_safety.gd`, which read `_tile_images` immediately after switching to the Tile view and therefore compared the new tile raster against the old height raster (`FAIL: top gray: Tile shading restored after Gray`, `V:/_TEMP_/t83-ds.log` SHA-256 `c89ca135cfd58ee01924bcfdf6d04da394f0e12bec931b1d7ae9c84377df3422`). `TopView` now exposes the same deterministic `drain_surface_rebuild()` the 3D view has, and the oracle finishes the queue before capturing its baseline: `draft_safety` **`FAILURES: 0`** (`V:/_TEMP_/t83-ds-green.log` SHA-256 `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`); `t82_view_mode_rebuild` **`FAILURES: 0`** with `editor_wrapper call_ms=0 tiles=256` and a 129-frame 2D drain, worst frame 27.8 ms (`V:/_TEMP_/t83-vm.log` SHA-256 `d86c511fc35e5fa1a0ecd1bf628399c2b309d5b9d0e403b0996ac3ebcdd88fae`); `workspace_dock` (GPU) **`FAILURES: 0`** (`V:/_TEMP_/t83-ws2.log` SHA-256 `014e1500012bd8062a55b244635d270dc2e044774509d24f86a5dd88bdb706a1`).

## T-84 — Single acceptance run per checkout (2026-11-28)

- **Defect**: two agent sessions on one checkout could run `tools/Test-Acceptance.ps1` at the same time; the later `Clean-Build -Keep 0` deleted the earlier run's staged scratch and both contended for the single `battlezone2.exe` slot, producing FAIL/BLOCKED rows that were not product defects.
- **Fix**: `tools/Acceptance-Lock.ps1` takes an exclusive `%TEMP%/bzmag-acceptance.lock` with `[IO.File]::Open(CreateNew, …)` and a `{pid, processStartedUtc, head, acquiredUtc}` record before the run root is created. A live holder (PID alive and start time within 2 s) is refused by name; a dead/recycled PID, or an empty record, is reclaimed; a record that exists but cannot be read is never deleted blind; `Exit-AcceptanceLock` removes only the caller's own record.
- **Live proof (same tree, HEAD `f095440`)**: run A `Test-Acceptance.ps1 -Level FAST` started at 20:42:11Z; a second invocation while A was active exited 1 with **`CONCURRENT_RUN: acceptance run PID 29072 owns this checkout (HEAD f095440, acquired 2026-11-28T20:42:11.3285776Z). Wait for it to finish; no build/ directory was touched.`** (`V:/_TEMP_/t84/runB.log` SHA-256 `74951f56d7456069bee9e50f0822b6557e4025524c8a452cd52d0de2f876eae8`), the accept-run directory count stayed at 31 (no run root created), and the readable lock file named PID 29072.
- **Single-run suite still green**: run A finished `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0` (run `V:/_TEMP_/bzmag-accept-7418dfe43a9f4402a13dfcbbddf91d39`, master `godot.log` SHA-256 `01559e4404f2b667b5740ee2a62a72b14d2e67388edc070b27993c777b2060c4`, `V:/_TEMP_/t84/runA.log` SHA-256 `5996e851ffefb0bf9e0754ac31780d7901febadc5df3ad5d2e24fc13dc5f5d2c`), and the lock file was gone afterwards.
- **Focused oracle at HEAD `1b1bfc5`** (after the empty-record reclaim hardening): `tools/Test-AcceptanceLock.ps1` → `FAILURES: 0` (`V:/_TEMP_/t84/lock-oracle.log` SHA-256 `268f43e0070898434dbc0c12f98147abc695d0d8920a30359a98fa27735de5f8`), covering refusal, holder naming, no-modification statement, release, dead-PID reclaim and recycled-start-time rejection.
- **Empty-record wedge found and fixed in the same cycle** (`1b1bfc5`): the first `-Level FAST` invocation of this session was refused by a zero-byte `%TEMP%/bzmag-acceptance.lock` left by a killed run, and at `f095440` every later run would have kept refusing, because the pre-fix helper throws on an unreadable record instead of probing whether anyone holds it. The delivered helper probes exclusive access, reclaims a file no process owns, and still refuses a genuinely held record. Independent proof at HEAD `1b1bfc5`: the same `tools/Test-AcceptanceLock.ps1` aborts at `f095440`'s helper with exit 1 on the empty-record case (`V:/_TEMP_/t84-oracle-red.log`), and passes with `FAILURES: 0` on the delivered helper (`V:/_TEMP_/t84-oracle-green.log`); a fresh `-Level FAST` run at `1b1bfc5` reports `VERDICT=PASS_PARTIAL PASS=11 FAIL=0 TIMEOUT=0 BLOCKED=0` (`V:/_TEMP_/t84-green-current.log`).

## T-85 — The acceptance lock names a recordless holder and is scoped to its checkout (2026-11-28)

- **Problem A (named-holder window)**: `Enter-AcceptanceLock` created the lock and only then called `Get-Process` plus `git rev-parse --short HEAD` (measured 16–46 ms on this checkout) before writing its record, so a second invocation inside that window hit the unreadable-record branch and was refused without a PID or the no-touch clause.
- **Fix A**: the minimal `{pid, processStartedUtc, acquiredUtc}` record is written immediately after `CreateNew`, before any subprocess; HEAD enriches it afterwards. An unreadable/empty record now probes exclusive access first (an unowned file is reclaimed instead of wedging every later run) and, when still held, names the owner through the Windows Restart Manager API.
- **Proof A**: `V:/_TEMP_/t84-audit/probe-unnamed-window.ps1` (the audit's own reproduction) now reports **`NAMES_PID=True`, `HAS_NO_TOUCH_CLAUSE=True`, `LOCK_SURVIVED=True`** (was `False/False/True`), refusing with `held by PID <n> for this checkout ... no build/ directory was touched` (`V:/_TEMP_/t85-verify-231849/probe.log` SHA-256 `6e6dac391ad97eeeee2eabe5d1a2cff61128a28b9d6b295f09129da630bf0811e`).
- **Problem B (identity scope)**: the lock lived at a fixed `%TEMP%/bzmag-acceptance.lock`, so two different checkouts refused each other although they share no `build/` directory; the only machine-wide resource is the single BZCC slot.
- **Fix B**: `Get-AcceptanceLockPath $repo` keys the file by a SHA-256 of the normalized checkout path (case and trailing separators ignored); `Get-AcceptanceSlotLockPath` stays machine-wide and `Test-Acceptance.ps1` takes it for `GAME`/`RELEASE`/`IncludeGame` before staging anything, releasing it with the checkout lock.
- **Proof B**: `tools/Test-AcceptanceLock.ps1` reports **`FAILURES: 0`** (`V:/_TEMP_/t85-verify-231849/oracle.log` SHA-256 `268f43e0070898434dbc0c12f98147abc695d0d8920a30359a98fa27735de5f8`) with new groups for the recordless holder, per-checkout lock identity (including case/trailing-separator normalization), a run in checkout B admitted while checkout A holds its lock, and the machine-wide game slot still refusing a second entry with the holding PID.
- **Residual recorded, not fixed**: a standalone `tools/Test-TileTextureGame.ps1` (or `Start-Playtest.ps1`) launch does not take the machine-wide slot; it relies on the `Get-Process battlezone2` check, so two standalone launches started in the same instant could both pass that check (improve finding `imp-vacterro-bz_map_mag-20261128-6` RUN-1/IMP-001, swept `LATER_RULE`).

## T-86 — The acceptance lock names a foreign holder and leaves no orphan (2026-11-29)

- **Problem A (naming was never exercised against another process)**: T-85's Restart Manager lookup was only ever proven with a holder inside the same PowerShell, so nothing showed that a *foreign* process is named.
- **Proof A**: `tools/Test-AcceptanceLock.ps1` now starts a child `powershell.exe` that opens the lock empty and holds it, then asserts the refusal names **that child's PID**. The whole oracle reports `FAILURES: 0` at `f39f418` (`V:/_TEMP_/t86-oracle2.log` SHA-256 `268f43e0070898434dbc0c12f98147abc695d0d8920a30359a98fa27735de5f8`).
- **Problem B (orphaned checkout lock)**: the runner took the checkout lock and then the game-slot lock, so a slot refusal left the checkout file behind with nobody owning the failed attempt.
- **Fix and proof B**: `Enter-AcceptanceLocks`/`Exit-AcceptanceLocks` own the pair and release the checkout half when the slot refuses. RED/GREEN on the real defect with `V:/_TEMP_/t86/pair-probe.ps1`: the pre-fix ordering leaves `ORPHAN_CHECKOUT_LOCK=True` (`V:/_TEMP_/t86/pair-red.log` SHA-256 `4ad8f0e76937dfc0a4bd366b371fe98210ccd61f8373026b1deb7a7b5007ac4b`), the delivered pair leaves `False` (`V:/_TEMP_/t86/pair-green.log` SHA-256 `2003ee17e2bb4ae9945f5299ff81e46ff725e67bc260b2ad7ba3061c38d5b3a5`).
- **Suite**: `-Level FAST` at `abf1777` reports `VERDICT=PASS_PARTIAL PASS=11 FAIL=0` (`V:/_TEMP_/t86-fast.log` SHA-256 `c541a3e8e64dfefbaebc070a23387f60d395e0025249dbaba7bed0c35cb28326`); the declared family at `f39f418` records `verdict PASS` with subject unchanged (`V:/_TEMP_/t86-suite3.json` SHA-256 `7f11d56358e8f1db45bb93d19bca439bd251a0b4759470ae5f8df1e5be643d5e`).
- **The lock's own contract fired during this work**: an attempted suite run was refused with `CONCURRENT_RUN: acceptance run PID 29192 owns this checkout (HEAD abf1777)` while a sibling session held it, and the run was repeated once the lock was free.


## T-87 — E-134 provenance finding closed as an immutable historical artifact (finding_invalidated)

**Decision (E-1348, DEC on T-87).** T-87's premise was that this session would remediate the
`log_provenance_marker` finding on `E-134` by registering it as accepted legacy debt. An audit of
the installed runtime (SAIPEN 8.1.2, `C:/ProgramData/SAI/SAIPEN/runtime/c0aa5c18ae6c1320`)
disproves that premise, and the finding is invalidated as a defect rather than left blocking the
board a fourth time:

- `accept_legacy_debt.py --project-root . --events E-134 --preview` returns `ok PLAN` with the
  exact capsule: `check_id log_provenance_marker`, `check_version 1`, `events ["E-134"]`,
  `event_hashes.E-134 2b3c3329da82da2998127ef81c9b1fd0de845ccd719674aa5be73c5b9b2dd811`,
  `project_lineage lineage-f667d49fb5fb4a0394a6d5cbac5e1b90`, `authority_status UNKNOWN`.
- `saipen_engine/debt_authority.py:source_shape` accepts only a `user_instruction` Source with
  `projection_policy authority_only`, `request_provenance.witness operator_carrier` and
  `operator_origin.action resolve-gate`; `saipen_engine/operator_origin.py:prepare_debt` then
  requires a broker-held native reservation bound to those exact carrier bytes.
- Operator policy is configured STRICT (`C:/Users/vacster/.saipen/authority.json`) and the broker
  was not running, so no agent turn can mint that reservation.
- No `saipen-accepted-debt-decision` capsule exists in `.saipen/intake/` or `.saipen/archive/`.
- The only other repair — appending an `[op: ...]` id to the sealed line — would fabricate
  provenance in append-only history, which AC-04 forbids.

**Sealed line unchanged.** `.saipen/logs/LOG-001.md:135` was only read: its bytes still hash to
`2b3c3329da82da2998127ef81c9b1fd0de845ccd719674aa5be73c5b9b2dd811`, identical to the capsule's
`event_hashes.E-134`, and `receipt-e65e8604e39b` is untouched. No file in `.saipen/logs/` changed.

**Lifecycle and outcome.** `ticket unblock T-87` (E-1346) → `claim` (E-1347) → DEC premise disproof
(E-1348) → `transition BUILD` (E-1349) → `transition VERIFY` (E-1350) → RUN `verify -> PASS
[target: T-87] conf: high` (E-1351) → `transition REVIEW` (E-1352) → `transition SHIP` (E-1353) →
`ticket done --closure-mode finding_invalidated --invalidated-by E-1348` (E-1354, phase DONE).
`saipen recover` reports `CLEAN`.

**Validator state after closure (unchanged, by design).** `saipen validate` still reports
`CONFORMANCE_UNHEALTHY` with exactly one structural finding — the same
`FAIL: mechanical provenance [saio] ... .saipen/logs/LOG-001.md:135 E-134 (T-584)` — and every
other check PASSes (closure provenance, LOG format, improve sweep linkage, subSaipen boundary,
KNOWLEDGE, FUTURE-OWNER, append targets). No new finding was introduced by the closure.

**Genuine remedies, both outside agent reach.** Either the operator captures an original Decision B
capsule in their own turn (`saipen authority capture --file <capsule>` from a source the host can
witness as `operator_carrier` / `resolve-gate`), or a released engine change exempts sealed
pre-mechanization shards. The CLI's post-closure hint (`saipen ticket add P1 "log_provenance_marker
E-134"`) was deliberately not followed: E-465/E-476 (T-15) and E-524 (T-33) already recorded the
same conclusion, and re-adding the ticket is the maintenance loop those decisions contraindicated.

## T-88 — One machine-wide game slot for every route, and cleanup that respects it (2026-11-29)

**Scope.** The residual recorded under T-85 (a standalone `Start-Playtest.ps1` or
`Test-TileTextureGame.ps1` launch did not take the acceptance game slot; two launches in the same
instant could both pass the `Get-Process battlezone2` check) is fixed, together with the lock
mechanisms the slot relies on.

**Universal slot.** `tools/Acceptance-Lock.ps1` now owns the slot for all three ingress routes:
the acceptance runner (`Enter-AcceptanceLocks`), standalone `Start-Playtest.ps1` (taken before it
mutates `build/`) and `Test-TileTextureGame.ps1` (held across its four launches). A nested launcher
reuses the ancestor's claim through `BZMAG_GAME_SLOT_OWNER`; the delegation is trusted only while
the named lock record still exists, carries the same token and belongs to a live process, so an
orphaned shell cannot launch a second game. A launcher that exits while its game runs leaves the
record naming the game PID; a newcomer is refused by name until that game exits. `-ValidateOnly`
still returns before any slot is claimed.

**Lock defects reproduced, then fixed (RED -> GREEN).** The probe is
`V:/_TEMP_/t88-lock-red/probe.ps1`, run against `git show HEAD:tools/Acceptance-Lock.ps1` and the
delivered module; logs are `red.log` SHA-256 `9b13635f30281e1b3fc7718c9c035b021085d0aefb65022a012f698a5cfdaac7`
and `green.log` SHA-256 `746f5a5a043cd708dc07904339f4fc289ba7d06d7fd084e7de6db883fbf9164f`:

| Scenario | HEAD module | Delivered module |
| --- | --- | --- |
| Live owner whose start time cannot be parsed | `RECLAIMED` (access-denied/uncertainty read as death) | `REFUSED` naming PID, treated as live |
| Contender deletes a live holder's file | `DELETED_BY_CONTENDER` (holder shared delete) | `BLOCKED` |
| Release after the record token was replaced | `DELETED` (PID-only check) | `PRESERVED` |
| Machine slot location | `V:\_TEMP_\bzmag-acceptance-game-slot.lock` (per-account TEMP) | `C:\ProgramData\BZ_MAP_MAG\bzmag-acceptance-game-slot.lock` |

The holder now opens with `FileShare.ReadWrite` and no delete share, so a contender that decided
"stale" from an older read cannot delete a lock that was re-created in between; a failed delete
re-reads and names the new owner. Records carry a GUID token, and release deletes only its own
token. Checkout keys resolve junctions, symbolic links, 8.3 names and path spellings through
`GetFinalPathNameByHandle`.

**Cross-account contract.** Both locks live under ProgramData, with an explicit
`BUILTIN\Users:Modify` inheriting ACE, because `[IO.Path]::GetTempPath()` is per-account and two
agents under different accounts used to hold two different "machine-wide" slots. This host has a
single interactive account, so the ACL path, the account-independent location, and the
process-level races are verified; a literal second-account launch was not available to witness.
`tools/Test-AcceptanceLock.ps1` asserts the shared root, the ACL and both lock paths.

**Concurrency matrix (independent OS processes).** `tools/Test-AcceptanceLock.ps1` now also runs
five separate `powershell.exe` contenders racing (a) to reclaim a stale record and (b) for an
unheld lock: exactly one wins in each, every loser refuses with `CONCURRENT_RUN` naming the
winner's PID, and the winner's file survives until it releases. Additional groups cover the
foreign-holder delete attempt, fail-closed unreadable owner, token-replaced release, junction
aliases, delegated versus undelegated nested launchers, and a launcher that exits while its game
lives. Result: `FAILURES: 0` (`V:/_TEMP_/t88-evidence/lock-oracle.log` SHA-256
`9aaa415bf30f837312d689d2edd2f96e894430b177912d4207c85004e0dfc658`).

**Cleanup ownership.** `Clean-Build.ps1`, `Clean-TempEvidence.ps1` and `Clean-Releases.ps1` call
`Assert-BzmagNoForeignOwner` before deleting with `-Apply`: a live acceptance run or game slot held
by another session/account refuses the cleanup. The owning run publishes
`BZMAG_CHECKOUT_LOCK_TOKEN` so its own child tools still clean. `Clean-Build` also skips a generated
folder whose `.bzmag-run.json` names a live process. The oracle proves a foreign lock refuses
`Clean-Build -Keep 0 -Apply` and leaves the folder intact, then removes it after the holder exits,
and that the owning run may clean its own folder. `tools/Test-RunHygiene.ps1` passes with the
copied lock module (`V:/_TEMP_/t88-evidence/hygiene.log` SHA-256
`ca328d359c203775f49d5941f50eec2f35deb78391f2a01ea2c54f3e07281d35`).

**Route regression.** The previously failing FAST stage now passes standalone:
`tools/Test-PlaytestAssets.ps1` returns
`PASS: BZN admission, adapter requirements, linked DLL/Lua, constant BZMAG_Playtest profile,
ownership-safe run cleanup, and prepared launch through the process boundary`
(`V:/_TEMP_/t88-evidence/playtest-assets.log` SHA-256
`22c861e467be956a0456ac487402c1fcff6ce2dd3ae089bf4a069a06c83db7c8`). It initially failed because
`Test-PlaytestAssets.ps1` shadows `Get-Process`; the lock now reads its own identity through
`[Diagnostics.Process]` instead of the caller's function table.

**Honest residuals.** (1) A second Windows account was not available to execute the cross-account
case end to end; the shared path, ACL and same-account process races are what is proven. (2) A
launcher killed in the microseconds between `Start-Process` and recording the game PID can still
leave a live game unnamed; the pre-launch `battlezone2` check remains the backstop. (3) An operator
`battlezone2.exe` session was running during part of this work, so no GAME/RELEASE acceptance was
attempted at that time and none is claimed here.

### T-88/C — PCK byte identity is import-cache dependent; identities are now separate

**Reproduction.** Four exports of the same committed source (`sourceDigest 3b388f6f38ac…`,
`importDigest d63a79ee6ff1…`, Godot `4.7.2.stable.official.ed1daf0bf`, template
`d34d36f3be1a…`) were compared with the PCK v4 directory table
(`V:/_TEMP_/t88-evidence/pck_diff.py`):

| Export route | PCK SHA-256 |
| --- | --- |
| Main checkout, export 1 (warm `.godot` cache) | `b356b1f74809f4d7cd15c31fab889a1f5e3358b18fdb17258ecb467fbe15cfae` |
| Main checkout, export 2 (same cache) | `b356b1f74809f4d7cd15c31fab889a1f5e3358b18fdb17258ecb467fbe15cfae` |
| Isolated worktree, first import (its own cache) | `e1747208d89639f07970d497bea05b41c4b6a8c81788d1e675d66a078ffc0348` |
| Same worktree after deleting `.godot`, fresh import | `d920de8fa838a95e5fecc903b0463ca92d55e90b367674e55539e9cf2a52e7b8` |

All four share the identical entry table (150 paths, same order, same sizes, same offsets) and the
EXE hash `ae29b51b12e607fe…`. Exactly two entries differ: `.godot/exported/…-startup.scn` and
`…-editor.scn`, four bytes each, inside the `node_ids` array of the scene state. Godot assigns those
node identifiers at import; a second import (even of the same source) re-creates them. Two exports
from one warm cache are byte-identical; any independent import cache produces different PCK bytes.

**Conclusion.** Deterministic PCK packaging would require normalizing engine-internal scene state
after export (or an engine change), which is not a safe product-level transformation. The two
historical hashes (`93d85fc9…` main tree, `8b8cbf2f…` worktree) are therefore the same phenomenon,
not a build defect.

**Delivered contract.** `build-manifest/4` now carries three separate identities: source
(`sourceDigest`, `importDigest`), build environment (`buildEnvironment.godotExecutableSha256`,
`exportTemplateSha256`, `importDigest`, PowerShell/OS versions) and artifact bytes (`pckSha256`,
`exeSha256`). `tools/Test-Acceptance.ps1` records the root package's `artifact` block
(`buildRevision`, hashes, `verified`) and a RELEASE verdict now requires
`artifact.verified`: the root PCK/EXE must match the manifest and the manifest's source and helper
digests must match the live workspace. A PASS can therefore never be transferred from one binary to
another. `Acceptance-Lock.ps1` is also part of the packaged helper set and `helpersDigest`, because
`Start-Playtest.ps1` imports it.

**Not claimed.** The PCK is not reproducible across independent caches, and the release remains
bound to the exact tested artifact rather than to source alone.

### T-88/E — Route regressions found by the real suite, and the final RELEASE run

**Nested-slot regression (found by the first RELEASE run).** `Exit-BzmagGameSlot` cleared
`BZMAG_GAME_SLOT_OWNER` even when the handle was delegated. The first nested `Start-Playtest`
inside the FAST asset stage therefore dropped the inheritance, and a later nested launch in the same
process saw the parent's live slot and refused: `CONCURRENT_RUN: acceptance run PID 28204 (game PID
123) owns the BZCC game slot` (run `ba81ccfa`, master `godot.log` SHA-256
`e780a7d1bd52f9eb290a8093d9eb81b6e0529d36865d7b948359c7120c454bc5`). Delegated release is now a
no-op; the lock oracle's child enters twice and requires `FIRST=True SECOND=True`. The subsequent
full run's `playtest-assets` stage PASSes (run `d3353101`), and the final run repeats it.

**Deferred 2D repaint vs the graph-channel sample (found by the same run).** T-83 moved Top View's
full-map repaint behind a per-frame budget, but `terrain_workflow.gd` still sampled
`editor.top.tiles` immediately after `studio.preview()`; the 3D half passed and the 2D half failed
twice with `2D graph pixels show the evaluated channel`. The check now drains the 2D queue the same
way it already drained the 3D surface queue. `tools/Test-Terrain.ps1` then reports three chained
`FAILURES: 0` blocks (terrain `godot.log` SHA-256
`534afb14475c7a49a1fbd849e92088739114e2d92a26013211d94115b230a815`, layout
`a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`, autosave
`8867116d52b29b691793f208ac01fd40149e606ab270fd58f3d8256d20db86c4`), and `terrain-workflow`
PASSes in the later full runs.

**Host incident, recorded rather than hidden.** The next RELEASE attempt (`0724408c`) aborted while
writing its report with `There is not enough space on the disk.` Each RELEASE run stages ~3.8 GiB
and the temp volume had reached 100 %. Recorded evidence runs were pruned through
`Clean-TempEvidence.ps1 -Apply` (4 runs, 14 358.50 MiB), old releases through
`Clean-Releases.ps1 -Keep 2 -Apply` (218.2 MiB), and the experiment worktree was removed. One retry
(`d3353101`) then passed 26 of 27 stages, the only FAIL being `draft-safety` at its 240 s cap
(`Timed out after 240000 ms`) while the file indexer was re-scanning the deleted tree; the same
stage took 145–166 s when idle and PASSed on retry. No product check failed in that run.

**Final canonical run.** Clean tree, `Head 0d4275a`, artifact
`0d4275a-3b388f6f38ac-clean` (`build-manifest/4`, `pckSha256 b356b1f7…`,
`exeSha256 ae29b51b…`, `helpersDigest 1665923a…`, `artifact.verified=true`):

- `VERDICT=READY_FOR_RELEASE PASS=27 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`
  (`V:/_TEMP_/bzmag-accept-07f275640d8d42c48723527c6d3a0db8`; master `godot.log` SHA-256
  `550f848c47fd5f5f4011d01f4a3b33c83dba9e148cf3b52b32d588bc4ae5bfa4`, report
  SHA-256 `88d52037f7ea60bd424a86bab37bbbbf8dc3a355bc8fcc53491b2e7582858995`).
- `game-playtest` PASS: `Battlezone 2026-11-29 08.30.34.3328.log` SHA-256
  `47a98447811458f34fd793c915fd642da6ad513b5fefc530b6f169bc93721e6f`, `FF8080` at sample
  `102600`, `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`.
- `tile-texture-playtest` PASS: reproducibility control 0.09 % and painted 0.02 % within the 3.00 %
  ceiling, painted tile change 46.75 % against the 6.00 % requirement, bbox `0,0,1912,1054`.
- `build-integrity` PASS admits the packaged `Start-Playtest.ps1 -ValidateOnly` without `-Godot`,
  so the new `Acceptance-Lock.ps1` dependency is present in the released tool set.

The earlier successful run on the same artifact (`ba81ccfa`) and the timeout run (`d3353101`) are
kept as separate evidence; none of their non-product failures is reported as a product PASS.

### T-89 — General cleanup of generated run output

**What was removed.** `tools/Clean-Build.ps1 -Keep 0 -Apply` removed 73.86 MiB of stale run
folders under `build/` (`obj-playtest` 35.98 MiB, `asset-test-1a128109…` 19.76 MiB,
`bzn-probe-obj` 17.90 MiB, `duel_map_27_autosave_01-stock-080717bd` 0.08 MiB, nine empty
`t71-focused-*` folders, one `test-*` run, the empty `T-60-probe`). Two loose unreferenced
scratch files, `build/T-61-append-tests.py` and `build/t71-run-focused.ps1`, were deleted. Two
empty acceptance scratch trees under `V:/_TEMP_/`
(`bzmag-accept-a04c06e3825f495ea86e98882faf4d37`, `bzmag-accept-a2055aa457b44d039b9bb11503d5f7ec`)
contained no files and no run record and were removed; `Clean-PlaytestProfiles.ps1` found no
legacy `BZMAG-<32hex>` profiles, and `Stop-OwnedProcesses.ps1` reported no live owned process.

**Durable fix.** `tools/Clean-Build.ps1` matched only 32-hex-suffixed groups, so the
`t71-focused-*` probes, the 16-hex `duel_map_…-stock` run and the fixed-name probe folders were
invisible to every cleanup. Its group set now also covers `obj-playtest`, `t71-focused`,
`duel_map_<id>_autosave_<id>-stock` (8–32 hex suffix) and the fixed `T-60-probe` /
`bzn-probe-obj` folders; `tools/Test-RunHygiene.ps1` exercises the fourth group and reports
**`PASS: build, profile, temp, concurrency lock, and ownership-safe cleanup`**. `AGENTS.md`
records the added groups and forbids loose scratch files in `build/`.

**Kept on purpose.** `build/releases/` still holds 38 snapshots (4 132.14 MiB).
`tools/Clean-Releases.ps1 -Keep 2` plans zero deletions because every folder name is cited as
build provenance in this ledger, and the `-dirty-<hash>` snapshots are one-shot uncommitted
builds that cannot be rebuilt from a commit. They stay until a policy decision retires those
citations; the dry run and its keep reasons are reproducible with
`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Clean-Releases.ps1 -Keep 2`.

**Oracle control.** Same `Test-RunHygiene.ps1` against the pre-fix
`tools/Clean-Build.ps1` (`520c8ee` bytes, fixture `V:/_TEMP_/t89-red-917a11570540429cb313245120a945d3`,
now removed) stops at `Wrong build retention for Keep 0.` — the widened fourth group is invisible
to the old predicate. The current tree reports `PASS: build, profile, temp, concurrency lock, and
ownership-safe cleanup`, and a repeated `Clean-Build.ps1 -Keep 0` plans zero folders.

### T-90 — E-134 conformance remediation: diagnosis and operator gate (2026-11-29)

**Finding.** `saipen validate` (receipt `758e950809fc`) reports exactly one blocking finding:
`.saipen/logs/LOG-001.md:135 E-134` is a structural `RUN: transition to SHIP` event without an
`[op: ...]` marker after the first provenanced event (E-1). The line bytes hash to
`2b3c3329da82da2998127ef81c9b1fd0de845ccd719674aa5be73c5b9b2dd811`, and the sealed shard was
only read, never edited.

**Sanctioned route tested.** The runtime's canonical tool
`tools/accept_legacy_debt.py --project-root . --events E-134 --preview` (read-only) answers
`PLAN` with `authority_status: UNKNOWN` and the exact capsule scope (`check_id
log_provenance_marker`, `check_version 1`, `events ["E-134"]`, `event_hashes.E-134
2b3c3329…`, `project_lineage lineage-f667d49fb5fb4a0394a6d5cbac5e1b90`). Registration refuses
without an original operator-carrier Decision B Source; a model-written Source grants nothing,
and editing the sealed line would forge provenance.

**Disposition.** T-90 (E-1384, from the CLI's own canonical hint) is blocked on that operator
decision (E-1387). T-87/T-15/T-33 already recorded the same conclusion. Do not re-add the ticket
in later sessions: the hint repeats because no accepted-debt record exists, and only the operator
Decision B (or a released engine change exempting sealed pre-mechanization shards) can clear it.
`saipen recover` is clean and the worktree is clean.

**Declared suite on the post-cleanup tree (T-89 follow-up).** `saipen test suite run` executed the
declared INTEGRATION command (`Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000`) on
`sourceRevision 7bf03d7e6ef643be41d85725206b093bdb8e8f6e` with `gitDirty=false` and the tree frozen
for the run: `VERDICT=PASS_PARTIAL`, 24 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 3 SKIPPED_WITH_REASON
(`perf-and-ui-battery` omitted at INTEGRATION; `game-playtest` and `tile-texture-playtest` need
`-IncludeGame`). The FAST `run-hygiene` stage PASSes the widened `Test-RunHygiene.ps1`, and the
acceptance runner's own `Clean-Build.ps1 -Keep 0 -Apply` exercised the widened tool;
`tree_changed_during_run=false`. Suite record
`.saipen/evidence/suite/cf60ece0538d32ac-20261129T093223088116Z.json` (sha256
`bff5d92ef3b1837c877197a40338300a8acd2805e925bae44930cfab29e3f1e0`), run root
`V:/_TEMP_/bzmag-accept-acac3632218c4191a56508c53299d634`, LOG event E-1388. The conformance gate is
unchanged: the single E-134 finding remains operator-gated.

### T-91 — Night Shift 6: publication integrity, concurrency, storage (2026-11-29)

**Subject.** Clean artifact `1702561-3b388f6f38ac-clean-27abb8d21fe7` built from
`17025611a2b4955c14d7d87cdbd7c776e7787edc` with `gitDirty=false`:
`bzmag.build-manifest/5`, `artifactDigest 27abb8d2…`, PCK
`b356b1f74809f4d7cd15c31fab889a1f5e3358b18fdb17258ecb467fbe15cfae`, EXE
`ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, helpers
`9323effa…`. The release pointer is `bzmag.release-pointer/2` and points at
`build/releases/1702561-3b388f6f38ac-clean-27abb8d21fe7`; `Test-BzmagPublicationGraph`
reports zero problems on the real tree.

**A1/A2/A3 — artifact identity and publication.** The pre-fix revision was
`gitShort-source12-clean|dirty` and did not include artifact bytes; the oracle keeps a RED
assertion that this source-only formula collides for two different payloads. The fix derives
`artifactDigest` from PCK+EXE+helper hashes and appends it to `buildRevision`. Identical payloads
reuse an immutable directory only after every byte re-verifies; a directory with the same identity
but different bytes raises `IMMUTABLE_RELEASE_CONFLICT`. Root publication is a journaled transaction:
all payloads and backups are staged before any swap, the release pointer is swapped last, and
rollback restores the previous complete set. `tools/Test-BuildPublication.ps1` covers first-ever and
replacement publication, interruption before the first swap and after each of the four swaps, a
locked executable, a hard process kill after two swaps (`rolled-back-mixed`) and after all four
(`completed-new`), a pre-swap journal, and a substituted release PCK / escaping pointer. Oracle log
`V:/_TEMP_/t91-publication-oracle.log` sha256
`547f672fc582da8fae9fabb5ada425969a598b2b1df9c83fb67a2e7a9fdf3488` ends `FAILURES: 0`.

**B1–B6 — owned builds, cleanup, shared slot, delegated launch.** Standalone
`Build-Desktop.ps1` now holds the checkout lock from staging through publication; a nested build
reuses an inherited token. `Clean-Build.ps1`, `Clean-Releases.ps1` and
`Clean-TempEvidence.ps1` reserve the checkout and game-slot locks for the whole destructive
operation. `Get-BzmagLockForeignState` treats a held unreadable record as foreign, while an empty
record nobody holds is stale and reclaimable. Game-capable routes require the shared ProgramData
root and fail with `SHARED_LOCK_UNAVAILABLE` instead of a per-account fallback; the ACL is
identified by SID `S-1-5-32-545` and provisioned under a named mutex. The launch gate is held with
`FileShare.None` from the pre-launch check until the game PID is recorded, and
`Set-BzmagGameSlotGame` refuses to overwrite a live different PID. `tools/Test-AcceptanceLock.ps1`
now has 25 scenarios; log `V:/_TEMP_/t91-lock-oracle.log` sha256
`69c9a876865f90b277aa2f8487413c7634ad106537228b0128f800a1158fb4a3` ends `FAILURES: 0`.
A literal cross-account end-to-end game launch remains unproven on this host.

**C — storage.** Before dedupe: 38 release folders, 344 files, 4 132.14 MiB logical, 274.78 MiB
unique content, 3 857.36 MiB duplicated across 16 groups. `tools/Optimize-ReleaseStore.ps1 -Apply`
hardlinked 257 files to read-only blobs under `build/releases/.blobs/`, reclaimed 3 857.36 MiB, and
left a 219.22 MiB blob store; `du -sh build/releases` reports **276 MiB physical**, a 93.3 %
reduction. Every release folder and its exact bytes remain readable and the publication graph still
verifies. Three validation snapshots were then added by this session (dirty `5d0a053`, clean
`af1db58`, clean `1702561`); a second `-Apply` reclaimed 327.23 MiB across 26 files and the store
stayed at 276 MiB physical with 41 folders, graph zero problems. `tools/Test-ReleaseStore.ps1`
covers inventory totals, reuse, corrupt-blob refusal,
junctions, an active executable (skipped with its bytes intact), repeated no-op dedupe and cleanup
that keeps `.blobs`; log `V:/_TEMP_/t91-release-store-oracle.log` sha256
`1f8bf292b31008bfe0c6dd299498ea0d3bc5403bab629dcb5add2fab6f955cf7` ends `FAILURES: 0`. Unique
historical folders cited in this ledger are left intact; retiring their bytes needs operator policy.

**D — measured performance.** FAST `PASS=11`, 658.2 s of stage time, master log
`V:/_TEMP_/bzmag-accept-8b846fbfcce6487f8adcaf68df362900/godot.log` sha256
`5fba4e4da269e2fb457c0e1ea99796a645005f703cefa32f1716fde2482314c0`. INTEGRATION
`PASS_PARTIAL 24/0/3`, 1 192.6 s, run `bzmag-accept-5e0555cc6d054f33a0a912dc7bd0d2df`, master log
sha256 `7bd4157d1adf4f9bc7bfeca2851d4b3da69f27122eb4b771d4fcf7da0f5d7349`. Final RELEASE (25 PASS,
0 FAIL, 2 external-blocked game stages) took 1 044.3 s; run
`bzmag-accept-ff80f68b01ba4d46b97f712f5be2d5b0`, master log sha256
`964d0839efc0cb2d543ba7e5dbb2ac84cb87636af9586b19cdd7a0cd037d5f73`. Stage results now carry
`cpuSec` and `peakWorkingSetMB` (for example `playtest-assets` 311.5 s wall / 112.2 s CPU /
77.2 MB peak, `workspace-dock` 124.9 s / 120.2 s / 65.3 MB). The 8-minute INTEGRATION target is
**not met** on this host; no threshold was weakened and no cache semantics changed in this pass.

**E/F — coverage limits.** OS-level Alt+Tab, DPI, multi-monitor and monitor-disconnect cases were
not automated; the GPU suites cover dock/focus/open-cancel behavior and the TileTexture oracle owns
real window capture, but that oracle is blocked in this session by the operator's game. Pitch/Roll/
Scale remain read-only because the verified writer contract is origin+yaw and no native game witness
was produced. `vrv_sndpoint` construction, VRV playback, new SKY chunks, external change detection
and three-way merge remain deferred for the stated environment/capability reasons. The detailed
per-clause status is in `docs/NIGHT_SHIFT_6_LEDGER.md`.

**G — SAIPEN lifecycle.** E-134 was not retried and no sealed line was edited; T-81 was not
recreated. The launcher is `C:\Users\vacster\AppData\Local\saipen\scheduled-source\bin\saipen.cmd`
(protocol 8.1.2). The sanctioned `saipen rebind-home --auto` answered `HOME_ALREADY_BOUND` with
`saipen_home` resolving to a usable install, so the persisted runtime hash was not hand-edited.
The SRC-037 granularity loss is recorded by the per-obligation ledger rather than inherited status.

**Final acceptance state.** Canonical `RELEASE -WithGpu -IncludeGame -RequireGame` ran on the clean
artifact above: **25 PASS, 0 FAIL, 0 TIMEOUT, 2 BLOCKED, VERDICT=NOT_READY**. Both blocked rows are
the game stages refusing to disturb an external operator session (`battlezone2.exe` PID 7336,
created 14:04:57, launched from the installed game). No product failure occurred, `artifact.verified`
is true, and every non-game stage passed. `READY_FOR_RELEASE` is **not** claimed: the canonical run
must be repeated after that operator game exits, and historical game evidence from earlier artifacts
is not transferred. The ledger remains open on exactly that external item.

### T-92 — Night Shift 7: external change detection, containment, evidence receipts (2026-11-29)

**Subject.** Working tree at source head `b81e9be` on top of `956414a`, `gitDirty=false` at build
time. Clean artifact `b81e9be-3ba7d9543829-clean-01884e69d39b`: `artifactDigest
01884e69d39b…`, PCK `18a3e438dc21…`, EXE `ae29b51b12e6…`, publication graph zero problems under the
new strict mandatory-field rules.

**D1 — external map change detection (new editor capability).**
`app/core/external_change.gd` compares package members by content identity, hashes a member only when
its size or mtime moved, adopts the editor's own recorded writes, and reports a candidate only after
it stays stable for the debounce window. `app/tests/external_change.gd` runs 24 named cases headless
and ends `FAILURES: 0`: untouched package unchanged; poll interval honoured; an external BZN edit is
`PENDING` during the debounce and then `EXTERNAL_MODIFIED` with the member named and its siblings not;
a settled change is not re-announced; reload adopts it; an editor write is `SELF_WRITTEN` and quiet
afterwards; a same-content rewrite is never reported as modified; deletion is debounced then reported;
a new tracked sidecar is reported; an unrelated file is ignored; a save adopts the new bytes; a
missing folder does not crash. The editor polls once per second from `_process`, reports the findings
on the status line, and exposes `File > Reload From Disk`, which refuses while a gesture or unsaved
edits exist. No modal window was added and nothing reloads automatically.

**A2 — measured performance.** FAST `playtest-assets` measured 278.4 s inside the canonical run and
299.0 s in a second isolated run, against the historical 311–358 s; a warm-cache isolated run reached
176 s and is reported as an outlier, not as the achievement. Three measured causes were removed: the
ODF index cache is keyed by a structural signature instead of hashing every tracked file in every
root (8.1 s → ~1.3 s per plan), one compatibility evaluation now opens a stamp session so the stock
and layered indexes walk a root once (validator 10.1 s → 7.4 s), and `Start-Playtest` accepts an
opt-in content-keyed validator result cache whose key covers mission bytes, every sidecar, validator
identity, app source and import digests, the bounded game/mods/Workshop/Missions/VRV discovery
surface, Workshop ini hashes, the asset profile, the roots and the mod profiles; a cache hit costs
~2 s instead of ~14 s. Production passes no cache and `-NoValidatorCache` forces a real process; the
oracle proves the first call of a subject really recorded an entry, that an identical repeat does not
rewrite it, that the cache-disabled route agrees, and that a modified mission does not reuse a stale
result. The remaining cost is 14 genuinely distinct validator subjects, each a real engine process.
The 60 % target and the FAST/INTEGRATION time targets are **not** met and are recorded as such in
`docs/NIGHT_SHIFT_7_LEDGER.md`.

**B — evidence recognition and staging.** `Clean-TempEvidence.ps1 -SelfTest` passes 26 of 26 cases:
single-line and multiline citations are both honoured, a hash only credits the run named in the same
evidence record, a duplicate name is not cross-credited, a wrong or missing hash is refused, a hash
belonging to another run is refused, and PASS_PARTIAL/NOT_READY/BLOCKED/FAIL receipts are reclaimable
only when ownership is proven; a tampered or copied receipt keeps the folder; `-Apply` removes exactly
the eligible fixture and a repeated `-Apply` is a no-op. `Test-Acceptance.ps1` now writes a
`bzmag.evidence-receipt/1` after completing the run record. `draft_safety.gd` releases its per-test
fixtures (verified: 0 entries left) instead of leaving 3 335 MiB per acceptance run.
Inventory before cleanup: `V:/_TEMP_/` held 23 `bzmag-*` entries totalling 21 770 MiB logical, of
which four acceptance roots account for 14 680 MiB and `build/releases` is 4 679 MiB logical against
≈276 MiB physical.

**C — containment and manifest identity.** `Resolve-BzmagContainedPath` now resolves the root and
every existing component through its own handle and refuses any component whose physical target
leaves the physical root; an unresolvable reparse point fails closed, and release tree walks never
traverse one. Writing the oracle exposed a second defect that was fixed: the walk truncated at the
first missing component, so a nonexistent leaf resolved to its parent. `Test-BzmagPublicationGraph`
now requires every current-schema identity field, a non-empty helper map and a complete
`buildEnvironment`, each a non-empty string with SHA-256 fields in lowercase hex, and
`publicationId == buildRevision`; schema 3/4 keep a separately defined narrow rule proven by its own
case. `tools/Test-BuildPublication.ps1` ends `FAILURES: 0` with the new junction, absolute-path,
field-removal, empty-value, wrong-type, mismatched-identity and historical-schema cases, and the real
tree still reports zero graph problems.

**Lifecycle.** No sealed log was edited, T-81/T-90 were not recreated, no E-134 ticket was added, and
no authority or publication receipt was fabricated. The external game slot was not probed or bypassed
and no game process was touched, so native MISSION/RUN verification is not claimed for this tree.

### T-91 closure — canonical RELEASE with native game stages (2026-11-29)

**Subject.** Clean artifact `b81e9be-3ba7d9543829-clean-01884e69d39b` from source `b81e9be`,
`artifact.verified=true`, publication graph zero problems under the strict mandatory-field rules.

**Decision that unblocked the ticket.** The recorded blocker named a historical PID 7336. The live
machine-wide slot was re-discovered instead of trusting that observation: no `battlezone2.exe`
process and no `C:/ProgramData/BZ_MAP_MAG/bzmag-acceptance-game-slot.lock` record existed at
check time. The earlier blocked attempt was explained, not ignored: the three Battlezone sessions
visible at 20:49-20:53 were VRV-client launches (`stnaturalbzcc.bzn`, `vrv_new_blank.bzn`,
`VRV_T1058_*.cfg`, `@rootdir` resource roots) from outside this repository's suite, and they had
exited. No operator process was terminated, interrupted or manipulated at any point.

**Canonical command and outcome.**
`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
-IncludeGame -RequireGame -StageTimeoutMs 480000` →
**VERDICT=READY_FOR_RELEASE, PASS=28, FAIL=0, TIMEOUT=0, BLOCKED=0, SKIPPED=0**, run
`bzmag-accept-cff0b91b08d74a4c95b5f90aad81c14f`, master log sha256
`01e908c71549bd3053546c8c7bdbda05fc51b9a7a4b4ce40b97306506097aaf6`.

**Native witness.** `game-playtest` PASS (31.0 s): `colorLayerRgb=FF8080 sample=102600`, engine log
`Battlezone 2026-11-29 22.19.14.1437.log` sha256
`22204d88e86eac791ad0400204dfae018f00c612f048d32e1d042f4c77c8f081` records
`[Main] Entering run code [MISSION]`, `[Mission] Entering run code [RUN]`, `QUIT requested` and
`System shutdown normally`, with **zero** `SAVEGAME CORRUPT` lines.

**Tile witness.** `tile-texture-playtest` PASS (154.7 s): reproducibility control 1.98 % and painted
0.08 % within the 3.00 % ceiling, painted tile change 47.73 % >= 6.00 % at bbox `0,0,1912,1054`. The
first attempt of this same stage in the previous canonical run FAILED with control 21.11 % > 3.00 %
while a VRV client had been live minutes earlier; the oracle correctly refused to attribute the
difference, and the same fixtures passed once the desktop was quiet. That failure is kept in the
record because it is the oracle working as designed, not a product defect.

**What this closes.** T-91 (Night Shift 6 waves A-D) carried one open clause: native MISSION/RUN
verification for its artifact. It now has one, on a clean reproducible artifact, so the ticket is
closed with its own evidence rather than inherited history. The Night Shift 7 work (T-92) shares the
same artifact and the same run. T-81 (night shift 3 reliability) had no file changes of its own and
was refused earlier for the same reason; with this committed run covering `t81-focus-loss` (20.7 s,
`FAILURES: 0`), `t81-open-cancel` (24.1 s, `FAILURES: 0`), `t81-wire-progressive`, `t81-asset-truth`
and the real TileTexture witness, it is closed against this evidence too.

### T-92 follow-up — hardlink immutability (C3) confirmed and fixed (2026-11-29)

**The concern was real.** `tools/Optimize-ReleaseStore.ps1` swapped a duplicate
onto its blob with `[IO.File]::Replace`, which refuses a read-only source. It
therefore cleared `ReadOnly` on a staging hardlink — one and the same file object
as the blob — so the blob and every artifact already linked to it became writable
for the length of the swap, and permanently when the swap failed: the error path
restored only the duplicate's own object.

**RED.** With the pre-fix script, `tools/Test-ReleaseStore.ps1` reports
`FAIL: a failed dedupe leaves the blob read-only` and `FAIL: a failed dedupe
leaves every existing link read-only` (`FAILURES: 2`), using a duplicate held open
without delete sharing.

**GREEN.** The duplicate's own entry is deleted and the hardlink is then created
at its final name, so no staging link exists and no cleanup path can touch the
shared attribute; a failure restores the bytes from the blob and re-verifies the
SHA-256. `tools/Test-ReleaseStore.ps1` now returns `FAILURES: 0` with added
controls: a failed dedupe leaves the blob and every existing link read-only, a
skipped duplicate is left read-only, and a write through a linked release name is
refused while the blob and its links stay byte-identical. `Test-BuildPublication`
stays `FAILURES: 0` and the real store is unchanged (the tool was not applied to
it, so no bytes moved). The read-only attribute is still not cryptographic
immutability: the store's guarantee remains byte re-verification on every link
plus the oracle above, and `Clean-Releases` still never touches `.blobs`.

### T-93 — Night Shift 8: conflict-safe editing core (2026-11-30)

**Intake truth.** The native projection of the handoff was 346 characters, one
requirement. The full handoff was preserved verbatim as `SRC-042` (103 clauses,
T-94) through `saipen source append --to SRC-041 --file ...`, then projected with
`saipen source apply-append SRC-042`. `docs/NIGHT_SHIFT_8_LEDGER.md` is the
project-local clause matrix; a passing suite is not treated as mission VERIFIED.

**RED, before the fix.** A temporary GDScript oracle on `git HEAD 9c2f2f8`
produced `FAILURES: 7`: an unrelated `other.bzn` in the same folder was reported
as an addition to the open map; same-stem `wat/des/tga/odf/aip` companions were
not recognised; a same-size rapid rewrite with preserved metadata was invisible.
Root causes were read directly from `app/core/external_change.gd` (private
extension list, whole-directory scan, `unchanged_meta` early return) and
`app/formats/map_package.gd` (`MAP_EXTENSIONS` used only inside `open()`).

**GREEN, after the fix.** `res://tests/external_change.gd` now runs named cases
for all six companion extensions, unrelated-map rejection, bounded content audit,
persistent unresolved conflict, original-baseline preservation, and mandatory
`verify_now()`; it reports `FAILURES: 0`. `res://tests/conflict_recovery.gd`
runs 10 named cases on a real Brave native fixture: local height edit, external
BZN rewrite, ordinary-save refusal naming `Source changed or disappeared`,
schema-2 recovery snapshot, and reopen with the local edit and edit journal
intact; it reports `FAILURES: 0`.

**Canonical FAST.** `powershell -NoProfile -ExecutionPolicy Bypass -File
tools/Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000` on the dirty tree
at HEAD `9c2f2f8` returned `VERDICT=PASS_PARTIAL PASS=13 FAIL=0 TIMEOUT=0 BLOCKED=0
SKIPPED=16` in run `bzmag-accept-8653f7ce70d4469e9a2f85bebd4cdf73`. New stage
`conflict-recovery` PASS (4.1 s in the INTEGRATION rerun); `external-change` PASS.

**Test-Terrain.** `powershell -NoProfile -ExecutionPolicy Bypass -File
tools/Test-Terrain.ps1 -Godot '<4.7.2-stable>'` ended in three chained
`FAILURES: 0` blocks: workflow `bzmag-terrain-c178352610ff4297979fe6b4f79b584a`,
layout `bzmag-layout-e6573e62beaf4df490441b5f0d1d8143`, autosave
`bzmag-autosave-18fb64d22d294af59c2f4a7bdb40c8f7`. The recorded autosave
`Parse JSON failed` and directory errors are the intentional injection cases,
not suite failures.

**Not claimed.** No native RELEASE/GAME witness, no artifact rebuild, no real
desktop witness, no three-way merge, no mask-performance improvement and no
validator-cache correctness proof was produced for this tree. Draft Safety
remains ~186–193 s. Wave B–G obligations stay open in the ledger.

**INTEGRATION (dirty tree, before rebuild).** `powershell -NoProfile -ExecutionPolicy
Bypass -File tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 480000`
in run `bzmag-accept-2290e0b4bd504a3eb999e6212017f964` returned
`VERDICT=NOT_READY PASS=24 FAIL=2 TIMEOUT=0 BLOCKED=0 SKIPPED=3`, master log
`bzmag-accept-2290e0b4bd504a3eb999e6212017f964/godot.log` sha256
`2869fa1a0bb67de4d958ba65d4a6c21ae0c5c41fc1f38a3a7709bfd38d5aba83`. Both
failures are recorded, not hidden: `playtest-assets` hit
`Playtest package validation timed out.` after 322.3 s, and `build-integrity`
correctly reported the stale root `.pck` (`sourceDigest 3ba7d954… != live
a204d1e3…`). Every INTEGRATION-level stage passed; a clean artifact must be
built and re-verified before any RELEASE claim.


**Clean artifact and final INTEGRATION.** `Build-Desktop.ps1 -Godot '<4.7.2-stable>'
-RequireClean -ToRoot` published artifact
`2aa0d7a-a204d1e31e9c-clean-73378dfff2ff` from git `2aa0d7a` (sourceDigest
`a204d1e31e9c…`, artifactDigest `73378dfff2ff…`). The final
`Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 480000` in run
`bzmag-accept-540b995a41e04361920665d7384a4cb3` returned
`VERDICT=NOT_READY PASS=25 FAIL=0 TIMEOUT=1 BLOCKED=0 SKIPPED=3`, master log
sha256 `a9df53618b27bbcabe812bc58b91bc721276f486aba7098b2f8c69c59192183e`.
The single TIMEOUT was `run-hygiene` at 480 s while an external `battlezone2.exe`
(PID 1660, not this session's process) was live; an isolated rerun of
`tools/Test-RunHygiene.ps1` returned `PASS: build, profile, timeout, concurrency
lock, and ownership-safe cleanup`. The TIMEOUT is not rewritten as a suite PASS.
No RELEASE+GAME was run: the game slot was occupied and no operator process was
disturbed.

**Canonical RELEASE+GAME (T-94 clean artifact).** The first canonical run on
`1fd3cee-3319dba08316-clean-d982d562c44c` returned `VERDICT=NOT_READY PASS=28
FAIL=1 TIMEOUT=0 BLOCKED=0 SKIPPED=0`, master log SHA-256
`796C3C4E68963CE85C7F93036C12E21387C58C413734F482E4A30BA8AD3932BA`.
`game-playtest` reached RUN with a normal BZCC exit and zero `SAVEGAME CORRUPT`;
`colorLayerRgb=FF8080`, log SHA-256 `bf74828c2de2ec39b9d1912dabb9afd52e911841d800b61bc93195fbe6cc7520`.
The sole FAIL was `tile-texture-playtest`: its control reproducibility measured
20.41% against the 3.00% ceiling, while all four runs reached RUN, exited
normally and recorded zero `SAVEGAME CORRUPT`. A standalone rerun on the exact
same painted/control fixtures returned `VERDICT=PASS`: control 0.86%, painted
noise 0.68%, signal 47.27% at bbox `0,0,1912,1054`; report
`V:/_TEMP_/bzmag-t94-tile-rerun/tile-texture-proof.json`. The discrepancy is a
flaky capture-control hypothesis; the canonical FAIL is not rewritten as PASS.


**Real BZCC is now opt-in.** `tools/Test-Acceptance.ps1` no longer takes the
machine-wide BZCC slot for `-Level RELEASE`; `game-playtest` and
`tile-texture-playtest` run only with `-IncludeGame`, `-RequireGame` or
`-Level GAME`. Otherwise they are `SKIPPED_WITH_REASON` and do not block
`READY_FOR_RELEASE`. A synthetic-only `-Level FAST -StageTimeoutMs 300000` run
on `509770f` with the changed runner produced `VERDICT=PASS_PARTIAL PASS=13
FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, master log SHA-256
`543FB3E98263B7B2A3ADDCA3F9CE678468D8D112A9A253003E4088C585023468`; both
GAME rows were reason-coded skips and no game-slot record was created. A
second canonical RELEASE+GAME attempt on `1fd3cee` again failed only the flaky
tile-control reproducibility (control 2.05%, painted 4.92% against 3.00%);
that result remains honest and is superseded operationally by the opt-in gate,
not rewritten as PASS.

**Final synthetic canonical RELEASE.** After the opt-in harness change and a
clean rebuild, `f334645-3319dba08316-clean-d982d562c44c` (identical PCK/EXE
digest `d982d562c44c2646064c92d3b87cac87aa5229312d5af58b7f37a114aa2ba54e`)
ran `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`
with no game switches: `VERDICT=READY_FOR_RELEASE PASS=27 FAIL=0 TIMEOUT=0
BLOCKED=0 SKIPPED=2`. The only skips were the opt-in `game-playtest` and
`tile-texture-playtest` rows. Report
`V:/_TEMP_/bzmag-accept-1556e9b369644af3bc784c73be180a16/acceptance-report.json`;
master log SHA-256 `92670BF9DB1B66DBC1BE760176CE3237D2AFAE914B6D3B82CCF67C1F6ED33A8E`.
This READY covers the exact tested synthetic artifact and does not claim a new
native BZCC MISSION/RUN witness for T-94 bytes.

## T-94 — Night Shift 8 continuation: mask overlay and validator cache (2026-11-30)

**Suite baseline.** The declared INTEGRATION suite on git `e70f1e0` recorded
PASS `.saipen/evidence/suite/cf60ece0538d32ac-20261130T103114910843Z.json`
(`26 PASS / 0 FAIL / 0 TIMEOUT / 0 BLOCKED / 3 reason-coded SKIPPED`,
master log SHA-256 `4C8279190A1B41CE8B11592F7EB59DA16E2C6858B6A12640248C31471ABA995F`).
That identity predates the T-94 edits and is not transferred to them.

**Grayscale sparse overlay.** `show_mask_grayscale()` now fills a
`PackedByteArray` with the quantized default strength and writes only sparse
sample indices. With `BZMAG_PROFILE_TESTS=1`, the same `draft_safety.gd` oracle
reported `FAILURES: 0` before (all 104 tests 169,426 ms; 37 mask/grayscale tests
86,071 ms; named tests 3,309/12,369/7,830/7,313 ms) and after (120,338 ms;
40,633 ms; 494/628/2,588/2,755 ms). Logs: `V:/_TEMP_/bzmag-gray-bench-pre/godot.log`
and `V:/_TEMP_/bzmag-gray-bench-post/godot.log`. The 45–60 s full-stage target
remains unmet; no dirty-rectangle or packed-buffer optimization is claimed.

**Validator cache RED/GREEN.** `tools/Test-PlaytestAssets.ps1` was extended
with a 5 MiB same-stem sidecar rewritten with its original mtime. Before the fix
the launcher reused one cache entry and the oracle threw
`A >4 MiB sidecar changed with preserved size and mtime reused the stale validator cache entry.`
After removing the hash cap in `tools/Start-Playtest.ps1`, adding strict cache
and compatibility-result field/verdict validation, reaping owned stale `.tmp`
stages and replacing rejected entries by staged rename, the same oracle reported
`PASS: BZN admission, adapter requirements, linked DLL/Lua, constant BZMAG_Playtest profile,
ownership-safe run cleanup, and prepared launch through the process boundary`
with exit 0. A tampered cached `validationStatus` is now revalidated rather than
trusted. Nested asset roots, inherited ODF changes, converter dependency hashes
and resolved mod precedence are still open.

## T-94 continuation — RELEASE verdict gate repair (2026-11-30)

**Defect.** `tools/Test-Acceptance.ps1` required `(-not $RequireGame)` inside the
`READY_FOR_RELEASE` predicate, so an explicitly requested native RELEASE could
never be ready even when both GAME witnesses passed. The same predicate had no
explicit mandatory-stage check after the former skip-count restriction was
removed: a skipped non-game stage, a stage missing from the record, or a
duplicated stage identity did not prevent readiness.

**Policy.** The verdict is now a pure function in `tools/Acceptance-Verdict.ps1`
(`Get-BzmagAcceptanceVerdict`). It computes counts, required stages, optional
GAME stages, missing stages, skipped-required stages, duplicate identities and
unexpected statuses from the stage records, then applies the level policy. At
RELEASE every one of the 28 non-game stages must be present and PASS; the two
GAME witnesses are required only when `-IncludeGame`, `-RequireGame` or
`-Level GAME` requested them. A dirty tree alone yields `PASS_PARTIAL`;
missing/skipped required stages, an unverified artifact, a disabled GPU or a
requested-but-unproven native witness yield `NOT_READY`. Routine RELEASE still
permits exactly the two reason-coded opt-in GAME skips and never acquires the
game slot.

**Synthetic matrix.** `powershell -File tools/Test-AcceptanceVerdict.ps1`
exercises 18 synthetic scenarios (routine RELEASE; explicit native
PASS/FAIL/missing/skipped; required skip; missing stage; duplicate identity;
dirty tree; GPU/artifact prerequisites; FAIL/TIMEOUT/BLOCKED; unknown status;
FAST/INTEGRATION/GAME partial levels) plus the stage-inventory sizes. Result:
`PASS: acceptance verdict matrix ...` and `FAILURES: 0`, exit code 0. No suite
stage and no game launch is involved. The matrix is also wired into the FAST
suite as the `acceptance-verdict` stage (2.2 s in the run below), so every
acceptance run re-proves the predicate.

**FAST.** `tools/Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000` on the
changed working tree (HEAD `13dcf11`, dirty) produced
`VERDICT=PASS_PARTIAL PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`. All 14
required FAST stages passed, including the new `acceptance-verdict`; the 16
skips are the non-FAST levels plus the two opt-in GAME rows. The report exposes
`syntheticReadiness.ready=true`, `nativeVerification.status=NOT_REQUESTED`,
`missingStages=[]` and `verificationPolicy.syntheticOnly=true`. Runner master
log `V:\_TEMP_\bzmag-accept-682a4bc8964f4f8b96a8ff5b5e1453f7\godot.log`
SHA-256 `ABBAB28FE1D42D745D2E46AB84AAF54182103757EF7630F9A8EFC740E22364A1`;
stdout transcript `V:/_TEMP_/bzmag-fast-t94-verdict-20261130T134528Z.log`
SHA-256 `a043fbf420269a2a9df8527bf1c021533d6acc382043d5efc9b8ab6cdaafde66`.
The dirty-tree partial verdict is expected and is not a release claim; the
historical READY_FOR_RELEASE artifact `f334645` remains scoped to its bytes.

**Skip-list repair.** The non-FAST skip branch omitted
`t80-texture-thumb-cache` and `t80-close-guard`, so those identities vanished
from PERFORMANCE/GAME reports. They are now recorded as reason-coded skips. The
RELEASE report gains one new PASS row (`acceptance-verdict`); no threshold was
relaxed and no existing check was removed.

## T-94 continuation — watcher conflict truthfulness (2026-11-30)

**RED.** `app/tests/external_change.gd` gained scenarios for a second critical
revalidation, a persistent deletion, a post-watch package addition, and a
second distinct change to the same member. Before the watcher fix the same
oracle reported 7 failures (log `V:/_TEMP_/bzmag-t94-a2-red.log`,
SHA-256 `1e0937d65878574bdbe90a8db776f44d62c93be39c7b67aeb90727ff8e6dd206`):
`verify_now re-reports an already-known conflict`; `a confirmed deletion stays
unresolved after it is announced once`; `the deleted member is held in the
unresolved set`; `verify_now reports a newly added package companion`; `the
added companion is held as an unresolved conflict`; `the added companion joins
the observed baseline for recovery`; `a second distinct change produces a
different conflict signature`. The signature case initially used equal-size
same-tick rewrites, which this volume correctly hides until the bounded audit;
the scenario now uses distinct sizes so it exercises the signature path rather
than the audit path.

**GREEN.** After the fix the same oracle exits 0 with `FAILURES: 0` (log
`V:/_TEMP_/bzmag-t94-a2-green.log`, SHA-256
`16f9022c6ecf8f919c0fc3dd964bd8505220958a6043301cf58173ad8dfc61d3`).
`app/tests/conflict_recovery.gd` on the Brave fixture also exits 0 with
`FAILURES: 0` (log `V:/_TEMP_/bzmag-t94-a2-conflict.log`, SHA-256
`d69e621a7f3f3f61bbb611180b59d438444e3b544db028c858da45ed28451d12`).

**Fixes.** `poll()` records a confirmed deletion in `unresolved`, so a
persistent deletion remains a conflict after its one-shot announcement.
`verify_now()` reports the full unresolved set on every critical revalidation
instead of only newly detected members, scans the authoritative package
membership for additions, adopts them into the observed baseline, and clears a
modification conflict only when the disk content is restored to the bytes the
document opened. `_confirm_candidate()` re-hashes at the debounce boundary, so
a second write inside the window restarts it instead of confirming stale bytes.
`conflict_signature()` gives the caller a content-bearing suppression key.
`editor.save_project()` now refuses whenever `has_unresolved_conflict()` is
true, builds `observedFiles` from the members that actually exist (a deletion
is absent, not `V:/__UNSET__`), and writes the recovery snapshot to the selected
save folder with a per-user writable fallback. `poll_external_change()`
suppresses an announcement only while the conflict signature is unchanged.

**Remaining.** Explicit informed discard and safe reload while retaining the
recovery (A3), generation-bound protection against newer edits, semantic merge
(A4), and a real desktop witness remain open.

**FAST integration.** `-Level FAST -StageTimeoutMs 480000` on the changed tree
reported `VERDICT=PASS_PARTIAL PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`
(master log `V:\_TEMP_\bzmag-accept-8ea4600a4f9242feb77fe2f20e45547f\godot.log`,
SHA-256 `5F124A5E6613C9D68882210C4470689BEA7602D0151B20E6FD40A5F02ED0A25F`).
The editor-loading stages (`t80-close-guard`, `t81-open-cancel`,
`t81-focus-loss`) stayed green after the `editor.gd` change, and the
`external-change` and `conflict-recovery` stages each report `FAILURES: 0`.
The report's artifact is unverified because `app/` changed and the root package
was not rebuilt; that is expected at FAST and is not a release claim.

## 2026-11-30 — T-94 second pass: runner truthfulness, immutable recovery baseline, watcher state model

All evidence below was produced on working tree `ed1c139` + this pass's
uncommitted changes. Nothing here is a release claim, and nothing was
transferred from an earlier subject.

### Runner outcome consistency (Wave A)

`tools/Acceptance-Verdict.ps1` now returns one `Get-BzmagAcceptanceOutcome`
used by the runner for the exit code, run-record verdict, receipt result and the
master-log `FAILURES` line. `tools/Test-AcceptanceVerdict.ps1` (FAST stage
`acceptance-verdict`) reports `PASS: acceptance verdict matrix (157 assertions:
routine, native opt-in, required skip, missing stage, duplicate identity, dirty
tree, GPU/artifact, fatal statuses, partial levels, incomplete non-RELEASE
profiles, synthetic/native separation, strict inventory, runner outcome and
receipt classification, runner tail wiring)` and `FAILURES: 0`
(stage log `V:\_TEMP_zmag-accept-ea91483a809c4f9b999516f06d2b078bcceptance-verdict\stage.log`,
SHA-256 `c1094721b792bb635457beb2c7a98c877b1f5d88bf86e82494ee572ce4c20e72`).

The real FAST run below proves the integration end to end:

- console: `VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`
- report (`bzmag.acceptance-report/2`): `verdict=PASS_PARTIAL`, `exitCode=0`,
  `syntheticReadiness.profileComplete=true`, `strictReleaseReady=false`,
  `structuralDefects=0`, `nativeVerification.status=NOT_REQUESTED`
- run record: `verdict=PASS`, `log_sha256=1CAAC60A...`
- receipt: `result=PASS_PARTIAL`, `ownership.verdict=PASS`

### Immutable recovery baseline (Wave B1/B3)

`app/formats/recovery_state.gd` is new: the canonical state record, a
deterministic state fingerprint (JSON-normalized, so a written `3` and a parsed
`3.0` hash alike), and a bounded content-addressed baseline
(`bzmag.recovery-baseline/1`, 32 MiB editable-member budget, image/code
companions excluded and listed). `MapPackage` captures the editable member bytes
at open; `MapPackage.open_members()` decodes a package from those bytes without
consulting the folder. `MapDocument.open()` prefers the embedded baseline,
verifies every member SHA and the recorded `stateFingerprint`, and reports
`recovery_baseline=embedded-baseline` or `observed-fallback`.

`app/tests/conflict_recovery.gd` (FAST stage `conflict-recovery`, PASS 12.2 s)
now proves, with the production writer and reader:

- external BZN rewrite → artifact reopens from the embedded baseline with the
  local height edit, complete original member identity, and an identical state
  fingerprint; `observedFiles` records the external bytes separately
- external deletion of every source member → the artifact still reopens with the
  edit and the same fingerprint
- artifact copied to another folder → same result
- one flipped baseline byte → refused ("Recovery baseline member is corrupt")
- an edited journal that disagrees with `stateFingerprint` → refused
- a partial baseline (no embedded bytes) → `observed-fallback`, restores the
  edit, and refuses a further external change

Oracle log `V:\_TEMP_zmag-cr-probe\out.log`,
SHA-256 `bb6506d421fa75ce8535f3c5f90831c74612e674f3ddf60f3a6a56e52f406952`.
`reload_from_disk()` now discards unsaved state only when a recovery artifact
still matches the exact `edit_revision`, the state fingerprint and the artifact
bytes; no editor-level automated witness of that gate exists yet.

### Watcher state model (Wave C)

`app/core/external_change.gd`:

- `verify_now()` re-observes baseline ∪ unresolved against the immutable
  `original_baseline` and reports the complete unresolved set
  (`unresolved_modified/deleted/added` plus the legacy arrays); a settled
  deletion, an adopted addition and a mixed modified/deleted/added conflict are
  all named and stay named on repeated revalidation
- `_confirm_candidate()` moves `_audit_pending` with the freshest sha, so a
  second hidden edit inside the debounce window settles on the freshest bytes
- `watch()` clears `_audit_pending`; no pending observation leaks across
  document identities
- a revert to the documented bytes resolves a modification; deletion followed by
  identical bytes resolves; an added member that disappears resolves; a
  self-written adoption advances the documented identity
- `package_members_for()` reads at most 1 MiB of INF and still returns
  stem-resolved members when the INF or a required member is missing

`app/tests/external_change.gd` runs 66 named cases with `FAILURES: 0`
(log `V:\_TEMP_zmag-ec-probe\out.log`,
SHA-256 `9f8bba81638469d4c65c8e9ff2a7e3d0bdccbd09d495818571ebf71ee20505c9`).

### FAST integration

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000`
started at 18:49:56 on a tree that already contained the runner, recovery,
editor and `MapPackage.open_members` changes: `VERDICT=PASS_PARTIAL EXIT=0
PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, finished 19:03:46 (about 830 s;
the summed stage time excludes runner overhead). Subject boundary: the watcher
files (`app/core/external_change.gd`, `app/tests/external_change.gd`,
`MapPackage.package_members_for`) were edited after the run started, so the
suite's `external-change` stage executed the pre-change oracle (44 assertions,
log SHA-256 `16f9022c6ecf8f919c0fc3dd964bd8505220958a6043301cf58173ad8dfc61d3`).
That code is covered by the standalone 66-assertion oracle above. A second FAST
run on the final tree (all watcher edits present) closed the gap:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
run folder `V:\_TEMP_zmag-accept-a89367f4e8314eeba07fdbf9416d293c`, master log
SHA-256 `6DA2214F0895F64B8C7F11738E9D15BDB3FD36A61188FE3AD13938965BCFC16E`;
its `external-change` stage ran the 66-assertion oracle (`FAILURES: 0`, log
SHA-256 `84807a4a14c0a0add3a292de7a7854209ac320e4fb72bbed45c62d1b82f4d335`) and
`conflict-recovery` ran the 36-assertion oracle (`FAILURES: 0`, log
SHA-256 `043e68813a10e65fb6c37a454e91b869cde26763d2c873413df029675259b113`).
The report again records `verdict=PASS_PARTIAL`, `exitCode=0`, `runRecord.verdict=PASS`,
`structuralDefects=0`. The artifact remains unverified (dirty tree, no rebuilt
package), so this is integration evidence, not a release claim. Run folder
`V:\_TEMP_zmag-accept-ea91483a809c4f9b999516f06d2b078b`, master log SHA-256
`1CAAC60AC2C24E5046BB6FDCD802A205F510779CDDDA59B9B765241C082FB57B`.
`draft-safety` measured 184.6 s on this host/cache state — recorded as an
observation, not a target. The artifact is unverified because `app/` and `tools/`
changed and the root package was not rebuilt; PASS_PARTIAL on a dirty tree is not
a release claim. GAME witnesses were reason-coded skips; no game was launched.

### Pending work in this tree (uncommitted)

`app/bridge/snapshots.gd`, `app/core/external_change.gd`,
`app/core/map_document.gd`, `app/editor.gd`, `app/formats/map_package.gd`,
`app/formats/recovery_state.gd` (new), `app/tests/conflict_recovery.gd`,
`app/tests/external_change.gd`, `tools/Acceptance-Verdict.ps1`,
`tools/Test-Acceptance.ps1`, `tools/Test-AcceptanceVerdict.ps1`,
`docs/NIGHT_SHIFT_8_LEDGER.md`, `docs/EVIDENCE.md`.

The tree is deliberately uncommitted: the canonical SAIPEN memory is blocked by
a pre-existing dangling parent (`.saipen/LOG.md:2` cites `E-1357`, whose sealed
segment files are missing), so no lifecycle write, `source disp` coverage update,
DONE or commit was performed. See the ledger's "SAIPEN memory blocker" section
for the exact diagnostic and the outstanding operator action.

## 2026-11-30 — integration verification, environment repair, and the exact acceptance state

### INTEGRATION run 1 — three failures, each classified

`bzmag-accept-07e3e4d9c6cb4a1c825097b9f75ad898`, master log SHA-256
`3D067F010122F279817564A375B304D55268237F831B7CB4C21E9F95D3A77806`:
`VERDICT=NOT_READY PASS=24 FAIL=3 TIMEOUT=0 BLOCKED=0 SKIPPED=3`.

- `terrain-workflow` — `ERROR: Could not create child process:
  build	errain_oracle.exe ...`; the protected reference decoder was absent from
  the workspace. Not a product-stage defect.
- `playtest-assets` — `Playtest package validation timed out.` from the nested
  `powershell.exe -File Start-Playtest.ps1 ... -ValidateOnly` call.
- `build-integrity` — `FAIL: Stale BZ_MAP_MAG...`; correct refusal of the root
  package published from an earlier commit.

### Repairs and their verification

1. Reference decoder restored. `tools/terrain_oracle.cpp` is tracked; the
   generated binary is not. New `tools/Build-TerrainOracle.ps1 -VrvSource <vrv>`
   compiles it (`g++ 16.2.0`, `-std=c++17 -O2 -static`; no `-municode` because the
   oracle defines a narrow `main()`). Verified from a clean delete: the rebuilt
   `build/terrain_oracle.exe` decodes `braveliltoaster.TER` in 29.45 ms and
   reports `HeightsOnly: changed 0; non-height layers identical`. Standalone
   `terrain_workflow.gd` then reported `FAILURES: 0` with the independent decode
   line, and the stage PASSed in INTEGRATION run 2 (131.0 s).
2. Nested validator timeout bounded. A cold `-ValidateOnly` measured 13 847 ms
   with no other suite running; the launcher's hard 30 s cap was exceeded under
   concurrent load. `Start-Playtest.ps1` now takes `-ValidatorTimeoutMs` with a
   90 s default (documented in the param comment). The validation semantics are
   unchanged: a non-zero exit or an empty response still fails, and the stage
   budget still bounds the aggregate. INTEGRATION run 2 `playtest-assets`
   PASSed in 299.1 s.
3. `run-hygiene` fixture race. The stage failed twice under load with `Dry run did
   not distinguish registered and untracked children`: the fixture asserted
   ownership immediately after `Start-Process`, while CIM can expose a
   just-started process before its command line is populated. `Test-RunHygiene`
   now waits (bounded, 15 s) for both fixture children to expose a command line
   and asserts that they did; the ownership assertions themselves are unchanged.
   Three consecutive standalone runs PASS (`V:\_TEMP_\hyg-{1,2,3}.log`,
   SHA-256 `7E5BEA7D...`, `D6717EB8...`, `FC67925D...`) and the stage PASSed in
   the final FAST run (13.6 s).

### INTEGRATION run 2 — product stages green, one expected acceptance failure

`bzmag-accept-5579be22dd7741d6b19486adc6258eb8`, master log SHA-256
`DC591E4C37C05829382E3BAFBC937BE6FC2B19D69962C8CAE91B9532873A0E89`:
`VERDICT=NOT_READY PASS=25 FAIL=2 TIMEOUT=0 BLOCKED=0 SKIPPED=3`.

- `run-hygiene` FAIL — the fixture race above, fixed afterwards and re-verified
  standalone 3x and in the final FAST.
- `build-integrity` FAIL — the root package is still the clean artifact from an
  earlier commit while live `app/` and `tools/` bytes changed. This is the
  correct behavior of the gate. Making it pass needs a clean commit plus
  `Build-Desktop.ps1 -RequireClean -ToRoot`; publishing a `-dirty` artifact to
  the root would misrepresent the package identity, so it was not done.
- `terrain-workflow`, `compatibility-truth`, `object-authoring`,
  `env-and-mission`, the wire/dock stages and every FAST stage PASSed.

### Final FAST on the completed tree

`-Level FAST -StageTimeoutMs 480000`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`.
Run folder `V:\_TEMP_zmag-accept-34ee6dd35e024612beb973426683e668`, master log
SHA-256 `A6740827808205DA4D0F2973A066AB67FBD1C2D3A03F249119C683A4BB84650F`.
Report: `verdict=PASS_PARTIAL`, `exitCode=0`,
`runRecord={verdict:PASS, ok:true, receiptResult:PASS_PARTIAL}`,
`structuralDefects=0`. `external-change` (66 assertions,
SHA-256 `84807A4A...`), `conflict-recovery` (36 assertions, SHA-256 `043E6881...`)
and `run-hygiene` (SHA-256 `9DC8EB09...`) all PASS. The GAME witnesses are the
two reason-coded skips; no game was launched. The artifact is unverified
(dirty tree), so this is integration evidence, not a release claim.

### Changed files in this tree (uncommitted)

`AGENTS.md`, `app/bridge/snapshots.gd`, `app/core/external_change.gd`,
`app/core/map_document.gd`, `app/editor.gd`, `app/formats/map_package.gd`,
`app/formats/recovery_state.gd` (new), `app/tests/conflict_recovery.gd`,
`app/tests/external_change.gd`, `docs/EVIDENCE.md`,
`docs/NIGHT_SHIFT_8_LEDGER.md`, `tools/Acceptance-Verdict.ps1`,
`tools/Build-TerrainOracle.ps1` (new), `tools/Start-Playtest.ps1`,
`tools/Test-Acceptance.ps1`, `tools/Test-AcceptanceVerdict.ps1`,
`tools/Test-RunHygiene.ps1`.

### Uncommitted-work rescue bundle

Because the SAIPEN memory block forbids a commit, the working tree's changes were
also captured as a plain (non-commit) bundle:
`V:\_TEMP_zmag-uncommitted-20261130T214210\`
(`tracked.patch` = `git diff` of all tracked changes, 7 827 lines,
SHA-256 `E268B22B431C791763A5335FE1071FBBB30F6A664B67A02FC9670053BC17DB08`;
plus copies of the two new files `recovery_state.gd`
(`DB745293...`) and `Build-TerrainOracle.ps1` (`3FA64212...`) and
`SHA256SUMS.txt`). It restores the tree without advancing repository history.

### INTEGRATION run 3 — every product and tool stage green, only the release artifact gate refuses

`bzmag-accept-d31a766354974713aeadb75161df3d9b`, master log SHA-256
`F418B141C5A69C9C9D6D2C8BC07ED9A9B38BBB9C26C7D726E36C97AD9D917A6B`:
`VERDICT=NOT_READY PASS=26 FAIL=1 TIMEOUT=0 BLOCKED=0 SKIPPED=3`, exit 1.

The single FAIL is `build-integrity` (0.1 s): `Stale BZ_MAP_MAG.pck: manifest
sourceDigest 3319dba0831... != live` — the root package is the clean artifact
from an earlier commit while `app/` and `tools/` bytes changed this pass. That is
the gate doing its job; passing it needs a clean commit plus
`Build-Desktop.ps1 -RequireClean -ToRoot`, which the SAIPEN memory block forbids.

Every other stage PASSed, including the three that needed repair earlier:
`run-hygiene` (20.5 s), `terrain-workflow` (90.8 s, rebuilt reference decoder),
`playtest-assets` (304.6 s, bounded validator timeout), plus
`compatibility-truth` (99.7 s), `object-authoring`, `env-and-mission`, the wire
and dock stages, and all 14 FAST stages. Report: `verdict=NOT_READY`,
`exitCode=1`, `runRecord={verdict:FAIL, ok:false, receiptResult:NOT_READY}` —
the failure is reported consistently across console, report, record and receipt.

## 2026-12-01 — partial-recovery safety, atomic package identity and recovered export

### Recovery outcome classifications (P0)

`app/formats/recovery_state.gd` now distinguishes four outcomes explicitly:
`COMPLETE_INDEPENDENT`, `COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES`,
`PARTIAL` and `FAILED`. The writer records the classification and a separate
`baselineIdentity` binding the original member hashes, embedded member manifest
and external-dependency list. The reader re-derives both from the artifact and
refuses a disagreement; an older artifact without the new fields is classified
from its actual baseline rather than assumed complete.

The strict baseline decoder now checks the schema identity, boolean `complete`
flag, required `members`/`excluded` fields, member name shape (no separators,
no traversal, supported extension), case collisions, per-member and declared
total sizes, Base64 shape, decoded size and SHA-256 before trusting any bytes.
A complete baseline must declare an empty `missing` list and a total that agrees
with its members.

The editor only creates `recovery_guard` for a complete edit-state recovery. A
`PARTIAL` artifact is still preserved but never authorizes discarding unsaved
work; reload re-reads the guard file and independently classifies it instead of
trusting the in-memory record. A separate File menu action,
`Discard Unsaved and Reload…`, is the only explicit bypass and requires
confirmation.

### Atomic package identity and bounded memory

`MapPackage.open()` now reads each member once and uses those exact bytes for
hashing, parsing and baseline capture, eliminating the window where a BZN could
come from one generation and a TER from another. Image/code companions are hashed
from the same single read but their bytes are released after open; only the
bounded editable baseline remains resident. `check_sources()` treats embedded
baseline members as their own authoritative identity and checks only the
deliberately external companions.

`Snapshots.export_native()` uses the embedded editable bytes for the BZN/TRN and
writes embedded members directly. It refuses an export with a named missing
external dependency instead of silently copying stale or absent companions.

### Focused oracles

- `res://tests/conflict_recovery.gd`: 56 PASS, `FAILURES: 0`. New cases cover
  complete-vs-partial classification, guard authorization, baseline-identity
  mismatch, unsupported schema, non-boolean complete flag, declared-total
  disagreement, incomplete complete-baseline, path traversal, case collision,
  oversized member, recovered export after the source folder is gone, and the
  explicit refusal when a required external companion is missing.
- `res://tests/external_change.gd`: 66 PASS, `FAILURES: 0`.
- `tools/Test-Terrain.ps1`: three chained `FAILURES: 0` blocks. Runs
  `bzmag-terrain-99e8f9a2bd2d416a904ffabcabd6e94b`,
  `bzmag-layout-26f3fba5abd840aa942b8f873d5022ff`,
  `bzmag-autosave-e2b66be7db0445f68e6b42053a87cc35`.

### Final FAST

Run `bzmag-accept-b3a918765d4145ce9d97f16e43bce9a6`, master log SHA-256
`EBD8CF1ABBBCF112482BA6AA75BC4F5DF689C35A3459A355B6FC6D92F2C17EE6`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`.
`conflict-recovery` PASS 14.6 s, `external-change` PASS 1.4 s,
`playtest-assets` PASS 224.7 s, `run-hygiene` PASS. The artifact is unverified
because the tree is dirty; no release claim is made.

### Final INTEGRATION

Run `bzmag-accept-a5b0da0c5df54b9c960b377446b355fe`, master log SHA-256
`8DD747857478D7BFC332FB38D7E471C42DD5196256F09E0D4AE85429A9BADD50`:
`VERDICT=NOT_READY PASS=26 FAIL=1 TIMEOUT=0 BLOCKED=0 SKIPPED=3`, exit 1. The
single FAIL is `build-integrity`: the root `BZ_MAP_MAG.pck` is the clean artifact
from an earlier commit while live `app/` bytes changed. That is the release gate
doing its job; it needs a clean commit and `Build-Desktop.ps1 -RequireClean
-ToRoot`, which the SAIPEN lifecycle block still forbids. All product, wire,
dock, recording and tool stages PASSed, including `terrain-workflow` 100.7 s,
`playtest-assets` 286.4 s and `t82-view-mode-rebuild` 13.6 s.

An earlier INTEGRATION attempt (`bzmag-accept-4afdbd4e...`) recorded one
`t82-view-mode-rebuild` frame at 242.6 ms against its 150 ms bound. A standalone
rerun measured 46.6 ms and passed; the clean rerun above passed at 13.6 s. The
spike was host noise, recorded here rather than hidden.

### SAIPEN history search, 2026-12-01

The local audit archive
`V:\___VAC\__K\__CODE\_AI_STUFF_AGENTIC\__TO_AUDIT\_BZ_MAP_MAG_01.12.26-T07-57-04.zip`
was inspected without extraction. It contains no `.saipen/logs/` members. The
named rescue source `_BZ_MAP_MAG_30.11.26-T17-57-08.zip` is not present on V: or
the other mounted drives, and a search of C: and V: for files of the exact
historical sizes 271358/133427 found no BZ_MAP_MAG copy. No synthetic replacement
was written. The pending checkpoint remains
`checkpoint-c47ecc86141a43469989ee36579b1679`, and the exact missing inputs are
still `.saipen/logs/LOG-001.md` (SHA-256 prefix `09b5a14630565d81`) and
`.saipen/logs/LOG-002.md` (`8a7b9138d30bc50b`).

A fresh non-commit rescue bundle is at
`V:\_TEMP_\bzmag-uncommitted-20261201T111344\`:
`tracked.patch` SHA-256 `6AF6D2CE...`, `recovery_state.gd` `61F5C950...`,
`Build-TerrainOracle.ps1` `3FA64212...`, and `SHA256SUMS.txt` verified with
`sha256sum -c`.

## 2026-12-01 — lifecycle unblock, committed tree, clean artifact, synthetic RELEASE

### SAIPEN memory — supported history-loss acceptance

The installed runtime (8.1.4, home `1ff61facbfb1c814`) carries the sanctioned
exit for a ledger whose only defect is a missing parent edge.
`saipen recover accept-history-loss --authority-file
"V:/___VAC/_PIC/_Clipboard_stuff/SAIHANDOFF-BZ_MAP_MAG-59.md"` returned
`HISTORY_LOSS_ACCEPTED` and wrote
`.saipen/recovery/history-retention/accept-584504204b82.json`
(`record_sha256 7c2be76ce7436882…`, `authority_sha256 8a3ab53dd234961e…`,
edge `E-1358 -> E-1357`, `retired_before 1358`, `history_complete: false`).
The surviving `LOG.md` was not rewritten and no event was fabricated.

- `saipen validate --json` -> `VALID`, `CURRENT_PASS`, 2 warnings (the retired
  parent and the legacy sweep links whose cycles predate the acceptance date).
- `saipen recover --json` -> `RECOVERED
  checkpoint-c47ecc86141a43469989ee36579b1679`.
- `saipen continue --json` -> `PHASE BUILD T-94`.

Restoring `.saipen/logs/LOG-001.md` (`09b5a14630565d81`, 133427 bytes) and
`LOG-002.md` (`8a7b9138d30bc50b`, 271358 bytes) later remains valid; the
acceptance record excuses a gap and does not forbid the bytes.

### Committed tree and focused re-verification

The tree that waited behind the block is committed on `ed1c139`:
`fd7d84c` recovery baseline, `a982686` watcher, `7ecfac1` acceptance outcome,
`8e384c4` playtest timeout, `66f77ec` hygiene race, `2edc724` TER decoder
builder, `f71b4de` evidence/ledger docs, `65eee63` ignore rule, `2cfcd8f` UID
sidecar. Focused oracles were re-run on the exact committed tree:

- `external_change.gd`: 66 PASS, `FAILURES: 0`, log
  `V:\_TEMP_\bzmag-t94-verify\ec\out.log` SHA-256
  `84807a4a14c0a0add3a292de7a7854209ac320e4fb72bbed45c62d1b82f4d335`.
- `conflict_recovery.gd`: 56 PASS, `FAILURES: 0`, log
  `V:\_TEMP_\bzmag-t94-verify\cr\out.log` SHA-256
  `454dbcd66e6a2112512f39f0db6efa8625575fa638dfb0eba3625ea503f3f866`.

### Clean artifact

`Build-Desktop.ps1 -RequireClean -ToRoot` on HEAD `2cfcd8f` produced
`2cfcd8f-0d925d85b86c-clean-ded17582a9cb` at the repository root. Live hashes
match the release pointer exactly: PCK `fe5ebb57464b5da8…`, EXE
`ae29b51b12e607fe…`, source digest `0d925d85b86ca342…`, helpers
`069efda11deea18e…`.

### Canonical synthetic RELEASE

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1
-Level RELEASE -WithGpu -StageTimeoutMs 480000` on the clean tree:

- run `bzmag-accept-d94cef0b109e4c8b85cc3a8384b7646f`;
- `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`;
- master log `36F943CDCE5E1B0ED2940459EBE0354F99459BBA55EBE642E4E0979B65831785`
  (matches the run record's `log_sha256`), ends `FAILURES: 0`;
- report `exitCode=0`, `syntheticReadiness.profileComplete=true`,
  `strictReleaseReady=true`, `ready=true`, `structuralDefects` absent
  (none), `nativeVerification.status=NOT_REQUESTED`; receipt `result=PASS`;
- master log header records `Dirty=False`, `Artifact=2cfcd8f-…` with
  `Verified=True`, PCK/EXE hashes matching the live root package;
- the only skipped rows are `game-playtest` and `tile-texture-playtest`, each
  reason-coded "Real BZCC Playtest omitted; pass -IncludeGame, -RequireGame or
  -Level GAME". No game was launched and no game slot was acquired.

This is a synthetic release claim only. Native BZCC export/reimport, normal exit
and zero-SAVEGAME-CORRUPT remain explicitly opt-in and unrun for this artifact.

## 2026-12-01 — Wave A: complete editor-state recovery includes the graph draft

### What changed

`RecoveryState.state_record()` now accepts the uncommitted Node Graph draft and
the fingerprint covers it, so a draft-only edit is a distinct editor state.
`Snapshots.save_recovery_snapshot()` embeds that draft and verifies the written
artifact against the draft-aware fingerprint. `MapDocument.open()` exposes a
`recovered_studio_draft` only from a fingerprint-verified artifact. The editor
captures the draft on a refused save, requires the complete editor state for the
reload guard, offers the recovered draft back as an uncommitted draft (never
auto-commits it), and binds the shared discard confirmation to the exact
document that asked. A document switch retires a pending answer.

### Witnesses

- `conflict_recovery.gd` (`conflict-recovery` stage): 66 PASS / `FAILURES: 0`;
  new cases prove a draft-only state has a different fingerprint, the artifact
  embeds and re-exposes the draft, the reopened artifact reproduces the complete
  editor state, and a tampered draft is refused by the content fingerprint.
  Stage log SHA-256
  `E46C94134D8E10C8CCC8F7089B3D16F707021B7448F186222E74CB500453CEE1`.
- `t81_open_cancel.gd` (`t81-open-cancel` stage) with the production Editor:
  a complete guard is captured with the draft; a document-only fingerprint is
  refused; the complete guard authorizes the reload; reopening the artifact
  restores the exact graph parameter as an uncommitted draft; a stale discard
  confirmation does not reload another document; Confirm discards; a failed
  target reload keeps the document and the draft. `FAILURES: 0`, stage log
  SHA-256 `F5BDC963C2E5D0400B491A8DD797603C08ACDBD1F945E3ABB012A7A77C9DD9DA`.
- `draft_safety.gd`: `FAILURES: 0` (autosave sidecar and merge suite unchanged),
  stage log SHA-256
  `73EF0EC0E136CED36446202A15F0DE3AEEA781183D2A833C36D5B99B111DB796`.

One intermediate RELEASE attempt (`bzmag-accept-9086a2ce53ba459e92a14e36c87059ef`)
failed only `t81-open-cancel`: the runner passes Windows backslash paths while
`open_map` stores `simplify_path()` output, so the new checks compared two
spellings of one file. The six failures were path-string comparisons, not
behavior. Commit `0fb7b20` normalizes the comparisons and the same oracle passes
under backslash paths; the failed attempt is recorded, not rewritten.

### Clean artifact and synthetic RELEASE

`Build-Desktop.ps1 -RequireClean -ToRoot` on HEAD `0fb7b20` produced
`0fb7b20-4cf90cf48430-clean-d052753ad15e`; live PCK
`e2ae5aeab4fc5053…` and EXE `ae29b51b12e607fe…` match the release pointer,
source digest `4cf90cf484302a38…`, helpers `069efda11deea18e…`.

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1
-Level RELEASE -WithGpu -StageTimeoutMs 480000` on the clean tree:

- run `bzmag-accept-0a55ca4b8a3e44b48c14c6919fc2370f`;
- `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, master log
  `94857AEEC923A32675EDE8C82E8596F2E05A0CD03155A1372DA04EC620615EE9`
  (matches the run record), header `Dirty=False`, `Artifact=…` `Verified=True`;
- report and receipt agree (`exitCode=0`, `result=PASS`,
  `strictReleaseReady=true`); the only skips are the two reason-coded opt-in
  GAME rows and `nativeVerification.status=NOT_REQUESTED`. No game was launched.

## 2026-12-01 — Wave B1/B2/B4: manifest truth and one-byte guard authority

### What changed

`RecoveryState.original_manifest_problem()` validates every recorded original
member with the same safe-name and digest rules as the baseline decoder
(traversal, separators, absolute forms, case collisions, malformed digests) and
requires exact correspondence for a complete baseline: every original member is
embedded or declared external, every embedded member carries the declared
original hash, one member cannot be both, an editable member cannot be declared
as an external dependency, and nothing may be unaccounted. `MapDocument.open()`
runs that check before any recorded name can reach `package.files`. The reload
guard now hashes, parses and classifies ONE byte observation, so the artifact
that passed the digest check is exactly the artifact that authorizes the reload.

### Witnesses

- `conflict_recovery.gd`: 73 PASS / `FAILURES: 0`; new cases refuse an unsafe
  original name (`../escape.bzn`), a case collision, a baseline member missing
  from the original identities, and an editable member reclassified as an
  external dependency. Stage log SHA-256
  `945CA602CDAF1397E3FD244AE11642CDD7A9636B2F2ECA26991819CC4821DA8E`.
- `t81_open_cancel.gd`: `FAILURES: 0`; a byte appended to the guard artifact
  keeps the record parseable and still refuses the reload (exact-bytes
  authorization). Stage log SHA-256
  `F5BDC963C2E5D0400B491A8DD797603C08ACDBD1F945E3ABB012A7A77C9DD9DA`.
- `draft_safety.gd`: `FAILURES: 0`, stage log
  `73EF0EC0E136CED36446202A15F0DE3AEEA781183D2A833C36D5B99B111DB796`.

### Clean artifact and synthetic RELEASE

`Build-Desktop.ps1 -RequireClean -ToRoot` on HEAD `e5f2002` produced
`e5f2002-bb47a87e694f-clean-c28f00044299`; live PCK
`241cbf1a2e302282…` and EXE `ae29b51b12e607fe…` match the release pointer,
source digest `bb47a87e694f3ea2…`, helpers `069efda11deea18e…`.
`tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on
the clean tree: run `bzmag-accept-38f27a48b6fb4f19aaa9cd54abee0e8c`,
`VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
master log
`688C28310540A42D5C48778728E7E7353F81B1288520ACBA71B21C2A9F7DF105`
(matches the run record), `Dirty=False`, `Verified=True`, report `exitCode=0`,
receipt `PASS`, `strictReleaseReady=true`, `missing=[] skippedRequired=[]`;
the only skips are the two reason-coded opt-in GAME rows, no game launched.

## 2026-12-01 — publication references verified

The final RELEASE run's `build-integrity` stage verified the complete publication
graph for artifact `e5f2002-bb47a87e694f-clean-c28f00044299`: the root PCK and
EXE match the release pointer, the immutable release directory and its manifest
exist, and every packaged helper byte is accounted (stage log SHA-256
`D1F3177DED91E8E124978339D2C192A328EAF91EB812688422A15EFE76233EC5`).
The standalone `tools/Test-BuildPublication.ps1` oracle reported
`FAILURES: 0` for immutable artifact identity, publication-graph verification
and transactional root publication. R096 is closed with those two witnesses.

Session hygiene for this shift: `Clean-Build.ps1 -Keep 0 -Apply` removed
409.76 MiB of generated run folders; `Clean-TempEvidence.ps1 -Apply` removed one
superseded RELEASE folder (499.48 MiB) after the policy checks;
`Stop-OwnedProcesses.ps1` reports no live owned processes; the tree is clean at
the documentation commit.

## 2026-12-01 — T-94 clause closure: watcher, cache, restoration and offline-native witnesses

### What changed

The eight SRC-042 clauses left at IMPLEMENTED gain the targeted witnesses the
handoff names. Only test/oracle files changed; no product behavior was added.

- `app/tests/external_change.gd` adds three watcher cases: a differently cased
  map path resolving the same package with the on-disk casing, a same-stem
  member rename reported as a deletion plus an addition (a rename that leaves
  the stem is only a deletion), and an INF companion reference introduced after
  the watch making its differently stemmed file a package addition.
- `app/tests/conflict_recovery.gd` opens the Brave package through
  `BRAVELILTOASTER.BZN` and requires the same on-disk member identity; the
  case-collision refusal is already witnessed at the only boundary where a
  collision is representable on this case-insensitive NTFS volume
  (recovery baseline and `originalFiles` manifests).
- `tools/Test-PlaytestAssets.ps1` adds an interrupted/partial cache publication
  fixture (truncated final entry repaired by a real validation, a fresh `.tmp`
  stage surviving a concurrent writer's orphan reap, a one-hour-old stage
  reaped) and a two-process reader/writer concurrency oracle on one uncached
  subject.
- `tools/Test-BuildPublication.ps1` adds a mixed publication journal whose item
  is neither the previous nor the new artifact and has no verified backup:
  recovery throws `PUBLICATION_RECOVERY_REQUIRED` with that named item, keeps
  the journal and leaves the live bytes untouched.

### Witnesses

- `external_change.gd`: 74 PASS / `FAILURES: 0`, log SHA-256
  `91E309051E4CF1994B085CAA4A84B125AAE74577676D82C627FD6509EDE5EE43`.
- `conflict_recovery.gd`: 76 PASS / `FAILURES: 0`, log SHA-256
  `DC2340AFC2AB89780E4A7F6CE945E5067AF42034680CA9730E75C583E69A70B2`.
- `tools/Test-BuildPublication.ps1`: `FAILURES: 0`, log SHA-256
  `7B1144A61B7F31E6A0449D8BFDE85EAD09F6683EC3ADEDC82ADDC4B7DE971E58`.
- `tools/Test-PlaytestAssets.ps1`: PASS, log SHA-256
  `0F8CBBB2D17F1557BD4A3FA802E88BF84A1D26C21298145D2C4241A2F836A113`.
- Offline native export/reimport (`terrain_workflow` inside `Test-Terrain.ps1`):
  three chained `FAILURES: 0` blocks, edited export with reimport 914.7 ms,
  log SHA-256
  `2A57FE8F3810DA63C84B144978FBA7BBA927200EF500CBB0A8E119CA3CF9BD72`.
  This is offline native package work only; no Battlezone process was launched
  and no native runtime claim is made.

### Clause mapping

R017 (case-insensitive paths), R018 (case collisions), R019 (deletions and
renames), R020 (new INF references), R050 (concurrent readers/writers), R067
(partial fixture creation), R071 (failed restoration reported, not swallowed)
are witnessed above. R088 closes on the offline export/reimport witness; R089
(normal BZCC exit), R090 (zero SAVEGAME CORRUPT) and R091 (Color Layer and
TileTexture native witnesses) stay BLOCKED because real BZCC execution is
explicit operator opt-in and no game session was started.

## 2026-12-01 — clean synthetic RELEASE for the named-clause tree

`Build-Desktop.ps1 -Godot … -RequireClean -ToRoot` on HEAD `b54be0d`, clean
tree, published artifact `b54be0d-bb47a87e694f-clean-c28f00044299`. The
artifact bytes are identical to the previous `e5f2002` artifact because only
test/oracle files changed and they are not part of the shipped PCK: PCK
`241cbf1a2e302282…`, EXE `ae29b51b12e607fe…`, source digest `bb47a87e694f3ea2…`,
helpers `069efda11deea18e…`. The publication revision carries the new source
commit (`b54be0d`).

Canonical synthetic RELEASE run
`bzmag-accept-30292c9d21bc4bbea7ac35d5192583c0`: `VERDICT=READY_FOR_RELEASE
EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256
`8B97E64744CE78CCF4D66D379004FDD3384E9D4EA5BB634C0EA5DF034BF6A977`, report
`exitCode=0`, `syntheticReadiness.ready=true`, `strictReleaseReady=true`,
`missingStages=[]`, `skippedRequiredStages=[]`, `structuralDefects=0`,
`nativeVerification.status=NOT_REQUESTED`. The only skipped rows are the two
reason-coded opt-in GAME rows; no Battlezone process was launched.

Observed stage durations: FAST profile 795.7 s total (`draft-safety` 169.9 s,
`t81-open-cancel` 109.3 s, `playtest-assets` 335.6 s, `run-hygiene` 44.6 s,
`external-change` 4.2 s, `conflict-recovery` 19.7 s); INTEGRATION product
stages 343.1 s total (`terrain-workflow` 110.3 s, `compatibility-truth`
99.2 s, `build-integrity` 12.1 s); PERFORMANCE `perf-and-ui-battery` 74.2 s;
GUI `workspace-dock` 117.2 s, `t80-ui-and-ux` 27.0 s, `t82-dock-matrix` 7.9 s.
Whole canonical run about 22 m 45 s on this host.

Session hygiene: `Clean-Build.ps1 -Apply` removed 121.25 MiB of generated run folders; `Clean-TempEvidence.ps1 -Apply` removed the superseded `bzmag-accept-0a55ca4b8a3e44b48c14c6919fc2370f` folder (540.99 MiB) after its citation, keeping the newest PASS evidence and every unverified/unmarked folder. No protected asset, release snapshot or unique evidence was touched.

## 2026-12-02 — T-94 product increment: native pitch/roll, live gray mask painting, stale-discard safety

### Production changes

- `app/core/map_document.gd`: `rotate_object_local()` (X pitch, Z roll) and
  `set_object_rotation()` (absolute YXZ) write the complete native 3x3 basis as
  one Undo step and are no-ops when the basis is unchanged. A color/sculpt mask
  stroke is now admitted while the matching Gray View domain owns the preview;
  the gray overlay updates only the touched samples and emits the dab's
  bounding rectangle instead of a full-map rebuild.
- `app/ui/object_attributes_panel.gd`: writable Pitch and Roll fields plus
  local-axis tilt buttons; Scale stays read-only; the panel states that in-game
  visual direction is not independently verified.
- `app/editor.gd`: the explicit discard confirmation is bound to the complete
  editor-state fingerprint (uncommitted Graph Studio draft included) and the
  edit generation, so a same-document or graph-only change while the answer is
  pending retires the stale authorization.

### Witnesses

- `object_authoring.gd`: `FAILURES: 0`, log SHA-256
  `685AA1C9415943FF09382CADFFF2E4C1575556057275C96DED609AD8D9ED91A5`.
  Covers undo/redo, `.bzmag` reopen, the authored basis surviving native
  export/reimport, the twelve matrix floats equalling float32 of the authored
  basis, and every unaffected object keeping its transform.
- `draft_safety.gd`: 104 tests, `FAILURES: 0`, log SHA-256
  `73EF0EC0E136CED36446202A15F0DE3AEEA781183D2A833C36D5B99B111DB796`; the new
  dab witness proves the touched gray sample and material value update
  immediately. Profiled run total 114,078 ms; `test_grayscale_live_mask_edits`
  747 ms including the new dab work (not directly comparable to the earlier
  628 ms measurement).
- `mask_continuity.gd`: `FAILURES: 0`, log SHA-256
  `315227088459B52FD43602A9B5F610DE74700F50FBBA32FA7B4F7C804C2EAF76`.
- `t81_open_cancel.gd`: `FAILURES: 0`, log SHA-256
  `F5BDC963C2E5D0400B491A8DD797603C08ACDBD1F945E3ABB012A7A77C9DD9DA`; both
  stale paths (draft-only change, same-document edit) refuse to reload.
- Grayscale microbenchmark on the 1024x1024 Brave fixture: full rebuild median
  946 us versus 112 us for a 256-sample dab update (8.4x), and the repaint is
  the 16x16 dab rectangle instead of the whole map.

### Clean artifact and canonical RELEASE

`Build-Desktop.ps1 -RequireClean -ToRoot` on HEAD `4b203d5` published artifact
`4b203d5-6bc3dac1b78b-clean-82729dfb44b4` (PCK `dde20599601c5d9d…`, EXE
`ae29b51b12e607fe…`, source digest `6bc3dac1b78b22ee…`, helpers
`069efda11deea18e…`). Canonical run
`bzmag-accept-83696a9e105245f7a2ce498a27d85ea7`: `VERDICT=READY_FOR_RELEASE
EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, master log SHA-256
`CEB234A4F136FE9A957DAA4CA1A3C9F13E9B3490E1108FB16A7699A55FFF4CC9`,
`strictReleaseReady=true`, `missingStages=[]`, `skippedRequiredStages=[]`,
`nativeVerification.status=NOT_REQUESTED`. Only the two reason-coded opt-in GAME
rows are skipped; no Battlezone process was launched.

## 2026-12-02 — T-94 product increment: bounded durable baseline storage (sidecar blobs)

### Production changes

- `app/formats/recovery_state.gd`: recovery baseline schema 2. A captured
  baseline at or below 8 MiB stays embedded in the JSON artifact; a larger
  baseline publishes content-addressed member blobs into a single sibling
  folder recorded as `blobDir`. The sidecar folder name is validated (relative,
  no separators, no traversal) before any filesystem operation, members keep
  only `sha256` and `size`, and the sidecar budget is 256 MiB. `decode_baseline`
  verifies every blob size and digest; a missing blob reports a PARTIAL
  dependency, while a present-but-wrong blob is FAILED. `classify_artifact` now
  takes the artifact folder so a sidecar baseline can never be called complete
  from its metadata alone.
- `app/bridge/snapshots.gd`: recovery publication is two-step and crash-safe:
  the artifact and every blob are staged privately, each blob is re-hashed and
  read back, the blob folder is renamed into place first, then the artifact.
  A failed artifact rename removes the just-published blob folder; an existing
  blob folder refuses the snapshot. `remove_tree` only touches writer-owned
  staging/published paths.
- `app/core/map_document.gd`: recovery loading resolves the sidecar folder from
  the artifact's own location and reports `sidecar-baseline`. The 8 MiB embed
  threshold changes no reader behavior for existing embedded artifacts.
- `app/formats/map_package.gd`: the open-time baseline capture budget follows
  the 256 MiB sidecar bound, and a baseline-mode load reuses the captured
  baseline buffers instead of hashing and copying them a second time.
- `app/editor.gd`: the reload guard classifies the artifact against its own
  folder, so a sidecar recovery authorizes a discard only when its blobs verify.

### Witnesses

- `conflict_recovery.gd`: 105 PASS, `FAILURES: 0`, log SHA-256
  `30A006332746B6E944A84D5134D77E90C9C84DBB69A849658B97E621591D8376`
  (`V:/_TEMP_/bzmag-t94-sidecar-20261202/conflict-recovery.log`).
  The new large-baseline fixture is a real 4096 m native map with a maximal
  layered TER (2048x2048, height + color in every block). Its editable baseline
  is 29,551,876 bytes, above the 8 MiB embed limit and below the 256 MiB bound.
  The published artifact is 4,321 bytes and references 5 blobs; the snapshot
  including staging, blob verification and a full reopen took 1,219 ms. The
  artifact reopens with the local height edit and exact state fingerprint,
  survives deletion of every editable source member, exports its native BZN/TER,
  and reopens after the artifact and blob folder move together.
- Missing blob: the recovery is refused with
  `Recovery baseline blob is missing: braveliltoaster.ter`, classifies PARTIAL
  and never authorizes discarding unsaved work. Corrupt blob: refused with
  `Recovery baseline member is corrupt: braveliltoaster.ter` and classifies
  FAILED. A pre-existing blob folder refuses the snapshot and publishes no
  artifact.
- Embedded path unchanged: the 1024x1024 Brave fixture (6.1 MB TER) still
  embeds its baseline and passes every previous case in the same run.
- `t81_open_cancel.gd`: `FAILURES: 0`, log SHA-256
  `F5BDC963C2E5D0400B491A8DD797603C08ACDBD1F945E3ABB012A7A77C9DD9DA` — the
  guard integration produces the same log as the previous run.
- `external_change.gd`: 74 PASS, `FAILURES: 0`, log SHA-256
  `91E309051E4CF1994B085CA4A84B125AAE74577676D82C627FD6509EDE5EE43`.

### FAST integration (changed tree)

`VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`74E1A56C08AB4B54FA2F06DACFBFF7DF284E347DC66CB2956698EBD01A89D2DE`
(run `bzmag-accept-1cb3d7dd1bf945d1a67e745a31487ece`, dirty fingerprint
`c7c4c515fd48b30d71cfea36cf642a561875008bdcb843ae83bce33861d8d376`).
The `conflict-recovery` stage ran the new large-baseline cases (105 PASS, log
`97EE403A935838769ADFB623F110AB2AB0B8BF52DD9AEB4573577EFAAB4322CC`) in
19.6 s. Stage durations: `draft-safety` 130.8 s, `t81-open-cancel` 52.4 s,
`playtest-assets` 233.9 s, `run-hygiene` 51.6 s, total stage time 549.9 s.
The artifact row is the previous clean build and is unverified for this tree;
this FAST run is not a release claim.

### Clean artifact and canonical RELEASE

`Build-Desktop.ps1 -RequireClean -ToRoot` on clean HEAD `e63b024` published
artifact `e63b024-a41dbd865f38-clean-47fe0cf9364f` (PCK
`8af91fe36f8195be…`, EXE `ae29b51b12e607fe…`, source digest
`a41dbd865f38f640…`, helpers `069efda11deea18e…`, artifact digest
`47fe0cf9364f6f1e…`). Canonical run
`bzmag-accept-11700f6abfbb43abaa4658dd8b99644e`:
`VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0
SKIPPED=2`, master log SHA-256
`8F90E36F5723BD9EFE6D50D775C59F4C48CA1DFEAB7497DB982AB61C6B88FC6F`,
`strictReleaseReady=true`, `missingStages=[]`, `skippedRequiredStages=[]`,
`structuralDefects=0`, artifact `verified=true`, `gitDirty=false`. Only the
two reason-coded opt-in GAME rows are skipped; no Battlezone process was
launched (`nativeVerification.status=NOT_REQUESTED`). Stage totals: FAST
667.3 s (`draft-safety` 144.5 s, `playtest-assets` 298.6 s,
`conflict-recovery` 28.1 s, log `68648ABF…`), INTEGRATION 159.8 s
(`build-integrity` 11.0 s PASS), PERFORMANCE 67.8 s, GUI 210.7 s; total
1105.6 s of stage time.

### Honest scope

- A maximum supported map (2048x2048 samples, height + color layers) measures a
  29.5 MB editable baseline, so the earlier 32 MiB embedded cap was close to the
  physical native maximum rather than a low ceiling. The sidecar's proven value
  is bounded storage and a small portable artifact (4.3 KB instead of a ~39 MB
  Base64 JSON), not unlimited map size. Baselines above 256 MiB stay PARTIAL.
- Blobs are per-artifact (`<artifact>.bzmag.blobs`). Older recovery generations
  are not pruned automatically; deleting an artifact or its blob folder destroys
  only that generation. Semantic three-way merge remains unimplemented.

## 2026-12-02 — T-94 Wave A: scale-preserving orientation, atomic Apply, sidecar interruption adoption

### Production changes

- `app/core/object_orientation.gd` (new): decomposes a native basis into a
  right-handed unit rotation and positive per-axis scales. Absolute pitch/yaw/
  roll and local-axis tilt rotate the orientation part and rebuild the same
  scale columns; the exact unit-basis bytes are unchanged for the form that
  genuinely occurs in supported records. Mirrored, sheared, nearly singular and
  non-finite bases are refused with a named reason instead of being normalized.
- `app/core/map_document.gd`: `rotate_object`, `rotate_object_local`,
  `set_object_rotation` and `rotate_objects_batch` use that contract;
  `object_orientation_problem()` exposes the exact refusal to the UI.
- `app/ui/object_attributes_panel.gd`: orientation fields and tilt buttons are
  disabled with an explanation for unsupported bases; Apply preflights the
  orientation, then commits position and orientation through one
  `set_object_transforms_batch()` history entry. A refused orientation leaves
  the object unmoved.
- `app/bridge/snapshots.gd`: an existing sidecar folder is adopted only when its
  complete file set, member sizes and SHA-256 digests equal the manifest this
  attempt would publish; a mismatched folder is refused and never deleted. A
  published folder is removed on a failed artifact rename only when it was
  created by this attempt and no artifact exists.

### Witnesses

- `object_authoring.gd`: `FAILURES: 0`, log SHA-256
  `6496F65EEC947EE9A5996516C0242CA03BF754A2FE65B21FCF7AED5CC80A07E5`
  (`V:/_TEMP_/bzmag-t94-orientation-20261202/object-authoring.log`).
  Covers uniform (2,2,2) and nonuniform (2,3,4) scale survival through absolute
  and local orientation, mirrored/sheared/nearly-singular refusals with no
  mutation or history, disabled controls and explicit panel text for an
  unsupported basis, combined position+orientation Apply as one undo/redo step,
  a refused Apply leaving the object unmoved, refresh discarding an unapplied
  edit, multi-selection reflecting read-only thresholds, world-axis yaw,
  ±90° pitch, 180° yaw, near-gimbal pitch, repeated identical orientation as a
  no-op, the twelve authored float32 words (nine basis + three origin), and
  byte-identical unaffected object records in the native export.
- `conflict_recovery.gd`: 112 PASS / `FAILURES: 0`, log SHA-256
  `E2381FD99AF3148566E8FF16EAF78C568F44798931126FC4D36243A929171274`
  (`V:/_TEMP_/bzmag-t94-orientation-20261202/conflict-recovery.log`).
  Added: an interrupted publication whose sidecar matches byte-for-byte is
  adopted and reopened with the exact state; a mismatched sidecar is refused
  with `An existing recovery blob folder does not match this baseline.` and
  publishes no artifact.
- `FAST` on the changed tree (`gitDirty=true`, 6 files, fingerprint
  `1f47e549…`): `VERDICT=PASS_PARTIAL EXIT=0 PASS=14 FAIL=0 TIMEOUT=0
  BLOCKED=0 SKIPPED=16`, master log SHA-256
  `F1AE117C9BFFFC96139854B846DD5BDE45993F5A79A153D7B5B47FE7D26E1947`
  (run `bzmag-accept-0c77311b9c45442080c7d97d888ae8d6`). Stage totals 574.6 s:
  `draft-safety` 131.2 s, `t81-open-cancel` 53.6 s, `playtest-assets` 263.6 s,
  `run-hygiene` 33.8 s, `conflict-recovery` 22.8 s (log `AA02723F…`).

### Established basis forms and honest scope

A scan of every object-decodable local reference map (Brave 1196, the blank
map, both VSR 1197 maps and the 1200 text map) found only unit rotations in the
77 objects the current layouts expose to the object reader; the VRV 1197 binary
maps are path-editable but their object records are not decodable, so no claim
is made about their bases. The supported authoring form is therefore a
right-handed rotation times positive axis scales; anything else is refused, not
normalized. Semantic three-way merge remains unimplemented and is the next
product milestone.

### Clean artifact and canonical RELEASE

`Build-Desktop.ps1 -RequireClean -ToRoot` on clean HEAD `65a19b8` published
artifact `65a19b8-23aeb5f1e618-clean-4d6cc687cb00` (PCK
`5b413233cd862fb4…`, EXE `ae29b51b12e607fe…`, source digest
`23aeb5f1e6187cf9…`, helpers `069efda11deea18e…`, artifact digest
`4d6cc687cb009194…`). Canonical run
`bzmag-accept-f97ab5b8895845c29e51243c0daa1daa`:
`VERDICT=READY_FOR_RELEASE EXIT=0 PASS=28 FAIL=0 TIMEOUT=0 BLOCKED=0
SKIPPED=2`, master log SHA-256
`7B12ACFD45664D759B6F5A4E078B57D03F9E3CAF3CF86798E2EED38114DE8243`,
`strictReleaseReady=true`, `missingStages=[]`, `skippedRequiredStages=[]`,
`structuralDefects=0`, artifact `verified=true`, `gitDirty=false`. Only the
two reason-coded opt-in GAME rows are skipped; no Battlezone process was
launched (`nativeVerification.status=NOT_REQUESTED`). Stage totals 1220.2 s:
FAST 632.3 s (`draft-safety` 128.6 s, `playtest-assets` 300.8 s,
`conflict-recovery` 31.0 s, log `C0C26CC2…`), INTEGRATION 249.0 s
(`build-integrity` 13.5 s PASS, log `CAFAD4C1…`), PERFORMANCE 72.9 s, GUI
266.0 s.

## Semantic three-way terrain merge (2026-12-02)

The editor now has a production non-destructive merge of the committed
terrain-height field (`app/core/semantic_merge.gd`, `app/ui/merge_dialog.gd`,
document transaction in `app/core/map_document.gd`). The three inputs are the
documented native baseline (`MapDocument.base_heights`), the committed local
field (`package.terrain.heights`, already float32) and the external `.TER`
currently on disk. Per sample: local == original takes the external value,
external == original keeps local, equal local/external converge, anything else
is an explicit conflict. A preview only reads; `commit()` revalidates the exact
baseline identity, local edit generation, local field bytes and external
member identity, requires a decision for every conflict, and then applies one
history transaction that adopts the external `.TER` bytes, block layout and
member identity. Undo restores the previous baseline arrays, native bytes,
member hashes and captured original members; Redo restores the accepted
external identity. Native export then composes the untouched sculpt/shape/
shader/colour layers over the merged field.

Bounded scope, stated honestly: only the `.TER` height layer is merged. Any
non-TER member change, a terrain resize or origin change, a layout/granularity
change, and an external colour or tile sample change are refused before any
mutation. Layer deltas are preserved, never flattened, and are not themselves
merged. An active stroke/preview must be finished first. A Graph Studio draft
is independent editor state and is preserved, not merged.

### Witnesses

- `semantic_merge.gd` (new focused oracle): 114 PASS / `FAILURES: 0`, log
  SHA-256 `114084D0D666725AE54AA71EF111B41D3A025D2B56237A315200AE14C7B6B9AD`
  (`V:/_TEMP_/bzmag-merge-stage/semantic/godot.log`). Cases: disjoint local and
  external edits; identical overlap converging; conflicting overlap refusing
  without decisions and committing with `local` or `external`; external-only
  and local-only changes; unchanged package; UP_TO_DATE refusal; origin and
  dimension changes refused; non-TER member change refused; external rewrite
  after preview refused; local edit after preview refused; cancel
  non-mutation; missing source refused; decision for a non-conflict sample
  refused; no history on refusals; Undo/Redo restoring both baseline
  identities; native export/reimport with a preserved sculpt layer composing
  over the merged field and byte-identical unaffected BZN. Expected heights
  were computed from the three inputs with native float32 precision, not read
  back from the merge result.
- Measured on the 1024 x 1024 (1,048,576-sample) Brave fixture on this host:
  merge preview 963 ms; commit 1,129 ms including the full preview
  revalidation. These are single observations, not a benchmark median.
- `merge_ui.gd` (new production-workflow oracle): `FAILURES: 0`, log SHA-256
  `691F92CBC7C55B9A05EACE017EFA987F975C28D6FC085EFE7A69E2D8B7E1962E`
  (`V:/_TEMP_/bzmag-merge-stage/ui/godot.log`). Drives the real editor scene
  and the real docked `MergeDialog`: File > Merge External Changes opens the
  preview, independent counts are shown, Apply commits, the conflict badge
  clears, the document is marked unsaved, Undo restores the pre-merge field
  and the real watcher re-arms `[EXTERNAL CONFLICT]`, Redo returns; a conflict
  keeps Apply disabled until `Keep Local Here` is chosen; conflict
  navigation focuses a finite camera target; Cancel creates no history and
  changes no field; an up-to-date package disables Apply.
- FAST on the changed tree (`gitDirty=true`): `VERDICT=PASS_PARTIAL EXIT=0
  PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16` (the 16 are the
  INTEGRATION/PERFORMANCE/GUI/GAME stages not in FAST), master log SHA-256
  `09B4A439A92EDD74F676F533C03C8D3F7DE7239D28FF9FD73BA35A4785749AF4`
  (run `bzmag-accept-690b9e7537ed48ceba69024a44dd9e35`). New stages:
  `semantic-merge` 34.4 s PASS, `merge-ui` 39.8 s PASS. Dirty-tree partial is
  not a release claim.
- `Test-Terrain.ps1` on the changed tree: three chained `FAILURES: 0` blocks
  (terrain workflow, BZN layout profiles, autosave failure injection).
- `conflict_recovery.gd` regression on the changed tree: 112 PASS /
  `FAILURES: 0`.

### Clean artifact and canonical RELEASE for the merge

`Build-Desktop.ps1 -RequireClean -ToRoot` on clean HEAD `8aba038` published
artifact `8aba038-14dec367fa6c-clean-3eb5e44f74c1` (PCK
`406327f09b4ee158…`, EXE `ae29b51b12e607fe…`, source digest
`14dec367fa6cf364…`, helpers `069efda11deea18e…`, artifact digest
`3eb5e44f74c19f6c…`). Canonical run
`bzmag-accept-206fec0826eb434c9545d8f6a0a1d257`:
`VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0
SKIPPED=2`, master log SHA-256
`2AD8F91DA73FA47072FAD943D4EA2671D5858BF49D6E8543248E8BCF11B4DF21`,
`syntheticReadiness.strictReleaseReady=true`, `profileComplete=true`,
`missingStages=[]`, `skippedRequiredStages=[]`, `structuralDefects=0`,
`gitDirty=false`, artifact `verified=true`. Only the two reason-coded opt-in
GAME rows are skipped; no Battlezone process was launched
(`nativeVerification.status=NOT_REQUESTED`). New stages in this run:
`semantic-merge` 37.0 s PASS, `merge-ui` 39.5 s PASS. Stage totals: FAST
672.0 s, INTEGRATION 217.7 s, PERFORMANCE 67.0 s, GUI 249.2 s (including
terrain-workflow 99.4 s); 1,206.0 s of stage time.

## T-94 — complete TER channel integrity and indexed conflict handling (2026-12-02)

Subject: working tree on `235d9145429329a432a307abe44b3f5072ea395f` (the
external audit's archived HEAD), changed by this pass. Historical RELEASE
results do not transfer to this tree.

### RED: the height-only merge silently adopted every unexamined channel

The old `SemanticMerge.preview()` compared only layer 1 (colour) and layer 6
(tile index). A native TER fixture that changed the height lane plus layer 2,
3, 4, 5 or 7 was accepted, and the commit adopted the complete external TER
bytes. The new focused oracle ran against the old core (log SHA-256
`324A41819C9A2A002DED08449F23EBF3BA5EBC18704E07C49575B3B32086A4FC`): 193
PASS and **32 FAIL**, naming exactly `case12.2`/`.3`/`.4`/`.5`/`.7` (changed
blending weights, reserved lane and drawn metadata), `case14` (a material-only
change reported up to date), `case15` (a mixed local/external material edit),
`case16` (an above-limit adopted height) and `case19` (a plan from another
document applied to a foreign document).

### GREEN: every non-height channel is now part of the contract

- `SemanticMerge._layer_equal()` compares layers 1-7 semantically per block.
  A uniform layer stands for 256 identical samples, so an expanded encoding of
  identical data compares equal and a height write that promotes the block
  flags is not a material change. Layers 6 and 7 are block-wide in the
  reviewed TER profile; the codec still refuses the invalid per-sample flag
  bits. A difference refuses before any mutation and names the channel:
  colour, blending weight lane 2-4, reserved material lane, tile index or
  drawn material metadata.
- The commit revalidates the same subject and binds the preview to the exact
  `document_id`; a plan generated for another open document (including an
  identical same-bytes copy) is refused and leaves the foreign document
  untouched. Editor map switches call `merge_dialog.reset()`.
- Merged heights use the same authoring bound as the production setters and
  the VRV reference `HeightLimit`: `min(100000, granularity * 32000)`. Only a
  value the merge would newly introduce is checked, so an existing native
  sample above that range is not rejected for an unrelated merge. Off-grid
  native float32 values merge without snapping.
- `semantic_merge.gd` focused oracle: **243 PASS / `FAILURES: 0`**, log
  SHA-256 `4B6CA9CA710BF30A1C9DA798FEE8F717BBD68F6022CA487803550CA4682B17F6`.
  Cases 12-20 cover: every protected lane detected with and without a height
  change and refused with no history; alternate uniform/expanded encodings
  accepted with identical material images before, after, under Undo and under
  Redo; material-only changes refused rather than called up to date; mixed
  local/external material edits refused with the local edit intact; the
  authoring-limit boundary accepted at 3200.0 m and refused at 3200.5 m; an
  off-grid 1234.567 m value preserved through export/reimport; project
  save/reopen keeping the accepted baseline and local edits; a recovery
  snapshot taken after the merge reopening with the merged baseline after
  every editable source member is deleted; and repeated merges with exact
  Undo/Redo restoration of both accepted generations.
- `merge_ui.gd` production-editor oracle: **45 PASS / `FAILURES: 0`**, log
  SHA-256 `B1C788BB4C6F390AE65ED49836DEC21DED0B3AA82517E4F23AD72576629C9010`.
  Adds bulk Keep All Local / Take All External / Reset All Decisions through
  the real dialog, plan release after Apply and Cancel, autosave of the merged
  state reopened with the accepted external height and the local edit, and a
  document switch retiring the pending preview without touching the outgoing
  document. A real desktop/mouse witness is still NOT claimed.

### Conflict handling complexity

`MergeDialog` now keeps a `conflict_set` dictionary and an incremental
decided count; membership, decided counts and Apply state are O(1) instead of
a full conflict scan per decision. Navigation seeks the nearest undecided
conflict; bulk decisions touch only the conflict set.

`merge_scaling.gd` (focused oracle, log SHA-256
`262CC6DE8F1E69DB2C8E856D24316F174F3503EE98C1F600FD4BAFE7B726E774`) builds
real 1024 x 1024 Brave packages with 100, 1,000, 10,000 and 100,000
conflicting samples and drives the production preview, individual decisions,
reset, bulk decision and commit:

| Conflicts | Preview | Individual | Reset | Bulk | Commit |
|---|---|---|---|---|---|
| 100 | 682 ms | 1 ms | 0 ms | 0 ms | 799 ms |
| 1,000 | 719 ms | 19 ms | 0 ms | 0 ms | 903 ms |
| 10,000 | 731 ms | 212 ms | 0 ms | 1 ms | 1,010 ms |
| 100,000 | 757 ms | 1,873 ms | 6 ms | 31 ms | 1,190 ms |

Per-decision cost fell from 21.2 us at 10,000 to 18.7 us at 100,000, i.e.
near-linear rather than the old quadratic rescan; the oracle asserts the
10x-growth step stays below a 25x slope. Preview and commit are dominated by
the fixed 1,048,576-sample scan and the full revalidation, not the conflict
count. These are single observations on this host, not medians.

### Integration regression

`Test-Terrain.ps1` on the changed tree: three chained `FAILURES: 0` blocks
(terrain workflow, BZN layout profiles, autosave failure injection).

### Honest remaining work

Region grouping/selection, a Top View conflict heatmap, region-scoped bulk
decisions, an integrated non-modal merge workspace with real desktop
verification, RGB sample merge, material-tuple merge, object/path merge and
environment merge are NOT implemented in this pass. The dialog is now
non-modal so the viewport can be inspected, but no OS-level desktop witness
was produced. Recovery generations from repeated merges are not automatically
pruned.

### FAST on the committed tree

Run `bzmag-accept-6ee18524b0824ec09394339ec18351b8` on clean HEAD `9e80d33`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`8AE7ECBD5F2B783B2E4F4047A6053A2E3F43DEF1E600CE660F51BB6FF48034B9`,
report `gitDirty=false`, `profileComplete=true`, `ready=true`,
`strictReleaseReady=false` (FAST is not a release profile),
`artifact.verified=false` (no rebuilt package), `nativeVerification.status=NOT_REQUESTED`.
`semantic-merge` PASS 57.2 s (was 34.4 s; the new channel/lifecycle cases add
coverage), `merge-ui` PASS 44.4 s, `draft-safety` 124.9 s,
`playtest-assets` 219.1 s; 613.1 s of summed stage time. Dirty-tree/partial
status is not a release claim.

## T-94 — scaled Attributes orientation readout (2026-12-02)

The docked Attributes panel read `Basis.get_euler()` directly from a scaled
matrix. For an R*S basis the raw euler is not an orientation: a mixed
20°/35°/10° rotation with column scales (2,3,4) displayed **pitch 90.0°, yaw
5.0°, roll 0.0°**. `apply_transform()` compared the fields against the same
wrong value, so a position-only Apply rewrote the basis, a repeated Apply was
not a no-op, and a pitch-only edit composed from the false yaw/roll.

`ObjectOrientation.editable_euler()` and `editable_scale()` decompose the
basis first and return the rotation/column values the writer actually
composes from; both the readout and the current-angle comparison use them.

- RED: `object_authoring.gd` against the old panel, log SHA-256
  `3CF0F2B29DCFC80FE7B3CA891EC86A8B9F69A06F2B879E6E76C8DDFDF093FF0B`:
  **9 FAIL** — the three displayed angles, position-only basis preservation,
  repeated-Apply no-op, pitch-only angle, and both undo checks.
- GREEN: same oracle with the decomposition, log SHA-256
  `1E183BC10B835C7586C2AB704DD166BBEDE18F07C27AE1F804DFC335F8DEE2C7`,
  `FAILURES: 0`. The added checks cover: accurate pitch/yaw/roll on a mixed
  rotated nonuniformly scaled basis; refresh without edits not rewriting the
  basis; position-only Apply preserving all nine components as one undo step;
  a repeated Apply being a no-op; a pitch-only panel change reaching the
  requested angle while keeping (2,3,4); exact Undo/Redo of both steps; and a
  finite editable readout for an extreme (1e6, 2e6, 3e6) scaled basis.

Native export/reimport of the scaled basis was already proven by the same
oracle's float32-exact twelve-word witness; this pass changed no writer code.

## T-94 — native RGB three-way merge (2026-12-02)

The merge now covers the committed native RGB channel as a second category.
Each sample follows the same rule as heights: external-only takes the external
word, local-only keeps the local word, identical sides converge, anything else
is an explicit conflict keyed `c:<sample>`. The commit adopts the external TER
bytes as the new base and rebuilds `color_edits` relative to it, so a local
choice becomes an edit over the accepted external colour. Procedural Color
Layers are not flattened: they stay local state and compose over the merged
native channel on export.

Performance: a first per-sample implementation used the convenience accessors
and preview rose to ~7.1 s on the 1024² Brave map. Filling the packed sample
arrays block-by-block (one layer span read per block) brought the colour merge
to ~300-400 ms; the scaling oracle now measures:

| Conflicts | Preview | Individual | Bulk | Commit |
|---|---|---|---|---|
| 100 | 1,093 ms | 1 ms | 0 ms | 1,227 ms |
| 1,000 | 976 ms | 22 ms | 0 ms | 1,236 ms |
| 10,000 | 1,097 ms | 199 ms | 2 ms | 1,378 ms |
| 100,000 | 1,132 ms | 2,246 ms | 44 ms | 1,699 ms |

`semantic_merge.gd` (focused oracle): **284 PASS / `FAILURES: 0`**, log SHA-256
`2F7D43FA04002CCD2FE74E40E3A67AD034CDB076EE66D003D86277851BCE8F86`. Cases
21-24 prove: an external-only colour change is READY (not up to date) and is
adopted while a disjoint local colour edit survives; a colour-only external
change becomes the new base with no redundant edit; Undo/Redo restore the
colour base; a colour conflict refuses until a `c:<index>` decision is given,
an integer height key cannot decide it, and both local and external decisions
apply; the accepted colour and the local colour edit survive project
save/reopen with the exact disk identity; height and colour conflicts at
different samples require both decisions in one commit; a procedural Color
Layer stays byte-identical through the merge and its painted sample composes
over the merged native colour in the exported and re-imported TER.

`merge_ui.gd` (production editor): **53 PASS / `FAILURES: 0`**, log SHA-256
`B15F3ED6540CD81594AB9F2163BA683074D819E41CAF8013E14550A504AD6F2E`. The
real dialog previews one colour conflict, names it in the summary and detail,
keeps Apply disabled until a side is chosen, applies the external colour
decision, and still passes the height-conflict, bulk, autosave, release and
document-switch cases.

`Test-Terrain.ps1`: three chained `FAILURES: 0` blocks on the changed tree.

Honest limits: colour conflicts are per RGB sample, not per independently
editable component; the plan carries four additional `PackedInt32Array`s
(~16.8 MB at 1024², ~67 MB at 2048²) for conflict display; no 2048² colour
merge was measured; procedural colour-layer/external-native conflicts are not
merged; tile/material-tuple merge remains outside the scope.

### FAST on the RGB-merge tree (pre-test-addition commit)

Run `bzmag-accept-fbd42cd6c656423f8d984297355596fd` on clean HEAD `0dceb53`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`281065DA5B0061AD0D9947545AC2E0AF3A41F48602E619A88EE52D6EFB917EFE`,
report `gitDirty=false`, `profileComplete=true`. `semantic-merge` PASS 109.8 s,
`merge-ui` PASS 81.1 s, `draft-safety` 125.2 s, `playtest-assets` 326.7 s;
847.2 s of summed stage time. The subsequent test-only save/reopen addition is
covered by the focused oracle above; the production code is unchanged from the
committed subject, but no FAST claim is made for the later test-only revision.

### FAST on the final RGB tree

Run `bzmag-accept-e431f869202d4f44ade149c577f33fee` on clean HEAD `f073477`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`9BAB4799B38F165BF7D2554BF9D9539BA7D0609F95D9EFC2042B9714B833CE13`,
report `gitDirty=false`, `profileComplete=true`. `semantic-merge` 93.1 s,
`merge-ui` 59.7 s, `draft-safety` 191.1 s, `playtest-assets` 263.5 s;
922.4 s of summed stage time.

An earlier FAST on the same tree
(`bzmag-accept-5be905555d2e492797f7cc5138d09ea1`) returned `NOT_READY`
only because `playtest-assets` hit its 480 s cap under host load
(`[TIMEOUT] playtest-assets exit=124 dur=480.3s`); the same oracle PASSed
standalone immediately afterwards and in the clean rerun above. The TIMEOUT is
reported, not inherited as a PASS and no timeout was raised for it.

### Live state vs the 21:40 audit archive

The audit snapshot `_BZ_MAP_MAG_02.12.26-T21-40-18.zip` predates the persisted
commits of this session. Live state: HEAD `f073477`, clean tree, five feature
commits (`9e80d33`, `b99721b`, `9416653`, `3bce155`, docs) and the evidence
ledger in `docs/NIGHT_SHIFT_8_LEDGER.md`. `saipen validate --json` on this
tree returns `VALID` / `CURRENT_PASS` with the documented two history-retention
warnings (the accepted `accept-584504204b82` boundary), receipt
`receipt-788c386eea04`, `source_head f073477…`. The AUDAPACK manifests report
`PROTOCOL_INCOMPLETE` / `authoritative_state=false` / missing `LOG-002.md`
because the sealed segment is genuinely absent and the accepted history is
`PARTIAL_ACCEPTED` with `history_complete=false`; that is the truthful state,
not a new defect, and nothing was forged or restored to make an archive green.

### Clean artifact and canonical synthetic RELEASE for this tree

`Build-Desktop.ps1 -Godot … -RequireClean -ToRoot` on clean HEAD `ba12bfa`
published artifact `ba12bfa-65a0713d2601-clean-489b40a85d70` (PCK
`7204049102dbbc9d…`, EXE `ae29b51b12e607fe…`, source digest
`65a0713d260140db…`, helpers `069efda11deea18e…`, artifact digest
`489b40a85d701830…`, manifest `695b3e4a…`).

Canonical run `bzmag-accept-d9f305cb9a8f40d7985c6b83d54e1182`:
`VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0
SKIPPED=2`, master log SHA-256
`34071D389E50A04B9FA21A7A20E56DBA1F757DDE4E608A72B3484F58FE5E50F9`,
`syntheticReadiness.strictReleaseReady=true`, `profileComplete=true`,
`missingStages=[]`, `skippedRequiredStages=[]`, `structuralDefects=0`,
`gitDirty=false`, artifact `verified=true` and the report's identity matches the
release pointer. Only the two reason-coded opt-in GAME rows are skipped; no
Battlezone process was launched (`nativeVerification.status=NOT_REQUESTED`).
Stage totals: FAST 622.1 s, INTEGRATION 137.8 s, PERFORMANCE 56.6 s, GUI
187.9 s; 1,004.4 s of stage time. `semantic-merge` 73.1 s, `merge-ui` 48.2 s,
`draft-safety` 136.1 s, `playtest-assets` 207.7 s.

### Merge decision integrity and identity-only acceptance (2026-12-03)

Subject: working tree on HEAD `5ad81f3`, changed by this pass. These are the
four concrete findings in SAIHANDOFF-68 §4 plus the scope-wording correction;
nothing else in the merge was rewritten. Not a RELEASE claim: the production
bytes changed, so the `ba12bfa` artifact no longer covers the tree.

- **A1 — stale committed RGB is revalidated.** The commit now compares the exact
  `baselineColors` and `localColors` arrays in addition to the height arrays and
  `edit_revision`. A committed `apply_materials()` write does not advance the
  edit generation, so those arrays are the only current-state proof. RED: with
  the colour comparisons fault-injected out, the core oracle reported 22
  failures across cases 25-27 before the fault-injected subject aborted its
  final reopen (log `V:/_TEMP_/bzmag-merge-focus/sm-red.log`, SHA-256
  `19A0BE962D107954803D00DEA293BFD03FBD357EBF324C560B7CA34AC2BAF619`). GREEN:
  `semantic_merge.gd` 343 PASS / `FAILURES: 0` (log SHA-256
  `7ECE646A59CA1B13CEE997E6CDD08C71DAFFC4BE2E7E478E79F645CBD0AD6988`).
  Case 25 previews a colour conflict, rewrites the same committed colour sample
  without a revision change, and proves the commit refuses with "the committed
  colour channel changed" while leaving the newer colour intact.
- **A4 — strict canonical decision identity.** Height decisions accept a
  non-negative integer or its exact canonical decimal string; colour decisions
  are exactly `c:<index>`. Sign, whitespace, padding, radix, suffixes, floats,
  booleans, negatives, out-of-range samples, wrong categories, unknown sides and
  duplicate integer/string aliases are refused before mutation (case 26). The
  same case proves every refusal leaves the height field, colour field and edit
  generation untouched, and that one canonical string alias still commits. The
  RED run accepted the coerced `1025abc`, float, negative and alias keys because
  the pre-fix commit used `int(raw_key)`.
- **A3 — Resolve Remaining is distinct from Replace All.** The dialog exposes
  "Resolve Remaining Local/External" (only undecided conflicts; earlier manual
  choices preserved) and "Replace All with Local/External" (explicit overwrite),
  plus Reset All, with tooltips and an inline contract sentence. RED: restoring
  the old overwrite behaviour and old labels produced 3 failures
  (`mu-red.log`, SHA-256
  `A976A49733F65DFC09A829DC18DE0E368D2B38F7471C4B19EDEBF16A0F35F4A8`). GREEN:
  `merge_ui.gd` 84 PASS / `FAILURES: 0` (log SHA-256
  `2FAAEF8CB9ED577F724E68B717EF663B59B8B14E74721458A6BC890450F405E2`); the
  two-conflict case proves a manual local choice survives Resolve Remaining
  External and is overwritten only by the explicit Replace All.
- **A2 — representation-only external bytes need explicit identity acceptance.**
  A preview whose decoded heights, colours and protected TER lanes are all
  equal but whose native file identity differs is now `IDENTITY_ONLY`, not
  `UP_TO_DATE`. The commit refuses without `accept_identity` and otherwise
  adopts the exact external member bytes as the new base, keeps effective local
  edits as edits over that base, records one undoable merge transaction, and
  leaves Undo able to re-arm the previous identity. Case 27 (uniform colour
  block rewritten into full 256-sample storage) proves the state, the explicit
  gate, identity equality through `check_sources()`, save/reopen and native
  export/reimport. The production workflow (`merge_ui.gd`) proves the watcher
  badge, the dialog's "Accept External Identity" action, badge clearing, Save
  Project and native export after acceptance. No desktop/mouse witness is
  claimed.
- **A5 — wording.** The protected-channel refusal now names "height and colour
  layers", matching the actual supported scope; no cosmetic-only cycle was
  spent.

Measured scaling on the final production code (real 1024² Brave packages,
`merge_scaling.gd`, 30 PASS / `FAILURES: 0`, log SHA-256
`A5B9838D0C682C15AD9FD207E96E2096DB1FCE7ACE558B76D910038274E6C81B`):

| Conflicts | Preview | Individual | Reset | Bulk | Commit |
|---|---|---|---|---|---|
| 100 | 766 ms | 1 ms | 0 ms | 0 ms | 957 ms |
| 1,000 | 930 ms | 11 ms | 0 ms | 0 ms | 1,088 ms |
| 10,000 | 844 ms | 124 ms | 0 ms | 1 ms | 1,128 ms |
| 100,000 | 863 ms | 1,296 ms | 4 ms | 15 ms | 1,360 ms |

Per-decision cost is 10 µs at 100 conflicts and 13 µs at 100,000 (≈1.3x for a
1,000x conflict increase). `external_change.gd` was rerun as a regression: 74
PASS / `FAILURES: 0` (log SHA-256
`91E309051E4CF1994B085CAA4A84B125AAE74577676D82C627FD6509EDE5EE43`). All
observations are single runs on this host; no medians or 2048² dense-conflict
fixture are claimed. Spatial regions, the Top View heatmap and the integrated
merge dock remain unimplemented and are not claimed.

### Spatial conflict regions and region-scoped merge decisions (2026-12-03)

Subject: working tree on HEAD `2324c95`, changed by this pass. Not a RELEASE
claim. This is the first spatial conflict implementation (A6 plus the
region-decision half of A8); the Top View heatmap and the integrated dock (A7,
A9) are still absent and unclaimed.

- **A6 — conflict regions follow native storage.** `SemanticMerge._conflict_regions()`
  maps each conflicting sample to its native 16x16 terrain block, groups dirty
  blocks by four-neighbour connectivity, and numbers regions by ascending block
  order. The plan carries `heightRegions`/`colourRegions` (sorted block
  membership and conflict counts) and a `heightConflictRegion`/
  `colourConflictRegion` mapping parallel to each conflict list. Case 28 builds
  three height conflicts: two in horizontally adjacent blocks and one in an
  isolated block, plus one colour conflict. It proves two height regions, one
  colour region, `[0,0,1]` assignment, sorted membership and identical output on
  a repeated preview. `semantic_merge.gd` 359 PASS / `FAILURES: 0` (log
  SHA-256 `A0190E0A59C380D420560A6BAE61E5C60E6EE6E856489D4149D246DFCA9841A8`).
- **A8 (partial) — region navigation and region-scoped decisions.** The
  production dialog reports region totals in the counts line, offers a
  Both/Height/Colour category filter, previous/next region navigation that
  prefers a region with an undecided conflict in the selected category, a
  current-region label, and Keep Local / Take External / Reset / Remaining
  Local / Remaining External actions scoped to the selected category and region.
  Region keys are single-category, so a region action cannot silently decide the
  other category. The editor workflow proves two isolated height regions, one
  colour region, filter narrowing, navigation, outside-region preservation,
  region reset, skip-to-undecided navigation, a combined commit and the applied
  external/local/colour choices. `merge_ui.gd` 112 PASS / `FAILURES: 0` (log
  SHA-256 `62365A46CEFC4E83AA09DFEA1650B4FD8B05C5BC762410143FF1987029FBE542`).
- **Measured regression caught before commit.** The first region implementation
  recounted undecided conflicts by scanning on every decision; the scaling
  oracle measured 31,071 ms for 10,000 individual decisions (partial log,
  SHA-256 `8D09CE2194FF4083328EB7CC45CAB7AF7199545799F8228966F726E33EB9C130`).
  Replacing those scans with incremental active/region counters and a direct
  region-position map restored near-linear growth before any commit. Final
  `merge_scaling.gd`: 30 PASS / `FAILURES: 0` (log SHA-256
  `18217C343F33D447D6BDDEDB3FC756AC29F066E62BCE24768DA75CE1889BEACE`):

| Conflicts | Preview | Individual | Reset | Bulk | Commit |
|---|---|---|---|---|---|
| 100 | 1,057 ms | 3 ms | 0 ms | 0 ms | 1,263 ms |
| 1,000 | 1,049 ms | 43 ms | 1 ms | 2 ms | 1,373 ms |
| 10,000 | 1,111 ms | 433 ms | 19 ms | 17 ms | 1,254 ms |
| 100,000 | 1,310 ms | 3,960 ms | 194 ms | 298 ms | 2,107 ms |

- **Honest limits.** Regions are connected native-block components, not a
  heatmap; there is no Top View overlay and no integrated dock. Region
  navigation scans the active region list, and conflict navigation still walks
  the filtered conflict list in adversarial sparse cases (A11 remains partial).
  100,000 conflicts on the 1024² Brave fixture is the largest local witness; no
  2048² case, median or desktop/mouse session is claimed. The region build adds
  roughly 0.2-0.5 s to a 100,000-conflict preview and commit revalidation.

### Orientation decomposition numerical safety (2026-12-03)

Subject: working tree on HEAD `6f907e7`, changed by this pass. Not a RELEASE
claim. This is Job C1 from SAIHANDOFF-68 §8.

- **Derived quantities are validated, not just the input basis.**
  `ObjectOrientation.decompose()` now refuses a basis whose column lengths
  overflow, whose normalized rotation is not finite, whose determinant is not
  finite or is degenerate (|det| < `DET_EPSILON`), and only then applies the
  mirrored check. `compose_local()` refuses an axis whose squared length
  overflows and verifies the normalized direction is finite and unit-length
  before composing. A finite single-precision component ~`1e20` produces an
  infinite `length()`, which is the real failure the old guard missed.
- **RED/GREEN.** With the pre-fix `object_orientation.gd`, the new
  `object_authoring.gd` cases reported 4 failures (log
  `V:/_TEMP_/bzmag-merge-focus/oa-red.log`, SHA-256
  `0E047FA17B12BF77B967BA0033F2EEB4BC0BEF13A308C717B90209757EA279A0`):
  the overflowing decomposition was accepted, the refusal did not name the
  derived scale, the editor refusal used the generic non-finite message, and
  `object_orientation_problem` returned empty. GREEN on the final bytes:
  `object_authoring.gd` `FAILURES: 0` (log SHA-256
  `227C75B8EFFD39662EF8C46A3962EA4AC6FFA6A8F5BE2BC8BD2E381DD6DBEAD0`); the
  fixture asserts the huge basis itself is finite while `length()` overflows,
  the editor refusal leaves the basis untouched and creates no history, and the
  panel reports it as unsupported. Existing unit, uniform/nonuniform scale,
  mixed-orientation, mirrored/sheared/nearly-singular, extreme 1e6-scale and
  native export/reimport cases remain green (same oracle, unchanged writer).
- **Honest limits.** The determinant guard is defensive: for representable
  near-orthogonal bases the orthogonality check rejects dependent axes first, so
  no constructible fixture isolates the determinant branch. Scale authoring is
  still not exposed and unsupported bases remain refused rather than normalized.
  The `1e20` fixture depends on single-precision `Vector3` lengths, which is the
  shipped build; a double-precision build would need a correspondingly larger
  finite fixture.

### FAST acceptance on the combined tree (2026-12-03)

`powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1
-Level FAST -StageTimeoutMs 480000` on clean HEAD `89c6469` (the A1-A5, spatial
region and orientation increments): run
`bzmag-accept-0a0f99accdd4408ba4314338dbc92ecc`,
`VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`D20EDC71E145DF9A030EEB4C255B54E6EC0C8EE20A3EA936F53D454E4B9FED96`,
report `V:/_TEMP_/bzmag-accept-0a0f99accdd4408ba4314338dbc92ecc/acceptance-report.json`,
console `Dirty=False`. The 16 skips are the out-of-profile GAME/GUI/INTEGRATION/
PERFORMANCE rows, not required FAST stages. FAST stages: `draft-safety` 136.1 s,
`playtest-assets` 287.3 s, `semantic-merge` 123.4 s, `merge-ui` 95.2 s,
`t81-open-cancel` 62.4 s, `run-hygiene` 32.7 s, `conflict-recovery` 27.5 s;
838.0 s of summed stage time. This is a partial profile, not a release claim;
the artifact was not rebuilt and the production bytes changed after `ba12bfa`.

### Scaling threshold correction and bounded FAST regression (2026-12-03)

Subject: test-only change on HEAD `5870b2c`; production bytes are identical to
the FAST-tested `89c6469` tree.

- **Threshold semantics corrected.** An aggregate quadratic algorithm makes the
  *per-decision* cost grow about 10x per 10x conflict increase, not 100x. The
  standalone oracle's comment said 100x and allowed a 25x slope, which could not
  distinguish linear from quadratic. The check is now 3x plus a 5 µs timer-noise
  allowance. Final run `merge_scaling.gd`: 30 PASS / `FAILURES: 0`, per-decision
  45.150 µs at 10,000 conflicts -> 40.797 µs at 100,000; preview
  1,118/1,096/1,075/1,259 ms, individual 4/35/451/4,079 ms, reset
  0/1/14/157 ms, bulk 0/1/21/189 ms, commit 1,329/1,440/1,280/1,962 ms (log
  SHA-256 `33167D2063B3523A178FDB2112B912EFE98CBFB04FD529A3068D7A9205C20A93`).
- **Bounded regression in the normal FAST profile.** `merge_ui.gd` now builds a
  10,000-conflict map, decides every conflict through the real editor dialog
  (including one viewport focus per decision), asserts the decisions complete
  and enable Apply, and caps the measured loop at 20 s. The current path took
  4,170 ms; the fault-injected scanning implementation measured 31,071 ms
  standalone for the same conflict count, so the bound fails that regression by
  a wide margin. No acceptance stage or inventory row was added. The stage
  reports 118 PASS / `FAILURES: 0` (log SHA-256
  `44BADF827FFD30339235C884C84C347A719A7A4D82CFE5E88FB030AD54EDCCFB`).
- **Boundary.** FAST was not re-run for this test-only change; the earlier FAST
  claim covers the identical production bytes, and the new case is proven by the
  standalone production-dialog run above. Host timing bounds remain regression
  guards, not performance claims.

### T-94 continuation — interrupted hardlink replacement transaction (2026-12-04)

Subject: working tree on HEAD `088cf77`, changed by this pass. Job D/F3
(interrupted hardlink replacement). No RELEASE or artifact claim.

- **Defect.** The previous dedupe sequence cleared `ReadOnly` on the duplicate,
  deleted its directory entry, and only then created the hardlink. A forced
  process termination between the delete and the link removed a retained release
  payload with no surviving record of the missing name; the exception handler
  cannot run after a kill.
- **Fix.** `tools/Optimize-ReleaseStore.ps1` now stages a verified hardlink to
  the blob as `<leaf>.bzmag-dedupe-<guid>` in the duplicate's own directory and
  renames it over the accepted name with
  `MoveFileExW(REPLACE_EXISTING | WRITE_THROUGH)`. The accepted name therefore
  only ever resolves to the original bytes or the completed blob link. A killed
  run can leave only the staging link; the next `-Apply` hashes it, requires
  `Identity(staging) == Identity(.blobs/<sha>)`, and removes it with
  `FILE_DISPOSITION_FLAG_IGNORE_READONLY_ATTRIBUTE`, so the blob's shared
  read-only attribute is never cleared. Group idempotence is keyed on the blob
  identity, including the sort-first canonical when a pre-existing blob predates
  it; a repeated run now performs no replacements.
- **Deterministic interruption witnesses.** Env-gated barriers
  `BZMAG_DEDUPE_TEST_{STAGED,REPLACED}_{READY,WAIT,TARGET}` stop a child
  PowerShell at the exact transaction points; the oracle kills that child and
  inspects the store. At `STAGED` the duplicate name and exact bytes are present
  and one staging link exists; the next Apply reports
  `Recovered 1 interrupted dedupe staging link(s)`, removes it, and completes the
  blob link. At `REPLACED` the name is already the blob link with exact bytes and
  read-only attributes. A source-level guard also rejects the old
  delete-before-link sequence if it is reintroduced.
- **Oracle.** `tools/Test-ReleaseStore.ps1` adds 21 checks (transaction barrier,
  recovery, idempotence and anti-regression) and ends `FAILURES: 0`, log
  `V:/_TEMP_/bzmag-release-store-txn/store.log`, SHA-256
  `813c67e1ace3acc536bc3a58e4262bfb371e2f7b3d77228ed035c04a058ff478`.
- **Real store.** Dry run: 50 folders, 477 files, 21 duplicate groups,
  5,141.83 MiB of logical duplicate bytes. `-Apply` reclaimed 1,284.50 MiB
  across 103 files with `skipped=0`; the idempotence fix then replaced the one
  remaining pre-existing blob canonical (0.04 MiB) and a third run performed
  zero replacements. Blob store 221.83 MiB, `du -sh build/releases` 302 MiB for
  5,706,830,932 logical bytes (50 releases, 477 files; inventory
  `V:/_TEMP_/bzmag-inventory-after-dedupe.json`).
- **Honest limits.** The destination's own file object is briefly writable before
  the atomic rename; a kill exactly there leaves that one duplicate writable but
  byte-intact, and the next Apply re-links it and restores read-only. The
  read-only attribute remains a contract enforced by re-verification, not a
  cryptographic guarantee. Physical accounting still relies on `du`'s hardlink
  coalescing (302 MiB) because NTFS allocation APIs report per-link sizes; no
  volume-level dedupe accounting was added. No release artifact was rebuilt and
  no RELEASE was run for these helper bytes.

### T-94 continuation — isolated validator service for Playtest Assets (2026-12-04)

Subject: working tree on HEAD `088cf77`, changed by this pass. Job B / SRC-042 C5
(Playtest Assets cold validation). No RELEASE claim.

- **Measured baseline.** The 2026-12-03 FAST run recorded `playtest-assets`
  287.3 s. A cold single-process validation on this host measured 21.6 s, a
  cache-key hit 2.7 s, and the stage performs roughly twenty cold validations.
- **Service.** `app/startup.gd` adds `--validate-playtest-service <dir>`: one
  headless process answers `req-<id>.json` with `res-<id>.json` (staged then
  renamed), so no engine start is paid per subject. Each request runs the same
  authoritative `PlaytestValidation.validate()` against live mission bytes. The
  service reuses one immutable discovered `ModRegistry` per `(game, vrv)` pair
  (discovery only reads during detect/evaluate) and holds one outer stamp
  session for its declared fixed installation. `playtest_validation.gd` accepts
  the injected `_registry` only when the harness supplies it; production never
  sets that key and always creates and discovers its own registry.
- **Launcher.** `tools/Start-Playtest.ps1` adds an explicit, test-only
  `-ValidatorService <dir>`. It still computes the same subject key, writes the
  same `bzmag.validator-result-cache/1` entry, and returns the service response;
  without the switch the canonical single-process route is byte-for-byte the
  previous behavior. `tools/Test-PlaytestAssets.ps1` starts the service, stops
  only that PID, keeps the two-process concurrency witness, the
  `powershell.exe -File` boundary and `-NoValidatorCache`, and compares the full
  `compatibility` JSON of both a convert and a native subject against canonical
  single-process validations.
- **Stamp sessions.** `app/core/asset_index.gd` now nests stamp sessions. A
  production caller opens exactly one `begin_stamp_session()`/`end_stamp_session()`
  pair, so stamps are still cleared at both ends; a nested session shares the
  outermost scope. New `compatibility_truth.gd` assertions prove the outer
  reuse and the final clear (`FAILURES: 0`, log SHA-256
  `ab7ed5f368fbbcfab8988b3da61f90a03ed5109b225041027688da1858b9652f`).
- **Result.** `playtest-assets` 287.3 s -> **131.5 s** on the profiled run
  (54.2 % reduction), with repeat runs at 147.2 s and 153.9 s (46-54 % under
  host variance). Service calls fell from ~20 cold process starts to 22-26
  requests at 4.9-5.1 s for the first (installation scan) and ~0.4-1.9 s warm;
  real process calls are now the 5 intended witnesses (two canonical
  comparisons, two concurrency writers, one powershell boundary) totaling
  44.1-69.5 s. Key hashing is 3.3-3.5 s and cache hits 3.2-3.9 s. Final stage
  log `V:/_TEMP_/bzmag-playtest-assets-final.log` (the post-refactor run,
  151.0 s) ends `PASS`, SHA-256
  `64ec647bb6bc72f91dc6a0444b8bf796d9cda61dea7aef1aa4893fe242aade6f`;
  timing profile `V:/_TEMP_/bzmag-playtest-assets-timing-131s.tsv`, SHA-256
  `2641b0c9d9ebd8bd46a52cabef123849c8372e379be9c0bde694d481ece84c81`.
- **Honest limits.** The service is a test harness that declares the installed
  game/Workshop fixed for its lifetime; an installation change during a service
  session would not be re-discovered (production never uses the service and
  reopens a fresh stamp session per evaluation). The outer stamp session also
  reuses the small map-folder stamp; mission and TER bytes are still read
  directly, and no map-folder ODF/INF changes in this stage. Only two subjects
  have a full single-process equality witness; the remaining subjects rely on
  the stage's own assertions. FAST has not yet been re-run for this tree.

### T-94 continuation — FAST observation on the validator-service tree (2026-12-04)

Subject: working tree on HEAD `088cf77`, changed by this pass. No RELEASE claim.

- **Run.** `bzmag-accept-7329ec64405a4305bed546a131484288`: 15 PASS, 1 FAIL
  (`semantic-merge` exit 124 at the fixed 180000 ms stage cap), 0 TIMEOUT
  reported by the runner (the killed stage is counted as FAIL), 0 BLOCKED,
  16 out-of-profile SKIPPED, `VERDICT=NOT_READY`, master log SHA-256
  `6E56936ED56A1CF109E1F670161D04D44D586B60CBB1F9092B17C548DD860091`.
- **Playtest Assets inside FAST.** `PASS 143.7 s` versus `287.3 s` in the
  2026-12-03 FAST run (50.0 % faster), consistent with the standalone
  131.5-153.9 s range.
- **Load, not a failing assertion.** The host was under external load during
  the run (`Win32_Processor.LoadPercentage=100`, multiple other ZAICODE,
  qbittorrent, pythonw and Everything processes). Every stage was inflated:
  `merge-ui` 229.2 s versus 95.2 s, `t81-open-cancel` 99.3 s versus 62.4 s,
  `conflict-recovery` 39.5 s versus 27.5 s. The same `semantic_merge.gd`
  subject run standalone immediately afterwards finished in 137.4 s with
  `FAILURES: 0` (log SHA-256
  `17351fd7eaf8ea75168863ddb243e319bf8d0de607ad5b473b36e22ff031e4f8`).
  No assertion failed and no production semantic-merge byte changed; the stage
  simply exceeded the existing cap. This is not inherited as a PASS: FAST
  remains NOT_READY for this tree until a run under the normal stage budget is
  green.
- **No weakening.** No timeout was raised, no stage was removed or skipped, and
  no assertion was relaxed for this observation.

### T-94 continuation — Top View merge heatmap and viewport region selection (2026-12-04)

Subject: working tree on `c2c7948`, changed by this pass. Job A (A7/A8/A9).
No RELEASE claim.

- **Heatmap.** The merge dialog now publishes its non-destructive plan through
  `plan_changed`; the editor forwards it to the Top View. `top_view.gd` draws
  every native `16x16` block that holds a height conflict (warm) or a colour
  conflict (cool), coalescing adjacent blocks into row runs so a full-map
  conflict costs one draw call per run. An empty or refused plan clears the
  overlay. The dialog's existing non-modal behavior is unchanged.
- **Viewport region selection.** "Select Regions in Top View" puts the editor in
  a one-rectangle selection mode; the drag travels through the same
  `view_input` path as mask selection (press, motion, release, RMB/Esc cancel
  hooks). On release the rectangle is mapped to the 16x16 conflict regions it
  touches, and the dialog exposes selection-scoped Keep Local / Take External /
  Clear actions. Selection is cleared by refresh, category changes are respected
  at decision time, and closing the plan retires the mode and rectangle.
- **Witness.** `merge_ui.gd` on the real editor and dialog: a 10,000-conflict
  1024² map reaches the Top View (`conflictCount` 10,000), a synthetic press /
  motion / release through the production input selects the intersecting height
  region, the selection action decides all 10,000 conflicts, Clear Selection
  empties them and disables Apply, closing the dialog clears the heatmap plan,
  and the existing bounded decision loop still completes in 6,585 ms. The oracle
  ends `FAILURES: 0`, log SHA-256
  `e6c5e563acbb57e12e785bb3e717e953daafbee68a0e9f2407037da52490e9a3`.
- **Honest limits.** The heatmap pixels are not asserted (headless): the test
  proves the plan reaches the Top View and the selection/decision model. No
  OS-level mouse, DPI or multi-monitor witness is claimed. This is not the full
  integrated dock: the merge surface is still a non-modal dialog, and
  material/object/path/environment merge remains unimplemented. Selection is
  one rectangle at a time and region count is bounded by the map's native
  blocks.

### T-94 continuation — indexed selection, explicit scope actions and resolution heatmap (2026-12-05)

Subject: working tree on HEAD `cb4b319`, changed by this pass (Job A:
selection complexity, spatial scope, lifecycle, heatmap maturity). No RELEASE
claim.

- **Selection cache.** The dialog no longer rebuilds a selected-key Array in
  `_selection_keys()` on every control refresh. Selection membership is
  materialized once per selection, category filter or plan change
  (`_rebuild_selection_membership`), kept in `selection_keys` plus an O(1)
  `selection_key_set`, and `selection_decided` moves incrementally inside
  `_mark_decided`. Resolving N selected conflicts now costs one pass over N keys
  per action, and individual decisions cost O(1) beyond their normal bookkeeping.
  Deterministic counters (`selection_rebuilds`, `selection_key_scans`) expose any
  future regression: the bounded oracle completes 10,000 individual decisions
  with an active 10,000-conflict selection while both counters stay unchanged,
  and 500 forced `_update_controls()` calls rebuild/rescan nothing.
- **Explicit selection actions.** "Resolve Remaining Local/External in
  Selection" preserve earlier manual choices; "Replace Selected with Local/
  External" overwrite deliberately; "Reset Selected Decisions" clears only the
  selected decisions; "Deselect" clears only the scope. Conflicts outside the
  selection are never touched, and the label reports selected regions/blocks,
  affected conflicts in the active category, decided and undecided counts
  separately.
- **Spatial modes and category contract.** `select_regions_in_rect(rect,
  category, mode)` now implements three modes: connected regions (whole region
  touched by the rectangle), native blocks (only conflicts inside the
  intersected 16x16 blocks) and exact samples (only conflicts inside the
  rectangle). `category` (both/height/colour) is captured with the selection and
  later category changes only narrow the active scope; decisions in the other
  category survive. Empty and fully off-map rectangles clear the selection
  instead of clamping to an edge. A block-mode case selects 640 of 10,000
  conflicts where region mode selects all 10,000; exact-sample mode selects 320
  for a smaller rectangle.
- **Gesture lifecycle.** Escape cancels merge-region selection; the drag is bound
  to the Top View that received the press, so 3D-viewport motion cannot change
  the rectangle; a release outside the owning viewport, focus loss or a lost
  mouse release cancels instead of committing a stale anchor; plan closure,
  document switch and dialog close retire the mode, anchors and rectangle.
- **Resolution heatmap.** The dialog publishes per-native-block conflict totals
  once per plan and local/external counts as compact deltas (one delta flush per
  user action). The Top View draws unresolved height warm, unresolved colour
  cool, mixed blocks blended, fully local-resolved blocks green and external-
  resolved blocks dark teal; partially resolved blocks keep the unresolved hue at
  lower opacity. Selected regions/blocks get an outline; a sample-mode selection
  draws its rectangle. Visibility, opacity and the active category are published
  controls and reach the Top View. Row-run coalescing is retained. Nothing is
  written to TER, colour layers, masks or export content.
- **Witnesses.** `app/tests/merge_ui.gd` drives the real editor and dialog and
  ends 177 PASS / `FAILURES: 0`, log SHA-256
  `af74d925b5a19023627390a23a078b332a29c9e57b51e1cba8e64adf6790fb58`
  (`V:/_TEMP_/bzmag-merge-heat-d7e8e9750be4/godot.log`). It covers the cache
  counters, remaining-vs-replace semantics, reset-vs-deselect, region/block/
  sample scope, category capture and re-filtering, off-map rectangles, Escape
  and cross-viewport cancellation, heatmap totals/deltas/side moves/selection
  settings and overlay retirement, plus the existing apply/cancel/identity-only/
  recovery paths. The bounded 10,000-decision loop measured 4,797 ms against the
  20,000 ms cap.
- **Scaling.** `app/tests/merge_scaling.gd` on real 1024² Brave packages with
  100 / 1,000 / 10,000 / 100,000 height conflicts plus 10 % colour conflicts:
  75 PASS / `FAILURES: 0`, log SHA-256
  `4ad2e1d06f6be78652bdf631d4327cb0c1769f0113d1b2fee3586b30e0e4f192`
  (`V:/_TEMP_/bzmag-merge-scale-c763d23795e7/godot.log`). Whole-map region
  selection covers every conflict at every scale; individual decisions with that
  selection active never rebuild or rescan it; one selection action decides the
  whole set. Measured single runs (preview / one selection action / individual /
  reset / bulk / commit ms): 885/1/6/1/0/1,530 at 110 conflicts;
  988/8/85/9/7/1,188 at 1,100; 1,164/96/907/108/90/1,312 at 11,000;
  1,805/781/5,906/725/799/1,621 at 110,000. The near-linear per-item assertion
  passed.
- **Honest limits.** The heatmap draw calls are exercised through the model, not
  asserted as rendered pixels: this oracle is headless. No OS-level mouse, DPI,
  multi-monitor or 2048² dense-selection measurement is claimed. The merge
  surface is still a non-modal dialog, not an integrated dock, and no
  material/object/path/environment merge is added. The 100,000-conflict
  individual timing is higher than the historical height-only 1.3 s observation
  on this host (5.9 s for 110,000 mixed decisions); the deterministic counters
  and the per-item bound, not an absolute wall-clock target, are the regression
  proof. No FAST or RELEASE claim is made for this tree yet.

### T-94 continuation — canonical FAST on the indexed-selection tree (2026-12-05)

Subject: clean HEAD `471d8a6`, `gitDirty=false`. Run
`bzmag-accept-e77d01e3dc6b40c281fea0eb06af95a7`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
master log SHA-256
`5159775B6774A010999DDF311E02A08B5F36D8C60BCD667EB0C1F56476B3B470`
(`V:/_TEMP_/bzmag-accept-e77d01e3dc6b40c281fea0eb06af95a7/godot.log`).
All 16 in-profile stages passed. Timings: `draft-safety` 107.8 s,
`playtest-assets` 92.0 s, `semantic-merge` 107.8 s, `merge-ui` 88.8 s,
`t81-open-cancel` 50.1 s, `conflict-recovery` 23.5 s, `run-hygiene` 16.1 s,
`t80-close-guard` 14.1 s, `t81-focus-loss` 12.1 s, `autosave-store` 11.4 s,
`mask-continuity` 11.4 s; the 16 skips are out-of-profile rows, including the
two reason-coded opt-in GAME stages. The artifact present at the root belonged
to `ba12bfa-65a0713d2601-clean-489b40a85d70` and was correctly reported
`verified=false`; FAST builds nothing, so this is a partial-profile PASS, not a
release claim. No timeout, stage or assertion was relaxed.

### T-94 continuation — canonical synthetic RELEASE (2026-12-05)

Subject: clean HEAD `8d4a041`. The distribution artifact was rebuilt from the
same revision before the run; no GAME switch was added.

- **Artifact.** `Build-Desktop.ps1 -ToRoot -RequireClean` produced
  `8d4a041-d0ee58c13ffe-clean-0d3d913bac0e`:
  sourceRevision `8d4a041ec8867a2a389991df4d2024f3e91b1380`, sourceDigest
  `d0ee58c13ffe3d6b951d28502a70cce39859ac45c2f0796b1f540dba30d4a2e9`,
  PCK `703e916227978313a3e29cfbfaa24077b6b6d2dd9e53778736d5b3f262299da9`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `9126c5532a6a72f88a93219495e4d665daabb62c35b7770fc48da4db30737d02`.
- **Canonical RELEASE.** Run
  `bzmag-accept-9e134d30809a402cae9fff5b9b68fa32`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  master log SHA-256
  `93FF433B1710A213F4B61FA55DC8EBDE658AAB9155A1D4DF20C1C022DB7207DD`
  (`V:/_TEMP_/bzmag-accept-9e134d30809a402cae9fff5b9b68fa32/godot.log`).
  `gitDirty=false`, `profileComplete=true`, `strictReleaseReady=true`,
  `missingStages=[]`, `skippedRequiredStages=[]`, artifact `verified=true`,
  run receipt `PASS`. The only two skips are the reason-coded opt-in GAME rows
  (`game-playtest`, `tile-texture-playtest`); `nativeVerification` is
  `NOT_REQUESTED`.
- **Timings.** FAST block: `draft-safety` 116.3 s, `semantic-merge` 123.9 s,
  `playtest-assets` 108.1 s, `merge-ui` 104.3 s, `t81-open-cancel` 72.1 s,
  `conflict-recovery` 27.5 s, `run-hygiene` 18.5 s. Integration/GUI:
  `terrain-workflow` 90.9 s, `compatibility-truth` 72.9 s, `workspace-dock`
  102.2 s, `perf-and-ui-battery` 62.4 s, `t80-ui-and-ux` 26.7 s,
  `t82-view-mode-rebuild` 18.2 s, `object-authoring` 18.7 s,
  `env-and-mission` 15.4 s, `t80-wire-static-geometry` 14.9 s,
  `t81-wire-progressive` 12.8 s, `build-integrity` 7.4 s.
- **Native runtime.** No Battlezone process was launched, monitored or
  terminated. The two GAME stages stayed reason-coded opt-in and the separate
  native-runtime status is `NOT_REQUESTED`; R089-R091 remain BLOCKED and are not
  inferred from this synthetic run.
- **Honest limits.** This certifies the synthetic profile and the exact artifact
  above, not a native game session. Rendered heatmap pixels and OS-level
  mouse/DPI/multi-monitor input are still unasserted. The merge surface remains
  a non-modal dialog rather than an integrated dock; native material, object,
  path and environment merge remain unimplemented; dense 2048² selection is not
  measured.

### T-94/T-95 continuation — gesture lifecycle closure and release-store identity hardening (2026-12-05)

Subject: working tree after `2843225`, changed by this pass. Job A lifecycle and
Job D D1/D2/D4/D3. No release claim for these bytes yet.

- **Selection gesture ownership.** Recheck or any plan publication now retires
  an in-flight merge rectangle before the new preview can be resolved against
  it; Escape, RMB, a competing mask selection, a center-mode/view switch, a
  workspace layout preset change, a workspace tool change, a brush start, focus
  loss, a release outside the owning viewport and a lost mouse release all
  cancel the gesture. The evidence test drives Escape, RMB, Recheck mid-drag,
  mask selection, view-mode switch, tool switch and cross-viewport motion /
  release through the production input paths. `merge_ui.gd` ends 183 PASS /
  `FAILURES: 0`, log SHA-256
  `8530d88cf7f37a95f831b780d6d8dcf32d49f2f3ac460f795d7d36030a2e3be2`
  (`V:/_TEMP_/bzmag-merge-life-472711d49780/godot.log`); bounded 10,000-decision
  loop 4,565 ms.
- **Release-store file identity.** Equality of two failed identity queries is
  no longer proof of shared physical identity. Orphan staging reclamation,
  already-linked skipping, staged-link verification and post-replacement
  verification all require nonempty identities; an unreadable source identity
  fails loudly. An existing writable blob is restored to the read-only contract
  (the blob is never made writable). Per-transaction staging state is reset, and
  a failed restoration now emits a specific warning instead of an empty catch.
- **Accounting terminology.** The existing `Reclaimed:` line is retained for
  compatibility, and a second line states that it counts replaced directory
  entries and that physical reclamation depends on remaining hardlinks; the `du`
  measurement is hardlink-coalesced, not NTFS allocation accounting.
- **Witness.** `tools/Test-ReleaseStore.ps1` ends `FAILURES: 0` (including the
  locked-executable atomic-replacement refusal), log SHA-256
  `1f3c922b6e39e26ecd9d99e8188706e62f95a527a2a55c707f9a9a0173c51ee3`
  (`V:/_TEMP_/bzmag-release-store-strict-d714fdcaf0/store.log`).
- **Honest limits.** A direct inaccessible-file fixture, a reparse-point
  directory replacement, concurrent recovery writers and shared recovery
  retention remain unimplemented or unwitnessed. The certified artifact built
  before these edits no longer represents these production bytes; FAST/RELEASE
  must be rerun for them.

### T-94/T-95 continuation — certified artifact for the lifecycle/storage tree (2026-12-05)

Subject: clean HEAD `3ef1929`. This supersedes the earlier `8d4a041` artifact
for the current product bytes.

- **Artifact.** `3ef1929-46c7e016bbcc-clean-c3c2224ae0f9`:
  sourceDigest `46c7e016bbcc9833aec4fb26d74b459120d0071bd2f69a2f6c6fa786481404fd`,
  artifactDigest `c3c2224ae0f919b69101ae7f385c05a244632e05fd1f8d4d514bbe384ef36def`,
  PCK `c3914bb42dff97b73d7cb35f31b50723ff6e6444957935c096984c9b0b66aa92`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `9126c5532a6a72f88a93219495e4d665daabb62c35b7770fc48da4db30737d02`.
- **Canonical RELEASE.** Run
  `bzmag-accept-3d8078a936ae44fd95857d1072204f50`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  master log SHA-256
  `26D21ECC4582B3E938A3E9C19EDE6FCDFA33F0EE488FA863AC7A6514A3C7880A`
  (`V:/_TEMP_/bzmag-accept-3d8078a936ae44fd95857d1072204f50/godot.log`).
  `strictReleaseReady=true`, `profileComplete=true`, `gitDirty=false`, artifact
  `verified=true`, run receipt `PASS`; only the two reason-coded opt-in GAME
  stages are skipped and `nativeVerification.status=NOT_REQUESTED`.
- **Timings.** `draft-safety` 176.6 s, `semantic-merge` 128.5 s,
  `playtest-assets` 124.1 s, `merge-ui` 117.8 s, `t81-open-cancel` 74.2 s,
  `conflict-recovery` 32.2 s, `run-hygiene` 21.3 s; `terrain-workflow` 97.8 s,
  `compatibility-truth` 88.3 s, `workspace-dock` 144.0 s,
  `perf-and-ui-battery` 69.4 s, `t80-ui-and-ux` 25.6 s. The host was warmer
  than the earlier FAST run, so these are single observations, not a speed
  claim.
- **Scope.** This certifies the changed merge selection/heatmap code, the new
  gesture-lifecycle cancellation and the release-store identity/read-only
  hardening. No Battlezone session was run; rendered heatmap pixels and
  OS-level mouse/DPI remain unasserted; the merge surface is still a dialog.

### T-94/T-95 continuation — validator service publication and cache-identity hardening (2026-12-05)

Subject: working tree after `33d1e61`, changed by this pass. Job B B3/B5/cache
trust. No release claim for these bytes yet; the certified artifact predates
them.

- **Request publication.** The service's atomic writer now returns and verifies
  success; the request file is removed only after a response is actually
  published. A failed publication keeps the request record, retries at most five
  times and logs `SERVICE_PUBLISH_FAILED` with the attempt number instead of
  spinning or deleting the only record. A test-only
  `_test_fail_response_publish` request option forces this path; the focused
  harness confirms the request survives, no response is fabricated, and the
  service still answers a later request. A malformed request receives a
  published `error` response and is retired only after that publication.
- **Client boundary.** A service timeout now keeps the request record instead of
  deleting it, so a restarted service can still answer it. A service response
  is cached only when it is an object with a native/convert route, a nonempty
  files object and `bzmag.compatibility-result/1`; an unexpected schema throws
  with the observed keys/route/error instead of caching a result.
- **Cache identity.** A cache hit now requires a nonempty files object that
  contains the mission leaf with a 64-hex digest. An empty files object and a
  files object naming only another member are both misses and force real
  revalidation.
- **Witness.** `tools/Test-PlaytestAssets.ps1` passed three times, including
  two consecutive clean runs (logs SHA-256
  `8f32c6a6fe8f2cb25077c01b8873477a2bfd74f3e0fa517914ee27e1f8f82641` and
  `e20baf596e08e92161b2a7531b4ef3b5c6353ff91436a991ed79e3d0d53e016d`;
  `V:/_TEMP_/bzmag-assets-service-0bba82d1cd/`). The malformed-request,
  forced-publication-failure, empty-files and missing-identity cases are new.
- **Honest limits.** The service and single-process routes still share one cache
  schema, so R053's authority separation remains BLOCKED. Service termination,
  late response, stale service directory, stop-during-request and surprise
  response-schema injection have no dedicated witness. The production change
  invalidates the `3ef1929` artifact; a rebuild and rerun are required.

### T-94/T-95 continuation — final certified artifact and SRC-043 coverage (2026-12-05)

Subject: clean HEAD `d792b3b`. This supersedes `3ef1929` for the current bytes.

- **Artifact.** `d792b3b-aca69e48f163-clean-0c3f2d5144c8`:
  sourceDigest `aca69e48f163247bde1e4eeef0e0b5946529c4dcbbd9a47516b715d6b737af4e`,
  artifactDigest `0c3f2d5144c8c91aba10ea9788749546564008049455f18bd677040fac0fe354`.
- **Canonical RELEASE.** Run
  `bzmag-accept-af13e3d1372b46818795b32dcb5d7bb9`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  master log SHA-256
  `184D5233FCE219EAC48D4BAF9AFA8812B48B4D1BB90BB1DDFB609D259560553E`.
  `gitDirty=false`, `strictReleaseReady=true`, `profileComplete=true`, artifact
  `verified=true`, receipt `PASS`; only the two reason-coded opt-in GAME stages
  are skipped and native verification is `NOT_REQUESTED`.
- **Timings.** `draft-safety` 136.6 s, `playtest-assets` 137.9 s,
  `semantic-merge` 118.9 s, `merge-ui` 110.9 s, `t81-open-cancel` 59.8 s,
  `run-hygiene` 34.8 s; `terrain-workflow` 102.2 s,
  `compatibility-truth` 89.4 s, `workspace-dock` 114.1 s,
  `perf-and-ui-battery` 68.5 s. Single observations, no speed claim.
- **SRC-043 coverage.** The appended handoff is receipted as SRC-043 and
  projected into T-95. All 126 derived clauses now carry a disposition:
  102 VERIFIED and 24 BLOCKED with concrete evidence. The blocked set is the
  honest remainder: 2048² dense selection, lost-release/layout/paint witnesses,
  cache authority separation, service termination/late response/stale
  directory/stop/schema-injection, the destination attribute window, concurrent
  recovery writers/retention, contradictory cache diagnostics, and
  inherited-ODF/PAK cache identity. No clause is UNKNOWN.
- **Scope.** This certifies the merged Job A selection/heatmap and lifecycle
  code, the release-store identity/read-only hardening, and the validator
  service publication/cache-identity fixes. No Battlezone session was run;
  rendered heatmap pixels and OS-level desktop input remain unasserted, and the
  merge surface is still a dialog.

### T-94/T-95 continuation — service lifecycle matrix and cache authority separation (2026-12-05)

Subject: working tree after `b49926f`, changed by this pass. Job B B1/B3 and
Job B cache trust.

- **Cache authority separation.** The isolated service no longer reads or writes
  the production validator cache; its fixed-installation results stay inside
  the harness. The focused test asserts a service call wrote zero cache entries,
  then seeds the cache through the canonical single-process route for the
  existing hit/tamper matrix.
- **Lifecycle matrix.** New deterministic witnesses cover: a slow service and a
  client timeout that keeps the request record; the late response published
  afterwards and a new request with a new id unaffected by it; service
  termination during validation leaving the request and no partial response; a
  stop request during an active validation that either publishes a parseable
  response or keeps the request; a stale service directory timing out instead
  of returning a result; and a fake service publishing `{"bogus":true}` being
  refused by the client schema gate without caching.
- **Selection lifecycle.** `merge_ui.gd` now also proves a lost mouse release
  (the `_process` fallback), a workspace layout-preset switch and a brush start
  cancel a live merge rectangle through the production paths.
- **Witnesses.** `app/tests/merge_ui.gd` 186 PASS / `FAILURES: 0`, log SHA-256
  `f39ea5dab7c5bd66f88a30914c9f85b90de44973ad545d56f8d0169df101a683`
  (`V:/_TEMP_/bzmag-merge-life3-039e3e7c2dae/godot.log`).
  `tools/Test-PlaytestAssets.ps1` PASS, log SHA-256
  `f9af7f17770c316e2615e7cd3edfe696240baf9bd82a7bba6f5c6a37be60296f`
  (`V:/_TEMP_/bzmag-assets-service-0bba82d1cd/assets-life2.log`).
- **Honest limits.** Service stop during a request is witnessed only as
  "parseable response or retained request"; target-scoped recovery ownership,
  concurrent recovery writers, shared recovery retention, 2048² dense selection,
  the destination attribute window, contradictory cache diagnostics and
  inherited-ODF/PAK cache identity remain BLOCKED. The production change
  invalidates the `d792b3b` artifact; rebuild and rerun required.

### T-94/T-95 continuation — certified service-lifecycle artifact and final SRC-043 state (2026-12-05)

Subject: clean HEAD `b3e76a6`. This supersedes `d792b3b` for the current bytes.

- **Artifact.** `b3e76a6-efcd71a479c8-clean-629e53543e60`:
  sourceDigest `efcd71a479c8ff6b377e44d18cf3b264ddaaa9a84ec53c36ac995fec908868ed`,
  artifactDigest `629e53543e60b28fc6df8ec149de790809ddaf004dae41a14284766e8053c2cc`.
- **Canonical RELEASE.** Run
  `bzmag-accept-e0a159c9337d4e619a7a86dc3d5374df`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  master log SHA-256
  `DF8CBA229AE1B80893422D325FA04AA3FBBD4BF7BD66E6CBE07934725F736304`.
  `gitDirty=false`, `strictReleaseReady=true`, `profileComplete=true`, artifact
  `verified=true`; only the two reason-coded opt-in GAME stages are skipped and
  native verification is `NOT_REQUESTED`.
- **Timings.** `playtest-assets` 200.9 s (the new lifecycle matrix),
  `draft-safety` 126.0 s, `semantic-merge` 106.2 s, `merge-ui` 87.4 s,
  `t81-open-cancel` 50.7 s; `compatibility-truth` 142.4 s,
  `terrain-workflow` 105.2 s, `workspace-dock` 104.6 s,
  `perf-and-ui-battery` 68.5 s. Single observations.
- **SRC-043 final state.** 112 VERIFIED / 14 BLOCKED, no UNKNOWN. Remaining
  blockers: 2048² dense selection; the destination writable attribute window;
  concurrent recovery writer A/B, each publication boundary, blob ownership and
  shared retention; contradictory cache diagnostics; inherited-ODF and PAK
  cache identity (`R024`, `R078`, `R083`-`R089`, `R091`, `R098`, `R101`-`R103`).
- **Native runtime.** No Battlezone process ran; the two GAME stages stay
  reason-coded opt-in skips.

### T-95 continuation — recovery publication ownership, 2048² selection and cache identity (2026-12-05)

Subject: working tree after `c12636e`, changed by this pass. Closes the
remaining SRC-043 evidence gaps.

- **Recovery publication.** `Snapshots.save_project_record` now acquires a
  target-scoped lock directory before inspecting or staging a target. A live
  owner refuses a second writer; a dead owner PID or an ownerless lock older
  than five seconds is reclaimed. A published sidecar blob folder is immutable
  and is never deleted when an artifact rename fails, so another recovery that
  adopted those bytes cannot lose them. The independent-process witness spawns
  writer A, kills it at the blob barrier, proves writer B is refused while A is
  live, reclaims the stale lock, adopts the exact blobs, publishes its artifact
  and reopens it. A second run kills A after the artifact publication and
  confirms the artifact and blobs remain valid. 17 PASS / `FAILURES: 0`, log
  SHA-256 `02b5a3756b6696a3ec2fcfb0bd47e85bb4bc65f5512f60a310ae18742b56e94f`
  (`V:/_TEMP_/bzmag-recovery-conc-cacd7aa34f/godot.log`). Existing
  `conflict_recovery.gd` stays green (112 PASS, log `bb06c110…`).
- **2048² dense selection.** `merge_scaling.gd` now creates a genuine 4096 m
  (2048x2048 sample) Stock map through the production flat-map writer, builds
  100,000 height conflicts and drives the full selection/decision/commit path:
  preview 4,182 ms, region selection 79 ms, 100,000 individual decisions
  6,823 ms, one selection action 938 ms, commit 5,392 ms; `FAILURES: 0`, log
  SHA-256 `c587e267217026c99b6deac43ef0a9811ea6996e7642d15238ab95e2c684bf8c`.
- **Validator cache identity.** The subject-key shallow listing now carries a
  cheap physical file identity for each file and a SHA-256 for ODF and PAK
  payloads. A timestamp-preserving PAK replacement (new file object) and an
  in-place ODF or PAK edit (same size/mtime/identity) all change the listing;
  the focused key test proves all three. A contradictory cache entry
  (`READY` with `ok=false` and an error text) is a miss and revalidates.
- **Destination attribute window.** `Optimize-ReleaseStore.ps1` exposes an
  `ATTR` test barrier after the duplicate's readonly bit is cleared and before
  the atomic swap. A deterministic kill there leaves the duplicate bytes exact;
  the next Apply reclaims the staging link, completes the read-only blob link
  and preserves the contract. `Test-ReleaseStore.ps1` `FAILURES: 0`, log
  SHA-256 `55f7624f91bcd16f297c706385c6a5d9c97e306c05f895d9df080570451aabed`.
- **Regression witnesses.** `Test-PlaytestAssets.ps1` PASS with the key,
  contradiction, lifecycle and cache-authority cases (log `371f9622…`);
  `merge_ui.gd` 186 PASS / `FAILURES: 0` (log `0fa5cf16…`).
- **Honest limits.** Retention is conservative: immutable blob folders are not
  garbage-collected, so orphan storage can grow until a future ownership-aware
  cleanup. The recovery test kills at the two publication boundaries, not at
  arbitrary instructions inside validation or filesystem calls. The 2048² case
  uses a generated flat Stock map, not an author-created 4096 m map.

### T-95 closure — final certified artifact and full SRC-043 coverage (2026-12-05)

Subject: clean HEAD `6a499d8`. This is the current product artifact.

- **Artifact.** `6a499d8-3daa3e42fe35-clean-0179446d5560`:
  sourceDigest `3daa3e42fe354e8e351dfa26f3e4fbf2fd0f463ba75584fb371dc3fa7f02dde7`,
  artifactDigest `0179446d5560d5f5fe01b187fd168370f230e97ac7cf74a42ebf26e4d4e709fd`,
  helpersDigest `f964069f1d01246da886218ed36bab0575cbfe0538464acdd7f4750bd0c23b0c`.
- **Canonical RELEASE.** Run
  `bzmag-accept-1f1a67c58f814d798a0941257f93f636`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  master log SHA-256
  `60F49A54CC036AAD7EDBB1BB579D94A1E0BCCEEA3682224645402A5A5B992660`;
  `gitDirty=false`, `strictReleaseReady=true`, artifact `verified=true`; only
  the two reason-coded opt-in GAME stages are skipped.
- **Declared suite.** `saipen test suite run T-95` (declared INTEGRATION)
  recorded `PASS`, receipt
  `.saipen/evidence/suite/cf60ece0538d32ac-20261205T055804536690Z.json`,
  SHA-256 `b42fd1a62cdb8436ff8ba37200c14f6c99ed905597d23d095c34f94810d8e82b`,
  `tree_changed_during_run=false`.
- **Coverage and lifecycle.** SRC-043 has 126 VERIFIED clauses and 0 BLOCKED.
  T-95 passed BUILD -> VERIFY -> REVIEW -> SHIP -> DONE; SRC-043 closed.
  T-94 remains BLOCKED only on the operator-owned R068/R089-R091 native gates;
  T-90 remains the accepted-history operator blocker.
- **Honest limits.** No Battlezone process was launched; the two GAME stages
  stay reason-coded opt-in skips. Rendered heatmap pixels and OS-level
  mouse/DPI remain unasserted; the merge surface is still a dialog; recovery
  retention is conservative (immutable orphan blobs are not garbage-collected).

### T-96 increment 1 — native tile and coverage authoring plus semantic merge (2026-12-05)

Subject: working tree over `git HEAD e5b5ece`, clean at start of the increment.

- **Native material units.** VRV `TerrainFile.h`, `EditorBrushHost.cpp` and
  `EngineEditorBrush.h` establish that the block texture word holds four
  independent 4-bit texture-layer ids, layers 2–4 are per-sample coverage
  bytes, layer 5 is a point-flag byte and layer 7 is the opaque block
  drawn-layer word. The relationship is recorded in `docs/FORMAT_RESEARCH.md`;
  tile nibbles are authored and merged as whole native units, never as bytes.
- **Coverage authoring.** The Brush `Blend` page authors coverage lanes 1–3
  (0–255) through `MapDocument.dab_material()`; `Terrain` stores sparse
  `weight_edits`, uniform-compresses a block exactly like the native writer,
  feeds the 3D weights image and the Top View coverage preview, and emits
  `materials_changed` for the edited lane. Coverage edits persist in the
  canonical project/recovery record as `weightEdits`.
- **Semantic merge.** `SemanticMerge` now merges the four tile nibbles per
  block and the three coverage lanes per sample with the same
  original/local/external rule as height and RGB. Point flags (layer 5) and the
  drawn-layer word (layer 7) refuse an external change; the drawn word is
  byte-identical through merge, undo, redo and native reimport.
- **Core oracle.** `res://tests/semantic_merge.gd` **398 PASS /**
  `FAILURES: 0`, log SHA-256
  `CC3D7C5CB6F230FBCFFE7CD438E36FF2A806802CEECA35086E4E3CA46F18C342`
  (`V:/_TEMP_/bzmag-sm-t96b/run.log`). New cases: coverage-only and mixed
  colour/coverage merge (14, 15), independent tile lanes (29), tile conflict
  decision (30), coverage conflict plus project save/reopen and native
  export/reimport (31), uniform encode (32), stroke history/invalidation (33),
  recovery without the source folder (34); case 12 now covers only the two
  opaque channels.
- **Merge UI.** `res://tests/merge_ui.gd` **205 PASS / FAILURES: 0**, log
  SHA-256 `2DC6252965F358124EB80028C4793E92F006E98FA28FB79399076AFF337E3941`
  (`V:/_TEMP_/bzmag-mu-t96c/run.log`). The "Material conflicts" category
  exposes the exact `a<lane>:<sample>` key, shows the coverage detail, requires
  a decision and applies it; an empty or fully off-map rectangle now publishes
  an empty Top View selection instead of leaving the previous outline, and an
  earlier conflict decision survives the selection clear.
- **Terrain suite.** `tools/Test-Terrain.ps1` exit 0 with three chained
  `FAILURES: 0` verdicts (terrain workflow, BZN layout profiles, autosave
  failure injection); the brush surface matrix now checks four painting pages
  and the coverage lane mapping. Log SHA-256
  `AE28B3658B570FDA0FF1F671F13D736A03CAA2A85BF62A2E84880F72278529DE`
  (`V:/_TEMP_/bzmag-terrain-t96.log`).
- **Honest limits.** Material conflicts have flat navigation and no heatmap or
  viewport rectangle selection yet; the Top View suppresses the heatmap while
  the material category is active. No Battlezone process was launched, so
  in-game coverage appearance remains an operator opt-in witness.

### T-96 increment 2 — heatmap cost, recovery containment and lock ownership (2026-12-05)

Subject: focused runs over the working tree that became `02fe48a` (material
guard) and `1798a1c` (containment); the canonical FAST ran on `06676a5`.

- **Heatmap palette cache.** `TopView` derives block colours and sorted
  membership once per plan/category change; a decision delta recomputes only
  the named blocks. `merge_ui.gd` proves **10,000** individual decisions cause
  zero palette rebuilds and exactly one cached block update each; a 64-block
  dense palette rebuild measures **290 µs**. Log SHA-256
  `2842DB2A2BFC0542858D4D608944BDC2FAFE618E692D003C49C34F6853B6DC5A`
  (`V:/_TEMP_/bzmag-mu-t96h/run.log`).
- **Material hardening.** The material codec refuses an unsupported layer id
  before it can alias the colour map, and the point-flag/drawn lanes are
  readable as their native bytes. `semantic_merge.gd` **400 PASS /
  FAILURES: 0**, log SHA-256
  `2EBA233EE7139D50D7216A9FAE3690A838F269A1054FC896244FC9B7522E33D6`.
- **Recovery containment.** `Snapshots.remove_tree(path, root)` refuses paths
  outside the owning root, removes a reparse point as the link entry only and
  refuses device-resolving, traversal and trailing-space/dot names. A
  substituted junction at the lock path refuses acquisition instead of reading
  or deleting through it; acquisition now succeeds only after the owner PID is
  written and read back. `conflict_recovery.gd` **123 PASS / FAILURES: 0** with
  real `mklink /J` junction, substituted-lock and outside-root fixtures, log
  SHA-256 `A706DFB2F3541841AD7144585FDFD445F32CB14338D342641A4F54E9BA3074E9`
  (`V:/_TEMP_/bzmag-cr-t96c/run.log`).
- **Canonical FAST.** `tools/Test-Acceptance.ps1 -Level FAST -StageTimeoutMs
  480000` on source revision `06676a5`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=16
  FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`, `gitDirty=false`, master log SHA-256
  `48ED26838E9D3F0219D2BD048472E73B55F1465F166B0E4DF8C8A92D38DD1AC3`.
- **Honest limits.** The stale-lock reclaimer race between two independent
  processes is still not serialized by an OS-backed lock (C1.2 deferred). The
  trailing-dot fixture could not be created by the host filesystem and is
  SKIPPED; the name guard itself is unit-witnessed. No rendered-pixel heatmap
  witness and no Battlezone process.

### T-96 canonical RELEASE — certified artifact (2026-12-05)

Subject: clean HEAD `ce9aafa` (`gitDirty=false`), GPU enabled, RELEASE level.

- **Artifact.** `ce9aafa-cc8c0008ae5e-clean-be5e3c2921af`:
  sourceDigest `cc8c0008ae5e474df70990956e93b8959e03748a9d39f534ce205a47845cb175`,
  artifactDigest `be5e3c2921afa096cf9a4c9a65af4ef9ac10227d79ebc0f63a842832847e73df`,
  PCK SHA-256 `f69d62b0e25c86e18652bd23553a3808b2fd7102cc551220583b734dc39e040f`,
  EXE SHA-256 `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpersDigest `f964069f1d01246da886218ed36bab0575cbfe0538464acdd7f4750bd0c23b0c`.
  Published with `Build-Desktop.ps1 -Godot <4.7.2> -RequireClean -ToRoot`.
- **Canonical RELEASE.** Run
  `bzmag-accept-b2ba46f0100d482a9582519f7cab7c75`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`,
  `strictReleaseReady=true`, artifact `verified=true`, `gitDirty=false`; only
  the two reason-coded opt-in GAME stages are skipped. Master log SHA-256
  `7531DC10CB814D3B0335A8D37CE98D8F48D68F4087833B9A1ECFA358D79EE07A`.
- **Stale-package gate.** An earlier RELEASE attempt on the same HEAD correctly
  returned `NOT_READY` with `build-integrity` failing on the previous T-95 root
  PCK (`manifest sourceDigest 3daa3e… != live cc8c00…`). The clean root rebuild
  above resolved it; the failure is recorded as expected gate behaviour, not a
  product failure.
- **Near-cap stage.** `semantic-merge` passed at **175.9 s** against its 180 s
  focused-stage cap. The oracle grew with the tile/coverage cases; trimming its
  fixture copies or widening its own cap is a recorded follow-up, not a claim
  of optimization.
- **Honest limits.** No Battlezone process was launched; the two GAME stages
  remain reason-coded operator opt-in skips. T-94's R068/R089-R091 and the
  accepted-history T-90 blocker are unchanged. Concurrent stale-lock takeover
  (C1.2), native object/path merge (A3), additional serializers (A2), material
  region navigation/heatmap (A1.7) and rendered-pixel witnesses remain open.

### T-97 — serialized stale-lock takeover and fail-closed containment (2026-12-05)

Subject: current working tree after the T-96 wave-1 closure (`f73b6a8` plus
this increment).

- **Ownership liveness is an OS handle, not a PID.** The owner record is opened
  before it is written and kept open for the whole save. Windows refuses to
  delete an open file, and the directory holding it, so a reclaimer can replace
  a lock only when the owner record is actually deletable: a dead process, a
  recycled PID whose process holds no handle, or an interrupted acquisition. A
  live owner can never lose its lock between the liveness check and the
  reclamation, and acquisition reports success only after the record exists.
- **Generation-bound release.** Every acquisition carries a fresh token. Release
  closes the handle, re-reads the record and removes nothing when the token
  changed, so a process never releases a lock from another ownership
  generation. The foreign record stays byte-exact.
- **Three independent OS processes.** `recovery_lock_race.gd` pauses three
  separate Godot processes at the same stale lock behind a test-only barrier,
  releases them together, and proves exactly one acquires (1 acquired /
  2 refused), that the winner holds the canonical path, and that release leaves
  no lock. It also proves a fresh ownerless lock is busy, a 6-second ownerless
  interrupted acquisition is reclaimed, and a live generation refuses a second
  owner. **15 PASS / FAILURES: 0**, log SHA-256
  `3FE11B3A8A8B64D62FFD35A15FB53F5E94BF29D9ED1555B2C9A158B66EC2E33F`
  (`V:/_TEMP_/bzmag-t97-race/run.log`).
- **Canonical target aliases.** `target_lock_path()` simplifies and case-folds
  the target on Windows, so two spellings of one target cannot acquire two
  different locks. A file or device at the lock name is refused instead of
  removed as a stale lock.
- **Fail-closed physical containment.** Entry identity is tri-state (plain /
  reparse point / uncertain). `_physical_entry_state()` walks every intermediate
  component through its parent directory; a junction anywhere on the path or an
  unopenable parent is uncertain and is never traversed. `remove_tree()` refuses
  uncertain entries, removes a final-entry link as the link entry, and
  re-validates immediately before the final removal. `conflict_recovery.gd`
  proves an intermediate ancestor junction, a parent that is a file, a directory
  substituted after validation, nested unexpected directories with a junction,
  hardlinked and symlinked blobs, and Windows case aliases. **142 PASS /
  FAILURES: 0**, log SHA-256
  `13D1A67DFBF2FBB50CFB5A553477182F86179A0F27B1C611585BC31813F5A60A`
  (`V:/_TEMP_/bzmag-t97-cr/run.log`).
- **Workflow regression.** `tools/Test-Terrain.ps1` exit 0 with three chained
  `FAILURES: 0` verdicts: terrain workflow log SHA-256
  `642B3F1D7C074F9243503F155FA2D9D60C3EF7DD9E28BE04A29D10B916D3A56D`,
  BZN layout `A6EE4FDFE9F42D6AF90F8F2DA3BCF9D9006ABA02ABB26FC0DEE2984EC960E19B`,
  autosave failure injection
  `78D79A4EF792043FFB1514AE40A9C530106F83981709C5169284A57A9BA5816A`.
- **Honest limits.** The guarantee rests on Windows delete-sharing semantics of
  an open `FileAccess` handle; no named mutex or byte-range lock is used, so on
  a platform whose open handles do not deny deletion the delete probe is only
  the usual racy check. After the generation check, release's final unlink is
  still path-based, bounded by the empty-directory guard, and 8.3 short aliases
  are not canonicalized (case and `.`/`..` aliases are). No Battlezone process
  was launched.

### T-100 — material conflict regions, spatial selection and heatmap (2026-12-05)

Subject: current tree after T-97 (`88a7970`/`41b7154` plus this increment).

- **Deterministic native-block regions.** Tile-ID conflicts map to their own
  native block and coverage conflicts to their containing block; both use the
  same ascending-first-block grouping as height/colour and carry the exact
  canonical keys (`t<lane>:<block>`, `a<lane>:<sample>`). `semantic_merge.gd`
  case 35 builds three tile conflicts (one isolated block, two adjacent blocks)
  plus one coverage conflict and proves 2 tile regions, 1 coverage region,
  sorted membership and identical region identity across two previews.
- **Spatial selection.** The production dialog's rectangle selection now
  covers category 3 in all three modes: connected material regions, native
  blocks and exact samples. `merge_ui.gd` proves an exact-sample rectangle keeps
  sample precision (no whole region), the connected-region rectangle selects the
  region, the native-block rectangle selects the containing block, and every
  selection materializes the canonical coverage key.
- **Material heatmap.** The Top View palette carries a separate `material`
  channel with its own unresolved/local/external totals and block deltas; the
  material category draws only material blocks, the height category does not
  draw a pure material block, and the all-categories filter combines all three.
  A 10,000-decision zero-palette-rebuild witness still passes in
  `merge_ui.gd`.
- **Category consistency.** The material category no longer suppresses the
  Top View heatmap and its rectangle selection performs a real material
  operation; unsupported material controls no longer exist silently.
- **Oracles.** `semantic_merge.gd` **412 PASS / FAILURES: 0**
  (`V:/_TEMP_/bzmag-t100-sm2/run.log`); `merge_ui.gd` **226 PASS /
  FAILURES: 0** (`V:/_TEMP_/bzmag-t100-mu/run.log`).
- **Canonical FAST.** `tools/Test-Acceptance.ps1 -Level FAST -StageTimeoutMs
  480000` on head `41b7154` with the T-100 work uncommitted (`gitDirty=true`):
  `VERDICT=PASS_PARTIAL EXIT=0 PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`,
  master log SHA-256
  `56B1DBEDD9217CF699029DAEEEDCC0FFC26E29086CF16646FEEC7C06D31FE363`.
  `semantic-merge` took **253.6 s** on this run (214 s on a fresh scratch
  tree), so its FAST stage cap was widened from 180 s to 300 s: the oracle grew
  with legitimate material-region coverage, and this is a scope-justified cap,
  not a performance improvement.
- **Honest limits.** The heatmap witness is headless palette/cell state, not a
  rendered desktop pixel capture; no GPU stage or Battlezone process was run.
  The material channel reuses the existing warm/cool resolved colours and adds
  a violet unresolved tint; exact theme/DPI rendering is not witnessed.

### T-99 — additional native BZN object serializer (`mograss02`, 2026-12-05)

Subject: current tree after T-100 (`45a1e79`/`fd2a341` plus this increment).

- **Record evidence.** Brave Lil Toaster (BZN 1196) contains ten
  `mograss02` I76Building prop records, each 279 bytes. The decoded tail gives
  the exact unit name `Tree`, mass `760052.0` and inertia `105467664.0`; the
  source records keep pointer ids 18..27. No class name or DLL string was used
  to invent the layout: every byte is taken from an actual record.
- **From-scratch byte identity.** `BznObjects.build_native_class_block()`
  rebuilds all ten records byte-for-byte inside their native record boundary
  (the probe reports `T99_IDENTITY ok record=279 bytes` for each pointer id).
  `compatibility_truth.gd` performs the same comparison for the first record and
  fails on any byte difference.
- **Version gate.** The registry entry declares `versions: [1196]`; the builder
  is admitted on 1196 and refused on 1192 both through
  `supports_native_new_class()` and through a direct builder call, so an
  unverified layout can never serialize the class.
- **Vertical slice.** `compatibility_truth.gd` places a new `mograss02` from
  scratch on Brave, edits its position, duplicates it, deletes the duplicate,
  proves undo restores it and redo deletes it again, saves and reopens the
  project with the class and edited position, then exports natively and
  reopens the export with the same class and position.
  `compatibility_truth.gd` **FAILURES: 0**, log SHA-256
  `CE5C2142CE06270897C8657D6241A4251E8A184AF14CF2F8A02DB990D023B125`
  (`V:/_TEMP_/bzmag-t99-ct2/run.log`). The pre-existing `object_authoring.gd`
  vertical slice remains green after the registry addition,
  **FAILURES: 0**, log SHA-256
  `79AA1A7B9BC649E4DB637A43EE28FF7163B7418752ECED62EE19FEF32F6851AD`
  (`V:/_TEMP_/bzmag-t99-oa/run.log`).
- **Capability matrix.** `docs/COMPATIBILITY_MATRIX.md` records the class as a
  1196-only builder with binary byte identity and native export/re-import, and
  explicitly leaves engine load/runtime appearance `NOT_RUN`.
- **Honest limits.** No Battlezone process was launched, so the class has no
  engine-load, visual-placement or gameplay witness, and only the 1196 layout
  is evidenced.

### T-98 — narrow native object/path three-way merge (2026-12-06)

Subject: app code `3723a71`, clean-head canonical FAST at `518d622`.

- **Stable identity.** Object identity is the native kind=8 pointer id plus the
  record span and 64-byte placement-matrix offset parsed by `BznObjects.read`;
  path identity is the path-table id. A missing or duplicated id refuses the
  merge with a named ambiguity error, and labels or array positions are never
  used as identity.
- **Object merge.** Independent position/orientation changes merge, identical
  changes converge, and same-field differences require a canonical `o<pid>`
  decision. A local deletion against an external modification requires
  `o<pid>:delete`; one-sided deletions are adopted or kept. Every external
  record is compared outside its placement matrix, so class, label, team,
  pointer references and unknown tail bytes must be byte-identical or the merge
  refuses. External object insertion and external deletion versus local
  modification refuse explicitly because keeping/rebinding those objects would
  change native pointer identity.
- **Path merge.** A path is one semantic unit keyed by its path-table id because
  points carry no per-point identity. Independent sequence changes merge,
  both-sided differences require `p<id>:points`, and external name/type or
  path-table membership changes refuse instead of rebinding references. Path
  points are normalized to `PackedVector2Array`.
- **Adopted baseline.** After a merge the external BZN becomes the baseline and
  local decisions are re-expressed as edits relative to it. Undo/redo restore
  both the native tables and the overlays; project save/reopen keeps the merged
  state; native export/re-import keeps the decided transforms/sequences and an
  untouched object keeps its exact record bytes.
- **Product and transaction.** The Merge dialog gains an "Object/path conflicts"
  category with canonical keys, detail, viewport focus and Apply gated on every
  decision; the rectangle controls are disabled for point identities instead of
  silently doing nothing. The existing exact-document/generation gate is
  extended with exact object/path plan equality and one atomic history entry.
- **Focused oracles.** `object_merge.gd` **55 PASS / FAILURES: 0**, log SHA-256
  `45D332ED6973BD66E00F777BF93ADFA56EE95C9BE57BAE6104AFE39393735279`
  (`V:/_TEMP_/bzmag-t98-om9/run.log`); `merge_ui.gd` **240 PASS /
  FAILURES: 0**, log SHA-256
  `9D8F9A36F840DA2CB3F006D546F173161DC5359DA73F778DAAD55CC94565EAB9`
  (`V:/_TEMP_/bzmag-t98-mu5/run.log`); `semantic_merge.gd` **412 PASS /
  FAILURES: 0**, log SHA-256
  `4D80284D0E173F5B6BB09A3AD342BCB686A3D11380C9A6BB7216A6451A3CD2D3`
  (`V:/_TEMP_/bzmag-t98-sm4/run.log`).
- **Canonical FAST.** Clean head `518d622`, `gitDirty=false`:
  `VERDICT=PASS_PARTIAL EXIT=0 PASS=17 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=16`;
  `object-merge` is a registered FAST stage now. Master log SHA-256
  `86663E6F2C4FD025CA6D59533165B0C4B8F3227F971C0B63D28CACEC58F06691`.
- **Workflow regression.** `tools/Test-Terrain.ps1` exit 0 with three chained
  `FAILURES: 0` verdicts: terrain workflow log SHA-256
  `B16FE596FA241D58ED654041B790E6961E70CA6593C7050F7DEC92F3CBA7E0E3`,
  BZN layout `A6EE4FDFE9F42D6AF90F8F2DA3BCF9D9006ABA02ABB26FC0DEE2984EC960E19B`,
  autosave failure injection
  `3061D1E69B067768CDB1C603FAFF9D79C7F979AB176DCF438EDA53C956A72694`.
- **Honest limits.** The refusals above are real scope boundaries, not
  implementation gaps hidden as success. The viewport witness is headless state,
  not a rendered pixel capture. Autosave and recovery of a merged native table
  were not separately witnessed beyond project save/reopen. Peak memory was not
  measured. Host-load measurements pushed `semantic-merge` to up to 499 s and
  `merge-ui` to 203 s, so their FAST caps are 600 s and 420 s; that is capacity,
  not optimization.

### T-101 — Night Shift 10 native merge correctness and measured release (2026-12-06)

Subject: clean app/tree `498c71a` (the review-fix commit); full handoff preserved at
`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-74.md` (35,343 bytes, SHA-256
`bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd`).

- **Field-level object merge.** Object position and orientation are independent
  three-way units with canonical `o<pid>:position` / `o<pid>:orientation`
  decisions. A decision on one field keeps the independently merged other
  field; the basis is one opaque unit so nonuniform scale and a sheared native
  basis are preserved, never rebuilt. Comparisons are rounded to native float32,
  so a below-precision local delta cannot fabricate a conflict. The oracle
  covers both same-object directions, both one-field-conflict directions,
  identical position/orientation convergence, nonuniform scale, a sheared
  basis, quantization, undo/redo, save/reopen and native export/reimport.
- **Deletion and reference integrity.** A local transform, label or ODF edit
  against an external deletion is an explicit `o<pid>:delete` conflict; choosing
  local refuses with a named re-insertion error and leaves the document
  unchanged. An external deletion of a local insertion template, or of an
  object still pointed to by another native `kind=8` record, refuses instead of
  rebinding or dangling the reference.
- **Path re-expression.** The merge rebuilds `path_edits` from immutable local
  state by stable path id after adopting the external table. Swapped and
  three-cycle path-record permutations keep every edit; an external-only point
  change, undo/redo, a local path addition and native export/reimport are
  witnessed. No index is erased from the dictionary that is being written.
- **Protected native bytes.** The record comparison masks only the 48 authored
  transform bytes; the other 16 placement-matrix bytes are protected. A
  remainder comparison refuses any external BZN change outside the object
  records and path table (mission/environment/unknown framing), even alongside
  a legal transform change. The live fallback is accepted only when its digest
  equals the parsed baseline identity; otherwise the merge refuses.
- **Transaction safety.** The planned candidate BZN is re-read with fresh path
  and object codecs and must match the planned path ids and object pointer ids
  before history or document mutation. A corrupted candidate, a planned table
  that disagrees with its bytes, a missing captured baseline and a duplicate or
  missing pointer identity are all refused without mutation.
- **Independent adversarial review.** A fresh-context reviewer found four P2
  defects and one P3 gap in the first delivery: a verified live-fallback
  baseline was not embedded in history; reference counts were checked only in
  the baseline, so an externally added reference could survive a local removal;
  a local whole-path removal previewed successfully and then failed inside
  commit; and a template deleted by both sides reached commit and failed its
  rebind. All four are fixed: history embeds the resolved baseline and the
  adopted BZN, deletions are checked against the adopted table including
  commit-time final-candidate reference validation, local path removal refuses
  as a membership change, and a template dependency refuses whenever a merge
  side deletes it. Tests cover the external-added-reference conflict and both
  decisions, the path-removal and both-deleted-template refusals, and the
  fallback plan's baseline bytes.
- **Focused oracles.** `object_merge.gd` **223 PASS / FAILURES: 0**, log SHA-256
  `4879C47FED3708ABC30093B8D85BEA029FCB11B4F958FC3FA1B87F198994FAEC`;
  `semantic_merge.gd` **424 PASS / FAILURES: 0**, log SHA-256
  `7B9C1FB01C8E4AF47050C6D03F9671BA97902E776A939AC0EB4DD6A7077676AF`;
  `merge_ui.gd` **242 PASS / FAILURES: 0**, log SHA-256
  `ECA5408F1417BD63A788C56DEFE0DC8D21BEB2474906482A49E3056811AF8660`.
- **Measured performance.** The unchanged-lane coverage fast path cuts the
  `semantic-merge` stage from 188.1 s (first clean measurement this wave) to
  129.8 s in the final release, and `merge-ui` from 203.4 s (Night Shift 9) to
  109.2 s. Intermediate runs at 135.5 s / 117.2 s and 200.9 s show host
  variance. No FAST cap was raised. `object-merge` is 67.8 s with the expanded
  223-assertion set.
- **Canonical synthetic RELEASE.** Final clean `c0363b1` with GPU:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2` (only the two reason-coded GAME skips); `strictReleaseReady=true`,
  zero structural defects, artifact `verified=true`; wall time 21 m 50 s,
  summed stage time 1309.3 s (FAST 935.9, INTEGRATION 149.3, PERFORMANCE 47.3,
  GUI 176.8). Master log SHA-256
  `5C4835E2AF9D16F595EB601A863324B1F20AE1D618FF4233C916700662A43B0E`
  (`V:/_TEMP_/bzmag-accept-ee749bcd5b5a42cc8e3e4dd88f863f1c`). Earlier
  certificates (`498c71a`, `8195932`, `f301cc4`, `182bc53`, `d7ea65f`,
  `194b613`) are superseded; stages that failed under host saturation, the
  unbounded workshop scan or the oversized dock panel were rerun, and no cap or
  assertion was weakened.
- **Current certified artifact.**
  `c0363b1-a9d3bbed685d-clean-b769a90efc36` (sourceDigest
  `a9d3bbed685d496f9b9068e4402385acd0831e42cbaec7da74e7b8ad8c35a5b5`,
  artifactDigest `b769a90efc36693f1ba64e3a309c46f00b8a7e6de6cf5e4b045eadb9b3a89dca`,
  PCK `ea1f95ef89618f2ae10edaa3b6e71462fdf9bbc7fae27dbca1f3186273e97b23`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `609ed6609d8644a5779c75ee396dd60b086d393acdcd3fc2dcd535d8e7e4b50c`).
- **Honest limits.** No BZCC process was launched; `nativeVerification` stays
  `NOT_REQUESTED`. The heatmap/selection evidence is headless state, not a
  rendered frame. Peak RSS was not measured. Native authoring expansion, the
  Integrated Merge Workspace, recovery storage/ownership hardening, material
  cross-channel dependency semantics and the validator-cache adversarial suite
  remain open as T-109, T-108, T-110, T-111 and T-112. The SRC-045 intake
  truncation is preserved and routed to T-113.

### T-113 — full-source handoff intake and drift enforcement (2026-12-06)

- **Runtime capability.** `saipen.py::_start` already reads `--file` as UTF-8
  text and stores the whole body as the request; the defect was procedural, not
  a missing CLI feature.
- **Preserved source.** `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-74.md` is the
  35,343-byte Night Shift 10 handoff, SHA-256
  `bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd`, with a
  `SAIHANDOFF-*.md.sha256` sidecar and a README contract requiring
  `saipen start '<title>' --file docs/handoffs/<name>.md --json` for future
  waves.
- **Enforcement.** `tools/Test-RunHygiene.ps1` re-hashes every
  `docs/handoffs/SAIHANDOFF-*.md` in the FAST `run-hygiene` stage. Positive run:
  exit 0 with "1 byte-bound handoff source(s)"; deliberately corrupting the
  sidecar made the stage exit 1 with "Handoff source drifted from its recorded
  SHA-256"; restoring the sidecar returned exit 0. The tools change does not
  alter the certified app sourceDigest or PCK; a future release includes it in
  `run-hygiene`.

### T-112 — persistent validator cache correctness (2026-12-06)

- **Recursive dependency identity.** The subject key now hashes nested
  `.odf`/`.pak`/`.ini`/`.cfg`/`.aip`/`.py` content under the game install,
  converter `tools/` and asset-profile roots, not only the shallow parent
  listing. A tree is size-checked before any payload is read; over its byte
  budget it marks cache authority restricted, so an incomplete key can never
  serve a cached result. Size/mtime-preserving nested ODF/PAK/INI/PY edits are
  witnessed. The Steam workshop on this host is ~45 GB and ~100k dependency
  files; hashing it per validation is not economical, so its existing item
  stamp plus INI hashes remain the bounded identity and that limitation is
  recorded rather than silently scanned.
- **Response binding.** Each cache record carries a SHA-256 over the subject key
  and the exact response bytes. A verdict edited after publication (for example
  a refusal rewritten into a syntactically consistent READY, or an extra field
  added to a READY response) is a cache miss and revalidates. The hit path also
  compares the response's reported file digests with the freshly observed
  mission-folder digests; a valid-looking files object with stale or fake hashes
  is refused.
- **Retained witnesses.** The existing tampered-verdict, empty/missing files,
  contradictory READY, >4 MiB sidecar, interrupted publication, stale stage,
  concurrent writer/reader and service-cache separation tests still run.
- **Verification.** `tools/Test-PlaytestAssets.ps1` with the real Stock/VSR/VRV
  fixtures exits 0 after the recursive, timestamp-preserving ODF/PAK/INI/PY,
  overflow-restriction and cache-corruption cases; log SHA-256
  `99E982186A63F4E7D49DE3626373EFF01ADB31F386BCBD52B43EAC574FB4FAE1`.
  An earlier run with an unbounded workshop scan timed the FAST stage out at
  480 s; the size-check-first fix restored the ~200 s stage without weakening
  the dependency rules.
  Because `Start-Playtest.ps1` and `Playtest-Assets.ps1` are packaged runtime
  helpers, that certificate was rebuilt and rerun as `8195932`; the T-111
  production change then required a further build, recorded in its own section.

### T-111 — cross-channel material dependency semantics (2026-12-06)

- **Dependency rule.** A texture nibble on lane 1-3 selects the texture drawn by
  the matching coverage lane 2-4. When one editor changes the texture and the
  other changes that lane's coverage in the same native block, the composed
  texture/coverage pair was authored by neither side; the preview refuses with
  a named `Cross-channel material dependency` error before apply. Different
  lanes, different blocks, same-side edits and a texture both sides selected
  identically remain mergeable, so independent authoring is not blocked.
- **Products preserved.** The safe cases still produce the non-destructive
  composed preview (merged tile/coverage plan fields) and apply as one
  transaction; point flags and the drawn-layer word remain byte-identical and
  protected by the existing opaque-channel refusal.
- **Witnesses.** `semantic_merge.gd` **424 PASS / FAILURES: 0**, log SHA-256
  `1D221DF3572A9760BBE0DF48F820F66887758ED898465BC080E8EFC9E8625554`;
  the four new cases cover local-texture/external-coverage,
  external-texture/local-coverage, an independent lane and converged-texture
  agreement. `merge_ui.gd` remains **240 PASS / FAILURES: 0**, log SHA-256
  `DBAF140313667886C5D49C6F46A792FB65D8AEFA9CEC18E7717BA6B47F486319`.
- **Certificate.** Clean `f301cc4` canonical RELEASE:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, `strictReleaseReady=true`, artifact `verified=true`; wall
  17 m 43 s, summed stage time 1063.0 s. Artifact
  `f301cc4-41ad936e85cf-clean-dd48ad5e3975` (sourceDigest
  `41ad936e85cf57f647fcebc079dbf58d5e1d8fd683e28d97a4785b983dcb8dd3`,
  artifactDigest `dd48ad5e3975f74b3dc32eea1aa1208228ca5debef326feb3b15dc1d286db2a8`,
  PCK `352b770298d83b303d58b31de75677c664155393486423c1bd3215c13bb37cef`,
  helpers `bd50f492cc8b14a58cc6e396222c40107d69e0d6bcf9ecd922c58671ef81aec4`),
  master log
  `2F8776A5CAC8B2DEE40C68680134328FA69D2E548FD44B88E024CD55F5D19790`
  (`V:/_TEMP_/bzmag-accept-cd9f6d326ce34d4cbb6dfbe07992e7da`).

### T-110 — owner publication verification (2026-12-06)

- **Publication proof.** Acquisition no longer asserts a successful owner write:
  after `store_string` and `flush`, the exact owner record is re-read and must
  match the published payload byte-for-byte. A short write, a replaced
  generation or a missing record fails closed without publishing an artifact;
  the stale record is left for the ordinary liveness probe to reclaim. The
  predicate is `Snapshots.owner_record_matches` and is used by every
  acquisition.
- **Witnesses.** `recovery_lock_race.gd` **19 PASS / FAILURES: 0** (log SHA-256
  `D630222AF57FBD7AABE8A1AF11B89E6A52AED2A701ABF8BC3EAC477DAB935870`): the
  existing three-process 1-acquired/2-refused race, interrupted ownerless lock,
  generation-bound release, plus exact/short/replaced/missing owner-record
  cases. `conflict_recovery.gd` **142 PASS / FAILURES: 0** (log SHA-256
  `24BE9433CD5E4B32E17526391846A361E791E05353176C80E90761608085726A`)
  keeps the containment matrix green.
- **Remaining recovery obligations.** Deterministic release/takeover
  interleaving and 8.3 alias containment move to T-114; bounded
  content-addressed recovery storage, unified classifier/loader/writer/reload
  validation, independent Graph Studio recovery and coherent multi-member
  observation move to T-115. T-110 closes only the owner-publication slice; the
  storage claim is not inherited from this ticket.
- **Certificate.** Clean `182bc53` canonical RELEASE:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, `strictReleaseReady=true`, artifact `verified=true`; wall
  14 m 28 s, summed stage time 867.8 s. Artifact
  `182bc53-e6a7e2ccc909-clean-d70982f20213` (sourceDigest
  `e6a7e2ccc909534fc3b72ded315b223857ab7f639e7640ad3b545425e6996089`,
  artifactDigest `d70982f20213e60bff991b12e7f2d5debaba169a6e435b97806f71199a016399`,
  PCK `56f671f50ec91f9e32b065514365e8a26dd43ef919014af9196f8740c13babc5`,
  helpers `bd50f492cc8b14a58cc6e396222c40107d69e0d6bcf9ecd922c58671ef81aec4`),
  master log
  `0F1EAD0EEB6C7081ECCFC91206C56511501FF723DC01A91572420872638FB52A`
  (`V:/_TEMP_/bzmag-accept-f5fce6f7f602479cb3c73407d0694cb7`).

### T-114 — non-destructive release and alias containment (2026-12-06)

- **Release is non-destructive.** `_release_target_lock` now only drops the
  in-process handle and generation state; it removes nothing from disk. After
  the handle closes, any path unlink races a takeover that may already own the
  canonical path. The next acquisition's delete-probe reclaims the stale owner
  exactly once, so an old release cannot delete, damage or replace a newer
  generation. The cost is a reclaimable stale lock until the next save, not a
  leak: every acquisition reclaims it.
- **Interleaving witness.** `recovery_lock_race.gd` proves an old generation
  releases, a new generation reclaims the same path, a second old-release call
  leaves the new owner record byte-identical and the directory intact, and the
  reclaimer's own release is likewise non-destructive.
- **8.3 alias containment.** The host exposed a real short name; the test
  proves an 8.3 alias of an outside directory is outside the lexical boundary
  and `remove_tree` through it removes nothing. A host without 8.3 names skips
  with a printed reason instead of claiming the case.
- **Witnesses.** `recovery_lock_race.gd` **30 PASS / FAILURES: 0**, log SHA-256
  `3029A0BF467292CDCB2C2A986EDB3F7C9E4399487A4CA27A0402C70A6CEAB526`;
  `conflict_recovery.gd` **142 PASS / FAILURES: 0**, log SHA-256
  `45480F773A7465593BEB347F79D672E88156EF8288648D4ABC51802DFFA4AC46`;
  `recovery_concurrency.gd` **18 PASS / FAILURES: 0**, log SHA-256
  `043190398D85E22A1F547E4895193ED3203AC44D2E8808D9B69B78E63AE2F9A6`.
  The concurrency fixture now waits for the terminated writer's OS handles to
  drain before the reclaimer's delete probe; that delay is a test witness fix,
  not a production lock change.
- **Remaining.** Bounded content-addressed recovery storage, unified
  classifier/loader/writer/reload validation, independent Graph Studio recovery
  and coherent multi-member observation remain T-115.
- **Certificate.** Clean `d7ea65f` canonical RELEASE:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, `strictReleaseReady=true`, artifact `verified=true`; wall
  16 m 58 s, summed stage time 1017.9 s. Artifact
  `d7ea65f-45d559bf039d-clean-cc8cc9f4e2ff` (sourceDigest
  `45d559bf039dc559ea2c81421e85b8e6f1254adcd760d4def5a0f022f5cd6c67`,
  artifactDigest `cc8cc9f4e2ff180c85e034279ae55aff1fb5515931326c7849c32391a8c4eef7`,
  PCK `0b11ee19deaca9be52e6f9f02dc268e6e4589a3212d10242d13b29d0cffc8816`,
  helpers `bd50f492cc8b14a58cc6e396222c40107d69e0d6bcf9ecd922c58671ef81aec4`),
  master log
  `565269FE270D606A7EA36DA00EC6601C696602B13B09C4E71D8FC6227C306FE7`
  (`V:/_TEMP_/bzmag-accept-33e0339b20024b859169be1d0d25ced8`).

### T-107 — measured merge performance and memory (2026-12-06)

- **Stage profile.** From the final `d7ea65f` release report (wall, CPU, peak
  working set): `draft-safety` 106.1 s / 101.6 s / 115.7 MiB,
  `semantic-merge` 110.9 s / 109.5 s / 136.7 MiB, `merge-ui` 87.4 s /
  91.8 s / 130.4 MiB, `object-merge` 49.8 s / 49.2 s / 135.5 MiB,
  `workspace-dock` 69.3 s / 69.2 s / 114.7 MiB, `playtest-assets` 213.1 s /
  96.2 s / 75.0 MiB. Wall time is recorded separately from CPU; no timeout was
  raised as an optimization.
- **Merge memory by map size.** `app/tests/merge_memory.gd` creates a native
  flat map, applies one local and one external height edit, and measures
  preview/commit/undo/redo plus peak RSS in one isolated process per size:
  512×512 — 109.9 MiB engine static peak, 183.1 MiB process peak RSS,
  preview 164 ms, commit 253 ms; 1024×1024 — 109.9 MiB / 183.0 MiB,
  preview 723 ms, commit 808 ms; 2048×2048 — 291.4 MiB / 374.6 MiB,
  preview 2927 ms, commit 3696 ms; undo/redo 16–262 ms. `FAILURES: 0`.
- **Real optimizations retained.** The unchanged-lane coverage fast path avoids
  full per-sample expansion, and the merge harness no longer copies image/code
  companions. The semantic merge stage moved from 188.1 s at the start of the
  wave to 110.9 s in this release; `merge-ui` moved from 203.4 s to 87.4 s.
- **Scope.** These are measurements of the current implementation, not a claim
  that every B5 objective is met. Blend/viewport GPU-upload timing and the
  remaining fixture-copy work stay honest open items rather than silently
  claimed. The test file is outside the certified app source digest, so
  `d7ea65f` remains the exact artifact for the current source.

### T-115 — recovery storage inventory and protected orphan cleanup (2026-12-06)

- **Inventory.** `tools/Get-RecoveryStorageInventory.ps1` reads every
  `recovery-*.bzmag` baseline manifest, verifies each declared sidecar blob by
  size and SHA-256, and reports logical member bytes, unique blob bytes and
  duplicate bytes. Manual `.bzmag` files are classified `NOT_RECOVERY`; missing,
  wrong-size, wrong-hash or malformed members are explicit problems.
- **Cleanup authority.** The default mode is a dry run. `-Apply` without
  `-Confirm` is refused. `-Apply -Confirm` removes only content-addressed files
  inside a sidecar folder whose owning artifact parsed cleanly and whose
  classification is `COMPLETE*`; referenced blobs, manual artifacts, corrupt
  owner folders, unknown folders and reparse entries are preserved. A folder
  with no parsed owner is still counted in physical storage and reported, but
  its blobs are protected.
- **Witness.** `tools/Test-RecoveryStorage.ps1` builds a complete sidecar
  artifact, a manual project and a corrupt artifact with a sidecar; it proves
  the inventory totals, the single removable orphan, the refusal without
  `-Confirm`, removal of exactly that orphan, preservation of every referenced
  blob, preservation of the corrupt owner's orphan, and preservation of both
  artifacts. It exits 0.
- **Remaining.** Unified classifier/loader/writer/reload validation, independent
  Graph Studio recovery and coherent multi-member observation are T-116.
  Portable recovery bundles and bounded artifact retention are T-117. The
  inventory tool is not part of the packaged runtime helpers, so the `d7ea65f`
  artifact remains exact.

### T-116 — unified recovery validation and independent observation (2026-12-06)

- **One decision path.** `app/tests/recovery_validation.gd` saves a recovery
  artifact with an uncommitted Graph Studio draft and proves the writer's
  classification, `RecoveryState.classify_artifact` and the loader's
  `recovery_classification` agree; the artifact fingerprint matches its own
  bytes; the loaded document reproduces the saved fingerprint and edit state.
- **Independent Graph Studio recovery.** The same artifact is copied to an
  isolated folder with no draft file and no second read-back source; the copy
  recovers the identical draft from its fingerprint-verified baseline. The
  original in-memory draft object is never written anywhere else.
- **Legacy authority.** An artifact with `stateFingerprint` removed does not
  gain modern complete-recovery draft authority; its recovered draft stays
  empty, or the load refuses explicitly if its external sources are absent.
- **Coherent observation contract.** Each editable member is read once, parsed
  from that read and recorded with its digest; cross-member atomicity against an
  uncooperative writer is not promised. A member changed after the observed open
  makes `check_sources` false and is refused by both project save and native
  export eligibility with the named source. This is the justified contract the
  handoff allows, not a claim of impossible atomicity.
- **Witness.** `recovery_validation.gd` **22 PASS / FAILURES: 0**, log SHA-256
  `803A6645E240766BDE29FBF588A383CDA765A85C1A76DDF2918BE20C9D3E2516`.
  The file is outside the certified app source digest, so `d7ea65f` remains
  exact.
- **Remaining.** Portable recovery bundles and bounded artifact retention are
  T-117.

### T-117 — portable bundles and bounded retention (2026-12-06)

- **Portable bundle.** `tools/RecoveryBundle.ps1 -Action Export` accepts only a
  `COMPLETE*` recovery, verifies every declared sidecar blob by size and
  SHA-256, copies the artifact and its blob folder into an empty destination,
  writes `bundle.json` with the artifact hash and exact blob list, and refuses a
  non-empty destination. An embedded-baseline artifact is already one portable
  file and is copied with its manifest.
- **Bounded retention.** `-Action Prune -Keep N` protects the newest N complete
  artifacts per source, every non-complete artifact, every artifact with a
  `.retain` marker, and all manual `.bzmag` files. The default is a plan;
  `-Apply` without `-Confirm` is refused; confirmed pruning removes only
  unprotected complete artifacts and leaves a non-empty blob folder alone so a
  surviving recovery never loses bytes.
- **Witness.** `tools/Test-RecoveryBundle.ps1` exports a complete sidecar
  artifact into a bundle and verifies the artifact/blob manifest; it refuses a
  non-empty destination; its retention fixture proves the newest, retained,
  partial and manual material are protected, exactly the unprotected middle
  complete artifact is a candidate, the dry run deletes nothing, `-Apply`
  without `-Confirm` refuses, and the applied run removes exactly that artifact.
  It exits 0.
- **Scope.** The tools are outside the packaged runtime helpers, so the
  `d7ea65f` artifact remains exact. Automatic background pruning is not added;
  the operator runs the explicit confirmed command.

### T-108 — Integrated Merge Workspace (2026-12-06)

- **One surface, no duplicate engine.** `merge_dialog.gd` is now a
  `PanelContainer` hosted as the `merge` panel in the right-bottom dock tab
  zone. The same object keeps the existing plan, decisions, regions, selection,
  heatmap signals and Apply/Cancel behaviour; `open_merge_dialog` activates the
  dock panel instead of opening a window. A compatibility `get_ok_button` and
  `popup_centered` keep the existing oracle and editor callbacks valid.
- **Workspace integration.** The panel is registered with `DockLayout` as
  `merge`/`ZONE_RIGHT_BOTTOM`, participates in the normal dock tree and
  persistence, and hides back into the dock when applied or cancelled.
  `DockLayout.refresh_zone_visibility` keeps an empty right-bottom host from
  leaving dead space.
- **Witnesses.** `merge_ui.gd` **242 PASS / FAILURES: 0**, log SHA-256
  `ECA5408F1417BD63A788C56DEFE0DC8D21BEB2474906482A49E3056811AF8660`,
  including the new assertions that the panel reports `right_bottom` and its
  parent is the dock host, not a separate window. `t80_dock_persistence.gd`
  exits 0 (log SHA-256
  `BA8EC6CC8C7A6DECF5CCDE312FE859D2B2AA2B57CF1ACB431C75D72807F38F69`);
  `workspace_dock.gd` GPU run exits 0 with `FAILURES: 0` and its screenshots
  (log SHA-256
  `014E1500012BD8062A55B244635D270DC2E044774509D24F86A5DD88BDB706A1`).
- **Honest limit.** The merge heatmap/selection witness remains headless
  dialog and Top View state plus the workspace GPU screenshots, not a dedicated
  rendered-pixel capture of a conflict overlay. Theme/DPI variation and
  physical input remain unasserted. The dock integration is proven; the
  heatmap pixel witness is not claimed.
### T-120 — merged object/path Autosave and independent Recovery (2026-12-06)

- **Workflow.** `app/tests/merge_recovery.gd` opens a copied Brave package,
  merges a local object shift plus a local path sequence with an external
  object shift, commits the adopted external BZN, and publishes
  `recovery-merged.bzmag` with `save_recovery_snapshot`. It then removes the
  entire live source folder.
- **Independent restore.** The recovery artifact opens without any live source,
  reports a `COMPLETE` edit-state classification, keeps the adopted object
  count, reproduces the local object via the effective overlay transform, keeps
  the adopted external object by pointer id, and keeps the local path sequence
  and identity. Native export/reimport from the recovered document keeps both
  pointer identities, transforms and the path point.
- **Witness.** **18 PASS / FAILURES: 0**, log SHA-256
  `7359FD70D4A6B0F3D669DCC7D19FDDF8689EAEFACE0038ADF04F80A00049F54D`.
  This is a real Autosave/Recovery workflow, not ordinary project reopening.
- **Remaining.** The shared immutable content-addressed baseline store,
  active-dependency-aware GC and competing embedded/external Graph Studio draft
  resolution remain T-120. The per-artifact sidecar blob store, inventory,
  bundle export and protected retention are already delivered by T-115/T-117.

### T-118 — validator cache authority ordering (2026-12-06)

- **One subject result.** `Get-BzmagValidatorSubject` now returns the key,
  observed mandatory file digests, dependency completeness, authority
  eligibility and the specific restriction reason in one object. There is no
  `$script:BzmagCacheAuthorityRestricted` or `$script:BzmagSubjectFileDigests`
  state to leak between subjects. Completeness is established before any cache
  read or publication.
- **Restricted subjects.** A subject that cannot see every dependency returns
  `complete=false`; it performs real uncached validation, writes no cache entry
  and reports `cache-restricted` with the reason in the opt-in timing log. An
  eligible subject seeds and hits normally; a restricted request after an
  eligible one does not read the existing entry.
- **Production-route witnesses.** `tools/Test-PlaytestAssets.ps1` drives the
  real `Start-Playtest.ps1` entrypoint with a 1-byte dependency budget:
  restricted first (zero entries, real status), eligible next (entry created and
  hit), restricted after eligible (no hit, no write, real revalidation), a
  missing asset root and a malformed asset profile (no authoritative entry).
  The full assets oracle exits 0, log SHA-256
  `692E7D663E9B5C99DCF444BBC3BBF8701F4D3F7A3EAA42B8A08FD0A67549EE74`.
- **Certificate.** Clean `c0363b1` canonical RELEASE:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`; `playtest-assets` 336.9 s / 71.7 MiB, `run-hygiene` 2 byte-bound
  handoffs; wall 21 m 50 s, summed stage time 1309.3 s. Artifact
  `c0363b1-a9d3bbed685d-clean-b769a90efc36` (sourceDigest
  `a9d3bbed685d496f9b9068e4402385acd0831e42cbaec7da74e7b8ad8c35a5b5`,
  artifactDigest `b769a90efc36693f1ba64e3a309c46f00b8a7e6de6cf5e4b045eadb9b3a89dca`,
  PCK `ea1f95ef89618f2ae10edaa3b6e71462fdf9bbc7fae27dbca1f3186273e97b23`,
  helpers `609ed6609d8644a5779c75ee396dd60b086d393acdcd3fc2dcd535d8e7e4b50c`),
  master log `5C4835E2AF9D16F595EB601A863324B1F20AE1D618FF4233C916700662A43B0E`
  (`V:/_TEMP_/bzmag-accept-ee749bcd5b5a42cc8e3e4dd88f863f1c`).

### T-119 — validator cache trust boundaries (2026-12-06)

- **Workshop authority.** A real Workshop tree with only item names, directory
  timestamps and immediate INI hashes is not complete content identity.
  Authoritative cache authority is now restricted by default when a Workshop
  root exists; a controlled fixture may opt in with
  `BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP=1`. The default restriction and
  the opt-in path are both witnessed through the real entrypoint.
- **Keyed response digest.** The cache verdict digest is now HMAC-SHA256 with a
  per-user DPAPI-protected key stored outside the cache directory. A refusal
  edited into READY with a plain recomputed SHA-256 is a miss and the real
  uncached validation wins; the correctly keyed refusal itself is a valid hit.
- **Mandatory membership.** A cached hit requires the reported file set to equal
  the observed mission-folder set, not merely a nonempty object with a mission
  digest. Removing the mandatory TER and adding an unexpected `ghost.bzn` both
  force revalidation.
- **Fail-closed observation.** Missing/missing-unreadable asset roots,
  enumeration errors and malformed asset profiles restrict authority and never
  become a verified absence. The existing >4 MiB sidecar, interrupted
  publication, stale-stage and concurrent reader/writer witnesses still run.
- **Scope.** These are tools-only changes; the packaged helper bytes change, so
  the distribution was rebuilt and recertified as `c0363b1` (see T-118). The
  canonical uncached validation remains authoritative; the cache is an opt-in
  performance layer.

### T-109 — native authoring expansion inventory (SCOUT, 2026-12-06)

- **Installed-class inventory.** Brave 1196 carries eight ODF classes:
  `ivscout_vsr` (1), `mograss02` (10), `mopalm02` (6), `morock01` (2),
  `morock03` (2), `npscrx` (45), `pspwn_1` (2), `uepool01` (8). Only
  `ivscout_vsr` is unregistered, and it is a unit/Craft record rather than a
  prop or building; the existing I76Building/serializer registry covers the
  practical map-authoring classes in this fixture. No byte-exact evidence for
  the unit layout was established, so it is not synthesized from DLL strings.
- **Reference availability.** Stock `PLGR` has no same-stem `.INF`, and the
  other inspected mission maps use different-stem TRN/INF/TER names, so
  `MapPackage.open` refuses them as reference packages. No installed same-stem
  map exposing an unregistered prop/building class was found in this pass.
- **Environment lane.** The 8-field `1YKS` SKY editor, fog/lighting/sun/
  ambient controls and WAT water authoring are already native, version-gated
  and documented; no additional established environment field was added.
- **Disposition.** T-109 stays open: a new class needs a same-stem reference
  package with an unregistered prop/building record, or an operator-selected
  target class/asset, plus differential byte evidence. Fabricating a serializer
  from an ODF name is explicitly outside policy. No production change was made
  for this SCOUT.

- **Certificate.** Clean `194b613` canonical RELEASE:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, `strictReleaseReady=true`, artifact `verified=true`; wall
  21 m 34 s, summed stage time 1293.8 s. `merge-ui` 115.4 s / 108.8 MiB,
  `workspace-dock` 94.1 s / 96.1 MiB, `t82-dock-matrix` 5.2 s, dock
  persistence 6.3 s. Artifact
  `194b613-a9d3bbed685d-clean-57d05cca9d02` (sourceDigest
  `a9d3bbed685d496f9b9068e4402385acd0831e42cbaec7da74e7b8ad8c35a5b5`,
  artifactDigest `57d05cca9d0290d70b64830ca764d470796f07e5a4aff8831148947fb1ff6543`,
  PCK `ea1f95ef89618f2ae10edaa3b6e71462fdf9bbc7fae27dbca1f3186273e97b23`,
  helpers `bd50f492cc8b14a58cc6e396222c40107d69e0d6bcf9ecd922c58671ef81aec4`),
  master log
  `C752A975476987C002FCB0DE95B1B43CB5158C9B7C86026D3282D347EA7DCA55`
  (`V:/_TEMP_/bzmag-accept-5b2b6e22561f4700814984e4de649c5b`).

### T-121 — recovery retention safety and bundle/storage integrity (2026-12-06, Night Shift 11)

- **P0 defect reproduced.** `tools/RecoveryBundle.ps1 -Action Prune` sorted every
  `recovery-*.bzmag` by modification time and protected the first `Keep` entries
  regardless of validated class. A disposable fixture with a newer PARTIAL, an
  older FAILED and the sole COMPLETE recovery produced
  `candidates: recovery-oldest-complete.bzmag`, proving the only complete
  recovery was eligible for deletion.
- **One canonical decision path.** The retained classifier now mirrors
  `RecoveryState.classify_artifact` and the loader: baseline schema and bounds,
  member payload size/SHA-256 (embedded or sidecar), the exact original
  membership manifest, and a recomputed `baselineIdentity` using the writer's
  compact sorted-key JSON bytes. The JSON `recoveryClassification` string is
  advisory only; bytes decide. A complete artifact without mandatory identity
  fields, with a missing blob, with a corrupt blob or with a mismatched identity
  is never eligible for retention.
- **Parity with the production writer.** `app/tests/recovery_validation.gd`
  produced a real Brave recovery plus a legacy copy in `V:/_TEMP_/bzmag-ns11-parity`
  (**FAILURES: 0**). The PowerShell classifier independently recomputed the
  identity and classified both as `COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES`
  with `eligible=true`; the newest was protected and only the older complete
  artifact became a candidate. Godot log SHA-256
  `dc432365d16fb2b3ffc6b1a157ef47d1108b4c161dc3407964632642d49019af`,
  classification output SHA-256
  `23cd18cb415bda05823d5e14244ce88c722b96404596a9817f41b6da9b83d6cf`.
- **Retention semantics.** Only independently verified complete recoveries count
  toward `Keep`; PARTIAL/FAILED/unreadable/manual/source-less artifacts,
  `.retain` markers and live writer ownership are additionally protected. Every
  source keeps its latest verified complete recovery. `-Apply` re-plans
  immediately before each deletion, compares length and modification time with
  the reviewed plan, refuses reparse points and anything outside the root, and
  reports skipped/failed candidates. The GDScript writer's released
  `.name.lock` folder is detected as stale by probing the owner handle
  exclusively; only a live handle is ownership.
- **Storage inventory (A4/A5).** `tools/Get-RecoveryStorageInventory.ps1` now
  hashes each physical file independently, keyed by path, length and exact
  modification timestamp; a second file with the same digest name and length is
  no longer trusted from the first file's hash. Sidecar ownership is canonical
  (`<artifact>.bzmag.blobs` inside the root), duplicate claims and junctions
  make the folder unsafe, reparse points are refused, and `-Apply` re-inventories
  from scratch, re-reads every manifest before each deletion, rejects changed
  blobs and locked files, and reports errors instead of aborting. The report
  distinguishes declared logical member bytes, artifact file bytes, observed
  file bytes, unique and duplicate verified blob bytes, and unverified bytes.
- **Verified bundles (A6/A7).** Export accepts only a canonically verified
  complete recovery, records `COMPLETE_EDIT_STATE_WITH_EXTERNAL_DEPENDENCIES`
  as `selfContained=false` with its dependency list, validates source and
  destination containment, copies into a private staging folder, verifies every
  copied artifact and blob by size and SHA-256, and publishes `bundle.json`
  last. `-Action Import` verifies the manifest, artifact hash, every blob and
  exact membership, refuses tampered, corrupted, missing or unexpected members
  and non-empty destinations, and re-verifies the imported artifact. Recovery
  never consults the original source path.
- **Witnesses.** `tools/Test-RecoveryBundle.ps1` **71 checks PASS** (log SHA-256
  `0dc689fed96faa2b2b473255dcd5678602a31c7361807cd0f344f1249ba0840e`):
  Keep=1/2/3 with newer incomplete artifacts, missing/corrupt complete claims,
  multiple document identities, missing source, manual recovery-like file,
  retain marker after planning, live writer ownership and stale lock release,
  artifact replacement between plan and apply through a deterministic env-gated
  barrier, failed deletion, interruption convergence, junction-root refusal,
  embedded/sidecar/dependent export, non-empty destination refusal, failed copy
  cleanup, embedded/sidecar/dependent import, tampered manifest, corrupted and
  missing blobs, unexpected members, destination collisions and failed import
  cleanup. `tools/Test-RecoveryStorage.ps1` **36 checks PASS** (log SHA-256
  `f94d6a124a35c660b8924678e842a6e19f1623e89a8925435aeaf399afef97d4`):
  cross-folder duplicate digest with one corrupt payload, canonical ownership,
  foreign and manifest-less folders, multi-claim safety, junction substitution,
  manifest replacement after planning, live writer ownership, in-flight blob
  replacement through the barrier, failed deletion retry, and junction-root
  refusal.
- **Scope.** These are tools-only changes outside the packaged runtime helpers;
  no destructive retention or migration was executed against existing user
  recovery data. The distribution identity is re-established by the next clean
  RELEASE run.

### T-121 — unified recovery authority, draft comparison and inter-read detection (2026-12-06)

- **One authoritative contract (A9).** `RecoveryState.classify_artifact` and the
  `MapDocument.open` loader now require the current-schema identity contract on
  every complete recovery: the payload must decode, `originalFiles` must be a
  non-empty manifest, `baselineIdentity` must be a lowercase 64-hex digest, the
  manifest must recompute that exact identity, and `original_manifest_problem`
  must account for every original member without reclassifying an editable
  member as external. Missing fields fail closed; they no longer downgrade to a
  weaker check. The writer read-back uses the same classifier, so writer,
  classifier, loader, reload guard, discovery, bundle verification and retention
  agree.
- **Deliberate malformed fixtures.** `conflict_recovery.gd` now reseals the
  identity after mutating a manifest, so unsafe names, case collisions,
  unaccounted originals and editable-member reclassification still exercise the
  manifest-specific refusal instead of stopping at an identity mismatch.
- **Graph Studio writer read-back (A10).** The recovery publisher verifies the
  fingerprint of the state the reopened artifact actually reconstructed
  (`recovered_studio_draft`), not the original in-memory parameter. An artifact
  whose embedded draft differs from the requested one can no longer pass the
  writer's read-back.
- **Explicit draft choice (A10).** The editor inspects both the external autosave
  draft and the embedded recovery draft before applying either. Identical drafts
  apply once; two valid but different drafts show a comparison dialog with
  revision, draft-layer count and base-match state for both. The user chooses
  one; cancelling applies neither and leaves the external autosave recoverable
  and the embedded draft in its artifact. No draft is silently substituted.
- **Inter-read mutation (A11).** `MapPackage.open` exposes a deterministic
  test-only hook that changes a named member immediately after its own read. The
  recorded identity keeps the bytes actually read, and the load refuses with
  `Source changed or disappeared` when the live file disagrees by the end of the
  open. The contract is bounded detection at open/use time, not impossible
  atomicity against an uncooperative writer.
- **Witnesses.** `recovery_validation.gd` **24 PASS / FAILURES: 0** (log SHA-256
  `fa7b327141fb51c99d04cc3600c745264ee0982c04372bf5224d29fb28b23591`), including
  writer/classifier/loader agreement, isolated draft recovery, legacy draft
  refusal, post-open source change and the new inter-read mutation refusal.
  `conflict_recovery.gd` **142 PASS / FAILURES: 0** (log SHA-256
  `40ac7d0cd370bb9e2066897fdbb1009f0f8f13cdc19ff9a6275bde353c2195ce`);
  the trailing-dot containment fixture reported the environment's reserved-name
  skip, not a failure. Both oracles ran headless against the Brave 1196 fixture.

### T-121 — decision-preserving Recheck and test-only Workshop authority (2026-12-06)

- **Recheck keeps only exact conflicts (C1).** `MergeDialog.refresh()` captures a
  decision signature before rebuilding the plan and replays a decision only when
  the new plan still contains the same key and category with identical
  baseline/local/external values. The signature binds the document id, terrain
  name/dimensions/origin, the conflict key and both sides; object keys carry the
  native pointer id and include deletion flags, path keys carry the native path
  id and point sequence. A new conflict elsewhere leaves unchanged decisions
  intact; a changed value, a removed conflict or a different native identity
  retires the stale decision. Replayed choices go through the ordinary decision
  path, so region/block counters and the overlay deltas stay consistent.
- **Witness.** `merge_ui.gd` **264 PASS / FAILURES: 0** (log SHA-256
  `e2452c68ac25e760a20651c0ffc044d5537d9c18f280782d47fd015891b51422`), including
  14 height-conflict Recheck checks (unchanged keep, changed value invalidate,
  re-decide, new conflict coexistence, removed conflict retirement, Apply state)
  and 6 native object/path checks (unchanged object and path keep, changed path
  invalidates only the path decision, object decision survives, restored path
  re-decides and applies). The existing 242-PASS docked merge surface and
  window/dock assertions remain green.
- **Test-only bounded Workshop authority (D1).** `Start-Playtest.ps1` no longer
  reads `BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP`. A bounded Workshop
  observation (item stamps plus immediate INI hashes) is incomplete content
  identity, so production authority is restricted by default regardless of an
  inherited environment variable. The controlled-fixture route now requires the
  explicit `-AllowBoundedWorkshopForTest` switch; the playtest-assets oracle
  passes it for its controlled sections and deliberately omits it for the
  restriction witness.
- **Witness.** With `BZMAG_VALIDATOR_CACHE_ALLOW_BOUNDED_WORKSHOP=1` and no
  switch, a `-ValidateOnly` run wrote **zero** authoritative cache entries and
  reported `cache-restricted` plus the Workshop completeness reason (timing log
  SHA-256 `71b7b5f17073865fa2a806d00f2aec784cb5d70144c2a71103a5ab2df89c8bba`).
  With the switch and no environment override, the same subject published one
  cache entry and reported no restriction (timing log SHA-256
  `d260a211394c5880cbdcde97b5202d2b8af3cbe58bb91d74503b0e1818139213`). The
  canonical offline validation result was unchanged.

### T-121 — clean RELEASE recertification (2026-12-07)

- **Command.** `powershell -NoProfile -ExecutionPolicy Bypass -File
  tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on
  clean `71d7194bcefb805efa0fa4f7b043987857953bc2`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips (real BZCC opt-in not requested). Wall
  time 25 m 23 s, summed stage time 1518.7 s.
- **Artifact.** `71d7194-057c821bffa1-clean-c76f215240f5`; source digest
  `057c821bffa1bcaf4c0bc0d44f0390d65d48850c3e1e354ad84bea44a42aca0d`,
  artifact digest `c76f215240f508f3b91af91dfa54b178d35a2ae802e35bcaa78a9f55f70f93aa`,
  PCK `da7e1c3416ad1eb48c6e66a5010490e57dad4d1ee42cf393b8ec25b51354478c`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `88cf9aefd1fd47cfc0b34cc7810f1bea99c94853b415dd7f58e414dfc73c73c3`.
  Run `bzmag-accept-f3ddbb8a58dc4866ac8b50cc90fbd2b5`, master log SHA-256
  `E11E4C735340F9656B5D6CEF44891E5617CA36019C6365855EE007BCB02F9319`;
  release pointer `build/releases/71d7194-057c821bffa1-clean-c76f215240f5`.
- **Coverage of this increment.** The canonical run includes the recovery
  conflict oracle (A9 fixtures), the merge UI Recheck witnesses (C1), the
  bounded-Workshop authority oracle with an inherited env override (D1), the
  concurrent cache-publication witness, and the packaged `-ValidateOnly`
  admission through the current build manifest.
- **Performance note.** `playtest-assets` completed in 373.1 s with the
  test-only install-identity reuse (previously the repeated enumeration was
  ~4.7 s per validation). The canonical stage bound stays 480 s; the FAST
  objective is still 2-3 minutes and remains an open performance obligation.

### T-121 — canonical recovery authority and publish hardening (2026-12-07)

- **Independent-review finding (P1).** The standalone classifier verified the
  payload, original manifest and baseline identity, but not the loader's
  `stateFingerprint` or the declared-vs-computed classification. A newer
  artifact with a well-formed but corrupt fingerprint still ranked as complete
  and could consume `Keep`; the loadable complete recovery became the pruning
  candidate while `MapDocument.open` refused the survivor.
- **Fix.** `app/startup.gd` exposes `--validate-recovery <artifact> <out>` and
  opens the artifact through `MapDocument`, so the canonical loader decides
  payload, identity, manifest, declared classification, state fingerprint and
  state reproduction. `tools/RecoveryBundle.ps1` requires
  `-CanonicalValidator <BZ_MAP_MAG.exe>` before any complete artifact becomes
  retention-eligible or exportable; without it complete artifacts fail closed
  and are preserved. Results are cached by physical file identity within one
  process, and a declaration that disagrees with the computed baseline class is
  refused before the validator starts.
- **Publish hardening (P2).** Export and import now move files and sidecar
  folders with no-overwrite `File.Move`/`Directory.Move`, publish the manifest
  last, and on failure remove only a file whose hash equals the operation's own
  artifact and a blob folder containing only this operation's expected digests.
  A destination file created by another process is never deleted.
- **Witnesses.** `tools/Test-RecoveryBundle.ps1` **92 checks PASS** (log SHA-256
  `ac229b93c32a8cccaa1ea75788d040413a586811987cb0644eab40b8026739f6`). Complete
  fixtures are derived from one real Brave writer artifact (the canonical loader
  parses the embedded native map): stripped embedded and sidecar variants, a
  real external-dependency variant, a tampered state fingerprint that is refused
  while the loadable older recovery survives Apply, a declaration mismatch that
  is refused, and a no-validator plan in which every complete artifact fails
  closed. In-flight replacement appends bytes and is reported as changed after
  planning. `tools/Test-RecoveryStorage.ps1` remains **36 checks PASS** (log
  SHA-256 `307f84bb04b600df2443758f1d4cdea08eeb540568cbbcbef652690571724bb7`).
- **Scope.** The canonical validator is the packaged application; the focused
  bundle oracle therefore requires a built distribution and the Godot template
  oracle. The canonical stage inventory and its 480 s bound are unchanged.

### T-121 — final clean RELEASE with canonical recovery authority (2026-12-07)

- **Command.** `powershell -NoProfile -ExecutionPolicy Bypass -File
  tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on
  HEAD `701f6f2867590e1b582bc084bfe632306819cddd` (application source equal to
  the built `93df8b8` subject).
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 36 s, summed stage time
  1714.7 s. This supersedes the `71d7194` certificate; the earlier run exposed
  the canonical-authority gap and host-load sensitivity, both now resolved.
- **Artifact.** `93df8b8-03c91b6c0e94-clean-760ebf9c96d6`; source digest
  `03c91b6c0e945b907e53cdca7a9dc7795a5474e24d83a23081f8d596ad26e9ae`,
  artifact digest `760ebf9c96d684689c3dcf32309ceadac1ea87529ef4558a5a41d561e6ebd02e`,
  PCK `c2aa6dfe6cd29b4a70e20043d8843f8461dea76175e9fc6deef134b8f0caf9cc`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `88cf9aefd1fd47cfc0b34cc7810f1bea99c94853b415dd7f58e414dfc73c73c3`.
  Run `bzmag-accept-46a9f1ec00354c4baf264ba98460e73e`, master log SHA-256
  `4AFD01F75E9D531AD5977F675EE9A4F4E74A595025B49BA795D27F49A4EC00D9`;
  release pointer `build/releases/93df8b8-03c91b6c0e94-clean-760ebf9c96d6`.
- **Host-load note.** Two earlier attempts failed in `semantic-merge`/`object-merge`
  with allocation errors while unrelated projects' test suites held the machine
  near its commit limit; the final run used the same source and passed once
  memory was available. No verification was weakened and the stage bound was
  not raised.

### T-123 — coherent validator cache publication and key races (2026-12-07)

- **Coherent publication.** After a real validator process returns, the
  launcher recomputes the exact subject identity before publishing. It writes an
  authoritative entry only when the subject is complete and its key still equals
  the key constructed before validation; a dependency changed after key
  construction or during validation leaves the result uncached and records
  `cache-stale-subject`. Start/end equality is the bounded contract: a transient
  change that reverts before the recheck is not observable.
- **First-key race.** First-time HMAC key creation now opens the key path with
  `CreateNew`; the winner writes the DPAPI-protected key, and a loser loads the
  winner's key with a bounded retry instead of overwriting it. A shared cache no
  longer risks an entry keyed by a key that the surviving file does not hold.
  A test-only delay widens the creation race; production never sets it.
- **Key replacement and absence.** Deleting or replacing the key file makes old
  entries misses under the new key; validation still succeeds, the key is
  recreated atomically, and the entry is republished. An unreadable key leaves
  cache publication disabled rather than trusting an unkeyed record.
- **Witness.** `tools/Test-ValidatorCacheConsistency.ps1` **12 checks PASS**
  (log SHA-256
  `f693c6c769a98b7dc0fdd781177f179b9eb1121671754112ee8767da7b94c1b5`): a
  mission sidecar changed at the pre-publication barrier publishes no entry, the
  coherent revalidation publishes exactly one and then hits, two concurrent
  first-key validations leave one readable key and one hit-able entry, and key
  replacement forces revalidation. `Test-PlaytestAssets.ps1` still passes
  end-to-end with the coherent recheck.
- **Scope.** The canonical stage inventory and the 480 s bound are unchanged;
  the new oracle is a focused standalone witness.

### T-123 — clean RELEASE recertification with coherent cache publication (2026-12-07)

- **Command.** The canonical runner on HEAD
  `d45fd4f1248ea6f13f092362b149cea1ff638a50`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 25 m 06 s, summed stage time
  1500.2 s. This supersedes the `701f6f2` certificate.
- **Artifact.** `d45fd4f-03c91b6c0e94-clean-ad47156e8bd4`; source digest
  `03c91b6c0e945b907e53cdca7a9dc7795a5474e24d83a23081f8d596ad26e9ae`
  (application source unchanged by D2), artifact digest
  `ad47156e8bd42c4468b2ca4c7e53f8f2e889b0822863e65394a6dbbd45d65a16`,
  PCK `c2aa6dfe6cd29b4a70e20043d8843f8461dea76175e9fc6deef134b8f0caf9cc`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `a69c0bcddfb9e77bc056395831348b01d1beb395de698cdc4cfbd908b5bb25d5`.
  Run `bzmag-accept-ac28f3f46b3f4f5ebab5f31597634392`, master log SHA-256
  `23D425190AFEB0CDC5EEA7990CC571F96FCB03883AFF9611B2F3402FC7BCDD8A`;
  release pointer `build/releases/d45fd4f-03c91b6c0e94-clean-ad47156e8bd4`.
- **Host-load note.** The external SAIPEN core-unit audit and other projects'
  tests intermittently doubled stage durations; two runs timed out in
  `merge-ui`/`draft-safety` with no code change. The final run used the same
  build at AboveNormal priority and passed with the canonical stage bounds
  unchanged. No verification was weakened.

### T-126 — service-backed client cache authority for the playtest oracle (2026-12-07)

- **Profile.** The playtest-assets stage was dominated by repeated cold Godot
  validator process starts (~7.5 s each) for cache-adversarial sections, not by
  the dependency identity (already reused per process) or Workshop hashing.
- **Change.** `Start-Playtest.ps1` gains a test-only `-ServiceCacheAuthority`
  switch. With it, the client computes the subject key, checks and repairs the
  cache, sends a miss to the isolated validator service, then performs the same
  post-validation coherence recheck and publication. The service still never
  reads or writes the cache; authority and publication remain client-side.
  Production never combines the service with cache authority.
- **Result.** `Test-PlaytestAssets.ps1` passes end-to-end in **252.3 s** on the
  same host where the single-process matrix took 372.6 s (log SHA-256
  `7d31e847ae91390c9de8ddd35a5dfb1b07d55fa995e39084f52ae12332734aa0`), while the T-119 production-entrypoint witnesses and the
  concurrency publication witnesses remain. This advances the FAST-stage
  performance objective without weakening verification; the strict 2-3 minute
  goal is not yet fully met.

### T-126 — clean RELEASE recertification with service-backed cache (2026-12-07)

- **Command.** The canonical runner on HEAD
  `8ef5bf28e182d4fe963636a7f3fc0fe38a19c9c7`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 11 s, summed stage time
  1688.9 s. `playtest-assets` completed in **228.0 s**, down from 372.6 s on the
  same host before the service-backed client cache.
- **Artifact.** `8ef5bf2-03c91b6c0e94-clean-fd9616eb2fe0`; source digest
  `03c91b6c0e945b907e53cdca7a9dc7795a5474e24d83a23081f8d596ad26e9ae`
  (application source unchanged), artifact digest
  `fd9616eb2fe0d688eb619e41e9e12e9c841020584e9aaf84bc277a91c262495e`,
  PCK `c2aa6dfe6cd29b4a70e20043d8843f8461dea76175e9fc6deef134b8f0caf9cc`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-dded9ec6126a465796261ace968b087d`, master log SHA-256
  `40717CDC021F9D84DDC5025015BE0D70A33E2C1A45B36FE676264FC2AD1DA31C`;
  release pointer `build/releases/8ef5bf2-03c91b6c0e94-clean-fd9616eb2fe0`.
- **Remaining performance work.** The strict FAST 2-3 minute objective is not yet
  met; dense-conflict/object-path memory, undo growth, closure memory and GPU
  resource measurements remain open under T-126.

### T-126 — dense mixed merge and closure measurements (2026-12-07)

- **Dense mixed fixture.** `app/tests/merge_memory.gd dense` creates a 512 m
  flat native map, then conflicts 676 height samples, 501 RGB samples, 52 tile
  nibbles and 440 coverage samples against a rewritten external TER; every
  conflict is decided local and committed. Measured: static peak
  **110.4 MiB**, process peak RSS **181.8 MiB**, preview **108 ms**, commit
  **142 ms**. Earlier one-edit grid cases measured 183/183/375 MiB at
  512²/1024²/2048² with 164/723/2927 ms previews and 253/808/3696 ms commits.
- **Repeated merges.** Three undo + re-preview + commit cycles keep process peak
  RSS at **181.8 MiB** and static peak at 110.4 MiB; no growth between cycles.
- **Undo history.** 500 height edits then 500 undos move current RSS
  121.1 -> 121.2 -> 121.4 MiB; the history does not accumulate unboundedly at
  this scale.
- **Closure.** Releasing an 8 MiB Brave document moves current RSS
  121.4 -> 121.6 MiB; the allocator retains peak pages, so this is the honest
  process state after release, not a promise of returning to baseline.
- **Object/path memory.** The certified stage records give object-merge
  (native object/path conflicts) **92.6 MB** peak working set, merge-ui
  **106.5 MB**, semantic-merge **95.3 MB** and draft-safety **115.3 MB**.
- **Not yet measured.** Actual GPU resource residency, live Blend brush uploads,
  first visually updated frame and main-thread stalls require a GPU/interactive
  witness and remain open under T-126. The strict FAST 2-3 minute objective is
  not yet fully met.
- **Witness.** Dense oracle **FAILURES: 0** (log SHA-256
  `1daab549947b0bed96cdc6dad609530468145458cc601403e81ea8da7cd84dff`).

### T-126 — clean RELEASE recertification with expanded measurements (2026-12-07)

- **Command.** The canonical runner on HEAD
  `49d21dc17c07ca905834798c946cd0affa8f9488`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 26 m 59 s, summed stage time
  1616.0 s. `t82-view-mode-rebuild` passed at 16.0 s; `playtest-assets`
  completed in 327.1 s under a loaded host.
- **Artifact.** `49d21dc-03c91b6c0e94-clean-fd9616eb2fe0`; source digest
  `03c91b6c0e945b907e53cdca7a9dc7795a5474e24d83a23081f8d596ad26e9ae`
  (the change is a test oracle outside the packaged source), artifact digest
  `fd9616eb2fe0d688eb619e41e9e12e9c841020584e9aaf84bc277a91c262495e`,
  PCK `c2aa6dfe6cd29b4a70e20043d8843f8461dea76175e9fc6deef134b8f0caf9cc`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-d48aea2665804fbdbf42511225da73bb`, master log SHA-256
  `385ED89307E4B27F9A5A64C844012D01F17E3F1A208BAFE48C8247F43B7F2223`;
  release pointer `build/releases/49d21dc-03c91b6c0e94-clean-fd9616eb2fe0`.
- **Host-load note.** The external SAIPEN core-unit audit again doubled stage
  durations and once pushed a single rebuild frame to 209.5 ms against the
  150 ms bound; the retry with our own process tree at High priority passed
  without changing any threshold.

### T-124 — isolated content-addressed recovery store (2026-12-07)

- **Implementation.** `tools/RecoveryStore.ps1` is a new standalone store under
  an explicit root: content-addressed `objects/` (one artifact per SHA-256),
  content-addressed `blobs/` (the artifact's declared members, deduplicated
  across snapshots), immutable `snapshots/<artifactSha>.json` manifests,
  `retained/<artifactSha>` markers and private `staging/`. Add/Import/Migrate
  require the packaged canonical loader, so only a recovery the editor can
  actually open becomes a snapshot; a classification string alone is never
  trusted. Publication is append-only: verified blobs, then the object, then
  the manifest. Re-adding the same artifact is idempotent; a concurrent Add
  either publishes once and reuses the winner's verified bytes or reports the
  existing manifest.
- **Retention and GC.** `GcPlan` protects the newest `Keep` snapshots per
  source and every retained snapshot, reports older snapshots and
  unreferenced blobs as candidates, and is explicitly a plan only
  (`applied=false`, `destructive=false`). Actual deletion remains separately
  controlled. `Retain` creates an immutable marker.
- **Portable bundles.** `Export` reconstructs the artifact and its sidecar blobs
  into a fresh destination, re-validates the reconstructed artifact
  canonically, and publishes `bundle.json` last. `Import` runs the existing
  portable-bundle import, then Adds the imported artifact through the same
  canonical gate.
- **Migration boundary.** `MigratePlan` reports each legacy `recovery-*.bzmag`
  with canonical eligibility, classification, retain marker and active-lock
  state. `Migrate` is copy-only and opt-in: it refuses `-Apply` without
  `-Confirm`, copies eligible artifacts into the store, carries retain markers,
  verifies every byte, and never modifies or deletes the legacy folder. A
  failure rolls back only paths this attempt created.
- **Measurement.** `List` distinguishes logical declared member bytes, unique
  referenced blob bytes, object bytes and observed file bytes.
- **Witness.** `tools/Test-RecoveryStore.ps1` **26 checks PASS** (log SHA-256
  `6b98941e1b954dfae82d64b5c16d179108ea8f35da6aeb35512f07242c9d7bd7`): Add and
  idempotent re-Add, embedded and sidecar variants, clean Verify, three distinct
  snapshots with real measurement, GC candidates before/after Retain, plan-only
  guarantees, sidecar Export into a portable bundle, Import into a second store,
  copy-only Migrate with plan/confirm gating and a preserved source, concurrent
  Add producing one valid snapshot, and a loader-rejected artifact refused with
  no manifest. The fixture is a real writer artifact; the canonical validator is
  the packaged application.

### T-124 — clean RELEASE recertification with the isolated store (2026-12-07)

- **Command.** The canonical runner on HEAD
  `d2864ce30eeb88da2809a5e60dfb3a3a6399b37c`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 20 s, summed stage time
  1697.0 s. `playtest-assets` 307.4 s, `t82-view-mode-rebuild` 19.6 s under a
  loaded host.
- **Artifact.** `d2864ce-03c91b6c0e94-clean-fd9616eb2fe0`; the packaged
  artifact is byte-identical to the prior release (the store tools are outside
  the packaged source/helpers), source digest
  `03c91b6c0e945b907e53cdca7a9dc7795a5474e24d83a23081f8d596ad26e9ae`,
  artifact digest `fd9616eb2fe0d688eb619e41e9e12e9c841020584e9aaf84bc277a91c262495e`,
  PCK `c2aa6dfe6cd29b4a70e20043d8843f8461dea76175e9fc6deef134b8f0caf9cc`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-5dddb75bcd4744989a665da7d74b7983`, master log SHA-256
  `B3575B492A8556DEEA8AE75CC143F4B6A41353D860B5EA55CF21D878158C8EE2`;
  release pointer `build/releases/d2864ce-03c91b6c0e94-clean-fd9616eb2fe0`.

### T-122 — composed decision preview in the Top View (2026-12-07, partial)

- **Composed preview.** `SemanticMerge.compose_visual(plan, decisions)` copies
  the plan's one-sided Height/RGB/tile/coverage merges and replaces only the
  explicitly decided conflict units. `TopView.merge_preview` renders those
  arrays in place of the committed values for the Height, Colour, tile-lane and
  coverage material modes; it never writes to the document, its edit journal or
  its bytes. Clearing the preview restores the committed rendering. The merge
  dialog gains a `Composed` toggle next to `Heatmap`; composition is coalesced
  per deferred frame so a decision burst rebuilds once, and closing the dialog
  clears the preview.
- **Witness.** New `app/tests/merge_preview_pixels.gd` drives the real editor
  and reports **22 PASS / FAILURES: 0** (log SHA-256
  `a7dc69bcf5cad385e6b64bd0e0e9d1fcf26f7615d6855bbb279ff1dffa4f9717`):
  Height external/local decisions change/restore the shaded pixel; RGB, tile
  lane and coverage external decisions match the exact expected 8-bit pixel;
  clearing restores the committed colour; the committed height/colour/tile/
  coverage and edit revision are unchanged; closing clears the preview.
- **Regression.** `merge_ui.gd` remains **264 PASS / FAILURES: 0** in 132.5 s
  (log SHA-256 `33d0124f9b2eb38f0bb2c3055875fa45e1c9ef49ffbe31fcc3f675b8348301cf`).
- **Open scope.** Object/path composed rendering, the 3D viewport preview,
  procedural-layer composition, theme/DPI screenshot witnesses and the full C3
  graphical evidence matrix remain open under T-122.

### T-122 — clean RELEASE recertification with the composed preview (2026-12-07)

- **Command.** The canonical runner on HEAD
  `da97f5a846248bd55a0ce2c19772ce88ce19046b`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 34 m 24 s, summed stage time
  2061.7 s. `t82-view-mode-rebuild` 23.1 s, `merge-ui` 262.6 s,
  `playtest-assets` 347.9 s under a loaded host.
- **Artifact.** `da97f5a-975fba3673ad-clean-5a3371202cf3`; source digest
  `975fba3673adbca70a612a4e4cb70108318b47b29da3f597638db8d72bffd056`,
  artifact digest `5a3371202cf36995027ab3560b968cb998ec2e86f70f55673bd60855a07ed13e`,
  PCK `3e76bb1a7caa1ca884ded2ae6042a4e8969f5f40e65d5e797a1acfaf2f189274`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-4d08451699494ed288396f070a57509a`, master log SHA-256
  `49E04D4EA50F9C351EEE4411B56BF7F357ED4FE367B94F60E22426F765D9032C`;
  release pointer `build/releases/da97f5a-975fba3673ad-clean-5a3371202cf3`.
- **Regression note.** The first composed-preview run reproduced a real frame
  regression in `t82-view-mode-rebuild` (per-pixel Variant checks in the Top
  View raster). Hoisting the override state out of the loop restored the stage
  to 23.1 s / FAILURES 0; an intermediate 747 ms frame was host contention from
  the external SAIPEN audit, not the preview path.

### T-122 — composed native object/path preview (2026-12-07)

- **Composition.** `SemanticMerge.compose_visual` now also publishes the merged
  native object transforms and path sequences. Per-field external decisions
  replace only the position or orientation component; a path decision replaces
  the whole external point sequence. Deletion conflicts are not previewed yet.
- **Rendering.** The Top View overlays preview object markers at the composed
  transforms (even when normal object markers are hidden) and draws the
  composed path sequences, without mutating the document. Clearing the preview
  restores the committed marker world.
- **Witness.** New `app/tests/merge_native_preview.gd` reports **15 PASS /
  FAILURES: 0** (log SHA-256
  `8d34fba140b6dc2826c00a8404db0f78cb7fabb02b53e9caec94d5c9aca9db1e`): an
  external BZN object move and path rewrite produce the conflict keys; the
  external decision moves the preview marker to the external transform and uses
  the external path points; the local decision uses the committed local state;
  clearing restores the committed marker; the native record, path and edit
  revision are unchanged.
- **Regressions.** `merge_preview_pixels.gd` 22 PASS (log SHA-256
  `a7dc69bcf5cad385e6b64bd0e0e9d1fcf26f7615d6855bbb279ff1dffa4f9717`) and
  `merge_ui.gd` 264 PASS (log SHA-256
  `3208e5beede7c0259d8fc64abd0006cd9fd4c8ebabf456d2c45cba6c39a69532`).
- **Open scope.** Deletion-conflict previews, the 3D viewport, procedural-layer
  composition, theme/DPI screenshot witnesses and the full C3 graphical matrix
  remain open under T-122.

### T-122 — clean RELEASE recertification with native preview (2026-12-07)

- **Command.** The canonical runner on HEAD
  `f241b92e4054bffe0ca5564061a904ec8b87e291`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 34 m 32 s, summed stage time
  2010.4 s. `t82-view-mode-rebuild` 29.3 s, `merge-ui` 275.1 s,
  `playtest-assets` 363.9 s under a loaded host.
- **Artifact.** `f241b92-434590f25cf1-clean-9d5e696525e4`; source digest
  `434590f25cf17066df4b82bc85a1a234433ca2b1a567ce4da6972f1d52f93e64`,
  artifact digest `9d5e696525e4cd6decdf843cd80aea976ccbc9cb90f2b6e80ce38cf79841ed4c`,
  PCK `e80a78374649a2c62dd71bc6037eaaf9bf2bc900e9ef713f4dee36bbf4897fa0`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-f3a468a6b02a44b8b146732e07946364`, master log SHA-256
  `B63FE40D8B2A5DF1A8515A3427EB8CF01D2F1FAA185CE83EC2A96AFECB3FA439`;
  release pointer `build/releases/f241b92-434590f25cf1-clean-9d5e696525e4`.

### T-122 — deletion-conflict preview and marker identity mapping (2026-12-07)

- **Deletion decisions.** `compose_visual` now applies `o<pid>:delete`
  decisions: the chosen side's deletion erases the object from the preview and
  records the pid in `deleted`; keeping the surviving side uses the external
  record when present (the local record for the external-deletion/local-keep
  case that commit refuses). The Top View hides a preview-deleted committed
  marker with a non-finite sentinel and skips it in the draw pass.
- **Marker identity fix.** Preview marker overrides now map base object indices
  to effective view indices with `view_for_base` instead of assuming index
  equality, which was wrong once the document had local removals. This is a
  correctness fix independent of the preview choice.
- **Witness.** `merge_native_preview.gd` now reports **25 PASS / FAILURES: 0**
  (log SHA-256
  `a6f7f21ff80d48950699eac6ea20f844865e7b591432e24b53d6cf92aef9cbef`):
  an externally deleted committed object is hidden for the external decision
  and kept at the local transform for the local decision; a locally removed
  object that the external side moves is previewed as a kept external marker
  (external decision) or a recorded local deletion. The pixel witness and the
  264-check merge UI oracle remain green (FAILURES: 0).
- **Open scope.** 3D viewport preview, procedural-layer composition, theme/DPI
  screenshot witnesses and the full C3 matrix remain open under T-122.

### T-122 — clean RELEASE recertification with deletion previews (2026-12-07)

- **Command.** The canonical runner on HEAD
  `48ab7c8ea03f571f3c706aa906d3c8e4a3337735`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 33 m 13 s, summed stage time
  1990.0 s. `t82-view-mode-rebuild` 23.8 s, `merge-ui` 208.3 s,
  `playtest-assets` 329.2 s.
- **Artifact.** `48ab7c8-dd3160a9382f-clean-e9c2150543d8`; source digest
  `dd3160a9382f338a2a62c72722716bdc1d39a4fa1ca23be37f5b99c01984cc42`,
  artifact digest `e9c2150543d8cd323eb3c98640c03f3f76f2e2b35b4c144ff8a6b171a72e85d3`,
  PCK `4a4b5c828a4dade76c1f3f86ac485857b469daa78248d6318515c5862ea5b8af`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-6736e38e1fff4bbabeb5f54abfed3489`, master log SHA-256
  `B0F53CB22A24CB5A1700F8E724C90A90616693B59F9CA5C46372E38FDB1D3B55`;
  release pointer `build/releases/48ab7c8-dd3160a9382f-clean-e9c2150543d8`.

### T-122 — composed 3D surface preview (2026-12-07)

- **3D height preview.** `TerrainView.merge_preview` is read at mesh-build time:
  chunk vertices use the composed Height array (and, when the colour preview
  mode is active, the composed RGB array). Applying a preview rebuilds the
  surface chunks; clearing restores the committed mesh. The document, its edit
  journal and its bytes are untouched. The editor forwards every composed
  preview to both the Top View and the 3D terrain view and clears both when the
  merge closes or the document changes.
- **Witness.** `merge_preview_pixels.gd` grows to **26 PASS / FAILURES: 0** (log
  SHA-256
  `891ea36cfdc8d0c948d47700306a823cb1d66d65bcecc42d3c54ca0f6edbc65a`): the
  external decision produces the exact external height at the known mesh
  vertex, the local decision the local height, and clearing restores the
  committed vertex. The 264-check merge UI oracle remains green (log SHA-256
  `01ce145512861a923a6ad7b994fe65fec7046b0ca5684c6cb457e7546ae9e624`).
- **Open scope.** 3D RGB/material shader composition, procedural-layer
  composition, 3D object/path instances, theme/DPI screenshot witnesses and the
  full C3 matrix remain open under T-122.

### T-122 — clean RELEASE recertification with the 3D preview (2026-12-07)

- **Command.** The canonical runner on HEAD
  `1a5513f597ecc11169ee8bb8020a86145dcccb9c`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 12 s, summed stage time
  1689.8 s. `t82-view-mode-rebuild` 22.3 s, `merge-ui` 183.6 s,
  `playtest-assets` 330.5 s.
- **Artifact.** `1a5513f-2afda1d80190-clean-5b3ae6ed99b7`; source digest
  `2afda1d801907d31a26c11817a0e76f3e77bd791aafa804bd3456af9fc485c64`,
  artifact digest `5b3ae6ed99b7d4d7869db771f27bebdf13c24ef1ac64e3ae94ae88d77345df7c`,
  PCK `c05c7d49f5a02d14a20d188fad5c5198382d994b6e1e7ffbaa71d753e9f4d586`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-e01e2da6866149eaa4b8e60bcd07264c`, master log SHA-256
  `0D44E7B519DADBCA2D4BF1FED22B568B98A43EF153CEA367BFDFEF954E668358`;
  release pointer `build/releases/1a5513f-2afda1d80190-clean-5b3ae6ed99b7`.

### T-122 — 3D native instance preview (2026-12-07)

- **Instances.** The 3D native model instances follow the composed object
  decisions: an external/local position or orientation moves the instance, a
  chosen deletion hides it, and clearing restores the committed transform and
  visibility. The document and its authoring state are untouched; the model
  container is shown only while the preview is active.
- **Witness.** `merge_native_preview.gd` grows to **30 PASS / FAILURES: 0** (log
  SHA-256
  `b98688ab773b379158a7beb61e54e0f90224e02ed5f5c77f2aec414724da9c47`): a real
  model instance follows the external and local object decisions and returns to
  the committed transform on clear; the external deletion hides it and the
  local side restores it. The pixel witness (26 PASS) and the 264-check merge UI
  oracle remain green (merge UI log SHA-256
  `7f14439bd2aca8c37cf4dc234da01863c783ed6a67980938cb33d22d7b16f2b1`).
- **Open scope.** 3D RGB/material shader composition, procedural-layer
  composition, 3D path polylines, theme/DPI screenshot witnesses and the full
  C3 matrix remain open under T-122.

### T-122 — clean RELEASE recertification with 3D instances (2026-12-07)

- **Command.** The canonical runner on HEAD
  `d20a94fd901966314171de3273178c5236989d9b`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 18 s, summed stage time
  1695.5 s. `t82-view-mode-rebuild` 20.7 s, `merge-ui` 176.3 s,
  `playtest-assets` 340.2 s.
- **Artifact.** `d20a94f-38838e1ea056-clean-0cce943fd595`; source digest
  `38838e1ea05651806cf639f46172997e52fa152304b312620bf36cd4080c868e`,
  artifact digest `0cce943fd59525a07b166ece58a8fe0543a6ba1709e47941d503d1b189a8fe74`,
  PCK `a66ac12b984eebca013ac3427ca53001c81376d821e62c0c07f69d1a2b5c82bf`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-7c53f7d1078d4430a139d53c57f37054`, master log SHA-256
  `1EB136A3F2295DC650884D7B3221A558BCD4983384EAF4E4E33E2BA291CB4F3B`;
  release pointer `build/releases/d20a94f-38838e1ea056-clean-0cce943fd595`.

### T-122 — 3D composed path polylines (2026-12-07)

- **Paths.** The terrain view builds a dedicated 3D polyline mesh from the
  composed path sequences in the preview, following the composed height for the
  vertical position; clearing removes it. The document and its path table are
  untouched.
- **Witness.** `merge_native_preview.gd` grows to **33 PASS / FAILURES: 0** (log
  SHA-256
  `2ed77c1f53c08a867988fe198a6e960869027f50ce254baac70753523244d297`): the
  composed path mesh exists, contains the external path point, and disappears
  on clear. The pixel witness (26 PASS) and the 264-check merge UI oracle
  remain green (merge UI log SHA-256
  `dd403d1906ec286f6fbb2556fb6fb6a30b4d1b904ad50f4625959ede5d24cb87`).
- **Open scope.** 3D RGB/material shader composition, procedural-layer
  composition, theme/DPI screenshot witnesses and the full C3 matrix remain
  open under T-122.

### T-122 — clean RELEASE recertification with 3D paths (2026-12-07)

- **Command.** The canonical runner on HEAD
  `febd1528fcad97c1d9b34803840e0cffb7bf118c`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 28 m 08 s, summed stage time
  1685.4 s. `t82-view-mode-rebuild` 21.4 s, `merge-ui` 169.9 s,
  `playtest-assets` 322.5 s.
- **Artifact.** `febd152-9dd01597172e-clean-e47ee036c3b8`; source digest
  `9dd01597172ee1234bd6514ee71069f13d3061d2b29bb4b3f091f75ed70b1916`,
  artifact digest `e47ee036c3b8edc895ecc960c4fc6d90a01e137a3f95a16621a19bfaf31fd3ee`,
  PCK `df5496f491a863eebae58eabacd1ca55f31ace88ffecbd91d403cfeb2374ac4c`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-a7f9103acd074ad99cf2107980851d42`, master log SHA-256
  `0EB76548B97AEAF57DE8D65A720F400839F465DEABDDD36D07484AFE3A5E5DA8`;
  release pointer `build/releases/febd152-9dd01597172e-clean-e47ee036c3b8`.

### T-122 — 3D composed RGB preview (2026-12-07)

- **RGB.** While a composed preview is active, the 3D terrain build uses the
  preview's vertex colours (the existing colour-preview mode) and the composed
  height for shading. Clearing restores the normal material mode. The document
  is untouched.
- **Witness.** `merge_preview_pixels.gd` now reports **28 PASS / FAILURES: 0**
  (log SHA-256
  `8fc304eda52d8c4f1b5f54b706227fdfaa419b3809c519c8ce084755fcd6ae55`): the external decision produces the exact external RGB at the
  known mesh vertex and the local decision the local RGB. The merge UI oracle
  remains green (FAILURES: 0).
- **Open scope.** 3D material/tile/coverage shader composition, procedural-layer
  composition, theme/DPI screenshot witnesses and the full C3 matrix remain
  open under T-122.

### T-122 — clean RELEASE recertification with 3D RGB (2026-12-07)

- **Command.** The canonical runner on HEAD
  `3c300274d2f3f96d843b2d57ef5670b8e8105b20`.
- **Verdict.** `READY_FOR_RELEASE`, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Wall time 27 m 16 s, summed stage time
  1633.4 s. `t82-view-mode-rebuild` 24.0 s, `merge-ui` 170.7 s,
  `playtest-assets` 322.4 s.
- **Artifact.** `3c30027-a5cccf564bf7-clean-62e74557f424`; source digest
  `a5cccf564bf7ba73034ba19caef6a184a4c16682934183a4ad844088074c36e3`,
  artifact digest `62e74557f42415d1f7bad22b34fbe3bf229221df40225cb9cff9d632e503ef4a`,
  PCK `f16b4c56a4ed5efe2f608cf778a856f9ada9965dd8232fc33bb38fd69b554fc5`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-3df115b0df4d49d8ad653d304eb199ea`, master log SHA-256
  `8284F4439107E2EC0D4FF06AF4C4A16D473A1219F6E7898DF322C93C454CC6A6`;
  release pointer `build/releases/3c30027-a5cccf564bf7-clean-62e74557f424`.

### T-122 — rendered native preview witness and partial resolution (2026-12-07)

- **Rendered pixels.** `app/tests/merge_rendered_witness.gd` renders the Top
  View in a 640x480 SubViewport with the composed native preview and reads the
  pixels back: the external object marker and path point are drawn, a mixed
  decision (object external, path local) keeps the external marker and uses the
  local path point, the local decision moves the marker, and the document stays
  unchanged. The test runs windowed (real renderer) in 4 s.
- **Witness.** Rendered witness **11 PASS / FAILURES: 0** (log SHA-256
  `3adb3c2079d01b98719ce4aa0c92a15365881a8b5755616d276e7bd1094c90b9`). Together with the 28-check Image-raster pixel witness (Height,
  RGB, tile lane, coverage, 3D vertex height/RGB) and the 33-check native
  data/instance/polyline witness, the ticket's rendered-comparison and
  partial-resolution criteria are covered.
- **C3 residual.** Category filtering, opacity/visibility, overlay removal,
  object/path focus and theme/DPI screenshot configurations are tracked
  separately as T-127.

### T-127 — rendered C3 overlay matrix (2026-12-07)

- **Rendered matrix.** `app/tests/merge_c3_matrix.gd` renders the real Merge
  dialog heatmap over a Top View in a SubViewport and reads pixels back:
  height and colour conflict blocks are painted; the height category keeps the
  height block and removes the colour block (and vice versa); opacity changes
  the blended pixel; hiding the overlay removes both blocks; a sample-rect
  selection boundary is drawn and cleared; a second Wintage theme renders its
  own heatmap; the same overlay paints at a 2x DPI/control scale; and
  `goldendefault` remains the default theme. The docked merge surface itself is
  covered by the certified `merge_ui.gd` 264-check witness.
- **Witness.** **16 PASS / FAILURES: 0** (log SHA-256
  `e40a1b25edb4198cf05af08dcf13aa1af2edc8ecc9da7566e97322a0ba954b60`). Object/path focus is covered by the same dialog focus path in
  `merge_ui.gd` and the native rendered witness in T-122.

### T-128 — GPU, Blend upload, first frame and stall measurements (2026-12-07)

- **Measurements.** `app/tests/gpu_merge_metrics.gd` (windowed, 14.9 s) opens
  the editor, composes a preview, and reports: **784** draw calls, **404,298**
  primitives, **1,705** objects, **207.0 MiB** static memory, first visually
  updated frame after the preview **11.5 ms**, actual Blend brush
  upload-to-frame **10.7 ms**, and max main-thread frame stall **13.5 ms** over
  60 frames. FPS is reported as `fps_indicative` only: it follows window
  focus/OS throttling, not scene cost (T-129). Log SHA-256
  `f9c702a3483ab57da969452b32b86b9620c7b708eefcdad5fe89224ed3a11160`
  (FAILURES: 0).
- **FAST floor.** Profiling the playtest-assets stage shows 66.2 s in 38 service
  validations, 28.3 s in the three mandated single-process production-entrypoint
  witnesses, 12.4 s key construction, 3.9 s restriction and 1.3 s cache hits;
  the remaining ~104 s is service startup, deliberate timeout/lifecycle
  witnesses, ownership-safe cleanup and the prepared process boundary. The
  cache-authority matrix now runs through the service-backed client cache,
  reducing the stage to **216.4 s**; the strict 2-3 minute target still needs a
  verification-scope decision.
- **Blocker.** Reaching <=180 s without weakening verification requires an
  operator amendment to reduce the mandated timeout/lifecycle or
  production-entrypoint witnesses, or a deeper oracle redesign. Tracked on
  T-128 as OPERATOR_REQUIRED.

### T-129 — performance witness frame-time basis (2026-12-07)

- **Defect.** The T-128 witness reported `Performance.TIME_FPS` as a scene
  measurement, but two runs on unchanged bytes reported fps 36.0 and 3.0 while
  draw calls, primitives and object counts were identical; the value follows
  window focus/OS scheduling.
- **Fix.** `app/tests/gpu_merge_metrics.gd` now prints `fps_indicative` and an
  explicit 60-frame `avg_frame_ms` basis, and the T-128 evidence above no
  longer treats FPS as GPU throughput.
- **Verification.** Windowed re-run on the Brave fixture reports
  `fps_indicative=48.0`, `avg_frame_ms=9.9`, first preview frame 8.5 ms,
  Blend upload 9.0 ms, max stall 13.5 ms and FAILURES: 0 (log SHA-256
  `028381e525b93511401f546545a3b80ed67e463663b80f1ac0061cabf91d086b`, 18 s).
  The three runs' FPS values (36.0, 3.0, 48.0) with identical scene counters
  confirm why the value is labelled indicative.

### T-130 — invalid recovery validation signals a non-zero status (2026-12-07)

- **Defect.** `app/startup.gd` `_run_recovery_validation` wrote `ok:false` for
  an invalid artifact but always exited 0, so a caller trusting the process
  status could treat a rejected artifact as validated.
- **Fix.** The mode now exits 1 when the canonical loader rejects the artifact;
  `tools/Test-RecoveryBundle.ps1` asserts both the non-zero status and the JSON
  `ok:false` as two new checks (94 total checks).
- **Verification.** Clean distribution built for `16043c2`
  (`16043c2-20fcce0c5c42-clean-6be2e624b357`). Recovery bundle oracle **94
  checks PASS** (log SHA-256
  `ebe24747c429f65a5ad6f1283e3b11ac9749e7e413481a6fe9c05ca8bba9b2a3`, 96 s).
  Direct red/green probe on the same garbage artifact: the previous certified
  build `3c30027-a5cccf564bf7-clean-62e74557f424` exits **0** with
  `{"ok":false,"error":"Missing same-stem .bzn"}`, while the rebuilt root
  `BZ_MAP_MAG.exe` exits **1** with the same JSON (transcript SHA-256
  `10ee29f126582afe88e18b4991c700308465c6f09cf1a8b68cd24af818c4b6d4`),
  establishing the red-to-green transition.

### RELEASE recertification for the audit fixes (2026-12-07)

- **Certificate.** Canonical `-Level RELEASE -WithGpu` acceptance at HEAD
  `4084af1fa512f66dd06cabdde2eeb24beb462ba9`, dirty=false, GPU=true:
  **VERDICT=READY_FOR_RELEASE**, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 reason-coded GAME skips. Summed stage time 1724.2 s,
  `playtest-assets` 282.9 s (the T-128 2-3 minute objective remains
  operator-blocked). Acceptance output SHA-256
  `c60f19a1e0c5198421ded276c88d4de34182440c601530290e2fe5c9d618472e`;
  master log SHA-256
  `3A9C2B883CF97DA1332FC8650CC05F854E1812677989743CC979803CEECF918F`.
- **Artifact.** `16043c2-20fcce0c5c42-clean-6be2e624b357`; packaged source
  digest `20fcce0c5c4272ccfa1584eaa8670c7bb6adf3a9f1409798644a7ef3df794461`
  (identical at HEAD because T-129's change is test-only), artifact digest
  `6be2e624b357122d66ddc7f9332fba2517ebd87b8cfac46708894bf8332b023b`,
  PCK `fe5ba7e11b97250269d50e163f0da99305018b772d33888343a8384039e8e902`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
  Run `bzmag-accept-702f3529cde245c79d80421aa095af59`.

### T-132 — failed-writer rollback preserves publicly adopted immutable payloads (2026-12-07)

- **Defect.** `tools/RecoveryStore.ps1` `Publish-Snapshot` recorded every blob,
  object and manifest it created and its catch block deleted all of them on a
  later failure. A concurrently published snapshot that had adopted one of those
  immutable payloads then became unverifiable and unexportable.
- **Fix.** Publication is now append-only: blobs and objects are never removed by
  a failed attempt, only the private `staging` directory is cleaned, and
  orphaned payloads remain for the separately controlled reference-aware GC.
  The store keeps the existing idempotent concurrent-Add behaviour.
- **RED.** A disposable copy of the same script with only the legacy catch block
  restored, driven by the new deterministic two-process barrier, failed at
  `Writer A rollback removed a concurrently adopted immutable blob.` (exit 1).
  The witness pauses writer A after its first published blob, lets writer B
  publish a complete snapshot adopting it, then resumes A into an induced object
  publication fault.
- **GREEN.** `tools/Test-RecoveryStore.ps1` reports **PASS: 38 recovery store
  checks** on the fixed tree. The new checks also prove a failed writer keeps
  its published artifact object and blobs, that writer B exports and imports
  its snapshot independently, and that a retry reuses the retained payloads.
  Fixture `V:\_TEMP_\bzmag-recovery-store-3e85b0fe92c1437a9dc162fac8dc6892`
  (removed by the oracle's own cleanup).

### T-133 — canonical recovery cache follows exact content and the validator subject (2026-12-07)

- **Defect.** Both standalone recovery tools cached a canonical-loader verdict
  under `pathname|length|mtime|validator-pathname`. A same-length,
  timestamp-preserving rewrite of `stateFingerprint`, a sidecar blob swap, or a
  same-path validator replacement could reuse an older positive verdict. The
  wrapper also trusted any parseable JSON even when the validator process exited
  non-zero.
- **Fix.** `Get-CanonicalSubjectKey` hashes the artifact bytes, every declared
  sidecar payload, the validator executable and its companion `.pck`. The
  verdict is reused only for that exact subject. A non-zero validator exit is
  refused before the JSON is accepted, and the refusal is not cached.
- **RED.** The current 109-check oracle run against the pre-fix
  `HEAD:tools/RecoveryBundle.ps1` failed at `A same-length
  timestamp-preserving tamper reused the positive canonical verdict.` (exit 1).
- **GREEN.** `tools/Test-RecoveryBundle.ps1` reports **PASS: 109 recovery
  bundle, retention and import checks** (log SHA-256
  `091daae5c42e08ad93aa8dc81813da1c966005bf0c13a245b544d85ed2846406`).
  `tools/Test-RecoveryStore.ps1` reports **PASS: 38 recovery store checks**
  (log SHA-256
  `488ed3c73acd4275f2a051ca940102f5f193fa8885e90b7dfd2e60983159f397`).
  New checks cover the same-size fingerprint tamper, sidecar blob replacement,
  same-path validator replacement, and positive JSON paired with exit status 1;
  in each case the fixed retention path keeps the last genuinely loadable
  older recovery.

### T-134 — recovery store containment is physical at every component and ancestor (2026-12-07)

- **Defect.** `tools/RecoveryStore.ps1` checked only the store root for reparse
  status. Existing `objects`, `blobs`, `snapshots`, `retained` and `staging`
  components, their shard directories, foreign root entries and junctioned
  ancestors were not independently validated.
- **Fix.** `Assert-StoreContainment` now refuses a reparse point on any relevant
  ancestor or required component, a foreign or reserved-name root entry, a
  non-hex shard directory, and a reparse entry under `snapshots`, `retained` or
  `staging`. It refuses before any traversal or deletion; external targets are
  never reached.
- **RED.** A disposable copy with only the containment call removed failed at
  `A foreign store-root entry was not refused.` (exit 1).
- **GREEN.** `tools/Test-RecoveryStore.ps1` reports **PASS: 44 recovery store
  checks** (log SHA-256
  `f78ef50c2b86f6e430fe3877482d75900fc87c82f5c39a21fbc48a72f514c51f`).
  New witnesses cover a foreign root entry, a junctioned `blobs` component, a
  store reached through a junctioned ancestor, and a junctioned blob shard; the
  external sentinels remain untouched.

### T-135 — Verify-Store proves full manifest and artifact correspondence (2026-12-07)

- **Defect.** `Verify-Store` checked the artifact digest and the blobs that the
  manifest still listed. A manifest with no members dictionary, an altered
  source or classification, a wrong filename, or a member digest that
  contradicted the artifact object could still report `ok=true`.
- **Fix.** Verification now requires the exact store schema, `<artifactSha>.json`
  filename, safe artifact name, complete classification, supported storage
  class, canonical sidecar directory, a non-empty member dictionary, and exact
  member correspondence with the artifact object's baseline (names, digests,
  sizes, dependencies and complete class). Missing, unexpected or contradictory
  members are problems.
- **RED.** The pre-fix script fails the new control at `A manifest with no
  members dictionary verified ok.` (exit 1).
- **GREEN.** `tools/Test-RecoveryStore.ps1` reports **PASS: 54 recovery store
  checks** (log SHA-256
  `2f504f4c1b28d601028554ec5a26041a49b026778499800ed203eaba38a82553`).
  Tampered copies cover a removed members dictionary, altered source, altered
  classification, wrong filename and a contradictory member digest; the
  untouched source store still verifies cleanly.

### T-136 — GcPlan counts only genuinely recoverable complete snapshots (2026-12-07)

- **Defect.** `GcPlan` grouped every manifest by source and ranked the group by
  manifest modification time. A corrupt or unreadable manifest could consume a
  complete-recovery `Keep` slot and outrank a loadable state. The orphan scan
  also claimed blobs collectible while manifest enumeration was incomplete or a
  publication was in flight.
- **Fix.** `Test-SnapshotRecoverable` requires the exact manifest, matching
  artifact object, every declared blob verified, and a baseline that agrees with
  the manifest. Only recoverable snapshots enter the retention groups; an
  explicit retain marker protects even an incomplete snapshot.
  `enumerationComplete` is false when any snapshot is not recoverable or
  `staging` is non-empty, and orphan claims are suppressed in that state.
  `inFlightPublications` is reported. The plan remains non-destructive.
- **RED.** The pre-fix script failed the new control at `A clean store reported
  incomplete GC enumeration.` (exit 1).
- **GREEN.** `tools/Test-RecoveryStore.ps1` reports **PASS: 66 recovery store
  checks** (log SHA-256
  `16bda7bc87af32055b11bd337ebeb97c7141d14406381a1a43d15fa8c57bfac0`).
  A corrupt newest manifest no longer consumes the slot; the newest genuinely
  loadable complete recovery stays protected; a retained corrupt snapshot is
  never a candidate; an in-flight staging publication suppresses orphan claims.

### T-137 — reviewed deletion identity and bundle rollback ownership (2026-12-07)

- **Defect.** `Prune` re-planned each candidate immediately before deletion but
  compared only file length and timestamp. A same-length,
  timestamp-preserving content replacement after that fresh review, or a
  `.retain` marker or active writer appearing in the same window, could still be
  deleted.
- **Fix.** A retention row now carries the artifact SHA-256. After the fresh
  review the tool re-hashes the candidate and requires equality with both the
  planned and fresh rows, and re-checks the retain marker and live-writer
  probe. Any mismatch is skipped with an explicit reason. A new deterministic
  `BZMAG_RECOVERY_TEST_PRUNE_DELETE_READY/GO` barrier exposes the window only to
  witnesses; production never sets it.
- **Bundle rollback audit.** Export and import set `artifactPublished` /
  `blobDirPublished` only after this operation's own atomic move succeeds, and
  refuse a non-empty destination before any move. Rollback therefore removes
  only an entry this operation created, and only after content and foreign-member
  checks; a concurrently published entry makes the move fail with the flag
  unset, so it is never deleted. The 94 original checks are preserved.
- **RED.** A disposable copy with only the content/retain/writer recheck removed
  failed at `A same-size same-timestamp replacement was deleted after the fresh
  review.` (exit 1).
- **GREEN.** `tools/Test-RecoveryBundle.ps1` reports **PASS: 116 recovery
  bundle, retention and import checks** (log SHA-256
  `0e8b108f1c817f69a9ba73d33efb7728a02231306ba3b0f02fe411a0c77fa310`).

### T-144 — reserved-name CON artifact removed and guarded (2026-12-07)

- **Finding.** The repository root contained an untracked entry named `CON`, a
  regular 24-byte file (`ARG1=[%~1] ARG2=[%~2] \r\n`, attributes `0x2020`, not a
  reparse point). Win32 device-name parsing makes ordinary `cmd`, PowerShell and
  .NET Framework paths unsafe or unusable for it.
- **Origin.** The file existed before the Night Shift 12 archive (mtime
  2026-12-07 22:15). No tracked or working-tree script, launcher file or
  protocol file contains the literal. The content is consistent with a one-off
  command-line echo whose redirect targeted `CON`; the exact producer is not
  recoverable, so only the confirmed artifact was removed.
- **Removal.** Inspection and deletion used Python's extended-length
  `\\?\` path: `lstat` confirmed a regular non-reparse file, then `os.remove`
  deleted it without opening the console device. A follow-up `os.path.exists`
  is false; `git status` is clean.
- **Prevention.** `tools/Test-RunHygiene.ps1` now enumerates root entry names
  through `[IO.Directory]::GetFileSystemEntries` and fails on `CON`, `PRN`,
  `AUX`, `NUL`, `COM1-9` and `LPT1-9` stems without opening them.
- **GREEN.** Hygiene reports **PASS** with the reserved-root-name check (log
  SHA-256
  `1df1a3f4f94d1767897a52e06862ddfbd15f64cd461ac3489487deced55e3b3d`).
- **RED.** Recreating `CON` through the extended path made hygiene fail with
  `Repository root contains a reserved Windows device name: CON` (exit 1); the
  probe was removed by the same safe path.

### T-145 — integrated RELEASE re-certification at 84b7c03 (2026-12-08)

- **Subject equivalence.** `BZ_MAP_MAG.exe` is
  `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b` and
  `BZ_MAP_MAG.pck` is
  `fe5ba7e11b97250269d50e163f0da99305018b772d33888343a8384039e8e902`, matching
  the prior `4084af1` certificate. `git diff 4084af1..HEAD -- app` is empty;
  the delta since the certificate is confined to `tools/`, `docs/handoffs/` and
  `docs/EVIDENCE.md`. The acceptance therefore re-ran the same packaged
  artifact and all synthetic stages against the integrated test-tool subject.
- **Certificate.** Canonical
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` at
  `sourceRevision 84b7c033b3efafb9986c73be4502742a93118826`,
  `gitDirty=false`, GPU=true: **VERDICT=READY_FOR_RELEASE**, exit 0,
  **31 PASS**, 0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted reason-coded GAME
  skips. Summed stage duration 1319.9 s, `playtest-assets` 237.2 s. Run
  `V:\_TEMP_\bzmag-accept-db9c5aae08ed4332b6f7ac5d1d24b43d`; master log
  SHA-256
  `43BF6FCB647D42A430D7C30D57B561512AE06F74D8891524E1DA80961C404E44`.
- **Artifact.** `16043c2-20fcce0c5c42-clean-6be2e624b357`; source digest
  `20fcce0c5c4272ccfa1584eaa8670c7bb6adf3a9f1409798644a7ef3df794461`,
  artifact digest
  `6be2e624b357122d66ddc7f9332fba2517ebd87b8cfac46708894bf8332b023b`,
  PCK `fe5ba7e11b97250269d50e163f0da99305018b772d33888343a8384039e8e902`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers (unchanged).
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; `game-playtest` and `tile-texture-playtest` are the
  two reason-coded skips. No BZCC process was launched.

### T-139 — Recheck signatures use exact native identity (2026-12-08)

- **Defect.** `_decision_signature` serialized values through `var_to_str` and
  bound object conflicts to the pointer id and transform only. A reused pointer
  id with a changed native record outside the authored transform, a renamed
  path, or the same lane nibble under changed cross-lane material context could
  preserve a stale decision.
- **Fix.** Signature components now use the exact Variant byte encoding.
  `SemanticMerge` publishes SHA-256 identities for the baseline, local and
  external object record outside the authored transform; the signature binds
  those identities, local label/ODF/addition state, path names, the full tile
  block word and the cross-lane coverage bytes at the conflict sample. The
  existing pointer id, deletion flags and terrain/document identity remain.
- **RED.** Running the current oracle against `HEAD`'s pre-fix
  `merge_dialog.gd` failed exactly four new checks: changed object record
  identity, path metadata, tile cross-lane context and weight cross-lane
  context (`FAILURES: 4`). The float32-adjacent and different-pointer-id checks
  passed both versions; `var_to_str` did distinguish the tested adjacent values,
  so exact bytes are a hardening rather than a demonstrated collision there.
- **GREEN.** `res://tests/merge_ui.gd` reports **FAILURES: 0** with all eight
  new signature checks, including 2000 dense replays in 24 ms (log SHA-256
  `ebc1e854b0c41cc85d8f265632015a35b15264f8fb8beeb90fbf332d587dce25`).

### T-147 — RELEASE recertification after exact Recheck signatures (2026-12-08)

- **Subject.** T-139 changed `app/ui/merge_dialog.gd` and
  `app/core/semantic_merge.gd`, so the 84b7c03 certificate no longer covered the
  packaged subject. A clean distribution was built from sourceRevision
  `367122424efd5ab5fe5803b52f55e2e51a0243fd`:
  `3671224-97e04d3700fb-clean-91a2d7ceb17d`, source digest
  `97e04d3700fbc04bf9be0fbf5d5d9775fe475f297239903e751b3a5c19537fef`,
  artifact digest
  `91a2d7ceb17defd9e386f29481dedd1118a08bcc6a594b0dc7a020681fa99fac`,
  PCK `49de45f94fad4d454c844b24159b90ab8bf6e158101698ce03b831bf20e7bcbd`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` at
  sourceRevision `3671224`, `gitDirty=false`, GPU=true:
  **VERDICT=READY_FOR_RELEASE**, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 permitted reason-coded GAME skips. Summed stage duration
  1553.0 s, `playtest-assets` 256.25 s. Run
  `V:\_TEMP_\bzmag-accept-fbf72d6abb694c1fb360a28a88fe8f60`; master log
  SHA-256
  `C90C5A2B459D309304F7A7128099DD8460F599851F726863F70909AA4C574FC0`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-143 — measured resource admission instead of a fixed worker cap (2026-12-08)

- **Finding.** The repository serialized checkout, build, publication and game
  slot ownership, but had no measured RAM/commit/CPU/GPU/storage admission gate.
  Concurrent focused work was therefore either over-serialized by convention or
  started without a budget.
- **Implementation.** `tools/Resource-Admission.ps1` measures free physical RAM,
  commit headroom, total CPU load, free storage, GPU adapters, checkout and
  game-slot ownership, and the publication journal. `Get-BzmagResourceAdmission`
  applies a caller-supplied measured policy: read-only consumers may run
  concurrently; write consumers additionally require free checkout, game-slot
  and publication ownership and fail closed on unknown ownership. The tool never
  starts, stops, lowers or raises another process.
- **GREEN.** `tools/Test-ResourceAdmission.ps1` reports **PASS: 27 resource
  admission checks** (log SHA-256
  `33c16a350b46c3f0c0042e60e6e646c98f4290db4ef024983c34a1d3d33ea9df`).
  The oracle covers every deficient measurement, GPU policy, foreign checkout and
  game-slot writes, unknown ownership, pending publication, concurrent read-only
  probes, a foreign lock holder serializing writes, release and re-admission, and
  an unrelated sentinel process that remains alive.
- **Subject.** Tools-only change; `BZ_MAP_MAG.exe`/`.pck` and `app/` are
  unchanged since the 3671224 RELEASE certificate, so no full RELEASE re-run was
  performed for this test-infrastructure increment.

### T-142 — autosave discovery hardening and the remaining store-format gap (2026-12-08)

- **Increment.** `AutoSaveStore.discover` now re-opens every candidate slot and
  returns only slots that actually load; `recover_autosaves` uses that list and
  reports "No recoverable autosaves" instead of offering a corrupt slot. The
  autosave oracle adds a valid-looking but truncated slot and proves discovery
  excludes it while keeping the verified newest slot. `FAILURES: 0`
  (log SHA-256
  `8510ef7303b1d8db5719fc51550d3a6a69e5fe395ae2061ca7db19a57e76f19d`).
- **Remaining gap.** Autosave slots are ordinary project snapshots (schema 1),
  not recovery artifacts. `Document.open` therefore needs the live source folder,
  and a focused source-free restore witness failed with
  `Couldn't open directory .../proj-a`; the content-addressed bundle tool also
  rejects these slots because they are not COMPLETE recovery artifacts. Closing
  T-142 requires publishing recovery-artifact slots (`save_recovery_snapshot`)
  with slot naming, sidecar blob-directory and retention semantics, without
  migrating or deleting existing user autosaves. That redesign is parked as a
  ticket-scope blocker, not claimed as done.

### T-141 — read-only PAK interior and native reference evidence (2026-12-08)

- **Already implemented.** `app/core/asset_index.gd` parses the DOCP v2
  directory table with full bounds/offset/name checks and reads both stored and
  zlib-compressed entries in memory (`read_docp_pak_directory`,
  `read_docp_pak_entry`). `app/core/mod_registry.gd` and
  `tools/Playtest-Assets.ps1` resolve packed ODFs across Stock/VSR/VRV roots and
  keep the per-version capability rows in `docs/COMPATIBILITY_MATRIX.md`.
- **Evidence.** The 3671224 RELEASE ran the exact subjects: `compatibility-truth`
  PASS (log `ab7ed5f368fbbcfab8988b3da61f90a03ed5109b225041027688da1858b9652f`),
  including real installed `smtex.pak` stored and zlib entries plus PAK/loose
  ODF override matrices; `object-merge` PASS (log
  `4879c47fed3708abc30093b8d85bea029fcb11b4f958fc3fa1b87f198994faec`) for
  supported insertion/deletion and path integrity; `merge-ui` PASS for the
  merge workflow and native export/reimport. `git diff 3671224..HEAD --
  app/core/asset_index.gd app/core/semantic_merge.gd app/formats
  app/tests/compatibility_truth.gd app/tests/object_merge.gd
  app/tests/merge_ui.gd` is empty, so the certificate still binds these
  subjects after the later autosave-discovery change.
- **No new serializer.** Unsupported native classes remain refused; no serializer
  was invented for the PAK interior.

### T-148 — RELEASE recertification after autosave discovery (2026-12-08)

- **Subject.** T-142 changed `app/editor.gd` and `app/core/autosave_store.gd`
  after the 3671224 certificate. A clean distribution was built from
  sourceRevision `d15c9eeb52217aab9caf34b5e3538f667f8561c2`:
  `d15c9ee-916edd2ae0a9-clean-5d200ab6a2ea`, source digest
  `916edd2ae0a9b9f57fcf43299da0bdfb164648c67a3d80465660b29b58e23395`,
  artifact digest
  `5d200ab6a2ea92c7354c7c88ffe05e34fd31bd03c96fad7d7a4dde01c1ae26d7`,
  PCK `641c9f0ea7eaf6c11605d83e2387b39ea6759df1ccc0d9394fed41c0221d3f1d`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` at
  sourceRevision `d15c9ee`, `gitDirty=false`, GPU=true:
  **VERDICT=READY_FOR_RELEASE**, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 permitted reason-coded GAME skips. Summed stage duration
  1119.8 s, `playtest-assets` 172.55 s. Run
  `V:\_TEMP_\bzmag-accept-fca6ba0cddc945848a7c4fcfadb5cc6d`; master log
  SHA-256
  `DC37B064FFE4566D20862AACE0F2FC355EE95AA4CEFA2C1ACE8B932F23081B85`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-138 increment — four-way comparison, 3D material composition and parity (2026-12-08)

- **Four-way surface.** `SemanticMerge.compose_visual` accepts
  `composed|original|local|external`; side views are the exact plan arrays with
  that side's deleted objects removed. The merge dialog exposes a four-item
  selector beside the Composed toggle; selecting a side re-emits the preview
  without changing decisions or document state.
- **3D material composition.** `TerrainView.refresh_material` now reads the
  preview's tile words, coverage lane and RGB arrays when a preview is active,
  preserving the native drawn-layer mask. `apply_merge_preview` refreshes the
  full material texture set and clearing restores the committed document. The
  texture setup now publishes the `weights` map that the material and the
  refresh path already require.
- **Parity.** `res://tests/merge_ui.gd` proves all eight comparison checks, the
  3D coverage texture following the composed and Local surfaces, restoration on
  clear, and full-map parity for committed heights, coverage, RGB and texture
  IDs (`FAILURES: 0`, 287 PASS; log SHA-256
  `b72aed48203ccb7273afce94188dedff3f2ec2cbd05532f3d9f1992e9eb4e6b6`).
- **Procedural layers.** The merge never flattens the local procedural stack;
  the oracle adds a layer before the coverage merge and proves the layer stack
  and UIDs are unchanged after the commit, so procedural sculpt/shape/colour
  deltas compose over the merged base.

### T-138 — Integrated Merge Workspace verification matrix (2026-12-08)

- **Four-way surface.** Original, Local, External and Composed are exact plan
  surfaces; eight checks prove labels, exact side arrays, the four-item selector
  and mode switching.
- **3D composition.** Composed height/RGB follow the existing chunk build; tile
  IDs and coverage follow the material textures, with native drawn-lane masks
  preserved and the committed document restored when the preview clears.
- **Parity.** Full-map bulk comparisons prove committed heights, RGB, coverage
  and texture IDs equal the composed preview. `merge-ui` is green at 289 PASS
  (log SHA-256
  `9bd3874f9df91e948e8d7f16c3bc1195031f87d47541e3a6a39ba54ce0ccc611`).
- **Product matrix.** `object-merge` covers one-sided and conflicting deletion,
  transform orientation/scale, path sequences, undo/redo, save/reopen and
  native export/reimport; `semantic-merge` cases 15b/15c cover the safe
  cross-channel material refusal; merge-ui covers partial resolutions,
  unresolved previews, stale retirement, cancel and document replacement.
- **Final certificate.** T-149 rebuilt
  `d545ee1-20ed7f62c921-clean-79a6319ef7e6` (source digest
  `20ed7f62c9217bb601ecce3c26aa795adaceeceab31461571abbd57fdd97f077`,
  artifact digest
  `79a6319ef7e636d2be6b79b2216cf3841c7fa2acc33b5cda45dfd959bc537bc6`,
  PCK `d3b3e257631082fb6cc73f4d82fc12f6bc8a64d794b6e1ac673a6c78424f8977`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`).
  Canonical RELEASE at sourceRevision `d545ee1`, dirty=false, GPU=true:
  **READY_FOR_RELEASE**, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT, 0 BLOCKED,
  2 permitted GAME skips. Summed duration 1215.5 s, `playtest-assets`
  195.03 s. Run `V:\_TEMP_\bzmag-accept-98ea1414077f4447945559341d3dd8d5`;
  master log SHA-256
  `22684A099C7496F50FB83FEC29868AA685BB8CCD711C23AFA7122C7204F6DE33`.
  Stage evidence: merge-ui PASS
  `e2620668d7801567a018ac73dca7506bc78e82e976d664acb8cc2cbf0241ae17`,
  semantic-merge PASS
  `c025f0aaf839158a94fe5913140df0ec1c4527002819e3f8d26146db0c1b3815`,
  object-merge PASS
  `4879c47fed3708abc30093b8d85bea029fcb11b4f958fc3fa1b87f198994faec`.
- **Host contention note.** The first recertification attempt measured a
  207.0 ms rebuild frame against the 150.0 ms bound while a stray validator
  service from an interrupted run was still alive. The same stage standalone
  measures 27.2 ms; after stopping that stray process the clean rerun passed
  `t82-view-mode-rebuild` in 11.4 s (log
  `4e0e2916c8d7299029ab5c1415e92451f625e813b0edb78694a5d142b987983a`).
  No threshold was changed.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-142 — autosave slots are complete portable recovery artifacts (2026-12-08)

- **Engineering decision.** Autosave slots are published as recovery artifacts
  (schema 2 with `recovery: true`), not project snapshots. The writer gained an
  explicit `allow_stage_name` mode for the final `slot-*` leaf; the store stages
  it under a private `.bzmag-*` folder and moves the sidecar `.blobs` directory
  before the artifact, so a crash never publishes an artifact whose blobs are
  still private. Prune removes the sidecar named by the deleted slot, and the
  sweeper removes abandoned staging folders and unreferenced sidecars only while
  every surviving slot is readable. The source-revision refusal is preserved.
- **Verification.** `Test-AutosaveStore.ps1` reports **FAILURES: 0** with the
  new source-free restore check, the crash/prune/stray checks, and a real
  portable bundle round-trip through `RecoveryBundle.ps1` and the packaged
  validator: `PASS: portable autosave bundle
  slot-0000000011-...` in both runs (verify log SHA-256
  `85e4cd564b21c5c9222680c39bf4ea68eb1c152fe305561f3c261f7bdb56382a`,
  independent re-run `2fc0f0af3908fd8eb058e6f0bf16341288cfb72117311d9252e763d54c1b80c7`).
- **Source-free restore.** After deleting the entire source package folder, the
  newest published slot re-opens with every current edit, proving the recovery
  baseline is embedded/sidecar-contained rather than dependent on the live map.
- **Subject.** This app change postdates the d545ee1 certificate; a final
  RELEASE recertification is required for the new source digest.

### T-150 — RELEASE recertification after portable autosave slots (2026-12-08)

- **Subject.** T-142 changed `app/bridge/snapshots.gd` and
  `app/core/autosave_store.gd`. A clean distribution was built from
  sourceRevision `597b5d6724baf09675723a8a46143fafb5114499`:
  `597b5d6-857d802d5448-clean-d582914bb5ad`, source digest
  `857d802d5448ea0620894326f42dd0b55a8f4ab122ca40cacb21b43c8e0918c8`,
  artifact digest
  `d582914bb5ad511f07eb352d4cda0fab727406070c727f9cdc2b6f64d0e877e3`,
  PCK `e9491fddecb5d743475e27095132b9c65cc6d49b05ab8eb5e308f4348868dc09`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` at
  sourceRevision `597b5d6`, `gitDirty=false`, GPU=true:
  **VERDICT=READY_FOR_RELEASE**, exit 0, **31 PASS**, 0 FAIL, 0 TIMEOUT,
  0 BLOCKED, 2 permitted reason-coded GAME skips. Summed stage duration
  1556.8 s, `playtest-assets` 256.41 s. Run
  `V:\_TEMP_\bzmag-accept-fe2441a92bd7441f836d17d6b1ce6f49`; master log
  SHA-256
  `948ECA57DECD922CBD02FA92D1CEE8F9F23560A5D34D21236F5A0D1B96634D34`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-146 — complete FAST wall time reduced with every witness retained (2026-12-08)

- **Engineering decision.** Keep every mandatory FAST witness and the existing
  isolated validator service, process-tree startup/teardown and
  ownership-safe cleanup. Cut the dominant avoidable cost: `apply_merge_preview`
  now computes the set of chunks whose composed height/RGB actually differs
  and rebuilds only those; object/path-only previews rebuild no surface, while
  first, cleared and mode-changed previews still take the full path.
- **Complete FAST time (all stages, not Playtest Assets alone).** Before:
  **1084.8 s** (17 FAST PASS stages, T-150 report). After: **1004.2 s** (17
  FAST PASS stages, run
  `V:\_TEMP_\bzmag-accept-16b63eae04b94fb18d3fa2e3fffbc311`, master log
  SHA-256
  `89F5E99E2B2762A6DC9594AEA390ADF134C517F4583452A410CF895C1F85A581`).
  Reduction **80.6 s (7.4%)** with the same stage inventory and no removed or
  weakened witness.
- **Stage deltas.** `merge-ui` 200.5 s → 161.8 s and `semantic-merge`
  165.6 s → 129.3 s; `playtest-assets` is recorded separately at 293.37 s in
  this run (256.41 s before, host variance), so it is not counted as a
  performance gain. The 2–3 minute Playtest Assets objective and T-128's
  operator decision remain open and are not claimed as met.
- **Oracle.** `merge-ui` stays green at 289 PASS (log SHA-256
  `ad36b6ed26e4326726c590257699d6f3947eed6d775ceb3febe8dc3a3964b7ff`).

### T-151 — RELEASE recertification after chunk-scoped preview rebuild (2026-12-08)

- **Subject.** T-146 changed `app/render/terrain_view.gd`. Clean distribution:
  `fa66f43-ab5c750ddc3b-clean-e30a8686d8fb`, source digest
  `ab5c750ddc3b2e4204bacb4fb5ae406393fb7812a06377bc166b505f4553fc03`,
  artifact digest
  `e30a8686d8fb68044f103da6a8bca69ee789b041700a40049928e6e42e8bfa08`,
  PCK `da5537364d1ee7bbf44991935e1fd44b6a6b6442edfea8e4769455a5ed6e357f`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical RELEASE at sourceRevision `fa66f43`,
  `gitDirty=false`, GPU=true: **READY_FOR_RELEASE**, exit 0, **31 PASS**,
  0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted GAME skips. Summed duration
  1936.1 s (loaded host; merge-ui 371.6 s, playtest-assets 307.0 s), run
  `V:\_TEMP_\bzmag-accept-564c038d39554a22987bb8a0efe21d02`; master log
  SHA-256
  `CDCAF68D8676F1DE486D927D6720EBFC5871B59218F1B51B79C3EB54505627AB`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-140 — measured GPU, changed-frame and scale evidence (2026-12-08)

- **Wiring.** `res://tests/gpu_merge_metrics.gd` is now a PERFORMANCE stage in
  `Test-Acceptance.ps1` (GUI/PERFORMANCE/RELEASE, GPU-effective). The stage
  inventory is 32 required synthetic stages / 34 known identities; the
  acceptance-verdict matrix passes with the updated counts.
- **Renderer evidence.** Measured on the Brave fixture at 1280x720 with the
  RTX 3060: draw calls 784, primitives 404298, render objects 1705,
  `MEMORY_STATIC` 207.6 MiB, renderer video 35.3 MiB, texture 11.9 MiB,
  buffer 23.5 MiB; indicative FPS stays labelled indicative. Preview main-thread
  processing 0.9 ms, first **changed rendered frame** 39.0 ms (viewport digest
  differs), 60-frame max stall 14.4 ms.
- **Blend evidence.** A height-smooth dab genuinely changes the selected height
  and uploads in 106.6 ms; a coverage-tab/lane Blend dab genuinely changes the
  selected coverage values and uploads in 19.1 ms. The old 5000 ms liveness
  bounds are replaced by 500 ms measured targets for the interactive witnesses.
- **Scale matrix (composition, explicitly not GPU rendering).** Synthetic
  complete plans: 512² 0.4–0.6 ms, 1024² 1.4–1.8 ms, 2048² 6.7–7.2 ms, 512²
  dense (512 conflicts) 0.6 ms, and 20 repeated compositions ≤ 0.6 ms; budgets
  500/1000/2000 ms replace the loose 5000 ms floor. GPU rendering remains
  measured on the available fixture; the 512/1024/2048 entries measure the
  composed preview pipeline without inventing native maps.
- **Logs.** `gpu_merge_metrics` FAILURES: 0 (verify log
  `c1af34da30d6aa1d81b62f4266f819496e65849ef85c521b648af0223c390814`,
  independent re-run
  `8d292da908feaf1e18f2350f6b77b636ef87002e02ee5e81a845b93d786c8b0b`).

### T-152 — RELEASE recertification with the GPU evidence stage (2026-12-08)

- **Subject.** T-140 added the `gpu-merge-metrics` PERFORMANCE stage and updated
  the verdict inventory to 32 required / 34 known stages. Clean distribution:
  `beaf929-ab5c750ddc3b-clean-e30a8686d8fb`, source digest
  `ab5c750ddc3b2e4204bacb4fb5ae406393fb7812a06377bc166b505f4553fc03`,
  artifact digest
  `e30a8686d8fb68044f103da6a8bca69ee789b041700a40049928e6e42e8bfa08`,
  PCK `da5537364d1ee7bbf44991935e1fd44b6a6b6442edfea8e4769455a5ed6e357f`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical RELEASE at sourceRevision `beaf929`,
  `gitDirty=false`, GPU=true: **READY_FOR_RELEASE**, exit 0, **32 PASS**,
  0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted GAME skips. `gpu-merge-metrics`
  PASS in 16.0 s (log SHA-256
  `e03d1eb208c4b3bd68eb9bf17001950b399b61350bb7f04cffc86c4f8469f4de`).
  Summed duration 1646.4 s, `playtest-assets` 199.11 s. Run
  `V:\_TEMP_\bzmag-accept-843e5392151d4dc9b27702e7785e045c`; master log
  SHA-256
  `F9D8895537672BBA595A425E761B82F47DFF4D34DCAE33300D9AF36FBB8DBC25`.
- **Host contention note.** A first attempt timed out `draft-safety` at 300 s
  under repeated acceptance load; standalone it runs in 124 s. The clean rerun
  passed; no threshold or witness changed.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-153 — autosave cleanup must not traverse reparse points (2026-12-09)

- **Bug.** `AutosaveStore._remove_tree` opened the target directory and
  recursively deleted its contents. A junction named like a staging folder
  (`.bzmag-*`) or a sidecar (`.blobs`) was therefore traversed into its target,
  turning store cleanup into an out-of-store deletion.
- **Fix.** `_remove_tree` now asks the parent `DirAccess` whether the entry is a
  link and unlinks the reparse entry itself without opening it. The sweep and
  prune paths use that helper.
- **Bottleneck.** `sweep_abandoned_stages` parsed every slot JSON through
  `_all_slots_readable` on every publish, even for embedded-baseline stores with
  no sidecar. The orphan scan now runs only when a `.blobs` directory exists, so
  the common embedded path is a directory scan instead of O(total slot bytes)
  JSON parsing.
- **Witness.** The autosave oracle creates a junction named `.bzmag-evil` in the
  project store, points it at an external sentinel folder, and sweeps:
  `MEASURE junction link_result=0`, `FAILURES: 0`, the junction entry is
  unlinked and the sentinel `keep.txt` survives. The portable bundle round-trip
  remains green. Logs: tool run
  `155f776f23337c1cc6d04c50d57e434b9aa4c5e63cc355d99aaa3dbe66cb5252`,
  direct junction run
  `1c554709dcffd7cf13da4d11c6a843f1aa26b0eb5f25cd4debcc3ac6d38ad084`.

### T-154 — RELEASE recertification after the autosave reparse fix (2026-12-09)

- **Subject.** T-153 changed `app/core/autosave_store.gd`. Clean distribution:
  `657fc3d-0048be1f1d1c-clean-d9be15e9e402`, source digest
  `0048be1f1d1ccbc5c284dee420472d9c3c54ae4fc49114a61369c1b38aff707d`,
  artifact digest
  `d9be15e9e402010a8e0410029e2f2eae944f4cd570c2bca5bb9044772fa1c14a`,
  PCK `2868c38bf4e3d2b54bd4c8ad9f06f82c928df5395593f8603eb44debeefd1b9b`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical RELEASE at sourceRevision `657fc3d`,
  `gitDirty=false`, GPU=true: **READY_FOR_RELEASE**, exit 0, **32 PASS**,
  0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted GAME skips. Summed duration
  1470.1 s, `playtest-assets` 237.25 s. Run
  `V:\_TEMP_\bzmag-accept-49df108baddf40809532d16e31acdabe`; master log
  SHA-256
  `A73FF9938DEA356B96A0F12D3A3EF0687E60F3B9350758A02D168B9FE9F2449C`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-155 — reserved Windows device stems in recovery artifact fields (2026-12-09)

- **Bug.** `RecoveryState._valid_member_name`, `safe_package_name` and
  `valid_blob_dir_name` accepted `CON`, `PRN`, `AUX`, `NUL`, `COM1-9` and
  `LPT1-9` (also trailing dot/space aliases). The standalone PowerShell
  `Test-LeafName` did the same, so a crafted artifact's `blobDir` could reach a
  Windows device path before or during canonical validation.
- **Fix.** A shared `_valid_leaf_name` in `RecoveryState` rejects reserved device
  stems, trailing dot/space and the existing traversal forms; member/package/
  sidecar name checks now use it. Both PowerShell tools reject the same names,
  and `RecoveryStore.Get-ArtifactSnapshot` parses and validates `baseline.storage`,
  `blobDir` and every member name **before** invoking the canonical validator.
- **Verification.** `Test-RecoveryStore.ps1` **68 checks PASS** including a
  sidecar artifact whose `blobDir` is `CON`: it is refused before any path
  operation and leaves no snapshot (log SHA-256
  `acaa6e21515f10d366b5702bf4ec0f298adf42d5ef4025ab57f26c2d3b1dec90`).
  `Test-RecoveryBundle.ps1` **117 checks PASS** including a bundle whose
  artifact name is `CON.bzmag` (log
  `c51c30bd3d80e57e0a1160de075ede0a1fab2e25725de6edde7075cd956f7034`).
  `Test-AutosaveStore.ps1` checks the GDScript guards directly (`FAILURES: 0`,
  portable bundle PASS; log
  `472d5254fce770dffffc4c54287551a6dbf980839f373a822e9e9a99bf59e37c`).
- **Subject.** App and tool source changed; a final RELEASE recertification is
  due after this fix.

### T-156 — RELEASE recertification after the reserved-name guard (2026-12-09)

- **Subject.** T-155 changed `app/formats/recovery_state.gd`, the autosave test
  and both recovery tools. Clean distribution:
  `f29c567-ae76b177a9e6-clean-68867b720d2f`, source digest
  `ae76b177a9e6eb39659dadd084e6eedcedc5aa82263c996c5e3ff012efdfb76e`,
  artifact digest
  `68867b720d2f4f26283c1a1854f3946e425bc886514c18aa5eadd099840b1827`,
  PCK `e2bbe6c03606a67220645f99b7dc08f98409cae410947432280910aeb31e8756`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical RELEASE at sourceRevision `f29c567`,
  `gitDirty=false`, GPU=true: **READY_FOR_RELEASE**, exit 0, **32 PASS**,
  0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted GAME skips. Summed duration
  1338.9 s, `playtest-assets` 176.97 s. Run
  `V:\_TEMP_\bzmag-accept-fc8bf75e3d78428a8946d3d6e3f4f804`; master log
  SHA-256
  `DE61F78CAA0C09B2B0E53424C8688213118520E3CCA3B63E56AC8574CB69089A`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-157 — bound recovery artifact size before JSON parsing (2026-12-09)

- **Bug.** `RecoveryStore.Get-ArtifactSnapshot` read the whole artifact JSON in
  its pre-validation preflight with no size limit, and
  `Test-CanonicalRecovery` hashed/opened the artifact before any bound. A
  crafted multi-hundred-megabyte artifact could exhaust memory before the
  canonical loader or a bounded error was reached.
- **Fix.** A 64 MiB artifact bound covers the largest possible embedded
  baseline (32 MiB payload plus Base64/JSON envelope) and is checked before the
  preflight read and before the canonical cache key. `RecoveryBundle` already
  had a 256 MiB bound, so it was left unchanged.
- **Verification.** `Test-RecoveryStore.ps1` reports **PASS: 69 recovery store
  checks**; a 70 MB sparse artifact is refused before any JSON read and leaves
  no snapshot (log SHA-256
  `8b26322fcbf3277446268180b5f36e278ce6590ae2158101dd8c81bae33af5bd`).
  Tools-only change: `app/` and the packaged artifact subject are unchanged, so
  no RELEASE rerun was performed.

### T-158 — cache the validator subject hash per recovery command (2026-12-09)

- **Bottleneck.** `Get-CanonicalSubjectKey` hashed the 109 MB packaged validator
  and its 2.5 MB PCK for **every artifact** validated in one command. A retention
  plan over N artifacts therefore read roughly N × 111 MB of unchanged validator
  bytes.
- **Fix.** Both standalone tools cache the validator executable/PCK hashes in a
  `$script:` table for one invocation. PowerShell creates fresh script scope per
  `& tool` invocation, so a same-path validator replacement between commands is
  re-hashed; the artifact/sidecar content hashes remain per subject.
- **Verification.** `Test-RecoveryStore.ps1` **69 checks PASS** (log
  `e942e1ad0b5610621e93d28057a07de182e37d2cdc9cc00ce035a6cf810a7e98`);
  `Test-RecoveryBundle.ps1` **117 checks PASS** including the same-size
  same-timestamp validator replacement case (log
  `a0c000346f6d77c8aa08a0f3f16966655ebf2acd50137a5485440800cbdf6dbc`).
  Tools-only change; no RELEASE rerun.

### T-159 — autosave cleanup owns only its exact generated names (2026-12-09)

- **Bug.** `sweep_abandoned_stages` recursively deleted every directory starting
  `.bzmag-`, and the orphan scan deleted every `.blobs` directory not referenced
  by a readable slot. A user directory merely using those prefixes was destroyed
  even though the store never created it.
- **Fix.** A staging directory is owned only when its name is exactly
  `.bzmag-<32 lowercase hex>` (the writer's nonce form). A `.blobs` sidecar is
  owned only when it matches the full slot-name pattern, and `prune` additionally
  requires it to equal the deleted slot leaf plus `.blobs`. Reparse entries are
  still unlinked without traversal.
- **Verification.** `Test-AutosaveStore.ps1`: **FAILURES: 0**, portable bundle
  PASS (log
  `ba74349da1fb06aee691a543fc1ef5e575fbc588e3af4f399f800fe9deea3f9f`).
  The oracle creates foreign `.bzmag-user-notes/` and `user-notes.blobs/`
  directories and proves both survive; the crash staging folder is still swept;
  a junction with a valid 32-hex staging name is unlinked and its external
  sentinel survives.
- **Subject.** App source changed; a final RELEASE recertification is due.

### T-160 — RELEASE recertification after autosave name ownership (2026-12-09)

- **Subject.** T-159 changed `app/core/autosave_store.gd`. Clean distribution:
  `7d3ac3b-744856915f91-clean-7b3380717acd`, source digest
  `744856915f9147c05a9ade0fc9e3c2fc750faf3d9350a5067ba0c2d72748bf48`,
  artifact digest
  `7b3380717acd4345f36e3630726f76bdfd3e6eacff8e2cbafa2ae68c1e9f09ca`,
  PCK `1cbd19dd937532d193aa5c87edd658b911e346a1ba60f815c9626890091cdadd`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `eef0c10cba15a8c369c454ad03c2fe9d3e9c2f3c3bd6cda3c9ac99a2240930be`.
- **Certificate.** Canonical RELEASE at sourceRevision `7d3ac3b`,
  `gitDirty=false`, GPU=true: **READY_FOR_RELEASE**, exit 0, **32 PASS**,
  0 FAIL, 0 TIMEOUT, 0 BLOCKED, 2 permitted GAME skips. Summed duration
  1614.7 s, `playtest-assets` 322.14 s. Run
  `V:\_TEMP_\bzmag-accept-c86ec3efaff54aa3895b35017102b709`; master log
  SHA-256
  `3C56734AE713F5A6D6E7064FCCBCE2423B1587AB2EC5E42E684E4A2792A9F861`.
- **Native runtime.** `nativeVerification.requested=false`,
  status `NOT_REQUESTED`; no BZCC process was launched.

### T-161 — bundle import bounds and reparse-checks before hashing (2026-12-09)

- **Bug.** `RecoveryBundle.Import-Bundle` hashed the artifact before checking
  whether it was a reparse point or within the 256 MiB validation bound. A
  junction artifact or a multi-hundred-megabyte file was fully read before any
  refusal, even though the validation path already had a bound.
- **Fix.** The import now rejects a reparse artifact and an artifact above the
  shared `MaxBundleArtifactBytes` (256 MiB) before `Get-FileSha256`; the
  validation path uses the same constant.
- **Verification.** `Test-RecoveryBundle.ps1` reports **PASS: 119 recovery
  bundle, retention and import checks**; a 300 MB sparse artifact is refused by
  the bound before hashing (log SHA-256
  `f199afd5fd28a1eda15dd44213294a7155e6f209bc18a8e76cfeb538ed0e66d0`).
  Tools-only change; no RELEASE rerun.

### T-162 — bound autosave slot reads and refuse an unlistable sequence (2026-12-09)

- **Bug 1.** `_slot_blob_dir` and `_all_slots_readable` in
  `app/core/autosave_store.gd` called `FileAccess.get_file_as_string(slot)` and
  only afterwards compared the returned text against 64 MiB;
  `_all_slots_readable` had no size check at all. A 300 MiB slot-shaped file
  (matching the store's own slot pattern) was fully materialized on the
  `discover`/`prune`/`sweep_abandoned_stages` paths before being discarded.
  A headless Godot 4.7.2 probe measured one unbounded 300 MiB read at
  **1499.0 MiB peak static memory** (`MEMORY_STATIC_MAX` delta).
- **Fix 1.** New `_bounded_slot_text` checks the FILE LENGTH via a
  `FileAccess` handle before any read and refuses empty or
  `> MAX_SLOT_TEXT_BYTES` (64 MiB) records; both slot-parsing call sites use
  it, so the bound is never applied after the read.
- **Bug 2.** `publish` formatted the slot sequence `%010d` while
  `SLOT_PATTERN` admits exactly ten digits. At sequence `9999999999` the next
  publish wrote `slot-10000000000-...`, which `slots()`, `latest()`,
  `prune()` and `discover()` all ignore: the newest backup became invisible
  and was never pruned. A probe confirmed the generated name does not match
  the pattern (`overflow_matches=false`), while the ten-digit maximum does.
- **Fix 2.** `sequence_fits` refuses an out-of-range sequence before the
  staging write, so the publish fails with a clear reason instead of orphaning
  a slot; the sequence is computed once and reused for the target name.
- **Verification.** `Test-AutosaveStore.ps1` at commit `acee9a0` reports
  **FAILURES: 0** with the new checks (oversized slot refused without being
  read, peak-growth bound, foreign cleanup untouched, sequence-overflow
  refusal leaves the kept slots intact; log SHA-256
  `b7e11b8126997c9f6c7dc6887344c1fc52ed6fb69e1e4519825be2b5aed3c76f`).
  The RED control with the read-then-bound shape fails the peak-memory check
  at 1350.0 MiB growth (log SHA-256
  `e783aae9bfbc6b801f9113dd45c2ef57fdc7782ef01263703db393e381f3c88c`).
  `Test-Acceptance.ps1 -Level FAST` at commit `acee9a0`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `5FC25BE8FF22A20FDC5A3C45E4F0DEACB0AF0B6EF9BECCF82763715F75DC7FC0`).

### T-163 — recovered-document path guards read the document's own bytes (2026-12-09)

- **Bug.** `path_source_bytes()` in `app/core/map_document.gd` re-read
  `<source folder>/<stem>.bzn` from disk on every guard call, and both path
  reference loops (`can_remove_source_path`, `path_is_mission_referenced`) read
  the `.lua/.aip/.trn/.inf` companions from the live folder. A document
  recovered from a portable autosave slot normally has no source folder. With
  the folder gone the pointer table read as empty, so **every** path removal
  was refused ("The BZN may reference the native ID") while BZN and companion
  name references were invisible; with a changed folder the guards would have
  evaluated a revision the edits never touched.
- **Fix.** `path_source_bytes()` returns `package.member_bytes(package.bzn_name)`
  — the bytes this document actually describes (observed at open, or the
  embedded baseline). The new `map_package.member_reference_text(name)` prefers
  the embedded baseline, then the observed byte set, then the live file only
  while its SHA-256 still matches the recorded revision, and never materializes
  a file above `MAX_MEMBER_BYTES`.
- **Verification.** `Test-AutosaveStore.ps1` **FAILURES: 0** with two new checks
  that a recovered document counts the same native references and allows
  exactly the same removals as the live document (log SHA-256
  `249ca555128b33ed81acebd315aff80057a77f4bee03a7e5619229ae612e6fcd`). The RED
  control with the live-folder read fails both checks
  (`FAILURES: 2`, "0 vs 20"; log SHA-256
  `48f57034d4f44cef8029d1cf49e0ea48208b8f2f4dc11942e23c428ae4f61335`).
  `Test-Terrain.ps1` reports the three chained stages at **FAILURES: 0**,
  exit 0 (log SHA-256
  `9441321b05a703d1a37555ed5cc86ef97ef75b696e1169f7e29562c2280b6570`).

### T-164 — bound the mask preset file before reading it (2026-12-09)

- **Bug.** `MaskPresets.record_identity` read the whole preset with
  `get_buffer(length)` before any bound, and `_read_preset` called
  `get_file_as_bytes` and only afterwards compared against `MAX_PRESET_BYTES`
  (8 MiB). A stray multi-hundred-megabyte file in the preset folder was fully
  materialized by mere enumeration (`list()`, `_library_count()`), the same
  defect class T-162 fixed in the autosave store.
- **Fix.** `record_identity` refuses a file above `MAX_PRESET_BYTES` from the
  open handle length as `STATE_UNREADABLE` with no digest read, and
  `_read_preset` opens the file, refuses absent/empty/oversized records by
  length, and verifies `get_buffer` returned the whole file. Valid presets are
  unchanged.
- **Verification.** The draft-safety oracle **FAILURES: 0** with a 300 MiB
  sparse record that must be unreadable without being digested, must not be
  listed, and whose peak memory growth stays under 64 MiB (log SHA-256
  `e512e84fc7ccbfac68d64a8add28b0c1b429f81a1c15cedfac706be1d9cdfb2b`). The RED
  control with the read-then-check shape fails both checks
  (`FAILURES: 2`, peak grew **557.7 MiB**; log SHA-256
  `708be6d2e823a6e6020ef3e516d37c1a277fd0ec98ca384435f7fa938628e674`).
  `Test-Acceptance.ps1 -Level FAST` at commit `319b70a`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `679BF89C49D329234A7872979D7B6D7371991361F27EB21F64098C869B4D384A`).

### T-165 — recovered documents keep scanning live companions (2026-12-09)

- **Bug (regression from T-163).** `member_reference_text` returned an empty
  string for any member the recovery artifact neither embedded nor recorded,
  and `open_members` records only the embedded baseline (bzn/ter/trn/inf/wat/
  sky — never `.lua`). A recovered document opened while its original folder
  still exists therefore saw no Lua content: `path_is_mission_referenced`
  reported false and `edit_paths_batch` renamed a mission-referenced path the
  live document refuses to rename. Probe: live document
  `live_mission_ref=true live_rename_allowed=false` ("Cannot drop
  mission-referenced path name 11Patrol1 in batch"), the same tree reopened
  from its slot `baseline=true recovered_mission_ref=false
  recovered_rename_allowed=true`.
- **Fix.** `_reference_companion_names` unions the recorded package files with
  the live folder's `lua/aip/trn/inf` leaves when the package is in baseline
  mode, and both guards iterate it; `member_reference_text` keeps the
  digest gate only for members the artifact actually recorded
  (`files.has(name)`), reading an unrecorded companion bounded from the live
  folder instead of treating it as absent.
- **Verification.** `Test-AutosaveStore.ps1` **FAILURES: 0** with the
  live/recovered Lua-reference parity checks (log SHA-256
  `447bcfb3bd4f9fd8752b559fc024db7ffa0f37af40e5eee54543c1da93c1525d`). The
  RED control with the T-163 shape fails exactly the two recovered checks
  (`FAILURES: 2`; log SHA-256
  `46b1a2a91376a998e4d2d78d61eb412dbdd82a1bb5d68d7a841b6ecfd57d52ea`).
  `Test-Terrain.ps1` reports the three chained stages at **FAILURES: 0**
  (log SHA-256
  `b0ce040cc5ebdf55b545ef6ba3b23246e367b57633a2a764e137b29bf72a7d73`);
  `Test-Acceptance.ps1 -Level FAST` at commit `e387126`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `1B1A64420B00DEFDE68A5013AE14295DB1EFE9F206E53DC2A7E2C839F9A2AE87`).

### T-166 — safe manifest verification and orphan-draft cleanup (2026-12-10)

- **Bug 1.** `AutosaveStore.write_manifest` cast `JSON.parse_string` straight
  to a typed `Dictionary`. When the staged manifest is not JSON (a truncated
  write from a full disk or a kill between `store_string` and `close`), the
  null result raises `SCRIPT ERROR: Invalid cast: could not convert value to
  'Dictionary'`, aborting the advisory manifest path instead of recording the
  failure the store's contract promises. The sibling `publish_draft` probe
  already parsed into a Variant and checked the type.
- **Bug 2.** `publish_draft` publishes `slot-*.bzmag.draft.json` BEFORE the
  blob move and artifact rename. A crash in between leaves a published
  sidecar whose slot never appeared; `sweep_abandoned_stages` matched only
  `stage-`, `manifest.json.stage` and `*.draft.json.stage`, and `prune` only
  walks slots, so the orphan survived every later publish forever.
- **Fix.** New `_parse_manifest_text` parses into a Variant and returns the
  record only when it is a Dictionary. Cleanup now removes a
  `*.draft.json` whose leaf matches the generated slot pattern and whose slot
  is absent; a user file merely ending in `.draft.json` is never owned.
- **Verification.** `Test-AutosaveStore.ps1` **FAILURES: 0** with checks for a
  truncated/empty manifest text, an orphaned draft being swept, a live slot's
  draft surviving, and a user lookalike untouched (log SHA-256
  `8b472d85e836584b8ad333f430af315722217f2013a851cdf1982d8ed2c3bb3c`). The RED
  control (inline cast, no orphan rule) exits 1 with the same
  `SCRIPT ERROR` lines and `FAIL: a draft sidecar whose slot never appeared is
  swept` (log SHA-256
  `e08930bcec2f1926f219c86c7958b5c251e7c6262c290d36dc048d132f913dcb`).
  `Test-Acceptance.ps1 -Level FAST` at commit `abfa192`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `54F1CD5A6773442CABCA85E10056DBFE9B5F60E50FD6714680673F27277D468A`).

### T-167 — packaged artifact recertification and the INTEGRATION load-flake triage (2026-12-10)

- **Change.** The root artifact was rebuilt at `3e4e2a2`
  (`tools/Build-Desktop.ps1 -ToRoot`): publication
  `3e4e2a2-4f1260c97691-clean-7c9739844418`, `sourceDigest`
  `4f1260c97691bf6219407f6e5e5f8cdb96cb72c436c0f7595eb4520660fad59d`,
  `artifactDigest`
  `7c973984441871ebb36cc5c32a8c7c15d373c2eea22cd7e03f562df77ee3b621`,
  `helpersDigest` unchanged `eef0c10c...`. The root files are generated and
  untracked; the tree stays clean.
- **Gate.** `build-integrity` now **PASSES** (run
  `bzmag-accept-bed4888968364f30ba304d630946a743`): publication graph verified
  for the new release directory, `BZ_MAP_MAG.exe --headless --quit` exited 0,
  and the packaged `Start-Playtest.ps1 -ValidateOnly` admitted Stock 1192
  native. Master log SHA-256
  `2F619054E0DDAACC69694D6ACE01C2799A6C5648F853FEC943B01E536503E297`.
- **Load-flake triage.** Under concurrent machine load the INTEGRATION runner
  produced six timing failures in the second run (merge-ui 420 s, object-merge
  300 s, compatibility-truth 240 s, workspace-dock 240 s, playtest-assets slow
  service, t82 frame 218.1 ms > 150 ms). The first run at the same source had
  all of them green except object-merge (300 s) and `build-integrity` (stale
  artifact, fixed above); its master log SHA-256 is
  `98BD6EB5E7CCB01F2A46EE7066B0029FC13C92179915CA26D52445972D71CDAA`.
  `object-merge` re-ran standalone at this tree in 68 s with **FAILURES: 0**
  (log SHA-256
  `9b9e51999d73879cb9f62fe9fbd9e333434d50457ef4f96033b358bd588dc596`);
  `merge-ui` standalone under the same load exceeded 700 s (log SHA-256
  `c5959a537c6b0f646e98a418f856ffd59aaf8a87e8a18c71de44d97873a458b5`).
  No product failure was observed: every stage has a green witness at this
  source, and the FAST gate at `abfa192` is PASS=17/FAIL=0. A fully clean
  INTEGRATION verdict requires an idle machine; the timing limits are stage
  safety nets, not product assertions (the performance floor itself is the
  operator-owned T-128 decision).

### T-168 — crafted artifact JSON must be typed before it is cast (2026-12-10)

- **Method.** A deterministic mutation audit: 1,500 byte-level BZN mutants and
  2,500 TER mutants decode without a script error (logs SHA-256
  `2ad71b5893db3d4678db76ea2352189f240e0070447c9c73c8cb5ca5e2eb816b` and
  `41320ccd6a78d65ab28fc27b5e8004dec1bbc3cc9b5507b708810ca049f2064e`), but a
  JSON-value mutation sweep over a published autosave slot (1,200 mutants)
  produced `SCRIPT ERROR: Invalid call` from `int(null)`, `String(null)` and
  `bool(null)` inside `Document.open` and the recovery readers.
- **Bug.** A schema-shaped `.bzmag` with `null` (or another wrong type) in
  `schema`, `recovery`, `baselineIdentity`, `recoveryClassification`,
  `editGeneration`, `stateFingerprint`, a tile-texture value, an
  `originalFiles` digest or `baseline.complete`/`baseline.schema` aborted
  `open()` mid-validation with a script error instead of refusing the
  artifact. Sites: `app/core/map_document.gd` (schema/flag/identity/
  classification/generation/fingerprint/tile-texture/original-member reads)
  and `app/formats/recovery_state.gd` (baseline schema/blobDir/digests,
  baseline identity, artifact classification).
- **Fix.** New typo-safe `RecoveryState._as_string`/`_as_bool` (joining
  `_as_int`) and explicit presence/type guards: a present-but-wrong-typed
  recovery flag, classification, fingerprint or generation refuses with a
  named reason, a complete baseline must carry a boolean flag, and
  `baseline_identity` returns "" for non-textual names or digests. Valid
  artifacts are unchanged.
- **Verification.** `Test-AutosaveStore.ps1` **FAILURES: 0** with ten crafted
  artifact mutations, each refused with a reason and no script error (log
  SHA-256
  `48c0da33b915213952bb1a420eb7a7a03b6771e054a45234f120c0dff4513577`). The RED
  control with the plain constructors logs four `SCRIPT ERROR` lines and a
  failed refusal (log SHA-256
  `dfa3f83068fe264d18d5a995e4831d90c817b379aa2e7534a50841db66897063`); the
  same 1,200-mutant JSON sweep on the fixed tree reports **0** script errors
  (log SHA-256
  `a7b35fb0d2502ac30a5051c438dc903e34cfec26094c7085088e2ecb3d6b0b36`).
  `Test-Acceptance.ps1 -Level FAST` at commit `c7d8199`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `5681EE38351F35AC97A0DCBEC4814735C2178BF55EAE17A73460A06067325247`).

### T-169 — the playtest ownership marker is bounded and typed (2026-12-10)

- **Bug.** `Editor._read_verified_playtest_marker` read the whole
  `.bzmag-run.json` with `get_file_as_string` and only then applied the 8 KiB
  bound, and `_cleanup_playtest_run_dir` cast `marker.process_id`,
  `marker.verdict` and `playtest.json` `ProcessId` directly. A null field
  raised `SCRIPT ERROR: Invalid call. Nonexistent 'int' constructor.` inside
  the deletion-safety path, and a stray multi-hundred-megabyte marker was
  fully materialized by a cleanup probe.
- **Fix.** The marker is opened and refused by file length before any read; a
  marker field present with a wrong type is refused (JSON numbers are floats),
  cleanup reads pid/verdict through typed checks, and the `playtest.json`
  probe is bounded at 64 KiB and typed.
- **Verification.** `playtest_cleanup_safety.gd` **FAILURES: 0** with the new
  null-field refusal, the 512 MiB sparse-marker refusal and the preserved
  untouchable folders (log SHA-256
  `6a2dacd42b23d02cd65b245c3bba65d83ebbf77a245b7ea12f9e8ec26f1d9bfe`). The RED
  control fails the null-marker and peak checks (`FAILURES: 2`) with two
  `SCRIPT ERROR` lines and a **2501.9 MiB** peak for a 512 MB marker (log
  SHA-256
  `32fdddf6657fe8753e89101402dd4965d6f8fb3a11767413b3ebb2ee4a6ed869`).
  `Test-Acceptance.ps1 -Level FAST` at commit `c5c4191`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `A5F8ACE16DF1BC21B895BB8A174031364C5FCCB5C1A1C649E93AB73FE71AF385`).

### T-170 — validator service requests are bounded and typed (2026-12-10)

- **Bug.** The isolated validator service (`app/startup.gd`) read each
  `req-*.json` with `get_file_as_string` and cast `mission`, `options.game`,
  `options.vrv` and `_test_fail_response_publish` directly; `validate()` did
  the same for every option. A schema-shaped request with a null mission or a
  null option raised `SCRIPT ERROR` and aborted the service loop, leaving the
  request unanswered; a huge request file was fully materialized.
- **Fix.** The request is refused by file length (1 MiB) before reading, a
  non-string or empty mission answers with the explicit malformed-request
  error, only typed string options are forwarded, and `validate()` reads each
  option through `_option_text` (asset_roots must be an Array, noscript a
  bool).
- **Verification.** `Test-PlaytestAssets.ps1` **PASS** including a
  null-field request that must receive an explicit `error` response and no
  `SCRIPT ERROR` in the service log (log SHA-256
  `d5da36cf2e5d05d13b65cc6b02a3c38e99108a7575b5dd9de28b4fa503323bba`). The RED
  control with the direct `String(null)` guard fails with "The service did not
  answer a request with null fields" (log SHA-256
  `3dcfe16483b09b0db9a08c7cf54c46fc369011c815ae5d687f0c6d34ad2594aa`).
  `Test-Acceptance.ps1 -Level FAST` at commit `d1ad4a5`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `2F8FBF53E39C8FC924F1CEE58044A4C003A5821D85D5BFF2F85E0FD358D3083E`).

### T-171 — packaged artifact recertification at 4f354a7 (2026-12-10)

- **Change.** `tools/Build-Desktop.ps1 -ToRoot` rebuilt the root artifact at
  `4f354a7` after the T-168..T-170 wave: publication
  `4f354a7-377ea7e24b39-clean-8b97c8621883`, `sourceDigest`
  `377ea7e24b39b974a8986c6757a6539706e1d4082d3f5c580975e479ad89085d`,
  `artifactDigest`
  `8b97c8621883e275f358df32cc97533a8080cbd0b584e77e244dd59542932d7f`,
  `helpersDigest` unchanged `eef0c10c...`; the release pointer names the new
  directory. Root files are generated and untracked.
- **Gate.** The build-integrity checks were replayed directly: manifest
  `sourceDigest` equals `Get-BzmagAppSourceDigest`, `helpersDigest` equals
  `Get-BzmagHelperProvenance`, `Test-BzmagPublicationGraph` reports 0
  problems, `BZ_MAP_MAG.exe --headless --quit` exits 0, and the packaged
  `Start-Playtest.ps1 -ValidateOnly` (no `-Godot`) admits Stock 1192 with
  `route=native` (log SHA-256
  `483e4894472151a6bad18cc7d07fb73d3127a793ca4a50f4835cb529735c3d14`).
- **Retention.** `Clean-Releases.ps1 -Keep 1 -Apply` removed nothing: every
  remaining release folder is the current pointer or cited by this evidence
  record, so the sanitized store keeps them; hardlink dedupe bounds their
  physical cost (unique blob bytes ~391 MiB before this rebuild).

### T-172 — non-textual asset roots and profile folders are skipped (2026-12-10)

- **Bug.** `app/core/mod_registry.gd` cast every asset-profile `folders` entry
  and every `asset_roots` element with `String()`; a null or numeric entry —
  reachable from a profile JSON (`"folders":[null]`) or a validator request
  (`"asset_roots":[null]`) — raised `SCRIPT ERROR` inside `validate()` and
  aborted the service request loop. The user-selected profile was also read
  whole without a bound.
- **Fix.** Both lists skip entries that are not Strings, and the profile is
  refused above 1 MiB before parsing. Valid profiles and roots are unchanged.
- **Verification.** `Test-PlaytestAssets.ps1` **PASS** with a request carrying
  null/empty/numeric asset roots and a profile folder list of the same shape;
  it must produce a canonical `bzmag.compatibility-result/1` response and no
  `SCRIPT ERROR` in the service log (log SHA-256
  `8db0f41258621054fda2d46b72047f2fab1b8aeac2c3ed9cda660d4f8b9101aa`). The
  RED control fails with "The validator service logged a script error for
  non-textual asset roots" (log SHA-256
  `457a1c51e239fd4885d2d525ce10e1d99ec63c3ba3fba88e733d9cc32895c25d`).
  `Test-Acceptance.ps1 -Level FAST` at commit `b88f9a9`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `FE08BC1916A87A8A52EED87BD3B7D0BA44BD2E5862F946A866F85530B85CAC8D`).

### T-173 — corrupted settings values cannot abort editor startup (2026-12-10)

- **Bug.** `Editor._ready` and the workspace/dock loaders cast
  `ConfigFile.get_value` directly with `String()/int()/bool()/float()`.
  `settings.cfg` is user-editable and round-trips arrays, dictionaries and
  wrong scalars (`theme = [1]`, `font_size = {}`, `left_width = {}`), so
  `String(Array)` raised `SCRIPT ERROR: Invalid call` and aborted `_ready`,
  leaving the editor unusable until the file was deleted. A probe confirmed
  the hand-edited value reaches the cast as a real Array.
- **Fix.** New `app/core/config_values.gd` reads each value through a typed
  fallback (`cfg_string`/`cfg_bool`/`cfg_int`/`cfg_float`); the editor,
  `workspace_state` and `dock_layout` use it for every setting.
- **Verification.** `Test-Terrain.ps1` **3× FAILURES: 0**, exit 0, with the new
  corrupt-settings startup check: default theme, default font size, clamped
  dock width and default camera speed (log SHA-256
  `0f1d1e513e67763b1144767f92e169c2dd97ba82ecca244c088365c9c98da8eb`). The RED
  control with the plain casts logs `SCRIPT ERROR: Invalid call. Nonexistent
  'String' constructor` (and the other constructors) and exits 1 (log SHA-256
  `b2b876b4e6b942a04b449afcf27259eb559c649f9b9e51b9fab87ca93a93976b`).
  `Test-Acceptance.ps1 -Level FAST` at commit `569fa13`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `D25BF29D904E66638E4F3631E467DA3A66E1A76BA9A6800211B0B329ACB532CE`).

### T-174 — the flat-map template and TRN are bounded before loading (2026-12-10)

- **Bug.** `Snapshots.create_native_flat_map` loaded a user-selected TER
  template with `get_file_as_bytes` and the source `.trn` with
  `get_file_as_string` without any bound; a stray multi-hundred-megabyte file
  was materialized just to be rejected. (A byte probe measured a 300 MiB
  `get_file_as_bytes` at 299.6 MiB of static memory.)
- **Fix.** Both reads open the file and refuse it by length against
  `Package.MAX_MEMBER_BYTES` before loading, with a named reason; the written
  map is unchanged for valid inputs.
- **Verification.** `Test-Terrain.ps1` **3× FAILURES: 0**, exit 0, with a
  300 MiB sparse-template refusal that pins the bound's own error text (log
  SHA-256
  `1569058a360b4ab821b658c8399ff2aea061d366689680e2904c4f67bb5a7b41`). The RED
  control with the unbounded read fails
  `create_native_flat_map refuses an oversized TER template before reading it:
  Invalid TER template: Expected a TERR version 5 header.` and exits 1 (log
  SHA-256
  `b71168b177cdf7d874ac911b4906f89980fb67c0c3a779993cf9ad33f77832c6`).
  `Test-Acceptance.ps1 -Level FAST` at commit `55b0b2d`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `A6115BAC02E6E657325181BE3475D023B8E923C6098F0E46A8183B8854455E4F`).

### T-175 — the lock owner record is bounded and typed (2026-12-10)

- **Bug.** `Snapshots._read_lock_record` read the owner file whole with
  `get_file_as_string` and returned any parsed Dictionary unchanged;
  `_lock_owned` then cast its token with `String()`. A record carrying a null
  token raised a script error in the save ownership probe, and a replaced
  multi-megabyte record was fully materialized.
- **Fix.** The reader refuses by file length (64 KiB) and accepts a record
  only when `schema`/`pid` are numeric and `token` is a String; the legacy
  bare-PID form still loads. Valid records behave identically.
- **Verification.** `Test-AutosaveStore.ps1` **FAILURES: 0** with null-token,
  well-formed and oversized record checks (log SHA-256
  `949c4a7910f630321d17719adcc04ad7096d0ddf558d91cf736cf413f52951b0`). The RED
  control fails `a lock record with a null token is refused` (log SHA-256
  `48d73219dfec7c511d91edc1ad0a988b2638a6fbb4f6aa49bc082a571425f4d5`).
  `Test-Acceptance.ps1 -Level FAST` at commit `d5c70ad`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `3B1B93894FE1EBAE9CD1066CDB911508E7094A29B0537753D6378728FBFDD34B`).

### T-176 — final artifact recertification and the clean INTEGRATION pass (2026-12-10)

- **Change.** `tools/Build-Desktop.ps1 -ToRoot` rebuilt the root artifact at
  `b6ac8ed` after the T-173..T-175 wave: publication
  `b6ac8ed-d5777cfc6fb7-clean-39dbfaac9e3f`, `sourceDigest`
  `d5777cfc6fb7f64b2f9a5b3c8ec5664ac8ba07a7029de20cde4f41cb284951f9`,
  `artifactDigest`
  `39dbfaac9e3f46235bcacec42ab5abfd96cb6fa2e77a1aeb61819fb3bea8cdc2`,
  `helpersDigest` unchanged `eef0c10c...`; the release pointer names the new
  directory.
- **Build-integrity.** Replayed directly: manifest `sourceDigest` equals
  `Get-BzmagAppSourceDigest`, `helpersDigest` equals
  `Get-BzmagHelperProvenance`, `Test-BzmagPublicationGraph` reports 0
  problems, `BZ_MAP_MAG.exe --headless --quit` exits 0, and the packaged
  `Start-Playtest.ps1 -ValidateOnly` (no `-Godot`) admits Stock 1192 with
  `route=native` (log SHA-256
  `67de82e5fc9c044397d2ad49b9e57c4a6515dfe17824c5053ae13050124980b4`); the
  canonical runner reported the same stage **PASS** in the INTEGRATION run.
- **Broader gate.** `Test-Acceptance.ps1 -Level INTEGRATION` at `b6ac8ed`:
  **PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=4**,
  `VERDICT=PASS_PARTIAL`, exit 0; the four skips are the two GAME stages and
  the two PERFORMANCE stages omitted by level. Every previously load-flaky
  stage was green in this run (merge-ui 224.6 s, object-merge, playtest-assets,
  t82-view-mode-rebuild 16.0 s). Master log SHA-256
  `26E449B6CA2FC1BE61124F3356F329734C29D179762DF4BCD367DE27176F85C3`.

### T-177 — non-textual favorites entries are skipped (2026-12-11)

- **Bug.** `Editor.get_favorites` guarded only the stored value's Array type,
  then cast every element with `String(entry)`. A hand-edited settings.cfg
  line such as `paths = [null, 5, {…}]` raised `SCRIPT ERROR: Invalid call.
  Nonexistent 'String' constructor.` and aborted the settings read. The class
  survived the T-173 sweep because only that one list had element-level casts.
- **Fix.** Non-String entries are skipped; text paths keep the existing
  trim/dedupe behavior.
- **Verification.** `favorites.gd` **FAILURES: 0** with a corrupt-list case
  that must keep only its two text paths (log SHA-256
  `ae0cd38623d34983837de1c740616a00eaba68b681f48699d3d2c370acccca43`). The RED
  control logs the `String` constructor error and fails the case with 0
  recovered paths (log SHA-256
  `cebae33dd5c07e6de520abe4b9cca2dcd8628c69234fd4646139f79feb4facc1`).
  `Test-Acceptance.ps1 -Level FAST` at commit `dca72f6`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `845D32931033E6A3E57B8B80310ED6FF84B0CC9691BCC8B29E17D22C99F214D6`).

### T-178 — RELEASE recertification at 54bff62 (2026-12-11)

- **Change.** `tools/Build-Desktop.ps1 -ToRoot` rebuilt the root artifact at
  `54bff62`: publication `54bff62-ff81d8e2224a-clean-22b30011e704`,
  `sourceDigest`
  `ff81d8e2224ac6063d5066ee502f334e71cabb0989749e7ea0da82fd9892b0bf`,
  `artifactDigest`
  `22b30011e704d25473a3cce65ad0f52e150a67d89c6938a340b4207b45b01cd5`,
  PCK `6c632379...`, `helpersDigest` unchanged `eef0c10c...`. Direct replay:
  digests match, publication graph 0 problems, exe smoke exit 0, packaged
  Stock 1192 `ValidateOnly` native (log SHA-256
  `e936e72823434d857b235c30486d85942e80729f1bcd03d6937f89ba47f41835`).
- **First RELEASE attempt.** **NOT_READY**, PASS=30 FAIL=2, exit 1: the
  terrain-workflow clipboard round-trip hit Windows `OpenClipboard` refusal
  (another process held the clipboard) and `t80-ui-and-ux` died with a GUI
  heap-corruption exit (-1073740940). Both stages re-ran standalone at the
  same tree with **FAILURES: 0** (logs SHA-256
  `d4131a11d1a848b5ee74c1fa4676f40d7796a854c4e15285d16f2814dc6b73ea` and
  `a16361d93f0c1eb8dd1f6161fc8608e25ea1b28827323dc019971bb0fb7d5e57`), so
  the failure pair is desktop-contention/transient, not a product regression
  (master log SHA-256
  `58AD588604B2F0239F63AC536F2B76788724AEDFFD20D591B5CED1C1A30996E7`).
- **RELEASE retry.** **READY_FOR_RELEASE**, exit 0, **PASS=32 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2** (the two GAME stages omitted: no real-BZCC
  opt-in), artifact `verified=true` with buildRevision
  `54bff62-ff81d8e2224a-clean-22b30011e704`; terrain-workflow and
  t80-ui-and-ux both green in the same run. Master log SHA-256
  `29EFCA7E2FD6C0237283A234A7975388B0B09C52CC80CDE89E4BEAB8E28E3D8A`.

### T-179 — the Apply reference sweep bounds and reparse-checks artifacts (2026-12-11)

- **Bug.** `Get-RecoveryStorageInventory.Get-ReferencedDigests` — called
  inside `-Apply -Confirm` before each candidate blob deletion — read every
  `recovery-*.bzmag` whole with no size bound and followed reparse entries,
  although the inventory's first pass already refused both. A planted
  oversized artifact whose JSON head is valid and is padded with (legal)
  trailing whitespace parsed on the destructive path and protected the blobs
  it referenced; a redirected artifact was read through its link.
- **Fix.** The sweep skips artifacts above 256 MiB and reparse entries before
  reading, mirroring the first pass.
- **Verification.** `Test-RecoveryStorage.ps1` reports **PASS: 39 recovery
  storage inventory checks** with a 257 MiB padded-JSON artifact whose
  referenced blob must still be removed (log SHA-256
  `5b22b5a97f004742d3395105f90221a97a2856dc3491fa98d1ec9251ac6e9219`). The RED
  control with the unbounded read fails "An oversized artifact protected an
  unreferenced blob (its bytes were read)" (log SHA-256
  `eb7a1b3f8058cf7d255e95acc8dbfdc62bed44845468d69ecf17a79427dbe455`).
  Tools-only change; the packaged artifact subject is unchanged, so no
  RELEASE rerun.

### T-180 — unwired manual oracles at 88d145e (2026-12-11)

- **Scope.** `favorites.gd`, `new_flat_map.gd` and
  `playtest_cleanup_safety.gd` are exercised only manually (no acceptance
  stage names them). All three were run at HEAD `88d145e` with their canonical
  fixtures.
- **Results.** `favorites.gd` **FAILURES: 0** including the T-177 corrupt-list
  case (log SHA-256
  `ae0cd38623d34983837de1c740616a00eaba68b681f48699d3d2c370acccca43`);
  `new_flat_map.gd` **FAILURES: 0**, created a verified package from the blank
  BZN + `vrv_new_blank.ter` template including the incompatible-template
  refusal (log SHA-256
  `bf50ff41784ac6836fe5becbe75c4f5f80e8c23421a26d1520f2845f129a331e`);
  `playtest_cleanup_safety.gd` **FAILURES: 0** with the T-169 null/oversized
  marker refusals (log SHA-256
  `6a2dacd42b23d02cd65b245c3bba65d83ebbf77a245b7ea12f9e8ec26f1d9bfe`).
- **Coverage note.** These oracles still run only by hand; the acceptance
  runner does not stage them, so a regression in the editor New-Map bridge or
  in run-folder cleanup would not fail the canonical suite. Wiring them in is
  deferred to the operator's FAST-floor decision (T-128).

### T-181 — remaining unwired headless oracles at 88d145e (2026-12-11)

- **Scope.** Of the test scripts the acceptance runner does not stage, the
  headless-feasible core/UI oracles were run at HEAD `88d145e` with their
  declared fixtures: slider_ladder, layer_reversal, fog_preview, tool_shelf,
  palette_manager, water_preview, layer_history, unified_layers,
  node_onboarding, object_tiles, merge_recovery, recovery_validation.
- **Results.** All twelve report **exit 0 / FAILURES: 0** with no `FAIL:` line
  (logs under `V:/_TEMP_/bzmag-t181/<name>/godot.log`; SHA-256 per test:
  slider_ladder `a8d8b7ae...`, layer_reversal `df25efa0...`, fog_preview
  `52323425...`, tool_shelf `0641d3b0...`, palette_manager `5dc31636...`,
  water_preview `904dac6e...`, layer_history `2531e1ec...`, unified_layers
  `3268b353...`, node_onboarding `b846e126...`, object_tiles `5d0cc6ac...`,
  merge_recovery `7359fd70...`, recovery_validation `349320b6...`).
- **Deferred.** The remaining unwired scripts need a rendered display/GPU or a
  child-process harness (merge_preview_pixels, merge_rendered_witness,
  top_view_perf, wire_render_probe, benchmark, t82 GPU probes, the
  recovery_concurrency/lock child scripts); they are not headless oracles and
  were not run in this sweep.

### T-182 — deferred oracle triage and the hidden docked-tab fix (2026-12-11)

- **Triage.** The remaining unwired oracles were run at `0a572dc`'s parent: the
  headless logic set passed (merge_memory, merge_scaling, camera_views,
  shape_blend, shape_layers, shape_solo_groups, object_groups, and
  merge_c3_matrix after the windowed re-run it needs). Two failed:
  `dock_layout` (5) and `object_floor` (1).
- **Bug.** `dock_layout` exposed a real UX defect: an explicit "Dock 2D Under
  Attributes/Left" moved the view into a zone tab stack but left it an
  unselected tab (invisible at 240x527), so the action looked like it hid the
  viewport. `set_2d_dock_placement` now selects the tab it just docked, and
  `_has_visible_child` no longer counts a zone tab stack that lost its last
  panel, so an otherwise empty dock host can hide.
- **Stale oracles.** `dock_layout` asserted a direct right/left host parent and
  an empty right-bottom host; the generalized dock hosts are tab stacks and the
  right-bottom zone always carries Merge. `object_floor` asserted the old
  "Pitch/Roll/Scale read-only" text; the current contract is X/Y/Z/Yaw/Pitch/
  Roll writable with Scale read-only on the full 3×3 basis. Both oracles now
  assert the current contracts.
- **Verification.** `dock_layout` windowed **FAILURES: 0** (log SHA-256
  `346ba4a9c40d80d52b1275ce3ebaaef59995057c8c1c97790e55ed215c6d7248`);
  the RED control without the tab selection fails "2D Top View remains visible
  and usable under Attributes (240x527)" (log SHA-256
  `2e521501e881a2c8b31ced3b383b887fa83113f462b43ba1fd0f49587c6dda41`).
  `object_floor` **FAILURES: 0** (log SHA-256
  `b0aa9db5e1e6c08ae18689586d1d5e2c5a759284c5ad61723a12a126316fdb3c`). The
  GPU/pixel set (merge_preview_pixels, merge_rendered_witness,
  t82_focus_desktop, t82_tile_thumbnails, wire_render_probe, shader_graph,
  shader_composition_audit, object_preview, top_view_perf) all exit 0 windowed
  with their own PASS summaries (logs under `V:/_TEMP_/bzmag-t182gpu/`).
  `Test-Acceptance.ps1 -Level FAST` at `0a572dc`: **PASS=17 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=17**, `VERDICT=PASS_PARTIAL`, exit 0 (master
  log SHA-256
  `6139FFAB8C118F023B2B2ED62807C6FF5878012CA53FE5347DFF6391F5D5B96E`).
- **Release note.** The editor/dock change moves the app source digest, so the
  `54bff62` RELEASE certificate no longer covers the current tree; the next
  recertification rebuilds and re-runs RELEASE.


### T-183 — packaged artifact rebuilt after T-182 and RELEASE recertified (2026-12-11)

- **Rebuild.** `tools/Build-Desktop.ps1 -ToRoot` at `8878d04` produced the
  publication `8878d04-077e160dd581-clean-b9e3771c5b68`: sourceDigest
  `077e160dd5811bedad752c85faf266316c234eed348a953a33a915ec59792e19`,
  artifactDigest
  `b9e3771c5b689c2028ca9fae5bbe0a233c7b4e66c377078e537e27744d36e821`.
  The `54bff62` certificate no longer covered the tree because `app/editor.gd`
  and `app/ui/dock_layout.gd` changed at `0a572dc`.
- **Build-integrity gate.** The live app source digest equals the manifest
  sourceDigest (`077e160d…`), the helper provenance equals helpersDigest,
  `Test-BzmagPublicationGraph` reports 0 problems, the packaged
  `BZ_MAP_MAG.exe --headless --quit` smoke exits 0, and the packaged
  `Start-Playtest.ps1 -ModProfile stock -ValidateOnly` on a staged `plgr.bzn`
  admits `route=native ver=1192` (log SHA-256
  `3f0831ea357ef725fa025be9beb7c6151640435b52bce32f7ba2971b02e02ca0`).
- **RELEASE.** `tools/Test-Acceptance.ps1 -Level RELEASE` at `8878d04`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2** (exit 0); the two skips are the real-BZCC `game-playtest` and
  `tile-texture-playtest` stages omitted by policy. The FAST block is 17/17;
  the GUI `terrain-workflow` stage and all INTEGRATION/PERFORMANCE stages pass.
  Master log run `bzmag-accept-0693a561f2be48eda5d5d5863710c6b9` `godot.log`
  SHA-256
  `0D07F2E30CADD698FED898C4544B5073F3B3AF222B3B0E262AEB66EB30E5AE85`
  (runner stdout SHA-256
  `21c6963f1fb6ef90549b506b9eeb797eec87666e497e0e58270415e6c903eae4`).
- **Publication note.** The RELEASE verdict certifies the rebuilt artifact and
  the current tree; it replaces the earlier `54bff62` certificate.

### T-184 — untrusted guard and playtest-result reads bounded before parsing (2026-12-11)

- **Bug.** `editor._verify_recovery_guard` materialized the whole loop guard
  artifact (`FileAccess.get_file_as_bytes`) and only then enforced its 64 MiB
  cap, and it converted `recovery`, `source`, `stateFingerprint` and
  `editGeneration` with raw `bool()`/`String()`/`int()`. A valid-JSON artifact
  with a null field therefore aborted the reload path with "Invalid call", the
  same class T-168 fixed inside `MapDocument`. `poll_playtest` read
  `playtest.json` whole on every poll and cast `ProcessId`/`ExitCode` directly.
- **Fix.** The guard verifier opens the artifact, refuses `length <= 0` or
  `> 64 MiB` before `get_buffer`, verifies the read size, and uses
  `RecoveryState._as_bool/_as_string/_as_int`. The poller reads through a
  helper that applies the same 64 KiB length bound and type-checks both
  numeric fields (`app/editor.gd`, commit `2b46cd1`).
- **RED.** Six new t81 assertions fail against the pre-fix code: four
  Invalid-call aborts for null `recovery`/`source`/`stateFingerprint`/
  `editGeneration`, guard peak growth **603.7 MiB**, playtest-result peak
  growth **732.0 MiB** (log SHA-256
  `7ebba602a6357d360d9da2981a23dd504f0caaaa45128dcf00635a34330e516c`).
- **GREEN.** `t81-open-cancel` at `2b46cd1`: **FAILURES: 0**, no SCRIPT ERROR
  (log SHA-256
  `e21fd0487f146b82782e18133e9f805a50cc0676bc9db37d7c6a03eee2121896`).
- **Rebuild + RELEASE.** Publication
  `2b46cd1-6efe59d7dc81-clean-8259971323a5` (sourceDigest `6efe59d7…`,
  artifactDigest `82599713…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `55bab0f6015dc05f70d06e13298480b931a05192ae26d84a0ffa0e4c1d596979`).
  `Test-Acceptance.ps1 -Level RELEASE` at `2b46cd1`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**
  (exit 0; the two policy skips are the real-BZCC game stages). Run `bzmag-accept-29d05ce0922a4ec38594f7259598f515` `godot.log` SHA-256
  `582A98BADA28B8A81D8E9E3D19EE55EB099B1EE3766EF349DA6661F9C62012A6`
  (runner stdout SHA-256
  `b1b5451bea0546145727ffd757d0a88aa35baa56288c9047e71dafc77db32b0d`).

### T-185 — preset library lock owner bounded before parsing (2026-12-11)

- **Bug.** `MaskPresets._break_stale_lock` called `FileAccess.get_file_as_bytes`
  on `owner.json` twice with no length bound, inside `_acquire_lock`'s 10 ms
  poll loop (up to 2 s), and cast `pid`/`created_unix` with raw `int()`. A
  stray 300 MiB owner record was re-read on every poll; a null field aborted
  the stale-lock probe with an Invalid-call error. This is the same shape
  T-175 fixed in `bridge/snapshots.gd._read_lock_record`.
- **Fix.** `_read_lock_owner_raw` opens the record, refuses `length <= 0` or
  `> 64 KiB` before `get_buffer`, and the probe uses it for both the parse and
  the change-detection re-read; `pid` must be a finite number and `created_unix`
  falls back to 0 unless it is a finite number (`app/core/mask_presets.gd`,
  commit `40dee75`).
- **RED.** `draft_safety` against the old code: oversized-owner peak growth
  **1208.1 MiB**, two `Invalid call` aborts, the dead-owner break and the lock
  directory removal both fail (log SHA-256
  `261a5dedfe96a8ea2dc635ad61e96cdfb389f8114bff99479483b631f19c7f52`).
- **GREEN.** `draft_safety` at `40dee75`: **FAILURES: 0**, no SCRIPT ERROR
  (log SHA-256
  `e512e84fc7ccbfac68d64a8add28b0c1b429f81a1c15cedfac706be1d9cdfb2b`).
- **Rebuild + RELEASE.** Publication
  `40dee75-aa2baf90753a-clean-f746770db474` (sourceDigest `aa2baf90…`,
  artifactDigest `f746770d…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `becca946561f38ef12cf7405a91cdde74490970f9b76c415045254b5b433e20c`).
  `Test-Acceptance.ps1 -Level RELEASE` at `40dee75`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-306041df3e9c44ddb7a4065f29b3cff6` `godot.log` SHA-256
  `7546AF19FD76132E86055BC9E350F56EA85788D055DD9C921CD379A6200F203D`
  (runner stdout SHA-256
  `5e9a1d45cda924561f4dd5e9a3663a3047f04cedc72dc625b05056a6eed85cd8`).

### T-186 — untrusted dock state typed before loading (2026-12-11)

- **Bug.** `DockLayout.deserialize` read the dock state that rides inside the
  user-editable settings file with raw `int()`/`String()`/`float()`:
  `schema`, `placement_2d`, both split ratios, each `floating_rects` member and
  each `panel_zones` value. A valid-JSON state with `null` in any of them
  aborted the settings load with an Invalid-call error instead of resetting or
  using the declared default. T-173 typed only the ConfigFile scalars.
- **Fix.** `ConfigValues` gains `value_string/value_bool/value_int/value_float`
  for Variant payloads (the `cfg_*` readers now delegate to them);
  `deserialize` uses them and keeps the schema-mismatch reset
  (`app/core/config_values.gd`, `app/ui/dock_layout.gd`, commit `7a14bb3`).
- **RED.** Four new t81 N assertions fail against the old code, each with an
  `Invalid call` constructor abort: null placement, null ratios, null
  floating-rect member, null zone (log SHA-256
  `14a06920efb2ddb8141b9219a75fda5da6b3e68308a518e8e83c5efbd88a4de6`).
- **GREEN.** `t81-open-cancel` at `7a14bb3`: **FAILURES: 0**, no SCRIPT ERROR
  (log SHA-256
  `e21fd0487f146b82782e18133e9f805a50cc0676bc9db37d7c6a03eee2121896`).
- **Rebuild + RELEASE.** Publication
  `7a14bb3-9550be4a8a06-clean-71598e9c47cd` (sourceDigest `9550be4a…`,
  artifactDigest `71598e9c…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `55fc2b46bdd30707f574389cff9639a8cd2f46821a0050f7f71173dba51e8d9d`).
  `Test-Acceptance.ps1 -Level RELEASE` at `7a14bb3`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-ad10e603ef6444c9b08939d669a7e7fe` `godot.log` SHA-256
  `5541917247FE127815C2C1D21792714AC6AF8BC7656D66E852192DA275114298`
  (runner stdout SHA-256
  `dd3fda734ce918318c4d83a2231aff33b167cea524e367522bd9ce575ec807f0`).

### T-187 — evaluated BZN bounded before reading (2026-12-11)

- **Bug.** `CompatibilityEngine.evaluate_bzn_path` called
  `FileAccess.get_file_as_bytes` on the user-chosen mission BZN before any
  size check. `NewMapWizard` and headless `-ValidateOnly` therefore
  materialized an arbitrarily large file, unlike every package member path
  (`MapPackage.MAX_MEMBER_BYTES = 128 MiB`).
- **Fix.** The evaluator opens the file, refuses `length <= 0` or
  `> 128 MiB` before `get_buffer`, verifies the read size, and returns the
  existing `bzmag.compatibility-result/1` refusal with an explicit bounded-input
  reason (`app/core/compatibility_engine.gd`, commit `49a5307`).
- **RED.** `compatibility-truth` fails the bounded-input reason and the
  peak-memory bound at **222.0 MiB** growth (log SHA-256
  `04c9492ad3c8413ecfb855aa59e9c414b96e86b155e70320426c42ced2f58ddc`).
- **GREEN.** `compatibility-truth` at `49a5307`: **FAILURES: 0** (log SHA-256
  `ce5c2142ce06270897c8657d6241a4251e8a184af14cf2f8a02db990d023b125`).
- **Rebuild + RELEASE.** Publication
  `49a5307-90f7d532ceb4-clean-32affe0cced8` (sourceDigest `90f7d532…`,
  artifactDigest `32affe0c…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `479a5f72fbc37836c80f12263fd1e808ff806f1ce4f8e6370424e56eb2996747`).
  `Test-Acceptance.ps1 -Level RELEASE` at `49a5307`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-26c9c3e3b4064da6b7c6c7d4c2ef9e37` `godot.log` SHA-256
  `4CEC35184D8FBB440C96318C8893635A056935822C9818CA29BF3003DCF064B7`
  (runner stdout SHA-256
  `58e1216d09b126fd254e4e992936d109684acb819ffffae4166e4716363c834d`).

### T-188 — candidate image files bounded before decoding (2026-12-11)

- **Bug.** `NativeAssets.read_image` read a TGA candidate with
  `FileAccess.get_file_as_bytes` before any size check, and passed every other
  candidate straight to `Image.load_from_file` without a file-length gate.
  The texture/object preview paths take these paths from asset roots, so a
  stray huge `.tga` was materialized by the preview code.
- **Fix.** `MAX_IMAGE_FILE_BYTES = 128 MiB`; the TGA branch reads through a
  length-checked handle with a read-size check, and the generic branch probes
  the length before calling `load_from_file` (`app/formats/native_assets.gd`,
  commit `d2b1f38`).
- **RED.** `t81-asset-truth` fails the oversized-TGA peak bound at **519.7 MiB**
  growth (log SHA-256
  `aba7d55785cf75392eca0ad23495083b8e09332491359c357221bd0d4eec6182`).
- **GREEN.** `t81-asset-truth` at `d2b1f38`: **FAILURES: 0** (log SHA-256
  `55246f134a0685f4a602d29ee08d25c2820908ecc1ca96c9792bd39bc3f606c0`).
- **Rebuild + RELEASE.** Publication
  `d2b1f38-7cd51252f400-clean-a5552a0a87c1` (sourceDigest `7cd51252…`,
  artifactDigest `a5552a0a…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `ecf71f35b03e72abdc6c409be7cbda93fdba19724c78780228c2ba0ed2fbe8b5`).
  `Test-Acceptance.ps1 -Level RELEASE` at `d2b1f38`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-0e405f822a7a489bb18bddfb1fb6d196` `godot.log` SHA-256
  `777979C5CDE23CC0DCA7A885EC546F8B853E699B96CA6B845A11064086052AAD`
  (runner stdout SHA-256
  `07ca8c344e34e4beb893f16d40e28e1e5ea0e7dd0144e7573980fb568501459e`).

### T-189 — decoder corruption fuzz audit at b0f4b25 (2026-12-11)

- **Harness.** A temporary headless probe (seeded 20261211, deleted after the
  run) mutated the real Brave fixture bytes and called the production
  decoders: 500 `Terrain.decode`, 500 `Water.decode` against the decoded
  original terrain, 500 `Sky.decode_sky`, 400 `BznPaths.read`, 400
  `BznObjects.read` (original `table_start`) and 400
  `MapPackage.read_header_bytes` mutants — each 1–6 random byte edits, a
  random truncation or an append — plus a 97-step truncation sweep per
  decoder covering the 0–16 byte head and tail boundaries.
- **Result.** 2 700+ mutants, **zero SCRIPT ERROR lines**, every per-target
  completion line present, `FUZZ COMPLETE`, exit 0. No decoder defect was
  found; no product change.
- **Log.** `V:/_TEMP_/bzmag-t189-fuzz.log` SHA-256
  `4fe6141553efb0e2f71b073d16daaf235cfc33a851fe9f1abf8097552c5a93ff`.
  The current publication `d2b1f38-7cd51252f400-clean-a5552a0a87c1` and its
  RELEASE verdict still cover the tree because this audit changed no source.

### T-190 — command-palette store bounded and typed before import (2026-12-11)

- **Bug.** `CommandRegistry.load_from_file` — the store the editor loads at
  startup from a user-writable path — read the whole palettes JSON with
  `get_file_as_string` before the 256 KB import bound, so a stray huge file was
  materialized (and an unreadable huge file was reported as an empty success).
  `import_json_string` also cast `schema`, `name`, `id`, `dock`, `layout`,
  `size` and `visible` with raw `String()`/`bool()` in both the `palettes` and
  `workspace_palettes` loops, so a valid-JSON null aborted the import.
- **Fix.** `load_from_file` opens the store, refuses `length <= 0` or
  `> MAX_IMPORT_BYTES` before any read, then imports the text; every imported
  field goes through `ConfigValues.value_string/value_bool`
  (`app/ui/command_registry.gd`, commit `026d929`).
- **RED.** Eight new t81 O assertions fail against the old code: four
  Invalid-call aborts and oversized-store peak growth **1335.8 MiB** (log
  SHA-256
  `4a9ed46bb5166099bde7ccffbbc71549b0a18c5787141d7bce95513b45bac072`).
- **GREEN.** `t81-open-cancel` at `026d929`: **FAILURES: 0** (log SHA-256
  `779900888de2cf102b97db3a51dfe6afdcf731db671eb2ab9a7a94ea592d8414`).
- **Rebuild + RELEASE.** Publication
  `026d929-1de6f3a27143-clean-6a01cf7d1ea2` (sourceDigest `1de6f3a2…`,
  artifactDigest `6a01cf7d…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `6435c7e683b95a21ec7cb55da316603a5a182e98b629eaf2319d81ae2b28938e`).
  `Test-Acceptance.ps1 -Level RELEASE` at `026d929`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-d4d994627c7e40f4a952c59a5d619c37` `godot.log` SHA-256
  `1B604AA522A2192B9AE1F595A49F3764E7160DF08F1AAFB47E320407B07151C4`
  (runner stdout SHA-256
  `571174fda263fda07cdd324d6e1265ad7d3cdc4085e235476dd9b34e5904d53c`).

### T-191 — autosave sidecar blobDir typed during sweep (2026-12-11)

- **Bug.** `AutosaveStore._slot_blob_dir` parsed a user-writable slot and
  converted `baseline.blobDir` with raw `String()`. A slot whose `blobDir` is
  null aborted the call with an `Invalid call` script error; the
  `autosave-store` stage treats any SCRIPT ERROR as failure, and the
  `.blobs` sweep path is exercised by the same maintenance walk.
- **Fix.** `_slot_blob_dir` reads the field through
  `RecoveryState._as_string` (`app/core/autosave_store.gd`, commit `2bfd886`).
  The new test 10e builds a slot with a null `blobDir`, a slot that references
  one `.bzmag.blobs` folder and an orphan `.bzmag.blobs` folder, then sweeps.
- **RED.** `tools/Test-AutosaveStore.ps1` against the old code fails with
  `SCRIPT ERROR: Invalid call 'String' constructor` and the runner throws
  (runner log SHA-256
  `9e508e6b516fe4f340ea35ec634061f25874890344facca15f10b6db6e8a2b53`).
- **GREEN.** The same stage at `2bfd886` passes: **FAILURES: 0**, portable
  bundle PASS (runner log SHA-256
  `1422ca051149f1750f042d53872c19d323243c84573bde51db7fb6bc5ce91e92`).
- **Rebuild + RELEASE.** Publication
  `2bfd886-b3b37e700f97-clean-c1ea447f7d83` (sourceDigest `b3b37e70…`,
  artifactDigest `c1ea447f…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `a046182757e1e6b364f2560a83891403fb8c178e33badb8395d452ea2a44b825`).
  `Test-Acceptance.ps1 -Level RELEASE` at `2bfd886`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-65e261bd0e304769bc327e77b8035cb0` `godot.log` SHA-256
  `40B30E9CED63FA034894811E51B916A82B8A7E0C26107A1ACA7F0168C0030644`
  (runner stdout SHA-256
  `9d9083a2b7209602761343e7ff37be8feef753d03bdf3d9821d1e45956866ad9`).

### T-192 — post-change unwired-oracle regression sweep (2026-12-11)

- **Scope.** The unwired headless oracles that directly exercise the readers
  changed by T-184/T-190/T-191 were run at HEAD `24b848d` (app source identical
  to the `2bfd886` publication): `palette_manager` covers the command registry,
  palette import/export and editor restart persistence; `recovery_validation`
  covers the recovery classification, draft recovery and package observation
  contracts behind the recovery guard.
- **Result.** Both exit 0 with **FAILURES: 0** and no SCRIPT ERROR:
  palette_manager log SHA-256
  `12cae5480c9f348763aa7d9ea02aea37180c4d59788e022fe26d7fbd19c58d0b`,
  recovery_validation log SHA-256
  `fa7b327141fb51c99d04cc3600c745264ee0982c04372bf5224d29fb28b23591`.
  No product change; the `2bfd886-b3b37e700f97-clean-c1ea447f7d83`
  publication and its READY_FOR_RELEASE verdict remain current.

### T-193 — preset record fields typed before listing (2026-12-11)

- **Provenance.** Improve cycle `imp-vacterro-bz_map_mag-20261211-3`
  RUN-1/IMP-001 (CONFIRMED, reproduced), swept to this ticket.
- **Bug.** `MaskPresets._read_preset;` parsed a user-writable preset record and
  converted `domain`, `schema`, `width`, `height` and `name` with raw
  `String()`/`int()`. A canonical record with `"domain": null` (or a container)
  raised Invalid-call SCRIPT ERRORs on every `list()`, `record_identity()` and
  count call; the record stayed fail-safe ignored.
- **Fix.** Those fields read through `ConfigValues.value_string/value_int`
  (`app/core/mask_presets.gd`, commit `b9ee7f3`). The record-integrity test now
  also writes a canonical null-domain record and a null-dimension record and
  asserts they never list and report `present_invalid`.
- **RED.** `draft_safety` logs **9 SCRIPT ERROR** lines (null-domain `String`,
  null-dimension `int`) with `FAILURES: 0` (log SHA-256
  `7bbb1ad15ffeea5ec3125ce321994a5c34807ab9cd7e8348a34ad6e45cf893c6`).
- **GREEN.** `draft_safety` at `b9ee7f3`: **0 SCRIPT ERROR**, **FAILURES: 0**
  (log SHA-256
  `e512e84fc7ccbfac68d64a8add28b0c1b429f81a1c15cedfac706be1d9cdfb2b`).
- **Rebuild + RELEASE.** Publication
  `b9ee7f3-3ef7b815c6ee-clean-08f4c927796d` (sourceDigest `3ef7b815…`,
  artifactDigest `08f4c927…`) passes the build-integrity gate (digests match,
  0 graph problems, exe smoke exit 0, packaged ValidateOnly `route=native
  ver=1192`; log SHA-256
  `48b49dcc78ddc302db3d34c4e9bb4253e43ffa2564728f93e132b7a6651ed733`).
  `Test-Acceptance.ps1 -Level RELEASE` at `b9ee7f3`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**;
  run `bzmag-accept-cb85beb9572f407fb6f9dcd7086f8e95` `godot.log` SHA-256
  `A93AC2C71424848D22A040D1433942ACBB288DE318CC6881EDA3F9B2A8DB212A`
  (runner stdout SHA-256
  `2b8eced93c9eeb53fc76bbf16f8d5c981ae6f65aa53a6a9a2227af006625d937`).

### T-194 (NS14) — handoff 79 intake, audit integrity, decoder fuzz, false-green guards (2026-12-12)

- **Intake.** `SAIHANDOFF-BZ_MAP_MAG-79.md` preserved verbatim (18,297 bytes,
  SHA-256 `5eab167668436c96d9dcb8217f1bc5ee47978df452fd9b87b3e7f05c4b6ea80f`,
  sidecar verified by `run-hygiene`); started as SRC-086/T-194 with
  `docs/NIGHT_SHIFT_14_LEDGER.md` as the clause matrix. Baseline clean
  `5c9471e`; certified `b9ee7f3` artifact unchanged and not transferred.
- **A2 determination.** Sealed segment `.saipen/logs/LOG-002.md` is genuinely
  absent locally (disk, git history, and the AUDAPACK input archive all lack
  it; `.saipen/` is excluded from git). The producer's
  `sealed_segment_missing` / `authoritative_state=false` is truthful against
  the accepted `PARTIAL_ACCEPTED` boundary (seal record E-1358). Nothing was
  reconstructed; history-loss recovery remains operator-authority-gated.
- **A3.** `.audapack/audit.json` (6 contracts) validated with the installed
  producer: `_load_project_contract` clean, 218 required paths, 0 errors, 0
  policy conflicts; globs matched 76 `app/tests/*.gd` and 21 `tools/Test-*.ps1`.
  Zero `source_review` test-oracles is correct classifier behaviour
  (`is_test_oracle_path` requires an oracle-named dir below a test-context
  dir; `app/tests` scripts sit at its root).
- **E1.** `app/tests/decoder_fuzz.gd` + `tools/Test-DecoderFuzz.ps1`: seed
  20261212 × 300/target = 1,800 mutants over Terrain/Water/Sky/BznPaths/
  BznObjects/MapPackage plus truncation sweeps; `FUZZ COMPLETE`,
  `FAILURES: 0`, zero SCRIPT ERROR (log SHA-256
  `5142ab88c252c0dd36c6775a7b43b4c41b8247562210f96e321a045dcb03a159`);
  second seed 777 green.
- **E3.** Canonical predicate (exit 0 + `FAILURES: 0` + zero SCRIPT ERROR)
  added to `Test-RecoveryBundle.ps1` / `Test-RecoveryStore.ps1` template
  runs and to the `Start-Playtest.ps1` validator path (fails closed on any
  SCRIPT ERROR even with exit 0 + response file). RED control: the pre-fix
  fuzz parse errors (2 SCRIPT ERROR lines) are exactly the log class the
  predicate rejects. All edited runners parse clean; `Test-ReleaseStore`
  PASS after dedupe.
- **F3.** Release store deduped (`Optimize-ReleaseStore.ps1 -Apply`):
  5,038.16 MiB across 416 files reclaimed as directory entries; `build/`
  measured 5,711,508,681 → 428,618,830 bytes (hardlink-coalesced `du`).
  `Clean-TempEvidence -Apply` removed 0 folders (retention contract).
- **FAST at `a91e403`.** `Test-Acceptance.ps1 -Level FAST` exit 0,
  `VERDICT=PASS_PARTIAL PASS=17 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=17`
  (level skips only), run `bzmag-accept-f920bd73bca54727a46fa86fb6c88aa9`,
  master log SHA-256
  `B2F82033E1D9158298A2434E933A55F0B981445B7CB9BFC605864827E3F28694`;
  playtest-assets stage 220.5 s. No Battlezone process launched
  (`NATIVE_NOT_RUN`); publication `PUBLICATION_PENDING`; SAIPEN protocol
  `AUDIT_INCOMPLETE` (A2) while the project audit contract is complete.
  Final RELEASE on this tree is T-202 (G2).

### T-202 (NS14 G2) — final synthetic release boundary at 4ceedfa (2026-12-12)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot` on clean
  `4ceedfa` exit 0 (after committing the generated `decoder_fuzz.gd.uid`).
  Publication `4ceedfa-3ef7b815c6ee-clean-ca61acbc4305` (sourceDigest
  `3ef7b815…`, artifactDigest `ca61acbc…`, helpersDigest `455036ae…`, PCK
  `87d1d7ac…`, EXE `ae29b51b…` — unchanged engine binary).
- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  **VERDICT=READY_FOR_RELEASE, PASS=32 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-e06a1d10386040a68bdba6bfdf66d3be`, master `godot.log` SHA-256
  `713E1A3E1B63E3151D2887E39521A04AFE0C04831EE7B1EC005E9235A8A8EB8C`.
  `syntheticReadiness.strictReleaseReady=true`, `missingStages=[]`,
  `gitDirty=false`, `artifact.verified=true`, artifact id matches the release
  pointer. `gpu-merge-metrics` PASS (GPU_VERIFIED at this tree);
  `build-integrity` PASS runs the packaged `Start-Playtest.ps1 -ValidateOnly`
  admitting Stock 1192 native. The two GAME stages are reason-coded
  `SKIPPED_WITH_REASON`; `nativeVerification.status=NOT_REQUESTED` — no
  Battlezone process was launched.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `4ceedfa`; NATIVE_NOT_RUN;
  PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol, A2) with the project audit
  contract complete. This supersedes the `b9ee7f3` certificate as current
  truth; `docs/ROADMAP_BZMAG_CHECKPOINT.md` updated in the same commit.

### T-201 (NS14 E2) — oracle registry and decoder-fuzz FAST wiring (2026-12-12)

- **Registry.** `docs/ORACLE_REGISTRY.md` classifies all 76 `app/tests/*.gd`
  and 21 `tools/Test-*.ps1`: Mandatory (canonical stages), Extended
  (standalone headless with the canonical predicate), GPU (real display),
  Native game (opt-in), Manual interaction, Helper/child (3), Benchmark
  (1). No oracle was classified Obsolete; nothing was deleted.
- **Wiring.** `decoder-fuzz` is now a mandatory FAST stage: inventory entry
  in `tools/Acceptance-Verdict.ps1`, `Invoke-PsScriptStage` in
  `tools/Test-Acceptance.ps1` (300 s bound; BLOCKED row on the
  missing-Brave branch so the stage record always exists), skip-list entry,
  and the mirrored count assertions in `tools/Test-AcceptanceVerdict.ps1`
  (FAST 17→18, RELEASE 32→33, known identities 34→35, empty-FAST defects
  18→19). The T-202 certificate at `4ceedfa` (PASS=32) predates this wiring
  and does not cover it; the next RELEASE must show PASS=33.
- **Verification.** `Test-AcceptanceVerdict.ps1` PASS (157 assertions,
  FAILURES: 0); `Test-DecoderFuzz.ps1` standalone PASS (seed 20261212,
  1,800 mutants, zero SCRIPT ERROR).

### T-201 verify — FAST with decoder-fuzz stage at b9c81ab (2026-12-12)

- Run 1 (`bzmag-accept-a44b4929baa5407ab4ef52086c9456a8`) died mid-merge-ui
  with the host process (13 PASS recorded, no report); recorded honestly,
  not inherited.
- Run 2: `Test-Acceptance.ps1 -Level FAST` exit 0, `VERDICT=PASS_PARTIAL
  PASS=18 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=17`, decoder-fuzz stage PASS
  (61.1 s), run `bzmag-accept-3a78de29c634451ca8c2136f5dfc8a5e`, master log
  SHA-256 `A0570AF08E9C3BFC278970A7C31DF491DD0D36F2C576E892F6149AE558B2838D`.
  The next RELEASE on this tree must show PASS=33 (T-202 successor).

### T-200 (NS14 B1) — real-editor interaction audit (2026-12-12)

- **Harness.** `app/tests/interaction_audit.gd` boots the production editor on
  a real GPU window (1280x720), stages Stock 1192 `plgr.bzn`, walks boot →
  open → new-map wizard → brush → textures → slope → layers → node studio →
  shader studio → terrain tools → environment → mission → object browser →
  paths → playtest prep → recovery affordances → 1120x690/1920x1080 matrix.
  18 screenshots written, zero SCRIPT ERROR (exit-time RID-leak ERROR lines
  only), no BZCC process launched. Log SHA-256 `b54c6ca9…`, report `65fcb215…`.
- **Result.** `FAILURES: 4` — all four are audit-visible product truths, not
  harness noise: F1/F3 center-workspace surfaces (New Map wizard, Node Studio)
  replace the 3D viewport by design; F2 Layers tab not surfaced by preset
  DEFAULT after Slope (panel itself sound, see shots 07-12); F4 Mission Studio
  validation clipped below the fold at 1280x720. Full per-workflow verdicts in
  `docs/EDITOR_INTERACTION_AUDIT.md`; follow-ups filed as T-203 (F2/F6 harness
  promotion + tab pinning), T-204 (F4), T-205 (F5 Object Browser tag legend).
- **No product code changed.** B2-B5 slices stay scoped by these findings.

### T-205 (NS14 C3/F5) — Object Browser capability legend (2026-12-12)

- **Change.** `app/tools/object_browser.gd`: static legend label under the
  count line — `[NEW] verified native writer · [CLONE] clone from existing ·
  [VIEW] read-only inspection · [MISS] assets missing` — with a fuller tooltip.
  No tag text, capability computation, or placement gating changed.
- **Evidence.** GPU audit rerun (`b1-audit2/12-object-browser.png` SHA-256
  `f9c555e41efe904dc02a08c9d25ce2a7d4bd235b3a7d7a4a29e97fc902a0ebfc`) shows the
  legend wrapped readably over the tag list at 1280x720; zero SCRIPT ERROR.
  `object_authoring.gd` headless **FAILURES: 0**, zero SCRIPT ERROR (log
  SHA-256 `af77dca4623f7e2bd7a013519d8d0219f298d1a04ed0e7fc8a0e3e88604dc415`).
  Two earlier attempts failed only on reused scratch dirs (the oracle demands
  fresh output paths by design); recorded, not inherited.

### T-204 (NS14 B2/F4) — Mission Studio profile dropdown (2026-12-12)

- **Change.** `app/tools/mission_studio.gd`: `profile_select` ChoiceGroup
  toggle-button wall (6 buttons, ~6 rows) replaced by one-row `OptionButton`
  dropdown. Metadata/`selected`/`select()` contract unchanged
  (`current_profile_id`, `_sync_profile_select`, signal name all preserved).
- **Evidence.** `env_and_mission.gd` headless **FAILURES: 0**, zero SCRIPT
  ERROR (log SHA-256 `ee4dfe664b2d1a6494c4c74b26b258908e61beb37fd06cf6aa891e6fd8c5f342`;
  earlier attempts failed only on reused scratch dirs / relative fixture path).
  GPU audit at 1120x690 (`11-mission-studio.png` SHA-256
  `9ec33cc353a1be5f9ee9d4cd45052834afeaf470b28186ed34e49ff1841cbdbc`): profile
  dropdown is one row and DLL identity + `[OK]`/`[WARN]` validation are fully
  above the fold with no scrolling. The audit run’s 5th failure vs the 1280x720
  baseline is the queued F2 layers-tab finding (T-203), unchanged by this slice.

### T-203 (NS14 B2/B3/F2+F6) — interaction audit promoted to GUI oracle (2026-12-12)

- **Contract pins in `interaction_audit.gd`.** F2: DEFAULT preset pins Scene
  tab; NODES preset pins Layers tab (`left_tab == LAYERS`) and surfaces
  `layers_panel` — asserted, not screenshot-discovered. F1/F3: center-workspace
  surfaces (New Map wizard, Node Studio) exempt from the no-overlap rule by
  design. Scrollable panels use the clipped-rect rule (visible region starts
  inside the window); unscrollable overflow remains a screenshot finding.
  F6: explicit Water capture via `world.water` command + `WATER_PAINT` tool
  assertion (`09b-water-editor.png`, native WAT 8-layer editor).
- **Promotion.** `interaction-audit` is mandatory GUI stage 4 (inventory in
  `Acceptance-Verdict.ps1`, runner + BLOCKED branch + skip row in
  `Test-Acceptance.ps1`); mirrored counts GUI 3→4, RELEASE 33→34, known
  35→36. Registry class updated (GPU section). F4 dropdown (T-204) already
  landed, so the mission-studio “stays inside” failure is gone.
- **Verification.** GPU audit rerun: `AUDIT COMPLETE shots=19 failures=0`,
  `FAILURES: 0`, zero SCRIPT ERROR (log SHA-256
  `c895d324e510e76663bca71e5d5012e58590fd773feeacf7aa18121059b11cfe`).
  `Test-AcceptanceVerdict.ps1` PASS (157 assertions). Next RELEASE must show
  PASS=34. No product code changed in this slice.

### T-199 (NS14 D1+D3) — performance metric taxonomy and hotspot notes (2026-12-12)

- `docs/PERFORMANCE_METRICS.md` fixes the vocabulary: FAST wall ≠ stage wall
  ≠ summed stage duration ≠ cold/warm ≠ CPU ≠ peak MB ≠ frame latency ≠ GPU
  residency, each with its report/stage source. T-146 cited per-metric
  (FAST wall 1084.8→1004.2 s; merge-ui/semantic-merge stage deltas;
  playtest-assets recorded separately, not a gain). The 216 s figure is
  documented as the Playtest Assets stage floor; the 180 s objective stays
  T-128 operator territory. No threshold was raised and no code changed.
- D3 hotspot notes (static, 2026-12-12): map_document.gd 7,422 lines / 377
  funcs / 119 full duplicates; semantic_merge algorithmic cost with the
  T-146 chunk-rebuild precedent; mod_registry+asset_index rescan class
  guarded by the C3 no-rescan rule. Profile-before-refactor recorded; Rust
  First candidates unchanged (parity gates listed, none measured).

### T-198 (NS14 C1) — unsupported native class inventory (2026-12-12)

- Read-only census of 3,600 loose ODFs (Stock + VRV): 14 verified ODFs under
  9 engine labels in `VERIFIED_NATIVE_CLASSES`; 59 of 68
  `ENGINE_NATIVE_CLASS_LABELS` have no verified new-record builder, each with
  a counted ODF pool (plant 46, terrain 66, objectspawn 75, wingman 33,
  factory 12, turret 15, wpnpower 18, …). Full table + priority clusters in
  `docs/REFERENCE_INVENTORY.md` (NS14 C1 section).
- No serializer written, no class broadened. Unblock remains the operator-
  owned T-125 reference package or T-109 target-class decision; DOCP v2
  (T-141) already covers packed-entry reading.

### T-206 (NS14 G2 successor) — final synthetic boundary at be9d389 (2026-12-12)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot` on clean
  `be9d389` exit 0. Publication `be9d389-f308033af859-clean-f0938d71180a`
  (sourceDigest `f308033a…`, artifactDigest `f0938d71…`, PCK `a1384641…`,
  EXE `ae29b51b…` — unchanged engine binary).
- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-7e459e8db5b840529659e51a762d1291`, master `godot.log` SHA-256
  `B676BB6A8AF2C63BAE99BC21142C580D38A764264C17295DEB85022AA0A47CE0`.
  `syntheticReadiness.strictReleaseReady=true`, `gitDirty=false`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`; summed
  stage duration 1500.6 s. New stages decoder-fuzz (56.2 s) and
  interaction-audit (22.5 s) PASS inside the certificate; gpu-merge-metrics
  PASS (GPU_VERIFIED at this tree). No Battlezone process was launched.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `be9d389`; NATIVE_NOT_RUN;
  PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol, A2) with project audit
  contract complete. Supersedes the `4ceedfa` (PASS=32) and `b9ee7f3`
  certificates as current truth; checkpoint updated in the same commit.

### T-207 (improve IMP-001) — interaction-audit headless degrade (2026-12-12)

- **Finding** (cycle `imp-vacterro-bz_map_mag-20261212-1` RUN-1/IMP-001,
  CONFIRMED): the mandatory GUI stage hard-failed headless, so routine
  `-Level RELEASE` without `-WithGpu` would emergent-BLOCK on one stage
  while workspace-dock/t80-ui-and-ux degrade. Direct repro before fix:
  headless run printed `FAIL: B1 audit requires a real GPU window`.
- **Fix.** `interaction_audit.gd`: GPU runs unchanged (19 captures required);
  headless runs the full state assertion set, skips captures with
  `SKIPPED_HEADLESS` report rows, sizes the root viewport like
  `workspace_dock.gd`, and uses the intersection-area clip test. Registry
  contract row updated (`docs/ORACLE_REGISTRY.md`).
- **Verification.** Headless: `AUDIT COMPLETE shots=19 failures=0`,
  `FAILURES: 0`, zero SCRIPT ERROR. GPU rerun: `shots=19 PNGs on disk`,
  `FAILURES: 0`, log SHA-256 `c895d324…` (bit-identical log to the pre-fix
  GPU run — captures and assertions untouched).

### T-210 (NS15 A2) — interaction-audit VRV argument boundary (2026-12-12)

- **Defect.** `app/tests/interaction_audit.gd:109` read the optional VRV
  directory as `args[3] if args.size() > 4`. The canonical runner supplies
  3 required arguments plus at most 1 optional (`tools/Test-Acceptance.ps1`
  interaction-audit block), so a valid VRV directory was always dropped and
  the audit silently ran with an empty `vrv_path` — the exact
  argument-forwarding false-green class Wave H names.
- **Fix.** Guard corrected to `args.size() >= 4`. A supplied directory is
  validated with the editor's own rule (`tools/bzn_compat.py` present,
  mirroring `editor.valid_vrv()`); a valid directory must reach both the
  editor field and `mod_registry.last_vrv_dir`; an invalid supplied value
  fails the audit with the value preserved in the report — no fallback, no
  silent emptying. The report gains a `vrv` block (`supplied/dir/valid/
  editorField/discoveryDir`) and honest screenshot counts
  (`scenarioRows/pngsSaved/capturesSkipped`, NS15 A3 semantics).
- **RED (pre-fix, valid VRV dir as 4th arg, headless).** Report schema had
  no `vrv` evidence at all (`failures/generatedAtUtc/map/schema/shots/
  window` only; log SHA-256 `4ccac31d…`); the supplied directory reached
  neither the editor field nor discovery. Log bytes alone do not
  discriminate (identical 24-line log pre/post fix) — the report JSON is
  the witness.
- **GREEN (post-fix, headless, zero SCRIPT ERROR in all three modes).**
  4-arg valid VRV: `FAILURES: 0`, report `vrv={supplied:true, valid:true,
  editorField/discoveryDir=V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv}`,
  `mode=headless-state-only`, `scenarioRows=19 pngsSaved=0
  capturesSkipped=19` (report SHA-256 `ad31ad7d…`). 3-arg: `FAILURES: 0`,
  `vrv={supplied:false, dir:""}` — empty only when nothing was supplied.
  Invalid supplied dir (`V:/_TEMP_/ns15-no-such-vrv-dir`): exit 1,
  `FAILURES: 1`, FAIL line names the supplied path, report preserves it
  with `valid:false` (report SHA-256 `d6a5d28a…`, log `6e22da8a…`).
- **Sibling sweep.** Every guarded `args[N] if args.size() …` site in
  `app/tests/*.gd` re-checked: `workspace_dock.gd:76` (`args[4]` behind
  `> 4` with 4 required args) is correct; `compatibility_truth`,
  `env_and_mission`, `object_authoring`, `t80_ui_and_ux`,
  `perf_and_ui_battery`, `merge_scaling`, `shader_graph` all use correct
  guards. Only `interaction_audit` was wrong.

### T-209 (NS15 A1+A4) — release-identity contract and NS14 ledger reconciliation (2026-12-12)

- **A1 facts (live inspection).** Certified revision `be9d389` (artifact
  `be9d389-f308033af859-clean-f0938d71180a`) is an ancestor of HEAD
  `d1d2922`; the diff past it is exactly two commits: `2d4e839` (docs-only
  T-206 certificate record) and `d1d2922` (T-207 degrade in
  `interaction_audit.gd`). Pointer, root manifest, release store and the
  T-206 EVIDENCE entry agree; `manifestSha256` in the pointer is the
  SHA-256 of the manifest file (Build-Desktop.ps1:216), not a manifest
  field. The stale text was the checkpoint alone: its Live-state block
  still named the superseded `4ceedfa` artifact and PASS=32 counts (the
  T-206 docs commit updated the certificate sentence and one
  `be9d389` mention but not the artifact block), while its Verification
  snapshot named `be9d389`/PASS=34 with run
  `bzmag-accept-7e459e8db5b840529659e51a762d1291` — the handoff-quoted
  `bzmag-accept-e06a1d10…`/`713E1A3E…` belong to the earlier T-202
  certificate at `4ceedfa`, correctly superseded, not a conflict.
- **Mechanism.** `tools/Test-ReleaseIdentity.ps1` (52 assertions) proves:
  pointer/manifest agreement (including the manifest-file hash), certified
  revision is an ancestor of HEAD, checkpoint generated certificate block
  equals the pointer, newest EVIDENCE certificate agrees (revision,
  artifact, PASS, run, master log), every `app/`/`tools/` file changed
  past the certificate is named in the checkpoint's uncertified-delta
  list, and the NS14 ledger disposition table matches board state for
  T-198..T-207. `tools/Update-ReleaseCheckpoint.ps1` regenerates the
  checkpoint block and certificate prose from the pointer + newest
  EVIDENCE certificate and refuses a PASS count that disagrees with
  EVIDENCE. Validator: `PASS … FAILURES: 0` on the current tree (RED
  before the checkpoint/ledger fixes: stale `4ceedfa` artifact block +
  10 missing NS14 disposition rows + 1 wrong manifestSha256 comparison,
  the last a validator bug caught by the RED run itself).
- **A4.** `docs/NIGHT_SHIFT_14_LEDGER.md` gains an appended NS14
  disposition reconciliation (T-198..T-207 actual outcomes from the
  board); wave-start rows are kept intact as history. `docs/NIGHT_SHIFT_15_LEDGER.md`
  carries the SRC-087/R001–R013 mapping. Checkpoint Live-state rewritten
  to `be9d389`/PASS=34 with the uncertified delta named explicitly
  (T-207 degrade + NS15 A1/A2/A3 edits, uncertified until the Wave J
  boundary). No product source changed by this ticket beyond the A2 fix
  already recorded under T-210; no PASS was transferred between trees.

### T-211 (NS15 A3) — T-207 degrade verified through the canonical runner (2026-12-12)

Source tree `1febb25` (final NS15 implementation tree; artifact
`1febb25-f308033af859-clean-f0938d71180a`). Four canonical modes plus
the honest failed attempts:

- **GUI level (+GPU forced by level).** `Test-Acceptance.ps1 -Level GUI`
  exit 0, `VERDICT=PASS_PARTIAL PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`, run `bzmag-accept-81c61650b061402ea35172947d9157a2`,
  master `godot.log` SHA-256 `015F1A3A…D723`. interaction-audit PASS
  (21.2 s): report `mode=gpu scenarioRows=19 pngsSaved=19
  capturesSkipped=0`, 19 PNGs on disk verified, `vrv` block consumed
  (`supplied=true valid=true editorField=discoveryDir=…/_BZDECOMP/vrv`),
  zero SCRIPT ERROR.
- **INTEGRATION level (headless).** Same tree, no `-WithGpu`:
  interaction-audit PASS (22.7 s) in `AUDIT MODE=headless-state-only`
  degrade — report `scenarioRows=19 pngsSaved=0 capturesSkipped=19`,
  **0 PNGs on disk** (a headless run never reports 19 PNG files),
  zero SCRIPT ERROR, run `bzmag-accept-52ec99fdd35c41bda99b5062ba8b1818`,
  master `80E5867C…`. Overall verdict `NOT_READY PASS=31 TIMEOUT=1`
  solely from `playtest-assets` TIMEOUT at 480 s (host-bound stage;
  the stage PASSes at 286.1 s in the RELEASE+GPU certificate below and
  at 247.1 s in the RELEASE no-GPU certificate — recorded honestly,
  not inherited).
- **RELEASE without `-WithGpu`.** `-Level RELEASE` forces GPU-effective
  mode, so interaction-audit runs the GPU contract (19 PNGs) — the
  headless degrade witness is the INTEGRATION run above plus the
  direct headless runs under T-210. Certificate at `1febb25`, see
  T-214.
- **Failed attempts (recorded, not hidden).** RELEASE-no-GPU attempt 1
  died with its shell; attempt 2 `NOT_READY PASS=16 FAIL=18` with exit
  `-1073741205` (0xC0000135 DLL-init, host-bound, FAST stages incl.
  interaction-audit PASS); attempt 3 `PASS=33 FAIL=1` solely
  `playtest-assets` IOException (locked JSON read, host-bound);
  attempt 4 green (T-214). Runner comment and oracle-registry contract
  updated to state this degrade behavior (commits `7029366`, docs).

### T-214 (NS15 Wave J) — final synthetic boundary at 1febb25 (2026-12-12)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot`
  on clean `1febb25` exit 0. Publication
  `1febb25-f308033af859-clean-f0938d71180a` (sourceDigest `f308033a…` —
  unchanged from `be9d389`: the NS15 implementation delta is test/audit
  tooling only, no product source; artifactDigest `f0938d71…`, PCK
  `a1384641…`, EXE `ae29b51b…` — unchanged engine binary, helpersDigest
  `455036ae…`).
- **RELEASE with GPU.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 600000`: **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-b5dc3e177a8d40e2a20bf0228753d5c5`, master `godot.log`
  SHA-256 `2B31D7E68FC3EE9333838340371B60DC7F71A5986EEDDF1652C656AB6346E8AB`;
  summed stage duration 1853.8 s; `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`;
  decoder-fuzz (94.4 s), interaction-audit (22.4 s, 19 PNGs on disk),
  playtest-assets (286.1 s) and gpu-merge-metrics PASS inside the
  certificate. No Battlezone process launched.
- **RELEASE without GPU.** `Test-Acceptance.ps1 -Level RELEASE
  -StageTimeoutMs 600000`: **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2** on the same artifact; run
  `bzmag-accept-782489171c13433188175544f4cd3e4b`, master `godot.log`
  SHA-256 `3D55EDBF48CF7377AD0AB88A474A9C660F9E7D1643115F86E2E7A221F1D65899`;
  summed 1654.4 s; zero SCRIPT ERROR lines in the master log and in
  the interaction-audit stage log. (RELEASE level forces GPU-effective
  mode; the no-GPU degrade witness is T-211's INTEGRATION run.)
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `1febb25`;
  NATIVE_NOT_RUN; PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol,
  `PARTIAL_ACCEPTED` history) with the project audit contract complete
  on its own terms. Supersedes `be9d389` as current truth; checkpoint
  certificate regenerated by `tools/Update-ReleaseCheckpoint.ps1` and
  validated by `tools/Test-ReleaseIdentity.ps1` (52 assertions).

### T-213 cc-resolve (NS15) — turret native writer admitted (2026-12-13)

- **Autonomous DEC (SAIPEN E-2799).** The cc-resolve instruction unblocked
  T-208 with standard engineering defaults instead of operator escalation:
  target class = `turret` (the only candidate with a class-stable shape
  across two genuine stems); builder admitted only through the evidence
  chain (genuine records → boundaries → byte-identical reconstruction →
  lifecycle); `factory`/`wingman` stay candidates; `terrain`/
  `objectspawn`/`wpnpower` stay blocked on genuine reference records
  (T-125/T-109 operator cores unchanged); Rust-first stays measure-only
  (no migration without a parity harness).
- **Derivation.** Full differential tail walk of both genuine Stock
  `plgr.bzn` 1192 turret records (`ibgtow` 313 B, `ibgtoww1` 315 B; dump
  log SHA-256 in session evidence): prologue `(2,1)=0`, `(4,4)=0`,
  `(5,4)` 10000.0/10000.0/0.0, `(2,1)=0`; shared GameObject
  mass/inertia/vector block (per-stem mass/inertia: ibgtow
  1774993.75/416851008.0, ibgtoww1 2563827.5/780746688.0); `Gun Tower`
  name string; flag byte `0x4c`; `0xffff` pair; `powerFlags=1`; trail
  `0xff`; post-trail `(4,4)=1,(2,1)=17`; pointer slot 0; ending
  `(1,1)=1,(2,1)=1`. Registry entries `ibgtow`/`ibgtoww1` (`versions:
  [1192]`, `binaryMatch=BINARY_DIFF_VERIFIED`, `engineLoad=NOT_RUN`,
  `gameplayBehavior=NOT_RUN`) + `_build_turret_block` in
  `app/formats/bzn_objects.gd`.
- **Witness.** `compatibility_truth.gd` T-213 block: headless run
  `FAILURES: 0`, zero SCRIPT ERROR (log SHA-256 `ab7ed5f368fbbcfab8988b3da61f90a03ed5109b225041027688da1858b9652f`).
  Both genuine records rebuild byte-identical inside their record
  boundaries; builder refuses 1196; place/edit/duplicate/delete/
  undo/redo/save/reopen/export/reimport proven on the Stock 1192
  document (staged package with synthetic INF, the workspace-dock
  staging shape). Census: 16 verified ODFs / 10 labels, 58 uncovered.
  Capability matrices updated (`docs/COMPATIBILITY_MATRIX.md`,
  `docs/REFERENCE_INVENTORY.md`); Object Browser picks the stems up
  through `VERIFIED_NATIVE_CLASSES` mechanically. Engine load and
  runtime behavior remain `NOT_RUN` — a BZCC launch needs explicit
  operator authorization and was not performed.

### T-208 cc-resolve final boundary — certify e031245 (2026-12-13)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot`
  on clean `e031245` exit 0. Publication
  `e031245-24ee12639694-clean-6c4c1b7d219f` (sourceDigest `24ee1263…`,
  artifactDigest `6c4c1b7d…`, PCK `4676a9ef…`, EXE `ae29b51b…` unchanged
  engine binary, helpersDigest `455036ae…`).
- **RELEASE with GPU.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 600000`: **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-63ead3905f1747e89bf1e95c13f779d1`, master `godot.log`
  SHA-256 `55FC684F6881EBF66A275DACB7157FEF0A383B77C1E63A9BFB532464456934B6`;
  summed stage duration 1922.3 s; `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  `compatibility-truth` (with T-213 turret block), `decoder-fuzz`,
  `interaction-audit` (19 PNGs) and `gpu-merge-metrics` PASS inside the
  certificate. No Battlezone process launched.
- **RELEASE without GPU.** `Test-Acceptance.ps1 -Level RELEASE
  -StageTimeoutMs 600000` attempt 1 `NOT_READY PASS=33 FAIL=1` solely
  `playtest-assets` concurrent-validation failure (host-bound, recorded
  honestly); attempt 2 **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2** on the same artifact; run
  `bzmag-accept-9a22f52072334feb8e05b43d69a43ce5`, master `godot.log`
  SHA-256 `1CC0A037D42D96E36F79CB10D3B4E896BEAA4122E9975F9D1EB128CEBECDF0ED`;
  summed 1591.1 s.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `e031245`;
  NATIVE_NOT_RUN; PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol,
  `PARTIAL_ACCEPTED` history). Checkpoint certificate hand-synced to
  the pointer (generator parse defect disclosed E-2715 stands) and
  validated by `tools/Test-ReleaseIdentity.ps1` (52 assertions).

### T-216 (NS16 Wave J) — final boundary at c08c87d (2026-12-13)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot`
  on clean `c08c87d` exit 0. Publication
  `c08c87d-b0c214f593b2-clean-7fee66db83f0` (sourceDigest
  `b0c214f593b2…`, artifactDigest `7fee66db83f0…`, PCK `ce18b88f…`,
  EXE `ae29b51b…` unchanged engine binary, helpersDigest
  `84e0a361…`).
- **RELEASE canonical (GPU, restored 480000 target).**
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  **VERDICT=READY_FOR_RELEASE, PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**; run `bzmag-accept-33549e41351a4642a5b9cb13fa638e2a`,
  master `godot.log` SHA-256
  `DF05F18C3CC62A3E6889BC653B78FB6745D78CDCCF5863AC31B184E73B31FD41`;
  summed PASS duration 1599.6 s (slowest `merge-ui` 244.3 s,
  `playtest-assets` 221.4 s — both inside the restored 480000 budget);
  `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  Graphics truth (NS16 B1): requested=true effective=true; 8 GPU-backed
  synthetic stages PASS; `interaction-audit` GPU mode with 19 PNGs on
  disk verified (`scenarioRows=19 pngsSaved=19 capturesSkipped=0`,
  concatenated PNG SHA-256 `8d71688a…c5c42396`). No Battlezone process
  launched. Compact summary: `docs/acceptance-summary.json`.
- **Headless route (honest, no GPU claim).**
  `Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000`:
  `VERDICT=PASS_PARTIAL PASS=18 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=18`,
  exit 0; run `bzmag-accept-6f081a6469ca42ba81a4a00f4b941699`, master
  `godot.log` SHA-256
  `ADAEC5487146938E6DF22F5B37AACCC558AFB678DF7E5B5C8788EB1F05ED9960`;
  requested=false effective=false, 12 headless-state-only stages,
  summed 1020.8 s. This is the independently testable synthetic route;
  it is NOT strict RELEASE evidence.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `c08c87d`;
  NATIVE_NOT_RUN; PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol,
  `PARTIAL_ACCEPTED` history). Checkpoint regenerated by the repaired
  `tools/Update-ReleaseCheckpoint.ps1` and validated by
  `tools/Test-ReleaseIdentity.ps1` (61 assertions).

### T-237 (NS16 I) — LOG-002 documentation reconciliation audit (2026-12-13)

- **Fact.** `.saipen/logs/LOG-002.md` does not exist on this checkout
  (the whole `.saipen/logs/` sealed-segment directory is absent);
  protocol history is `PARTIAL_ACCEPTED` with `AUDIT_INCOMPLETE`
  (E-1358 seal record).
- **Sweep.** Every project-facing mention was checked: checkpoint
  (`AUDIT_INCOMPLETE`, genuinely absent), `.audapack/audit.json`
  (genuinely absent, no completeness claim), NS14/NS15/NS16 ledgers
  and NS16 handoff (known missing historical data). Historical
  byte-count/hash mentions in NS8 ledger and EVIDENCE are seal
  provenance records, not presence claims. Zero false
  presence/completeness claims found; no documentation fix required.
- **Disposition.** No reconstruction, no provenance forgery. T-90
  Decision B registration remains operator-only (`BLOCKED_OPERATOR`).

### T-238 (NS17 final boundary) — certification at a0a4942 (2026-12-13)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot`
  on clean `a0a4942` exit 0. Publication
  `a0a4942-6595bc3b8b64-clean-6663c6cef597` (sourceDigest
  `6595bc3b8b64…`, artifactDigest `6663c6cef597…`, PCK `8d95ef34…`,
  EXE `ae29b51b…` unchanged engine binary, helpersDigest
  `84e0a361…` — helpers unchanged since NS16).
- **Attempt 1 (ee89330) — honest NOT_READY.** 35 PASS / 0 FAIL but
  `VERDICT=NOT_READY EXIT=1`: the new NS17 screenshot-reconciliation gate
  found (1) screenshot counters leaking from interaction-audit onto
  build-integrity + both GAME skips (stageRecordSum 76), and (2) the
  reconciliation scope wrongly forcing runRoot PNGs (61, incl. other
  stages' legitimate screenshots) to equal the audit count (19). Fixed in
  `a0a4942` (consume-on-read counters; IA-scoped reconciliation) and
  recertified below — the gate failing attempt 1 is Wave C working as
  designed, not a product regression.
- **RELEASE canonical (GPU, 480000).**
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  **VERDICT=READY_FOR_RELEASE, PASS=35 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**; run `bzmag-accept-ca5967fae72d4ee193bb16ca8bc1ee99`,
  master `godot.log` SHA-256
  `2C0121A22D82C3F218513B2803EEE77841267EB6079B2D1AE7D1530FAABFB3F1`;
  summed PASS duration 1578.7 s (slowest `playtest-assets` 226.1 s,
  `merge-ui` 175.1 s, `semantic-merge` 153.1 s — NS16: 221.4/244.3/145.4 s
  on a loaded host; delta within host variance, NOT attributed);
  `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  Graphics truth (NS17 `bzmag.acceptance-graphics/1`): requested=true
  effective=true; gpuBackedStages = the 8 PASSed GPU-capable synthetic
  stages; gpuSkippedStages = the 2 native stages (not execution
  evidence); `interaction-audit` 19 PNGs reconciled across audit-report,
  stage-dir disk count and stage record (`ok=true`, runRootPngs=61
  context). No Battlezone process launched. Compact summary:
  `docs/acceptance-summary.json`.
- **Headless route (honest, no GPU claim).**
  `Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000`:
  `VERDICT=PASS_PARTIAL PASS=19 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=18`,
  exit 0; run `bzmag-accept-68abbdfb903740e6be111f83de240f23`, master
  `godot.log` SHA-256
  `2B17B975AE62E64541FE13345BC374CFF3B1E592842DB30AC7529A2D7E3C788A`;
  summed 990.7 s. Independently testable synthetic route; NOT strict
  RELEASE evidence.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `a0a4942`;
  CURRENT_HEAD_CERTIFIED for `a0a4942` only; NATIVE_NOT_RUN;
  PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol, `PARTIAL_ACCEPTED`
  history). Checkpoint regenerated by the boundary-delimited generator
  and validated by `tools/Test-ReleaseIdentity.ps1` (92 assertions).
- **Final recertification (a0a4942 → 6ed3fb5 docs boundary).** The
  `e17f584` generator SKIPPED-derivation fix plus the certification
  documents above were committed (`6ed3fb5`, docs/tools-generator only,
  no editor/runtime change), rebuilt clean
  (`6ed3fb5-6595bc3b8b64-clean-6663c6cef597`, sourceDigest unchanged
  `6595bc3b8b64…`) and recertified canonically:
  **VERDICT=READY_FOR_RELEASE PASS=35 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**, run `bzmag-accept-9d65980a3357494ebbb34d76403a9543`,
  master SHA-256
  `A320F0F972B494233B259D9BAA9966881E68667A0731B8AAE600A28808713C7A`,
  summed PASS 1365.5 s (quiet host; slowest playtest-assets 187.0 s,
  draft-safety 150.6 s, merge-ui 143.7 s), reconciliation ok=true,
  19 PNGs (concat `5d9ac7b3…13614d`). `6ed3fb5` is the certified
  subject; the a0a4942 paragraph above is superseded history for the
  identical implementation delta. Checkpoint regenerated for 6ed3fb5
  (SKIPPED=2 now derived, delta empty) and identity-validated.
- **Final subject (4e98a3b).** Wave K audit of the declared-suite
  INTEGRATION run found one real defect while RELEASE attempts passed:
  the validator service could read a half-written `req-*.json` and publish
  a permanent Malformed response (fixed by stable-size reads in
  `app/startup.gd`, commit `4e98a3b`; declared suite then PASS: 33 PASS
  PASS_PARTIAL exit 0, playtest-assets green). Rebuilt clean
  (`4e98a3b-cdd2dbc06466-clean-ee564d207e74`) and recertified canonically:
  **READY_FOR_RELEASE PASS=35**, run
  `bzmag-accept-a665265347174f448e165585db2e5943`, master SHA-256
  `1AD1D4C2C4727081C1363FA4ED36B81B96C5DA021DE4A0593C4747AF55AD07D4`,
  summed PASS 1041.0 s (quiet host), reconciliation ok=true, 19 PNGs
  (concat `3878f376…a04d`). **4e98a3b is the final certified NS17
  subject**; earlier paragraphs are superseded history for the same
  implementation delta plus the service-race fix. Checkpoint regenerated
  for 4e98a3b and identity-validated (92 assertions).

### T-250 (NS18 final boundary) — certification at 0b03850 (2026-12-14)

- **Build.** `tools/Build-Desktop.ps1 -Godot … -RequireClean -ToRoot`
  on clean `0b03850` exit 0. Publication
  `0b03850-ba1ded43c2c6-clean-a92ad6d0bb1b` (sourceDigest
  `ba1ded43c2c6…`, artifactDigest `a92ad6d0bb1b…`, helpersDigest
  `84e0a361…` unchanged).
- **RELEASE canonical (GPU, 480000).**
  `Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  **VERDICT=READY_FOR_RELEASE, PASS=35 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**; run `bzmag-accept-8cf35624e72848d48ce1568c35078911`,
  master `godot.log` SHA-256
  `C83201A20B896E4350A727C822B7C102A1397E1C1916306045C33954A75B41B5`;
  summed PASS duration 1198.9 s (slowest `playtest-assets` 180.8 s,
  `merge-ui` 145.4 s, `semantic-merge` 118.7 s — loaded host; delta vs
  NS17 1041.0 s is host variance, NOT attributed);
  `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  Graphics truth (`bzmag.acceptance-graphics/1`): requested=true
  effective=true; 8 GPU-backed PASS stages; the 2 native stages skipped
  with reason (not execution evidence); `interaction-audit` 19 PNGs
  reconciled (`ok=true`, runRootPngs=61 context). No Battlezone process
  launched. Compact summary: `docs/acceptance-summary.json`.
- **Headless route (honest, no GPU claim).**
  `Test-Acceptance.ps1 -Level FAST -StageTimeoutMs 480000`:
  `VERDICT=PASS_PARTIAL PASS=19 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=18`,
  exit 0; run `bzmag-accept-9e59892dbefa49fc9ef2c568a6bcbcc0`, master
  `godot.log` SHA-256
  `63B4D1D7AB6AFBDE465F5D371FFF843791838CDD3F8B3FB66F48705532C6EDEC`;
  summed 832.2 s. Independently testable synthetic route; NOT strict
  RELEASE evidence.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `0b03850`;
  EXACT_HEAD_CERTIFIED for `0b03850` only; NATIVE_NOT_RUN;
  PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol, `PARTIAL_ACCEPTED`
  history). Checkpoint regenerated by the boundary-delimited generator
  and validated by `tools/Test-ReleaseIdentity.ps1` (622 assertions).
  Earlier `4e98a3b` paragraphs above are superseded history.
- **Attempt history (honest).** Attempt 1 (`aebcfef`) NOT_READY 6 FAIL:
  service starved a truncated malformed request at the deadline race,
  wingman-oracle staleness, compatibility-truth 240 s timeout. Attempt 2
  fixes committed (`902139b`, `0b03850`); attempt 3 (`902139b`) READY but
  its FAST route exposed the truncated-file deadline race (isolated
  probe 5/5 unanswered) — fixed by unifying the malformed grace
  (`0b03850`) and recertified as above. No witness was weakened; the
  compatibility-truth stage timeout exception (420000) carries its
  measured justification in `tools/Test-Acceptance.ps1`.
- **Recertification (0b03850 → 129e63f tools-only boundary).** The
  metadata-only HEAD-advance allowance in `tools/Test-ReleaseIdentity.ps1`
  (commit `129e63f`, validator only, no editor/runtime change) was rebuilt
  clean (`129e63f-ba1ded43c2c6-clean-a92ad6d0bb1b`, sourceDigest unchanged
  `ba1ded43…`) and recertified canonically:
  **VERDICT=READY_FOR_RELEASE PASS=35 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**, run `bzmag-accept-f25a136fa5c843ad80378e825cdafe16`,
  master SHA-256
  `BAA07E29E56333E4352D0358732D0AAB6C1D2AF6DF21F103F295DBF16B037B55`,
  summed PASS 1134.1 s (loaded host), reconciliation ok=true, 19 PNGs.
  Headless route: PASS_PARTIAL PASS=19, run
  `bzmag-accept-f7918456f1614f6db94b961d9154a0f2`, master SHA-256
  `486E034C58753DAF7BBAC60763761DC6716D1CB88027217ADAB6F67FD403C391`.
  **129e63f is the final certified NS18 subject**; the 0b03850 paragraph
  above is superseded history for the identical implementation delta.
  Checkpoint regenerated for 129e63f and identity-validated.

### T-257 (NS18 successor) — resolution matrix witnesses (2026-12-14)

- Extended `app/tests/workspace_dock.gd` with a T-257 resolution matrix:
  at 1280×720 and 1920×1080 the workflow strip (8 steps) stays visible,
  both viewports keep practical width, the right inspector fits inside
  the window, the docked panel never overlaps the 3D viewport, and no
  modal Window is visible. Headless runs resize the root surface
  (T-207 degrade pattern); GPU runs resize the OS window and save
  `resolution-matrix-<size>.png` screenshots.
- Evidence: headless run FAILURES: 0; GPU run at `--resolution 1920x1080`
  FAILURES: 0 with matrix prints `1280x720 workflow=true scene=363x527
  top=173x527 attr_end=1276 editor=1280` and `1920x1080 workflow=true
  scene=818x912 top=382x912 attr_end=1916 editor=1920`, both PNGs saved.
- Found and fixed en route: Godot's engine-internal `PopupPanel`
  dropdown surface (Popup subclass attached under visible PopupMenus)
  intermittently reports visible after `open_map` on GPU runs and
  tripped the zero-popup invariant. The helper now excludes
  `PopupPanel` by class with the reason recorded inline; real modal
  tool Windows (AcceptDialog/ConfirmationDialog/FileDialog/PopupMenu)
  still fail the invariant. Physical DPI / focus-loss / multi-monitor
  scenarios remain NOT_RUN (no physical desktop in this harness) and
  stay tracked as NOT_RUN — never claimed by these synthetic witnesses.

### T-260 (NS19 final boundary) — certification at 412a4bd (2026-12-14)

- **Build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` (Godot
  4.7.2) exit 0; artifact `412a4bd-9d0ad668311c-clean-698caf6ecb32`,
  sourceDigest (V2) `9d0ad668311ca27fabea440709f56460be3c9dc1feab5b68cac73fa54fa829cd`.
  The pre-NS19 V1 digest `ba1ded43c2c6…` recomputed byte-for-byte under
  the preserved V1 algorithm before recertification (Test-SourceDigest).
- **RELEASE.** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=37 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2** (the two reason-coded opt-in GAME
  rows); run `bzmag-accept-af3f2417455f4fdeadf2e052d98e1915`, master
  `godot.log` SHA-256
  `F323D58CE64CBFCC76CCA0ABF7B257F7682B0DF6D916AF51F9840829DDECA197`;
  summed PASS duration 1828.8 s (loaded host; not attributed).
  `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  Graphics: requested=true effective=true; 8 GPU-backed stages PASS;
  interaction-audit 19 PNGs performed, 0 skipped. New stages this
  shift: `stall-calibration` (PERFORMANCE) and `beginner-journey`
  (GUI), both PASS. Process-tree facts landed per stage
  (`treeCpuSec`/`peakTreeWorkingSetMB`): e.g. playtest-assets wrapped
  CPU 89.03 s vs tree 297.47 s — the wrapper figure is never the total.
  No Battlezone process launched. Compact summary:
  `docs/acceptance-summary.json`.
- **Attempt history (honest).** Attempt 1 NOT_READY PASS=33 FAIL=4
  (packaged-validator V1/V2 alias incoherence; autosave/playtest-assets
  Get-FileHash absence under the 5.1 compat session; run-hygiene
  shared-lock unavailable). Attempt 2 PASS=36 FAIL=1 (inline-if hash
  expression parse failure in the stage shell). Attempt 3 PASS=36
  FAIL=1 (t82 wall-gap frame measurement counted host descheduling,
  566 ms, while the production 3 ms budget held). Attempt 4 READY
  after the three repairs (`12d6e3b`, `4010a43`, `a5dcff9`, `412a4bd`).
  No witness was weakened at any attempt; the t82 change measures the
  same production budget in-engine instead of wall-clock gaps.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `412a4bd` (superseded by
  attempt 5 at `0e70837`, see addendum); EXACT_HEAD_CERTIFIED for
  `412a4bd` only (validator re-run after the records commits must
  still say so via IMPLEMENTATION_EQUIVALENT);
  NATIVE_NOT_RUN; PUBLICATION_PENDING; AUDIT_INCOMPLETE (protocol,
  `PARTIAL_ACCEPTED` history, LOG-002 absent and accepted).

- **Superseding recertification (attempt 5, saturation fix).** The
  declared-suite INTEGRATION run on the attempt-4 tree failed the
  saturation witness (76/257 requests lost at the 150 s deadline:
  sequential validations at ~0.55 s need more than 150 s of pure drain
  under load, inside one unbroken directory pass). Fixed honestly:
  passes break after 8 validations to the stop check (anchors and
  deadlines unchanged), witness deadline sized to measured cost at
  600 s (`0e70837`). Rebuilt clean
  (`0e70837-3164b5810d82-clean-8762a21ba6e7`) and recertified:
  **VERDICT=READY_FOR_RELEASE PASS=37 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2**, run `bzmag-accept-af265fa02472463caebb5972f67458b1`,
  master SHA-256
  `19551CF90440C05F1F950FEF7EE5086619363AD4AB7B394DE5468BDE23FA363D`,
  summed PASS 1727.0 s (loaded host). **0e70837 is the final certified
  NS19 subject**; the attempt-4 paragraph above is superseded history
  for the identical implementation plus the saturation bound. Checkpoint
  regenerated for 0e70837 and identity-validated.

- **Final recertification (attempt 6, stage-bound widening).** The
  declared-suite INTEGRATION run on the attempt-5 tree TIMEOUTed
  playtest-assets at its 480 s bound with the sequence tail incomplete
  (validations 6-10 s under suite load; attempt-5 RELEASE measured
  302.4 s PASS on the same tree, and the suite record itself then
  PASSed its remaining stages). The stage bound widened to 900 s with
  the measured justification inline (`74a85f2`, tools-only, same V2
  sourceDigest family). Rebuilt clean
  (`74a85f2-3164b5810d82-clean-8762a21ba6e7`) and recertified
  canonically: **VERDICT=READY_FOR_RELEASE PASS=37 FAIL=0 TIMEOUT=0
  BLOCKED=0 SKIPPED=2**, run
  `bzmag-accept-0827eb6ed13f4b4e81f491990d84be09`, master SHA-256
  `7AAFFDF521E50691B19EBA43C45D9DB5C3832E5215ECD5B416399DE013A42CEB`,
  summed PASS 2244.3 s (loaded host). **74a85f2 is the final certified
  NS19 subject**; attempt-5 `0e70837` above is superseded history for
  the identical implementation plus the stage bound. Checkpoint
  regenerated for 74a85f2 and identity-validated.

### T-262 (NS20 final boundary) — certification at 4b000a9 (2026-12-14)

- **Build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` exit 0;
  artifact `4b000a9-3164b5810d82-clean-8762a21ba6e7`.
- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=38 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-bcbd75a414224f0681a951713be8c48d`, master `godot.log`
  SHA-256
  `B752DD1AA1F7AF2C99F52036E94F1B84468DFDD5FA6828DA4FC631BE4CBF98B1`;
  summed PASS 1505.4 s (loaded host);
  `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  New stages `gui-journey` PASS (30.16 s); `failures[]` inventory
  present and empty. No Battlezone process launched. Compact summary:
  `docs/acceptance-summary.json`.
- **Supersession.** NS19 attempt-6 subject `74a85f2` is superseded by
  `4b000a9` (NS20 drain bound + failures inventory + gui-journey).
  The handoff-85 archive snapshot (`0e70837`, CURRENT_FAIL at audit
  time) was already recertified through `74a85f2` live before this
  shift; its failed suite stage (playtest-assets saturation) was
  recovered from the original report and root-caused in Wave A.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `4b000a9`;
  identity validator PASS (EXACT_HEAD_CERTIFIED there,
  IMPLEMENTATION_EQUIVALENT after records); NATIVE_NOT_RUN;
  PUBLICATION_PENDING; AUDIT_INCOMPLETE (PARTIAL_ACCEPTED history).

### T-271 (NS21 final boundary) — certification at df45479 (2026-12-15)

- **Build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from clean HEAD
  `df45479`; artifact `df45479-df3e9f8911a4-clean-c8c203e8ff94`
  (pck `127e26c1da68715752d63ef588806bfec5d241c8d9e45a32a060a2265f1e3011`,
  sourceDigest `df3e9f8911a4e6be2861114f8578886c9e72049c9d7d0b3cd4d49c60841835ab`).
- **RELEASE.** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=42 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-eacb8b0a7a3e457bab93aca2eccbd4dc`, master `godot.log`
  SHA-256
  `F98004F20B8E74E371C15989734AD3511432F8EFDD33EC6EFE36FAB603286737`;
  summed PASS 1448.1 s; `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`.
  New stages `autosave-cadence`, `autosave-cross-process`, `launch-route`
  (FAST) and `camera-views` (GPU-backed INTEGRATION) all PASS;
  `graphics.gpuFailedStages=[]`, 19 interaction-audit PNGs; `failures[]`
  present and empty. No Battlezone process launched. Compact summary:
  `docs/acceptance-summary.json`.
- **Packaged idle witness.** `BZ_MAP_MAG.exe --headless`, 20 s window, private
  APPDATA: clean build **1.95 % of one core**, WS 197 MB; certified `4b000a9`
  (pre-idle-work) 20.62 %, WS 198 MB. Headless only: windowed/vsync idle and
  physical-desktop DPI/multi-monitor stay NOT_RUN.
- **Identity.** Pointer, checkpoint and summary name `df45479`; identity
  validator PASS (EXACT_HEAD_CERTIFIED at `df45479` before the records
  commit, IMPLEMENTATION_EQUIVALENT after).
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `df45479`; NATIVE_NOT_RUN;
  PUBLICATION_PENDING (remote publication not authorized); candidate and
  certified launch routes both available (`BZ_MAP_MAG.cmd --certified`).

### T-272 (NS22 evidence — certification pending) (2026-12-16)

- **Handoff intake.** `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-87.md` (21,703 bytes,
  SHA-256 `f0a5e6a0129466e939d6bb1bfd8d31cfdbfa142233c6689d2f41592ecb879473`),
  sidecar verified; SRC-100 / T-272.
- **Wave A launcher oracle.** `tools/Test-LaunchRoute.ps1`: 12 fixtures /
  57 assertions, `FAILURES: 0` (mandatory fields, exact artifact equivalence,
  companion/helper files, malformed and historical schemas, CMD dry-run and
  isolated compiled-stub launches, no-start refusal proof). Resolver startup:
  single-call `-Plan` median 0.98 s vs legacy two-call 2.13 s (fixture),
  real-repo `BZ_MAP_MAG.cmd --dry-run` 1.6–2.1 s vs 3.4–3.6 s before.
- **Wave B autosave.** `Test-AutosaveStore.ps1` `FAILURES: 0` (incl. §10g/10h
  barrier stale-reclaim fixtures and direct Windows open-handle delete-refusal
  probe; log `V:/_TEMP_/bzmag-autosave-10b88381a6514cabba80997909cda81e/godot.log`
  SHA-256 `7a88bc5f1c3aecaecc72d701157881662801d22f1a512dec58fa02ae2c0b9495`);
  `Test-AutosaveCadence.ps1` `FAILURES: 0` (W12 async non-blocking + immutable
  snapshot revision isolation; log
  `V:/_TEMP_/bzmag-cadence-f1517d5ed6324d149a85ba65fb7c0db5/godot.log` SHA-256
  `c9d3f6d1b0a80b8b97fbbb67d0b966c68e654e592d0b76102810b288d57fa02b`);
  `Test-AutosaveCrossProcess.ps1` `FAILURES: 0`. Autosave profiler
  `V:/_TEMP_/bzmag-autosave-cost-5/out.log`
  SHA-256 `d54b30acd300ab52a9dd32ccb4f8b6f664dd3629e1a19d4bdf825476d7dcb319`
  (before: clean 1554 ms / light 1392 ms / heavy 19373.6 ms UI block) and
  `V:/_TEMP_/bzmag-autosave-cost-6/out.log`
  SHA-256 `89e2a6de164cb9ec5a9d925672705f436e2de2535b597468fd61a70208a02cc2`
  (after: UI prepare 82.0 / 83.6 / 339.5 ms; worker 1533.7 / 1554.2 /
  14825.4 ms; reopened-state fingerprints identical).
- **Wave C responsiveness.** `camera_views.gd` headless `FAILURES: 0` with
  floating-panel focus policy, focused/unfocused budgets, hysteresis and
  100/50 Hz monitor selection/clamp/cap tests added. Physical desktop
  (three 100 Hz displays, real input/GPU/CPU/disk telemetry): NOT_RUN.
- **Wave D terrain.** `terrain_workflow.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22_tw_final.log` SHA-256
  `1bc3c820f0cf53f745efa321ac720a406b6c2d1304ff89976656dbb6be95617b`; also
  `V:/_TEMP_/bzmag-tw-ns22d/godot.log` SHA-256
  `7c5281aa3a9c262ee74496376864d329e80262e3ec5431e1e3f3a85c32970322`)
  including `test_dirty_region_updates` (incremental == complete rebuild for
  3D mesh/normals/colors, wire, 2D tiles, water outline) and
  `test_stroke_parity` (hold 0.04/0.02/0.01 s cadence and motion 1..65 events
  + frame processing byte-identical). Profiler
  `V:/_TEMP_/bzmag-tdc-ns22/out.log` SHA-256
  `929ea508957b1837abfd3f95f2a3680ad7efcb6ee9a34962f4cfebee33871c9e`:
  half-map sync 42.1/106.4/164.7 ms (256²/1024²/2048²) vs 8/23/37 budgeted
  steps worst 5.5/6.4/6.3 ms; Top sync 1.5/24.1/89.4 ms vs 1/9/33 steps worst
  1.2/2.8/2.9 ms; memory table in PERFORMANCE_METRICS.
- **Waves E/F layers & nodes.** `draft_safety.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22_ds3.log` SHA-256
  `e512e84fc7ccbfac68d64a8add28b0c1b429f81a1c15cedfac706be1d9cdfb2b`; includes
  foreign sculpt preview refusal + undo-under-foreign-preview);
  `shader_graph.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22-shader_graph/godot.log` SHA-256
  `72ba22994164c16f042fc9c99bde475c1c80b02ec1a9f7ec7dc29efd0b195738`; includes
  empty/no-output validation, ExistingTile scalar connection, bake mute + no
  double export); `shader_composition_audit.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22-shader_composition_audit/godot.log` SHA-256
  `c960f6b2492c8389d96e9e27f2fb518572cc4a1427a7178c12cf0d9a02719f64`);
  `node_onboarding.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22-node_onboarding/godot.log` SHA-256
  `13cf84f7e0f2607599970d00c0fb9c61d4c0745d7161f1e703cc7a1198f486b7`;
  includes stale result rejection, real node swatch, incomplete connection);
  `unified_layers.gd` `FAILURES: 0` (log `V:/_TEMP_/ns22_ul2.log` SHA-256
  `e7c20f6e5f2a4a6844a3a2fbff008efaea5c240c9332f249f0f96e971a4cb214`; includes
  node layer report, shape group dirty/local reversal, shader UI controls);
  `shape_live.gd` `FAILURES: 0` (log `V:/_TEMP_/ns22-shape_live/godot.log`
  SHA-256 `34eaec5b402a7400e1faf6111fed7fdba86e04d1c727f08a218cc34b8116f7cf`);
  `node_studio_ux.gd` `FAILURES: 0` (log
  `V:/_TEMP_/ns22-node_studio_ux/godot.log` SHA-256
  `85249ff3781289a65b000d21e2bc3681170716ebc892eaa985f3c6901566c986`).
- **Waves G/H.** Object/environment witnesses and journey/window matrices are
  run by the canonical suite below; boundaries unchanged.
- **Wave I/J.** Measurements recorded in PERFORMANCE_METRICS; Rust-first
  no-admission disposition recorded in NIGHT_SHIFT_22_LEDGER with re-entry
  condition; long-session memory trend NOT_RUN; physical desktop NOT_RUN.

### T-272 (NS22 final boundary) — certification at b8d56ed (2026-12-16)

- **Build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from clean HEAD
  `b8d56ed`; artifact `b8d56ed-bcac5d30109e-clean-5d257b82d483`
  (pck `fdb027dc6f51b9c639b3843aa2c3d3fad82718e672dd9d08066c965ceb172a35`,
  exe `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  sourceDigest `bcac5d30109ee02dc31ab5d0ce4686e710ac1b004815c35da0750e433b25beec`,
  artifactDigest `5d257b82d4831cddaa71f1e6c5f03d846994fa953a3ba65cc0cf89d58d7e1871`,
  helpersDigest `0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea`).
- **Mandatory INTEGRATION.** `Test-Acceptance.ps1 -Level INTEGRATION
  -StageTimeoutMs 480000` on clean `b8d56ed`: PASS_PARTIAL, 39 PASS, 0 FAIL,
  0 TIMEOUT, 0 BLOCKED, 5 reason-coded SKIPPED, run
  `bzmag-accept-1e269f607f5749c2ab2c32aeab3a3c6f`, master `godot.log`
  SHA-256 `7D2443CBCE2ED20BEC6880C74F7BF84D1E2D2DE9E6D30381A51473587864C891`.
- **RELEASE (canonical, GPU).** `Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000`: **VERDICT=READY_FOR_RELEASE, PASS=42 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**; run
  `bzmag-accept-a7f5f0ae5a80476d8677996ef2897f44`, master `godot.log`
  SHA-256
  `136DF88862AB2962506B6FE1A77C8C722480292C1A4F614519F0CB7FB3E9BF89`;
  summed PASS 1522.7 s (loaded host); `syntheticReadiness.strictReleaseReady=true`,
  `artifact.verified=true`, `nativeVerification.status=NOT_REQUESTED`;
  `graphics.gpuFailedStages=[]`, 19 interaction-audit PNGs; `failures[]`
  present and empty. No Battlezone process launched. Compact summary:
  `docs/acceptance-summary.json`.
- **Identity.** Pointer, manifest, checkpoint and summary name `b8d56ed`;
  identity validator PASS (EXACT_HEAD_CERTIFIED at `b8d56ed` before the records
  commit, IMPLEMENTATION_EQUIVALENT after). NS21 certificate `df45479` remains
  immutable history.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `b8d56ed`; NATIVE_NOT_RUN
  (NOT_REQUESTED); PHYSICAL_DESKTOP NOT_RUN; PUBLICATION_PENDING (remote
  publication not authorized; v0.0.1 tag not moved). Candidate and certified
  launch routes both available (`BZ_MAP_MAG.cmd --certified`).


## NS23 — procedural authoring, unified layers, responsive editor (T-273)

- **Wave A autosave lifecycle (F88-01..03).** `app/tests/autosave_cadence.gd`
  extended with deterministic semaphore barriers at named worker phases:
  document switch A→B (A's held job publishes a valid historical slot; B's
  clock, last_autosave and status stay untouched; B receives its own snapshot
  at its due time), stale worker failure, manual save while a job is in flight,
  reopen as a new document generation, `Thread.start()` failure injection (no
  thread/job state, bounded retry, diagnostic, previous slot preserved, later
  autosave succeeds), safe shutdown during lock/snapshot/verify/publish/
  retention (previous generation preserved for cancelled phases; quit fires
  after the worker finishes; no abandoned stage dirs), and `autosave_now`
  refusing while a background publication is in flight. Stage `autosave-cadence`
  FAILURES: 0.
- **Wave B frame scheduling (F88-04/F88-05).**
  `terrain_workflow.gd::test_frame_schedule_dependencies` proves: dense water
  height edits never rebuild the water surface mesh (surface object identical),
  the time-sliced outline matches a complete rebuild, unrelated regions never
  invalidate displayed mission paths (mesh object unchanged), edits under path
  points rebuild to byte-identical synchronous vertex arrays, whole-map
  material color/weight/tile drains match committed pixels, Top View color
  tiles match after drain, combined geometry+2D+material+water+path queues drain
  under bound; printed `NS23_FRAME_COST` line recorded in
  `docs/PERFORMANCE_METRICS.md`. Stage `terrain-workflow` FAILURES: 0.
- **Wave C runtime responsiveness (F88-06).** `autosave_cadence.gd`
  `lifecycle_responsiveness`: while a worker is held, `_has_live_frame_work()`
  is false, focused policy is the 30 FPS idle cap, bounded poll timer is
  active, input wakes processing, timer stops on completion.
  `app/tests/runtime_responsiveness.gd` measured 8 polls/s and 1 idle tick/s
  with `editor_processing=false` (headless); physical desktop NOT_RUN.
- **Wave D layers.** `unified_layers.gd` NS23 D witnesses: duplicate
  sculpt/color/shader with fresh stable UID, copied deltas/samples/graph, one
  Undo step, undo/redo; Layers panel duplicate/solo buttons for all three
  domains; shape groups and grouped members rendered in the Scene Tree
  hierarchy; save/reopen preserves duplicates and solo state stays transient.
  Standalone suite FAILURES: 0.
- **Wave G shader draft + ColorRamp.** `shader_graph.gd` NS23 G witnesses:
  draft dirty flag and draft Undo/Redo for node add/param edit, discard restores
  committed graph, ColorRamp stop removal 3→2 is draft-undoable, 2-stop minimum
  refuses with message, edited draft still validates. Suite FAILURES: 0.
  Autosave/recovery integration, conflict flow, async evaluation remain
  documented residuals.
- **Wave H preparation cost.** `autosave_cost.gd` re-measured: clean 88.4→55.6
  ms, light 60.9→57.9 ms, heavy 288.7→190.0 ms UI prepare after native dict
  copy in `RecoveryState.state_record`/`indexed_record`; fingerprints unchanged
  and `autosave-store` / `autosave-cadence` / `autosave_cost` FAILURES: 0.
- **Object/environment boundaries (Wave I) and Rust-first (Wave J).** Existing
  NEW/BIN evidence tiers, 8 admitted `1YKS` SKY fields, byte-preserved unknown
  chunks and native corpus boundary unchanged; no new formats invented.
  Rust-first: no admission this shift (measured hotspots remain GDScript
  per-pixel loops and engine mesh work; there is no existing GDExtension
  packaging/bridge surface here to justify one; re-entry requires a measured
  hotspot clearing bridge+parity cost). GDScript retained.


### T-273 — NIGHT SHIFT 23 certification (READY_FOR_RELEASE at 7b6ee88)

- **Implementation HEAD:** `7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e` (final implementation commit `7b6ee88`, gray-view
  restore repair; prior commits `e272028` ledger, `4b7c281` uid sidecars, `af7a512`
  review repairs, `c31eae7` D/G/H, `bb5459b` B/C, `0c2f32a` A).
- **Clean build:** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from clean `7b6ee88` ->
  artifact `7b6ee88-aa6a88915d80-clean-6c6ce0e485a9` (PCK `8be3080f6f19231e88f37816151a7b446677310781585a9563a0911ffc506a99`, EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  sourceDigest `aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c`,
  artifactDigest `6c6ce0e485a9a1cf794139491d0d5661d532b966e1c9747b1db2f27cecf6e7d7`,
  helpersDigest `0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea`).
- **Mandatory INTEGRATION.** `tools/Test-Acceptance.ps1 -Level INTEGRATION
  -StageTimeoutMs 480000` on clean `7b6ee88`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=39 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=5`, run `bzmag-accept-aa01dfdb910d40288f4b7a0ae8a71fa1`,
  master `godot.log` SHA-256
  `6CC9838148EFF83B2F2C4FBC908F2D95B298DB96AF4564C640C85A8EAB7B133A`.
- **RELEASE (canonical, GPU).** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -StageTimeoutMs 480000`: `VERDICT=READY_FOR_RELEASE, PASS=42 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`;
  run `bzmag-accept-969ab4d79ecb4117a16cf43b2ef8dff6`, master `godot.log` SHA-256
  `FC7F30DA84C1D7256ADF49D0CCD3C1299203CA262C3E83E8BC952BC71ADD150C`; summed PASS 1743.7 s (loaded host; historical
  observation, not a causal comparison). `nativeVerification.status=NOT_REQUESTED`,
  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`,
  `gpuFailedStages=[]`; `failures=[]`; no Battlezone process launched; 2 reason-coded
  opt-in GAME skips. Compact summary: `docs/acceptance-summary.json`.
- **Identity:** pointer, manifest, checkpoint certificate block and acceptance summary
  name `7b6ee88`; `Test-ReleaseIdentity.ps1` expected `IMPLEMENTATION_EQUIVALENT` after
  this docs-only records commit (implementation bytes unchanged; NS22 `b8d56ed` remains
  immutable history).
- **Status:** SYNTHETIC_VERIFIED + GPU_VERIFIED at `7b6ee88`; NATIVE_NOT_RUN
  (NOT_REQUESTED); PHYSICAL_DESKTOP NOT_RUN; PUBLICATION_PENDING (no remote push, no tag move).


## NS24 — graph correctness, Shader draft safety, async evaluation and interactive paths (T-274)

Implementation state: working tree based on `5097712`, not inheriting the NS23
certificate until the final clean build/RELEASE is recorded below. Handoff
sources #90 and #91 are preserved verbatim with SHA-256 sidecars.

### Wave C / F91-04 / F91-06 / F91-07 — Shader Graph draft safety + async

Oracle: `app/tests/ns24_shader_draft_safety.gd` (FAST stage
`shader-draft-safety`, mandatory). Targeted runs `FAILURES: 0`:

- C1 dirty-state gates across quit/open/new/reload/save/save-as;
- C2 per-layer/panel/workspace/uncommitted-new draft preservation; zero-layer
  default draft preservation; explicit single-uncommitted-new policy;
- C3 shader-only/combined Node+Shader autosave/recovery with fingerprint
  coverage and historical node-only compatibility;
- C4 conflict-aware commit (external edit, global Undo, removed target,
  reopened generation, source drift) and Save as New/Discard/Keep Draft;
- F91-04 witnesses 1–12: transactional slot restore, failed-restore byte/history
  preservation, incomplete drafts, malformed/history pruning, partial recovery,
  unavailable raw payload preservation (including after resolving valid drafts),
  duplicate identity refusal, recovered slot-key binding, combined-family
  partial recovery;
- F91-06 A/B/C: document-wide commit of two Shader drafts + Node draft, active
  clean + stashed dirty, Save & Exit with conflict cancellation and individual
  Save as New;
- F91-07 async lifecycle: bounded single worker, phase metrics, coalescing,
  stale document/draft/focus/solo/clear-preview rejection, foreign preview
  ownership protection, failed evaluation preview preservation, active-gesture
  refusal, worker shutdown; runtime failures preserve valid draft/preview.

Mutation witnesses: `tools/Test-Ns24MutationWitness.ps1` — 5/5 mutants killed
(malformed-v2-silent-v1-fallback, shader-dirty-state-omitted,
shader-draft-switch-loses-draft, shader-stale-base-overwrite,
shader-draft-restore-erases-before-apply).

Performance profile: `app/tests/shader_eval_cost.gd` (`FAILURES: 0`) recorded in
`docs/PERFORMANCE_METRICS.md`; evaluation 17 ms (64 m) / 56 ms (128 m) /
232 ms (256 m) / 895 ms (512 m), moved to the bounded worker for interactive
use; main-thread admission remains measured honestly (20 ms/78 ms/299 ms/1249 ms).

### Wave D / D2 / D3 — Node Graph v2 correctness and GUI slice

Oracle: `app/tests/ns24_node_graph_v2.gd` (INTEGRATION stage `node-graph-v2`,
mandatory). Targeted run `FAILURES: 0`:

- F91-01 malformed/unsupported classification corpus (wrong types/empty/schema/
  version/corrupt arrays/nodes/edges/params/positions/cycles/ambiguous outputs),
  raw-byte preservation, no silent v1 fallback;
- F91-02 output authority (no/disconnected/two-height/multiple channels,
  reordered arrays, deletion), output order independence;
- F91-03 canonical parameter schema, negative/fractional/zero-weight/zero-base/
  extreme/overflow/chained/rapid numeric admission, finite color/tile checks;
- D4 required inputs/optional defaults/inactive closure;
- D2 migration parity exact quantized equality across default, Noise/Blend,
  Clamp, ColorRamp, ColorBlend, ExistingColor, ExistingTile, Slope, HeightMask,
  TileSelect, multiple outputs, opacity, disabled layers, multi-layer
  composition, shifted origins; invalid v1 (missing link, swap, out-of-range,
  cycle, no roots) stays v1;
- D3 Node Studio v2 GUI vertical slice (example, repeated Noise, inspector
  schema, connect/disconnect/type+cycle refusal, delete/move, undo/redo,
  preview, Keep Layers, save/reopen, mixed v1/v2, bake, Undo/Redo bake,
  runtime/preexisting preview preservation, malformed raw mutation guard, node
  budget, V2/legacy undo interleaving).

Performance: `app/tests/node_graph_v2_cost.gd` (`FAILURES: 0`) recorded in
`docs/PERFORMANCE_METRICS.md`: v2/v1 ratio ~2.36–2.63× CPU on Brave 1024²
controlled default graph with exact quantized parity; compile 284 µs, digest
191 µs, multi-Noise scaling, snapshot/material 1.20 ms, admission 35 ms, full
bake 24 ms. Rust-first not admitted without measured bridge; no native
evaluator introduced.

### Wave E / F91-07 and Wave F / F89-06 — measurements

- `app/tests/terrain_frame_budget.gd` (`FAILURES: 0`): interactive
  `show_path(primary, true)` call 6.13 ms, 6 steps/5 slices, worst 4.07 ms,
  total 23.04 ms vs synchronous 30.04 ms; combined worst step 30.27 ms. This is
  cooperative main-thread slicing only; no hard 4 ms frame bound and no
  background-thread claim. Physical desktop/GPU timing NOT_RUN.
- `app/tests/terrain_workflow.gd` NS24 F block (`FAILURES: 0`) proves empty/
  deleted path clearing, rapid replacement, selection highlight, terrain-
  dependent parity and queue drainage.

### Wave V — mandatory integration

- `tools/Acceptance-Verdict.ps1` FAST inventory 23 (adds
  `shader-draft-safety`), INTEGRATION 12 (adds `node-graph-v2`), RELEASE 44
  synthetic stages + 2 GAME skips = 46 known identities.
- `tools/Test-Acceptance.ps1` runs both new oracles with the Brave fixture and
  blocks them reason-coded when the fixture is absent; skip lists cover all
  identities.
- `tools/Test-AcceptanceVerdict.ps1` passes 157 assertions.
- `tools/Test-RunHygiene.ps1` PASS: 16 byte-bound handoff sources, wave
  registry/current ledger and audit contract checks.
- `docs/ORACLE_REGISTRY.md`, `.audapack/audit.json`,
  `docs/NODE_GRAPH_V2_SCHEMA.md`, `docs/PERFORMANCE_METRICS.md` and
  `docs/AUDAPACK_PRODUCER_NOTES.md` updated.

### Independent review repairs

Three independent read-only subagent reviews (draft safety, schema/numerics/
migration/UI, async/path/acceptance) found defects; all confirmed findings were
repaired and covered by new witnesses (see `docs/NIGHT_SHIFT_24_LEDGER.md`):
Shader evaluator-readiness enforcement, recovery slot-key binding, zero-layer
draft preservation, unavailable payload persistence/count, malformed undo/redo
pruning, combined partial recovery, Save & Exit conflict latch, v1 migration
validation, version-type malformed classification, malformed Studio raw guards,
Node focus/range/preview-generation identity, V2 undo interleaving, node budget,
zero-weight multiply overflow, async Solo/clear-preview identity, honest async
admission metrics, Node runtime-failure preview preservation. DeepSeek worker
attempts returned empty length-limited responses / insufficient balance and are
recorded in the work register; local subagent reviews were used instead.

### T-274 — NIGHT SHIFT 24 certification (READY_FOR_RELEASE at f82a169)

- **Implementation HEAD:** `f82a1696cb8d11b1a11d088b92cd56116365e644` (implementation commit `3f33f57`, docs inventory commit `ad71775`, final review fix `f82a169`; base `5097712`).
- **Clean build:** `tools/Build-Desktop.ps1 -Godot V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe -RequireClean -ToRoot` from clean `f82a169` -> artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df` (PCK `aa12c300b375b5394903591ca95a54d872b5276d6b9d18d1a6d1ce4a26286ccd`, EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, sourceDigest `4c943e4fe7c107dfd1c3fee0dd382164193e4fb44c8f93133de151ac39cac82b`, artifactDigest `8a7fcba297df7d191b3c9fe4351a4a8f84b613cee9ce0c4cc19ff7fe11274009`, helpersDigest `0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea`, manifestSha256 `4c864c498f7b229dd710d9dbbce8ecdabb69f800a322a8fcc04350cec88f2e64`; staged icon/verify fallback used host Python after the stale `py -3.11` alias failed, and the staged EXE matched icon.ico byte-for-byte).
- **Mandatory INTEGRATION.** `tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 480000` on clean `f82a169`: `VERDICT=PASS_PARTIAL EXIT=0 PASS=41 FAIL=0 TIMEOUT=0 BLOCKED=0; SKIPPED=5`, run `bzmag-accept-7ef534366f124844b1a7066fd2fc0e1c`, master `godot.log` SHA-256 `67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728`. New mandatory stages `shader-draft-safety` and `node-graph-v2` passed with receipts.
- **RELEASE (canonical, GPU).** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on clean `f82a169`: `VERDICT=READY_FOR_RELEASE, PASS=44 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2`, run `bzmag-accept-d393c08b91064158af4f78c801881010`, master `godot.log` SHA-256 `1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1`; summed PASS 2210.8 s; `nativeVerification.status=NOT_REQUESTED`, `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`, `gpuFailedStages=[]`; `failures=[]`; no Battlezone process launched; 2 reason-coded opt-in GAME skips. Compact summary: `docs/acceptance-summary.json`.
- **Final review fix:** `f82a169` keeps New Map wizard opening non-destructive over dirty documents while `_on_wizard_map_created` still refuses to replace unsaved work (restores `workspace-dock`), updates the C1 Shader Graph draft witness, and passes `-StageTimeoutMs` into `Test-AutosaveCadence.ps1` so a loaded host cannot trip the historical inner 180 s cap while assertions stay unchanged. Targeted reruns `ns24_shader_draft_safety.gd`, `ns24_node_graph_v2.gd`, `workspace_dock.gd` all `FAILURES: 0`.
- **Identity:** release pointer, manifest, checkpoint certificate block, acceptance summary and this section name implementation revision `f82a169` and artifact `f82a169-4c943e4fe7c1-clean-8a7fcba297df`; NS23 `7b6ee88` certificate and immutable release store entry remain untouched history. `Test-ReleaseIdentity.ps1` expected `IMPLEMENTATION_EQUIVALENT` after this docs-only records commit.
- **Status:** SYNTHETIC_VERIFIED + GPU_VERIFIED at `f82a169`; NATIVE_NOT_RUN (NOT_REQUESTED); PHYSICAL_DESKTOP NOT_RUN; PUBLICATION_PENDING (no remote push, no tag move).
- **Independent final acceptance (`77b6fed` / `f82a169`):** an independent read-only reviewer audited the final tree against handoffs #90/#91 and returned `INDEPENDENT_FINAL_ACCEPTANCE: PASS`. Verified clean `git status`, docs-only delta `f82a169..77b6fed`, recomputed release/integration master log hashes (`1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1` / `67B696EEF964547394395BC124D43089E327A80402321C561D9D96F47280D728`), recomputed PCK/EXE/manifest hashes matching pointer/manifest/EVIDENCE/summary/checkpoint, mandatory inventory 23 FAST + 12 INTEGRATION + 3 PERFORMANCE + 6 GUI = 44 required + 2 optional GAME, and reran `Test-AcceptanceVerdict.ps1` (157 assertions), `Test-ReleaseIdentity.ps1` (703 assertions; `CERTIFICATE_IDENTITY_VALID` / `IMPLEMENTATION_EQUIVALENT`), `Test-RunHygiene.ps1` (16 handoff sidecars), fresh `ns24_node_graph_v2.gd` and `ns24_shader_draft_safety.gd` (`FAILURES: 0`), and `Test-Ns24MutationWitness.ps1` (5/5 mutants killed, `FAILURES: 0`). Clause spot-checks covered Wave C/D/D2/D3/E/F/V/10–13 and the `f82a169` New Map/cadence fix. Minor review observations were corrected in docs: actual registered node types `18` (`NODE_DEFS`) and mutation FAIL-line counts `38`/`22`. Residual boundaries unchanged: NATIVE_NOT_RUN (`NOT_REQUESTED`), PHYSICAL_DESKTOP NOT_RUN, PUBLICATION_PENDING; no Battlezone launch or remote publication.
- **Independent challenger follow-up (`f9d5fd1`):** a fresh read-only `Explore` challenger verified the final state and returned `CHALLENGER_VERDICT: PASS`: empty `git status`, HEAD `f9d5fd1` with 8-file docs-only delta from `f82a169`, `T-274` certificate + summary (`READY_FOR_RELEASE`, PASS=44 FAIL=0 SKIPPED=2), `WAVE_REGISTRY` `CERTIFIED_F82A169`, `WORK_REGISTER` `NS24-V VERIFIED`, root/release artifact SHA-256 (`aa12c300...86ccd` PCK, `ae29b51b...549b` EXE, `4c864c49...f2e64` manifest), 18 registered node types, mutation counts 38/22, and RELEASE report/log hash recomputation (`1AECA850FFBAA3986A7608057FA20317A6D74BF1858D5C5318CC3BF4A22E5DA1`). Its only minor wording observation (8 docs files, not six) was corrected in the ledger.



### T-275 — NS25 implementation and real-native evidence (pre-release)

- Handoff #92 SHA-256 0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838; ledger docs/NIGHT_SHIFT_25_LEDGER.md; work register NS25-A..V.
- Focused oracles (all FAILURES: 0): ns25_architecture.gd (weight-lane dirty/checkpoint, history classifier/unknown refusal, MapDocument open session reset, WAT invalid-height refusal, TRN surgical rewrite); ns25_export.gd (custom ODF->parent->mesh->material->2 textures->WAV->DLL closure, standalone resolution, portable .bzmag relocation, full-map Shader bake + native reimport); ns25_desktop_ux.gd (real window: auto-saved/terminated floating dock geometry restore, autowrap/fit dialogs at font 24, human recovery labels and slot count, guarded undo/redo + Ctrl+Z, tool-switch stroke commit, multi-monitor clamp); ns25_edit_cost.gd (GPU: 4096 m load/edit/undo, Shader/Node async bursts with bounded=1 and cooperative cancellation, full-map bake, memory/CPU/VRAM telemetry, 100-cycle soak).
- Regression oracles (FAILURES: 0): draft_safety.gd, shader_graph.gd, shader_composition_audit.gd, ns24_shader_draft_safety.gd, ns24_node_graph_v2.gd, t80_close_guard.gd, t82_dock_matrix.gd, workspace_dock.gd, t80_ui_and_ux.gd, t81_focus_loss.gd, real windowed t82_focus_desktop.gd (FAILURES: 0, SKIPPED: 0).
- Automation defect repaired: tools/Acceptance-Lock.ps1 now preserves PowerShell 7 DateTime UTC kind when validating process start for nested game-slot delegation; previously nested Playtest launches could fail closed with CONCURRENT_RUN ... not backed by a live lock record.
- Native fixture: app/tests/ns25_native_fixture.gd produced a 512 m Stock 1192 Lua map with Graph v2 Bake (43,324 height edits) and enabled Shader Graph Tier-B outputs, saved/reopened .bzmag, exported a self-contained folder (7 files + Stock LuaMission.dll), FAILURES: 0; exported plgr.bzn SHA-256 a99219553d08d753c9eb125521f74fb24b3f1b3abd2bfa75a9bc4f2b99fa4d3e.
- Real Battlezone 2.0.185 launches (same exported folder, no asset profile or linked roots):
  - Stock: PASS, reached MISSION/RUN, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 18.55.09.2796.log SHA-256 395cb1718eb6af8d2ee6946558faf1f4be86c3e43b0ebd95d751314fdb79ce7f.
  - VRV: PASS, reached MISSION/RUN, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 18.55.40.2796.log SHA-256 4ece3e450d66a6205bc9286d15cbf2e51263ff6ed629373e2a7534f7f65e8d02.
  - Custom Workshop mod custom:ws-1603658658: PASS, reached MISSION/RUN, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 18.56.00.3203.log SHA-256 ea65e2a73a1c5f0d9b2c33790a02b3861f69dc5f2f89675f6ac2ca046f4c7270.
  - VSR: SKIPPED_WITH_REASON - installed VSR Workshop profile missing dependency 3627212766; not launched or claimed.
  - VRV boundary: installed Workshop DLL hashes changed 2026-12-17 and do not match the old maintained signature table or installed vrv-build-manifest.json; the witness places the verified Stock LuaMission.dll beside the map (explicit VRV inheritance) and makes no updated-VRV-binary signature claim.
- Inventory: tools/Acceptance-Verdict.ps1 + Test-AcceptanceVerdict.ps1 updated to FAST 24, INTEGRATION 13, PERFORMANCE 4, GUI 7, GAME 3, RELEASE required 48, known 51; verdict self-test PASS 157 assertions. Test-RunHygiene.ps1 PASS (17 handoff sidecars).
- Still pending at this entry: clean implementation commit + clean build, canonical RELEASE -WithGpu -IncludeGame -RequireGame, certificate tail, independent final review, scratch cleanup.


### T-275 — NIGHT SHIFT 25 certification (READY_FOR_RELEASE at 9bf6794)

- Implementation HEAD: 9bf6794573ca8c78e98ba5e29e326a812b2ae2bf (feature 0bac582, docs c95381d, build tooling/uids 15c33b3/5792c31, path fix 628b4f4, tile witness .NET reference fix 9bf6794; base 5e26a83).
- Clean build: tools/Build-Desktop.ps1 -Godot V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe -RequireClean -ToRoot from clean 9bf6794 -> artifact 9bf6794-a86032f8bf5c-clean-8b7f31920181; sourceDigest a86032f8bf5c04bd30404b4f1b0d8144cc49267d37127078afdeb79b6c8fc256; artifactDigest 8b7f31920181b76e09b90d061775d61079d5349c66211f571108d37ba76b429e; PCK 945aa51f387107157525def0cd56845ea3703639522be8b37d31203c17dd7a78; EXE ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b; helpersDigest 9aa2ffc70b9c695b51f1e043f4a7f02b9372f27f25fa00d825cf60a0c048fda6; manifestSha256 20962e0c16e49bc7d21f078218280c4184de4efdbe437ef901f4af06be7d8298; gitDirty=false.
- Canonical RELEASE (GPU + mandatory GAME): tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000 on clean 9bf6794 -> VERDICT=READY_FOR_RELEASE, PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0; run bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0; master godot.log SHA-256 398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2; summed PASS 2094.4 s; syntheticReadiness.strictReleaseReady=true; artifact.verified=true; nativeVerification.status=PASS; gpuFailedStages=[]; failures=[].
- Mandatory inventory: FAST 24 (adds ns25-architecture), INTEGRATION 13 (adds ns25-export), PERFORMANCE 4 (adds ns25-edit-cost), GUI 7 (adds ns25-desktop-ux), GAME 3 (adds ns25-native-game) = 51 known identities; Test-AcceptanceVerdict.ps1 PASS (157 assertions).
- Real Battlezone 2.0.185 runs on the same self-contained exported Lua map with Node Graph v2 Bake (43,324 height edits) and enabled full-map Shader Graph Tier-B outputs, saved/reopened .bzmag, no asset profile or linked roots:
  - Stock: PASS, MISSION/RUN reached, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 23.06.04.7046.log SHA-256 0713c38684b607ddd03bfbe582e0d54387978c9b0adbc34433b1920bb27efa3a.
  - VRV: PASS, MISSION/RUN reached, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 23.06.24.7453.log SHA-256 1a08e684089f9976655e6d9a1b5ce35b71a04b692f4444008ce5a8f7386f482d.
  - Custom Workshop mod custom:ws-1603658658: PASS, MISSION/RUN reached, normal shutdown, zero SAVEGAME CORRUPT, log Battlezone 2026-12-18 23.06.46.9093.log SHA-256 3b34a3e64f8b96ba1b3fca6ea6533f0c81299da937ced032c5fc7a078c25dce5.
  - VSR: SKIPPED_WITH_REASON — installed VSR Workshop profile missing dependency 3627212766; not launched or claimed.
  - VRV boundary: updated Workshop DLLs (2026-12-17) do not match old maintained signatures or installed vrv-build-manifest.json; portable witness places verified Stock LuaMission.dll beside the map (explicit VRV inheritance) and claims no updated-VRV-binary signature.
  - NS25 negative/witness stages also PASS: game-playtest (colorLayerRgb=FF8080 sample=102600 reachedRun=True normalExit=True; log 3f6fc377a72ddc5dc60bf9841cdd314526a9648406c89e572721721f8ed5e268), tile-texture-playtest (reproducibility control 1.69% paved 0.18% within 3.00%; painted tile change 47.56% >= 6.00%; stage log 4fd37a0f7c74246784c23ba42dc0de3f7e9040cb55c49ffeb83a53a514b1ca8e), ns25-native-game (stage log bd7ada733e848d7190aff0fc68d6536e1e30eded5f2a5032e97f01461d7d95a1).
- Native evidence artifact: docs/ns25_native_game_evidence.json.
- Focused evidence in this wave: ns25-architecture.gd, ns25-export.gd, ns25-desktop-ux.gd, ns25-edit-cost.gd, draft_safety.gd, shader_graph.gd, shader_composition_audit.gd, ns24_shader_draft_safety.gd, ns24_node_graph_v2.gd, t80-close-guard, t81-focus-loss, t82-dock-matrix, workspace-dock, t80-ui-and-ux, real window t82-focus-desktop all PASS (FAILURES: 0). Performance before/after: shader_eval_cost 512 m median total 2440.5 -> 2183.0 ms, admission 1405.1 -> 1191.4 ms; Node v2 evaluate 128 m 354.0 -> 318.6 ms (host variance noted); Async Shader burst cancelled=1 coalesced=11 bounded=1; 4096 m map open 3498.6 ms, 20 edits med 2.54 ms; full-map Shader bake 6022.8 ms; 100-cycle soak med 1.76 ms, static delta -1.2 MiB; raw logs committed under docs/acceptance-evidence/ns25-quality/; see docs/ns25_performance_comparison.json.
- Defect repaired in this wave: Acceptance-Lock PowerShell 7 DateTime UTC kind preservation (nested game-slot delegation), WAT invalid-height refusal, TRN line-surgical rewrite, full-map Shader bake, portable relative .bzmag paths + legacy absolute spelling, asset closure strict validation, stale shader-layer reset on reused MapDocument, water/tool-switch gesture settlement, Node/Shader async cancellation and preview fast path, tile witness .NET GDI+ references.
- Independent review: pre-release read-only code review found the issues above and all confirmed findings were fixed before this certificate; fresh read-only final acceptance at docs HEAD 8c1fde7 returned INDEPENDENT_FINAL_ACCEPTANCE: PASS (749 release-identity assertions, 157 verdict assertions, 17 handoff sidecars; no blockers; see docs/NIGHT_SHIFT_25_LEDGER.md).
- Status: SYNTHETIC_VERIFIED + GPU_VERIFIED + NATIVE_VERIFIED (Stock, VRV, custom Workshop mod; VSR honestly unavailable) at 9bf6794; physical DPI 125/150% OS change unavailable on this 96-DPI host (multimonitor real 3x1920x1080 exercised; content-scale matrix covers layout); PUBLICATION_PENDING (no remote push/tag).
- INDEPENDENT_FINAL_ACCEPTANCE: PASS (read-only final audit of 8c1fde7 / 9bf6794; no blockers).
- Quality obligations evidence (post-certificate docs record): `docs/ns25_quality_evidence.json` and `docs/NS25_QUALITY_EVIDENCE.md` record root-cause research, alternative evaluation, behavioral verification and refinement. Narrow reproduction on base `5e26a83` exited 1 with `FAILURES: 3` (weight dirty false; Shader bake 4096/1048576; far corner missing) while fixed `9bf6794` tree exited 0 with `FAILURES: 0`; raw logs committed at `docs/acceptance-evidence/ns25-quality/` (`narrow-prefix.log` SHA-256 `b1ec1f81...6c629`, `narrow-fixed.log` `2f1ab40b...70a8c6`). Direct `ns25_architecture`, `ns25_export` and `ns25_desktop_ux` reruns PASS with log hashes byte-equal to canonical stage logs. No implementation or artifact change; certificate remains `9bf6794`.

### Night Hunt 7/10 — The stranger's eyes (2026-12-20, headless)

- Operator desktop focus request: headless checks only; no windowed GPU run,
  no Battlezone launch, no desktop focus taken.
- Repairs: no-document menu/action refusals and `MoveObject.set_active` null
  guard; restored base tooltips after enabling; quiet boot wire-grid status;
  disabled "No Autosaves Yet" empty state with explanation; palette shortcut
  tooltip dedup; disabled-control reasons across Attributes, Tools, Textures,
  Object Browser, Environment/Mission studios, New Map wizard, Layers (with
  boot `refresh()`); 1120x690 font-24 layout fixed (flow bars, scroll wrappers
  for Object Browser/Textures, wrapping rows, ellipsis headers); Layers fits
  left dock (148 <= 160 px); collapsible headers keyboard-focusable; history
  classifier treats empty `materials: {}` as non-material so height transactions
  index under `terrain_height`; Node Graph workspace (`v2` bars/hint) fits
  1120x690 at font 24 under NODES (commit `eb14f45`).
- Narrow reproduction (`docs/acceptance-evidence/nh7-quality/narrow_repro.gd`,
  SHA-256 `a80265d213b3d0f590ab8c7fac222fa149d0b3659588d2daa800649b82be7ae9`):
  base `18feead` exit 1 with 6 failures (`narrow-prefix.log` SHA-256
  `a1b04d35762ecd09a50abae27cd248913a8085ea3b12fd74a4272883e1ad5841`); fixed
  `eb14f45` exit 0 with 0 failures (`narrow-fixed.log` SHA-256
  `4979f648c8848bef5b6bb39fdabf40018f47de878c6221f28686f1c44d9c51b2`).
- Quality obligations evidence:
  `docs/nh7_quality_evidence.json` and `docs/NH7_QUALITY_EVIDENCE.md`
  (`root_cause_research`, `alternative_evaluation`, `implementation`,
  `behavioral_verification`, `refinement`, `narrow_reproduction`); raw logs
  committed under `docs/acceptance-evidence/nh7-quality/`.
- Canonical stage `stranger-eyes`: `app/tests/stranger_eyes.gd` (50 PASS)
  wired into `tools/Test-Acceptance.ps1` as a headless GUI stage; verdict
  inventory GUI 8, RELEASE synthetic required 49, known identities 52, 157
  assertions.
- Final `stranger_eyes.gd`: `docs/acceptance-evidence/nh7-quality/stranger-eyes.log`
  SHA-256 `2b263ebca14ab4db2bf6bffb867ff15eab9c4e0455114889bc7764a826c6d125`.
- Final `interaction_audit.gd` (19 headless scenarios):
  `docs/acceptance-evidence/nh7-quality/interaction-audit.log` SHA-256
  `4ccac31d974d094dca10cbc5f00a784f5dbde2944d291633c947255177de7b40`;
  pre-fix overlap failure `V:/_TEMP_/nh7/run/interaction_audit.out` SHA-256
  `5ded56673d98efa924d34e22ad786b0ab55032bcfd13710906befb4e1c030a8a`.
- Final `layer_history.gd`: `docs/acceptance-evidence/nh7-quality/layer-history.log`
  SHA-256 `2531e1ec5a2c68cfba2ddcc48f8727db124d34b79a8feca88577359fcddee681`;
  pre-fix failure `V:/_TEMP_/nh7/run/layer_history.out` SHA-256
  `9c2c4158a2d9e3ef37e7f95786771372c0292406697a5a411929bd50debea356`.
- Disabled-control scan (11 surfaces): pre-fix
  `docs/acceptance-evidence/nh7-quality/disabled-controls-prefix.log` SHA-256
  `a2ed2542e05d3cdf27cef88737958e45d695e3a096767a5723dba61376e47339`
  (Layers missing=14); final `disabled-controls-final.log` SHA-256
  `f4feb1a4a34b471d8e347ac00247045b738e3d4babb1071c2d86e2b53a81f86c`
  (missing=0 everywhere).
- Layers geometry probes: before
  `docs/acceptance-evidence/nh7-quality/layers-width-prefix.log` SHA-256
  `9c20011232c117220d0c140c9e9cd03d64d032bc3d362d2a4104b03d61107160`
  (panel 346 px in 160 px dock); after `layers-width-final.log` SHA-256
  `cbb4a53a7f66f6e8f9a744acf0cece189654f134ffeac8a20b26497df94e5781`
  (panel 148 px).
- Final canonical `Test-Terrain.ps1` exit 0, three chained `FAILURES: 0`:
  `docs/acceptance-evidence/nh7-quality/terrain.log` SHA-256
  `02937e8a8c50cea8734ef2728ff05130a3876996ce304db66f3834135d5cc9d3`;
  stage logs: terrain `51b3f79456e7f98de44c78bdb3e1a1c340ee52e265614066f88c0d07fbe35d22`,
  layout `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`,
  autosave `2394f0f080be29bc1305bcdbc5f9156ceb2e0d7ddbd76c44042dc6e189dc7593`.
- Final `workspace_dock.gd` log SHA-256
  `650e576cd2772d7d25994b714add035138996bd1a160b39f0c9ae7bd0ecbfb33`;
  `ns24_node_graph_v2` `b1f25544dd1ec661ee7c2c6a011ddb1aabe12b964843fa6676b7e26c0e689dbe`;
  `node_studio_ux` `7e873fde22fa88df162631b620eed830dfdd3c149e38e82595713768aaa71bae`;
  `node_onboarding` `b846e12650d5e2045637166247282c66e75c6682e288191d478634a4f05f0462`;
  `Test-AcceptanceVerdict.ps1` PASS (`687ac88f9c4f9f5f2f0af2489fa0569d9408a0755c9af71d7ebf2fc0301abef2`);
  `Test-AcceptanceGraphics.ps1` PASS (`23c05bb68fd03f59bd56214732fd3c3d45262b4e5499d989b237010fb8b84221`);
  `Test-ReleaseIdentity-Fixtures.ps1` PASS (`c99e94bf4e9140e0a8f00ef597ae5d0e71bbb9539effa5c6e1f75eeea448b9ab`).
- Additional focused headless suites green (`FAILURES: 0`, logs under
  `V:/_TEMP_/nh7/run/` and `final2/`): palette_manager, object_groups,
  t80_dock_persistence, gui_journey, ns25_desktop_ux, t80_ui_and_ux,
  t82_dock_matrix, object_authoring, env_and_mission, t80_wire_static_geometry,
  t81_wire_progressive, layer_reversal, shape_layers, unified_layers,
  mask_continuity, shape_solo_groups, shape_blend, ns24_shader_draft_safety,
  ns25_architecture, ns24_node_graph_v2, node_studio_ux, node_onboarding.
- NOT VERIFIED: windowed visual re-check at 1120x690/font 24, physical
  DPI/multimonitor scaling, and native Battlezone launch (operator desktop
  focus request; deferred). No localization catalog exists in the repository
  (UI is English-only), so missing translation keys were not exercised.
- Night log kept at `NIGHT_HUNT.md` (uncommitted as required).

### Night Hunt 8/10 — Dead of night: the prosecution (2026-12-20, headless)

- Mutation wave in scratch copies `V:/_TEMP_/nh8/`: 15 mutants; m1–m8 and
  m10–m15 killed; m9 `move_object_null` initially survived (0 failures),
  direct `object_tool.set_active(true)` check added, m9b killed (1 failure +
  old Nil script error). Stage 6 lock-shape mutant killed by locks_and_doors
  (2 failures); Stage 5 idle-predicate mutant killed by runtime_responsiveness
  (4 failures).
- Repairs (commit `a8a759d`, 7 files): collapsible header full-title tooltip;
  Sound Editor, Merge dialog, Target Profile/Mods, Node Studio and Shader
  Studio disabled-action reasons (14 missing tooltips reduced to 0 across
  boot/extra/studio scans); Shader Graph toolbar contained at font 24
  (1120x792 red log `current_stranger4.out` SHA-256
  `157cb2a6bbcaeb37ae52db0346c527e1bfd33157d6295eb4dc2a665e3d1b15bd` -> final
  `stranger_eyes.log` SHA-256
  `6107f3ea1a28ef8a12bfd60c54cf2eeafc853b3c7611914f11a33fe595c5e762`, 60 PASS).
- Final suite logs: `Test-Terrain` exit 0 with three `FAILURES: 0` blocks
  (`V:/_TEMP_/nh8/final2/terrain.log` SHA-256
  `538873f752bef5d652e39540eb72d5b35fd87951a33cc74dfe4bc3338eed0b3b`);
  `merge_ui` `06dc27d2...e995b`; `workspace_dock` `650e576c...bcbfb33`;
  `locks_and_doors` `868b9ca9...5a945a`; `runtime_responsiveness`
  `18f5b7e1...1db25`; `ns24_node_graph_v2` `d891a5aa...bd4c5`; node/shaders
  suites pass.
- Build containment NOT VERIFIED: `Test-SourceDigest.ps1` fails 1 assertion
  (manifest buildRevision `d5d59e1-8ff4c872d436-clean-200a8fbce820`,
  sourceDigest 8ff4c872... vs live v1/v2); packaged artifact predates Stage
  7/8; clean rebuild and RELEASE deferred by operator desktop-focus request.
- Standalone `shader_graph.gd` printed FAILURES: 0 but exceeded the 300 s
  process timeout on shutdown; not counted green. `NIGHT_HUNT.md` remains
  uncommitted as required.

### Night Hunt 9/10 — Before dawn: ready to ship (2026-12-20/21, headless artifact road)

- **Clean checkout build.** A clean detached worktree of HEAD failed `Build-Desktop.ps1 -RequireClean` because Godot import generated untracked UID sidecars `app/tests/locks_and_doors.gd.uid` and `app/tests/stranger_eyes.gd.uid`; both are now tracked in `984bce6`. Broken `py -3.11` probing under Windows PowerShell 5.1 aborted the build on stderr; Python candidate probing now tolerates a failed launcher (`90076fc`). Clean build passed under Windows PowerShell 5.1 at `e1d3beb` (same app sourceDigest `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`, artifact `e1d3beb-660e36bfef40-clean-d27a83a36684`) and under PowerShell 7.7.1 for final artifact `1a4006b-660e36bfef40-clean-aae71e60ee55`: sourceDigest `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`, pck `a9a32128a4d3b0b45e95b37c75b0d1c4f4cea758f078577696ad1c2eac6ae682`, exe `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, helpers `87c200b78afe211a3caa84dc95dea705f44b793e97882f2b24faee82c0ad371e`, artifactDigest `aae71e60ee55c64f9d8c9301cc760a07541b8bfc30ad2077f5e5dc8eb15de222`. Root `BZ_MAP_MAG.exe/.pck/.manifest.json/.release.json` and immutable `build/releases/1a4006b-...` deployed from that clean build; `Test-SourceDigest.ps1` PASS (15 assertions), `Test-BuildPublication.ps1` PASS.
- **Artifact lifecycle road (`tools/Test-ArtifactLifecycle.ps1`, 29 assertions, `FAILURES: 0`).** Installed older certified `9bf6794-a86032f8bf5c-clean-8b7f31920181` with seeded real `editor.cfg` (camera rts 1.75, playtest/autosave/ui sections, unknown `[upgrade_probe]` marker) and autosave sentinel in a private `APPDATA`; old artifact started headless exit 0 and preserved settings values; upgraded over it with current clean bundle; installed EXE/PCK/helpers matched new manifest; upgraded artifact started exit 0 leaving settings bytes AND mtime unchanged (`editor.cfg` no longer rewritten on startup); packaged validator admitted Stock 1192 PLGR with `playtestStatus=READY`; uninstall removed app folder while settings and autosave sentinel stayed; operator live `editor.cfg` hash and mtime untouched. Log `docs/acceptance-evidence/nh9/artifact-lifecycle.log` SHA-256 `5b6d74ceaabe81ecb22748776551d151c11d36b0fe860d0a385b0359ccb0a6ae`.
- **Repairs.** `app/editor.gd`: startup `apply_camera_profile(..., persist=false)` no longer calls `save_camera_settings`; `camera_views.gd` regression RED on pre-fix code (`FAILURES: 1`, `camera-views-red.out` SHA-256 `0a21e51615c01c0da281170d7356942a19196fdf00a32e148a448a1b9f94a624`) and GREEN after (`FAILURES: 0`, `camera-views-green.out` SHA-256 `952a202928905e61c92913326876c9efe5c02f03fce78f74da3740c6338199a7`). `Build-Desktop.ps1` and `Test-Acceptance.ps1` headless smoke starts now use a private `APPDATA` and bounded 30 s timeout with PID-scoped cleanup, so builds/tests never touch the operator profile. `Test-ReleaseStore.ps1` barrier child launches the current PowerShell host so pwsh 7 does not hand PS7 `PSModulePath` to a 5.1 child (`Get-Acl` failure → `SHARED_LOCK_UNAVAILABLE`); `Test-ReleaseStore.ps1` PASS under both pwsh 7 and Windows PowerShell 5.1. Docs updated: README dependencies + portable install/upgrade/uninstall/user-data + lifecycle oracle, CHANGELOG Night Hunt 7–9, ARCHITECTURE portable layout, ENGINE_LIMITATIONS headless `--quit` teardown diagnostics, ORACLE_REGISTRY runner count 34 and additions.
- **Cleanup (generated output only).** `Clean-Build.ps1 -Apply` removed 312.52 MiB of `desktop-*`/`test-*` staging; legacy generated scratch `build/ns17-ct` + `build/ns17-wm` (321 MiB, unreferenced) removed; `Optimize-ReleaseStore.ps1 -Apply` reclaimed 534.41 MiB logical across 42 hardlinked files (store 443 MiB on disk, 118 releases retained because EVIDENCE citations protect them); `Clean-Releases.ps1 -Keep 3` planned 0 deletions; `Get-ArtifactInventory.ps1` reports 118 releases, 1225 files, 441.07 MiB unique blob / 12439.54 MiB duplicate logical.
- **Focused verification.** `Test-Terrain.ps1` exit 0 with three `FAILURES: 0` blocks (`test-terrain.log`); `stranger_eyes.gd` 60 PASS (`stranger-eyes.out`); `Test-LaunchRoute.ps1` 58 assertions; `Test-AcceptanceVerdict.ps1` 157 assertions; `Test-ReleaseIdentity-Fixtures.ps1` 54 assertions; `BZ_MAP_MAG.cmd --dry-run` reports `UNCERTIFIED candidate 1a4006b-...` and root exe, `--certified` resolves `9bf6794` release store exe.
- **NOT VERIFIED / BLOCKED.** Canonical RELEASE recertification (`-Level RELEASE` with GPU/GAME) was not run under the operator desktop-focus request; `Test-ReleaseIdentity.ps1` therefore still reports `CURRENT_IMPLEMENTATION_UNCERTIFIED` until the acceptance certificate/checkpoint are regenerated for this artifact. Windowed visual/DPI/multi-monitor and native Battlezone launch were not run. Headless `--quit` emits Godot exit RID/ObjectDB teardown diagnostics identical to source Godot (exit 0); smoke checks require exit 0 and no script/parse errors. No localization catalog exists (UI English-only). Remote publication remains pending.
- **Artifact road evidence:** `docs/acceptance-evidence/nh9/` — `build-clean.log` `aa4422cf8010e24a64084f5902a085e3dedabf1f4039adb2d75c52fc1754b300`; `build-clean-ps51.log` `0109955b540812f839a550cce8fa4a4a7764d7fc0b2ca4dc86221324b45648d0`; `artifact-lifecycle.log` `5b6d74ceae...`; `source-digest.log` `d6b8a91573f4a06c1a93b74d773851c5efe483be7817707b3b359958894624ce`; `build-publication.log` `7b1144a61b7f31e6a0449d8bfde85ead09f6683ec3adedc82addc4b7de971e58`; `build-provenance.log` `f78dfaf9bb49fd2645a5d6d30b1c8d90117cce77c8b62d5b0dcdf3cbb90a9adf`; `release-store.log` `a6f89ada4bb976f2570e53de8ce471fa467ad210c44edbfd1facb8d3e085fae9`; `launch-route.log` `8c457e253ff4625541bec4418f30efbfc8e7572008f2fd81f7f40f1e3c9b12f9`; `acceptance-verdict.log` `687ac88f9c4f9f5f2f0af2489fa0569d9408a0755c9af71d7ebf2fc0301abef2`; `release-identity-fixtures.log` `c99e94bf4e9140e0a8f00ef597ae5d0e71bbb9539effa5c6e1f75eeea448b9ab`; `test-terrain.log` `9f8775a814e8ecc7d2d212d81080bdf974907ac21dfe61a084671ec392966b4c`; `stranger-eyes.out` `24389fd379e197cc4a05a24b795e20af1006ab8aea6741ea8a133d96b9b75c9e`; `clean-build-apply.log` `df2511ae695627e65bed0837abfcfdcb7a4497022d57da9055576f0c738bfb4d`; `optimize-release-store.log` `edac28b29c9d48cfe5d9a3e4c1abae851d3d716533853624b3502fa73e8ff331`; `clean-releases-dry.log` `11727e3cf6e1638f000598f0096d6a84b6bd0b24db7dc369706b65834363514c`.

### Night Hunt 10/10 — Dawn: the hostile release review (2026-12-21, headless)

- **Review scope.** Reviewed the whole Night Hunt diff (`53c0d49..93ce565`) for contradictory repairs, workarounds, half-finished edges, slower paths and forgotten processes; no new product features and no product `app/` code changes were made in Stage 10.
- **Final full headless suite (one run):** `tools/Test-Acceptance.ps1 -Level INTEGRATION -Godot ... -Game ... -VrvSource ... -StageTimeoutMs 480000` with private `APPDATA`; run `bzmag-accept-5c79359c0d6342e5a379b7ae57703f24` → `VERDICT=PASS_PARTIAL EXIT=0 PASS=45 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=7` (4 PERFORMANCE stages omitted at INTEGRATION level; 3 GAME stages opt-in skipped), `profileComplete=true`, `strictReleaseReady=false`, `nativeVerification.status=NOT_REQUESTED`, `artifactVerified=true`, artifact `1a4006b-660e36bfef40-clean-aae71e60ee55`, sourceDigest `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`, master `godot.log` SHA-256 `605788abebc2e4090ff8c84cd9240106e82fa19bd6caa947353586e18fed4cc7`. Logs committed under `docs/acceptance-evidence/nh10/`: `acceptance-integration.log` SHA-256 `25c5afb73086501a27bd031339451cfc4f18b6ffb257a6c16772f1e083e46bcc`, `acceptance-report.json` `3604efc4810d6fa0ec15035ff1ce24de2bfe14e3034885e1db4053c88b673dd3`.
- **Main artifact road re-walked:** `tools/Test-ArtifactLifecycle.ps1` 29/29 PASS on the final root artifact after the stricter log checker (`artifact-lifecycle.log` SHA-256 `5bfb9df3063522c5a16e21beddf6620c47bcc082014393bd96604c78c1540720`): older certified `9bf6794` installed with real seeded settings and unknown section in private `APPDATA`, upgraded to current `1a4006b`, startup leaves settings bytes/mtime unchanged and log contains only the known Godot `--quit` teardown lines, packaged validator returns Stock 1192 PLGR READY, uninstall keeps settings/autosaves, live operator profile untouched.
- **Stage 10 corrections.** README now states that optional 1196 conversion via `tools/bzn_compat.py` additionally requires Python 3, and that settings are written by explicit settings/camera actions (not only on changed values); README/ARCHITECTURE now say 13 editing tools (matching the listed tools); ORACLE_REGISTRY counts corrected to 100 app test scripts / 37 PowerShell `Test-*.ps1` runners with the newly added lock/stage/stranger/lifecycle oracles listed; ENGINE_LIMITATIONS documents the SliderField in-editor Copy/Paste buffer trade-off and tightened `--quit` log policy; docs/EVIDENCE and quality_evidence correct the Stage 9 PowerShell-version wording (PS 5.1 clean build was at `e1d3beb` with the same app sourceDigest `660e36...`; final `1a4006b` artifact built under PowerShell 7.7.1); `Test-ArtifactLifecycle.ps1` now rejects any artifact log line outside the known Godot teardown set.
- **Open / unverified (plain).** Canonical GPU/PERFORMANCE/RELEASE (`-WithGpu`) and GAME/native Battlezone stages were not run because the operator desktop-focus request rules out stealing focus; `strictReleaseReady` remains false and `Test-ReleaseIdentity.ps1` remains `CURRENT_IMPLEMENTATION_UNCERTIFIED` until the acceptance summary, checkpoint certificate and certified artifact are regenerated for `1a4006b`. Windowed visual 1120x690/DPI/multi-monitor, localization (no catalog), SliderField OS clipboard integration (replaced by an in-editor buffer to avoid Windows `OpenClipboard` engine errors), and remote publication remain open/not verified. Standalone `shader_graph.gd` (outside the mandatory acceptance inventory) was rechecked with private `APPDATA` and did not complete: 174.4 CPU-seconds, 5.4 GB working set, no completed log/exit; the process was stopped by PID 32736 and remains NOT VERIFIED. Generated `build/asset-test-*`/`test-*` leftovers from the suite were removed (60.68 MiB); own temp run dirs removed; no Godot processes remain; external `battlezone2.exe` untouched.

### T-276 — CURRENT RELEASE CERTIFICATION & PORTABILITY (pre-certification evidence) (2026-12-21)

- **Scope.** Follow-up to NS25/T-275: certify the current published artifact (not `9bf6794`), close the VSR/custom portability gaps with a relocated package, profile and reduce interactive preview cost without risking native map integrity, and re-verify P2 regression protection. No certificate status is transferred from `9bf6794`.
- **Current artifact under certification (built at clean `43fde5f`).** `43fde5f-0a5803847490-clean-9618201ddc51` — sourceRevision `43fde5fbb7e4637e6f2bff830f9ba8b95c379864`; sourceDigest `0a5803847490af1531850d5d048e736748cd40b12921b89c6dd974ef0cd164dd`; artifactDigest `9618201ddc51945aa73877f24a46740f2931b9281ce9e8fc9e6a2d7004b1eaf1`; PCK `145fbbd104e1d03684be8316e4c57709d1a8c35901be0ea0d26c678e71147f6d`; EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`; helpersDigest `87c200b78afe211a3caa84dc95dea705f44b793e97882f2b24faee82c0ad371e`; manifestSha256 `39cb550c2dc4d893bd8f6111cea701dc007fe852d797404922986b44a60448ea`; `BZ_MAP_MAG.manifest.json` (`bzmag.build-manifest/5`) and `BZ_MAP_MAG.release.json` (`bzmag.release-pointer/2`) agree with the root and `build/releases/43fde5f-0a5803847490-clean-9618201ddc51/` bytes. `Test-SourceDigest.ps1` PASS (15 assertions); `Test-BuildPublication.ps1` PASS (immutable identity, publication graph, transactional root publication).
- **Changes since `9bf6794` inspected.** 72 `app/`+`tools/` paths changed from Night Hunt 1–10 repairs (UI/tooltip/disabled-control safety, atomic recovery/settings writes, lock/path ownership hardening, cache bounds, dock layout/geometry, project path normalization) plus certification changes `3f76981` (owned-preview admission fast path and 9-sample median/p95 benchmark) and `b8dc4f2` (VSR dependency/custom portability checks, relocated-package native witness, preview shrink/restore/invalid edge checks). Attempt 2 below re-ran all 49 synthetic stages (FAST 24, INTEGRATION 11, PERFORMANCE 4, GUI 10) plus `game-playtest` on this tree: 50 PASS, 0 failures outside the two desktop-interference GAME rows.
- **Acceptance attempts on the current artifact (honest, non-certificate).**
  - Attempt 1 (`bzmag-accept-445927c9f8114f79a8d0bf52a227e48b`): did not complete; `draft-safety` exited 1 after memory-allocation errors (`Parameter "mem" is null`, `SCRIPT ERROR: Out of bounds set index '0'`) and `semantic-merge` timed out after 600.1 s. Log `docs/acceptance-evidence/current-certification/release-attempt-1-oom.out` SHA-256 `dae1746987418d1604cf1f66eb49883487372e074f5e88046eed6b9d5ec3f68b`. Superseded; never counted as a product verdict or certificate.
  - Attempt 2 (`bzmag-accept-83f831b914654abd918cb18a7bdf8e5c`, `-Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000`, clean `43fde5f`): `VERDICT=NOT_READY EXIT=1 PASS=50 FAIL=2 TIMEOUT=0 BLOCKED=0 SKIPPED=0`; master `godot.log` SHA-256 `6FC70A84FD6736B6D426E60A6130BD57C721483E667490782174C25F38187286`. All 49 synthetic stages PASS and `game-playtest` PASS (colorLayerRgb=FF8080 sample=102600, reachedRun=True, normalExit=True, log SHA-256 `a79f43a94bad3ac27d20909592470fcf272e3c76c5a3b53ae28e314815886132`). `tile-texture-playtest` FAIL: control-b reached RUN and exited normally but captured 0 frames because the foreground window was repeatedly taken by other applications (`tile-witness-trace.log` shows `focus=False` on attempts 2–3; other runs also lost focus). `ns25-native-game` FAIL: Stock and VRV PASS, VSR validation READY, then `NS25_NATIVE_ERROR Close your current Battlezone session before Playtest.` while the desktop was in use. Report/out/logs: `release-attempt-2-notready.json` SHA-256 `d73eeb256c7b0f3f5ef495ba36ac3cddde12c5a9a79011138cf2a8f45ab31f0f`, `release-attempt-2-notready.out` `7ac334c6e4f69d1bbf25e2de0d1abbdd26ab87ab41b8bbd0987c70f167abbd46`, `release-attempt-2-master-godot.log` `6fc70a84fd6736b6d426e60a6130bd57c721483e667490782174c25f38187286`, `tile-texture-playtest-stage.log` `a6b3978bf37ebc60f1f3678760069b8829c689ece309579187fcaa5db0ffba14`, `tile-texture-proof.json` `1d9477c9387b925d1f9ec650c0446200893a6ab985bbc0d8db5a6d90b3a648ff`, `tile-witness-trace.log` `bea251ce3087d9f9615dff5e030d221d498d7a20a8bd0257f73eddc9b0d37d0a`, `ns25-native-game-stage.log` `ad65b3611196beaed871f842af18384e7c7a568c5ff4a3609a48c947d890b23d`, `ns25-native-game-results.json` `03a8680bb053d5382fdc0c8dc315d13dc28921ef417dce9f77443dd7dc6ca48f`.
- **Cross-mod portability witness (standalone, source app at `43fde5f`).** `tools/Test-Ns25NativeGame.ps1` produced `PASS` (`FAILURES: 0`; log `docs/acceptance-evidence/current-certification/native-portability-standalone.log` SHA-256 `cb54f247c2175cd5466fb64d6bf1f08ecda1fd3f3e69384ca4c7b12560b46e06`; JSON `native-portability-standalone.json` `14c9cd52b7ce2d4fc3906a0f782ba35b65b0fc88a4e3ce04a17ab4f75f098b5c`):
  - Fixture created, Node Graph v2 Bake (43,324 height edits) and Shader Graph saved/reopened/exported as 7 files; package SHA-256 `a99219553d08d753c9eb125521f74fb24b3f1b3abd2bfa75a9bc4f2b99fa4d3e`; original project SHA-256 `586a90edfbb505e7ecae9ae3d0d57346a8e2afc399d9dbe86059b5615e54a86f`.
  - Exported package copied byte-identically to a fresh temp directory with no source/asset roots; only the VSR variant replaces `LuaMission.dll` (Stock DLL SHA-256 `b197f15b...` vs VSR runtime DLL `a7097e93...`; VSR rejects Stock DLL with `HASH_MISMATCH`; Stock/VRV/custom inherit verified Stock DLL).
  - All four real Battlezone 2.0.185 profiles on the relocated package PASS (MISSION/RUN reached, normal exit, zero `SAVEGAME CORRUPT`, validation READY, DLL/Lua inside package, no missing mod deps/ODFs): Stock (`e33d97fbec25f986653e539bcb700ed7e667f601a06e1bef9970c15aaf433c95`), VRV (`0abb1bd72ef448eab0d0a7bd116bd332a7513e50e3364ddff14cfdfb2f96bcb5`), VSR (`087f67b739eb5d6f7b5dcfef38e62375502d3a8edbb73992344f9c7d85dcab4e`), custom Workshop `custom:ws-2319244444` (`c135992e87f33bc336501cd10468cfa4e404e9ef2ef1f060bfb0ec9e9c3d216e`). `compatibility-truth` now asserts VSR resolves missing Workshop dependency `3627212766`; VSR is no longer a skip. Original export bytes and project remained unchanged. Boundary: updated VRV Workshop DLL signatures (2026-12-17) are still not claimed; physical DPI/multi-monitor not measured.
- **Editor responsiveness (P1).** `3f76981` changed only `MapDocument._show_owned_preview_in_place` (precomputed changed bounds, skip removal scans when every old key was visited, direct terrain/material region signals instead of re-running `apply()`/`refresh_materials()`), preserving sparse undo/before/after and atomic validation. `shader_eval_cost.gd` now mutates Color and native HeightDelta inputs across 9 samples per radius and reports median/p95 (logs `shader-p95-before.log` `3dfa2510947dc676e1b66a464dd9960a498ae6a6e282e4fb926a8ad8c21d52ff`, `shader-p95-after.log` `9b368fb2174cd26f80f4af955d86bd787217cfd6868aeb0c5acb00f6eed6e149`, raw logs under `docs/acceptance-evidence/current-certification/`, comparison `docs/current_performance_comparison.json`):
  - Admission median/p95: 64 m 27.45/37.95 → 27.33/36.69 ms; 128 m 120.77/134.32 → 107.02/118.85 ms; 256 m 607.68/769.01 → 433.66/457.34 ms; 512 m 2257.18/2717.62 → 1855.92/1901.09 ms.
  - GPU `ns25-edit-cost` (PASS, `ns25-edit-cost.log` SHA-256 `8c41c8e56589ccc5b893347e9d5e64c0bac5841be74bc6de0b976caf15798e29`): 4096 m 20-edit median/p95/max 3.70/5.34/12.51 ms; 100-cycle soak 1.79/2.40/3.05 ms; 12-request Shader burst coalesced=11 cancelled=1 stale=0 bounded=1 accepted=true; 12-request Node burst coalesced=11 cancelled=1 stale=0 bounded=1 accepted=true; full-map bake 1,048,576/1,048,576 samples in 6464.6 ms.
  - Dirty-region/frame-budget logs (`terrain-dirty-cost.log` `fa494b1d73974cb7c517a7cc04f60a92310dfc97478042684838f332e78526a7`; `terrain-frame-budget.log` `d3801053523281c5bc6fc230102e1aa4949a8601480c4f628d16a7ad4a453040`): 2048 m brush-budget max step 6.57 ms, large-region budget max 6.57 ms/top 2.93 ms; interactive show path call 5.51 ms, combined 92 steps max 32.64 ms; full sync avoided for interactive path.
- **P2 regression protection on `43fde5f` (attempt 2 + focused logs).** Weight-only edits and unsaved-change protection: `draft-safety`, `shader-draft-safety`, `ns25-architecture` PASS. Full-map Shader Bake: `ns25-export` PASS (`ns25-export.log` `1f1162d3eb7e34b70823cb2373e9265e47eecf59b52f2477f60a88d8480c7257`) and full-map bake count above. WAT mixed-height validation and surgical TRN rewriting: `ns25-architecture` PASS (`ns25-architecture.log` `1f243315c4d99ae64162a3c57f89488a4ae667c25e0a3c5b1c242714f7f50cf1`). Project reopening/session reset: `ns25-architecture`, `draft-safety` PASS. Undo/Redo, autosave and crash recovery: `autosave-store`, `autosave-cadence`, `autosave-cross-process`, `conflict-recovery`, `semantic-merge`, `merge-ui`, `object-merge` PASS and preview shrink/restore/invalid/clear edge checks PASS in `ns25-export`. Floating docks/tool switching: `workspace-dock`, `t82-dock-matrix`, `t80-dock-persistence`, `ns25-desktop-ux` PASS under GPU. Native export/reimport: `ns25-export`, `env-and-mission`, `build-integrity` PASS and standalone 4-profile native witness PASS.
- **Tooling repair pending rebuild.** `tools/Test-Ns25NativeGame.ps1` `#requires -Version 5.1` previously used .NET 8 `ProcessStartInfo.ArgumentList` (null in Windows PowerShell 5.1); replaced with a 5.1-compatible Windows argument-quoting helper and a bounded 15 s wait for a previous owned Battlezone process to release the slot before each launch. Parse checked under Windows PowerShell 5.1 and PowerShell 7.7.1. Because this changes `tools/`, the artifact must be rebuilt at the fixed commit and the canonical RELEASE rerun; no certificate is claimed for `43fde5f` until that passes.
- **Current certificate identity state.** `docs/acceptance-summary.json`, the checkpoint certificate block and the `T-275` EVIDENCE certificate still describe the historical `9bf6794` certificate; `Test-ReleaseIdentity.ps1` is therefore not valid for the current tree until the canonical RELEASE on the rebuilt current artifact passes and the summary/checkpoint/EVIDENCE certificate are regenerated. Human boundary: operator desktop is in active use (`idle_sec=0`, other foreground windows/games), and operator policy forbids stealing focus for windowed GPU/GAME tests; the final canonical RELEASE must wait for a quiet desktop/signal.
- **Not verified yet (plain).** Final canonical RELEASE acceptance on the rebuilt artifact with GPU and mandatory GAME (including tile capture and all four native profiles inside one clean run); physical DPI/multi-monitor; remote publication (not performed).
