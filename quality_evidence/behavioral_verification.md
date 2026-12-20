# Behavioral verification — Night Hunt 7/10

All runs are real Godot 4.7.2 headless executions on final tree `eb14f45`;
all created processes were ours and stopped. Deferred windowed GPU visual
re-check, physical DPI/multi-monitor and Battlezone/RELEASE launch remain
explicitly NOT VERIFIED/BLOCKED due the operator desktop-focus request.

| Check | Result | Evidence |
|---|---|---|
| `app/tests/stranger_eyes.gd` | 50 PASS; `FAILURES: 0` | `docs/acceptance-evidence/nh7-quality/stranger-eyes.log` SHA-256 `2b263ebca14ab4db2bf6bffb867ff15eab9c4e0455114889bc7764a826c6d125` |
| `Test-Terrain.ps1` | exit 0; three `FAILURES: 0` | `terrain.log` `02937e8a8c50cea8734ef2728ff05130a3876996ce304db66f3834135d5cc9d3`; terrain `51b3f794...`, layout `a6ee4fdf...`, autosave `2394f0f0...` |
| `interaction_audit.gd` | 19 scenarios; `FAILURES: 0` | `interaction-audit.log` `4ccac31d...` |
| `workspace_dock.gd` | `FAILURES: 0` | `workspace-dock.log` `650e576c...` |
| `layer_history.gd` | `FAILURES: 0` | `layer-history.log` `2531e1ec...` |
| `ns24_node_graph_v2.gd`, `node_studio_ux.gd`, `node_onboarding.gd` | all `FAILURES: 0` | `ns24-node-graph-v2.log`, `node-studio-ux.log`, `node-onboarding.log` |
| `Test-AcceptanceVerdict.ps1` | PASS 157 assertions | `verdict.log` `687ac88f...` |
| `Test-AcceptanceGraphics.ps1` | PASS 25 assertions | `graphics.log` `23c05bb6...` |
| `Test-ReleaseIdentity-Fixtures.ps1` | PASS 54 assertions | `release-identity-fixtures.log` `c99e94bf...` |
| disabled-control scan | Layers missing 14 -> 0 on 11 surfaces | `disabled-controls-prefix.log` `a2ed2542...` vs `disabled-controls-final.log` `f4feb1a4...` |
| Layers width | 346 > 160 -> 148 <= 160 | `layers-width-prefix.log` `9c200112...` vs `layers-width-final.log` `cbb4a53a...` |
| narrow repro (6 checks) | base `18feead` 6 failures -> fixed `eb14f45` 0 | `narrow-prefix.log` `a1b04d35...`, `narrow-fixed.log` `4979f648...` |
| narrow single defect | base `DOMAIN=terrain_material` exit 1 -> fixed `DOMAIN=terrain_height` exit 0 | `narrow-single-prefix.log` `e65b49ca...`, `narrow-single-fixed.log` `270af745...` |

Additional focused suites green: `palette_manager`, `object_groups`,
`t80_dock_persistence`, `gui_journey`, `ns25_desktop_ux`, `t80_ui_and_ux`,
`t82_dock_matrix`, `object_authoring`, `env_and_mission`,
`t80_wire_static_geometry`, `t81_wire_progressive`, `layer_reversal`,
`shape_layers`, `unified_layers`, `mask_continuity`, `shape_solo_groups`,
`shape_blend`, `ns24_shader_draft_safety`, `ns25_architecture`.

## Stage 8 behavioral verification (headless source app)

- 15 mutation runs in scratch copies `V:/_TEMP_/nh8/`: m1–m8 and m10–m15
  killed by their owning tests; m9 `move_object_null` initially survived
  (FAILURES: 0), direct test added, m9b killed (FAILURES: 1 + old Nil script
  error).
- Broader disabled scans: prefix `disabled_extra_brave.log` sound=2/merge=4,
  `disabled_boot_extra.log` target-profile=2/mods=1, `disabled_centers.log`
  node-studio=4/shader-studio=1; final scans
  `disabled_extra_brave2.log`, `disabled_boot_extra2.log`,
  `disabled_centers3.log` all missing=0.
- Shader Graph font-24 red log `V:/_TEMP_/nh8/logs/current_stranger4.out`
  (1120x792) -> green `V:/_TEMP_/nh8/final2/stranger_eyes.log`
  (`6107f3ea...c5e762`, 60 PASS).
- Final Test-Terrain exit 0 three FAILURES: 0
  (`538873f7...ed0b3b`); merge_ui `06dc27d2...e995b`; workspace_dock
  `650e576c...bcbfb33`; locks_and_doors `868b9ca9...5a945a`;
  runtime_responsiveness `18f5b7e1...1db25`; ns24_node_graph_v2
  `d891a5aa...bd4c5`; node_studio_ux/node_onboarding/ns24_shader_draft_safety/
  shader_composition_audit all pass.
- `Test-SourceDigest.ps1` fails 1 assertion: packaged manifest `sourceDigest`
  8ff4c872... (buildRevision `d5d59e1-8ff4c872d436-clean-200a8fbce820`) vs
  live v1=40954ae3... / v2=79d214c3...; packaged artifact does not contain
  Stage 7/8 changes; clean rebuild/RELEASE deferred by operator desktop-focus
  request. Standalone shader_graph.gd printed FAILURES: 0 but exceeded the
  300 s process timeout on shutdown; not counted green.

## Stage 9 behavioral verification (artifact road, headless)

- Clean build passed under Windows PowerShell 5.1 at `e1d3beb` (same app
  sourceDigest `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`)
  and under PowerShell 7.7.1 for detached worktree of `1a4006b` with
  `-RequireClean -ToRoot`: artifact
  `1a4006b-660e36bfef40-clean-aae71e60ee55`, sourceDigest `660e36bf...`,
  pck `a9a32128...`, exe `ae29b51b...`, helpers `87c200b7...`, artifactDigest
  `aae71e60...`; live operator `editor.cfg` hash/mtime unchanged across build
  smoke.
- `tools/Test-ArtifactLifecycle.ps1` 29/29 PASS: older certified `9bf6794`
  installed with seeded camera/playtest/autosave/ui + `[upgrade_probe]` and
  autosave sentinel in private APPDATA → start exit 0 → values preserved →
  upgrade to `1a4006b` → EXE/PCK/helper hashes match manifest → start exit 0 →
  settings bytes AND mtime unchanged → packaged validator Stock 1192 PLGR
  `playtestStatus=READY` → uninstall removes app folder, settings/autosave
  remain → operator profile untouched. Log SHA-256
  `5b6d74ceaabe81ecb22748776551d151c11d36b0fe860d0a385b0359ccb0a6ae`.
- `camera_views.gd` red on pre-fix code (`FAILURES: 1`, `camera-views-red.out`
  SHA-256 `0a21e516...`), green after (`FAILURES: 0`, `camera-views-green.out`
  SHA-256 `952a2029...`); `Test-BuildProvenance.ps1` 10 assertions PASS;
  `Test-ReleaseStore.ps1` PASS under pwsh 7 and PS 5.1; `Test-SourceDigest.ps1`
  15 assertions PASS; `Test-BuildPublication.ps1` PASS; `Test-LaunchRoute.ps1`
  58 assertions; `Test-AcceptanceVerdict.ps1` 157; identity fixtures 54;
  `Test-Terrain.ps1` exit 0 with three `FAILURES: 0`; `stranger_eyes.gd`
  60 PASS; `BZ_MAP_MAG.cmd --dry-run` reports uncertified candidate `1a4006b`
  and certified route `9bf6794`.
- Cleanup: `Clean-Build -Apply` removed 312.52 MiB; legacy `build/ns17-ct` and
  `build/ns17-wm` 321 MiB removed; `Optimize-ReleaseStore -Apply` reclaimed
  534.41 MiB logical (store 443 MiB, 118 releases preserved as EVIDENCE-cited);
  `Clean-Releases -Keep 3` planned 0 deletions; own temp dirs/worktree removed;
  no Godot processes remain (external battlezone2 not ours, untouched).
- NOT VERIFIED/BLOCKED: canonical GPU/native RELEASE recertification not run
  under operator desktop-focus request; `Test-ReleaseIdentity.ps1` still reports
  `CURRENT_IMPLEMENTATION_UNCERTIFIED` until summary/checkpoint regenerated for
  this candidate; windowed visual/DPI/multi-monitor and Battlezone launch not
  run; no localization catalog; headless `--quit` RID/ObjectDB teardown lines
  match source Godot and exit 0 with no SCRIPT ERROR/Parse Error; remote
  publication pending.

## Stage 10 final review verification (headless, one full run)

- `tools/Test-Acceptance.ps1 -Level INTEGRATION` with private APPDATA, run
  `bzmag-accept-5c79359c0d6342e5a379b7ae57703f24`: `VERDICT=PASS_PARTIAL
  EXIT=0 PASS=45 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=7` (4 PERFORMANCE stages
  omitted for INTEGRATION level; 3 GAME stages opt-in skipped);
  profileComplete=true, strictReleaseReady=false, nativeVerification
  NOT_REQUESTED, artifactVerified=true, artifact
  `1a4006b-660e36bfef40-clean-aae71e60ee55`, sourceDigest `660e36bf...`,
  sourceRevision 93ce565 (docs/NIGHT_HUNT uncommitted during run);
  master `godot.log` SHA-256
  `605788abebc2e4090ff8c84cd9240106e82fa19bd6caa947353586e18fed4cc7`.
  Logs: `docs/acceptance-evidence/nh10/acceptance-integration.log`
  SHA-256 `25c5afb7...`; `acceptance-report.json` `3604efc4...`.
- Tightened `tools/Test-ArtifactLifecycle.ps1`: 29/29 PASS on final root
  artifact, log SHA-256 `5bfb9df3063522c5a16e21beddf6620c47bcc082014393bd96604c78c1540720`:
  older certified `9bf6794` installed with real seeded settings + unknown
  section in private APPDATA → upgrade to `1a4006b` → EXE/PCK/helpers hashes
  match → startup leaves editor.cfg bytes/mtime unchanged and log contains
  only expected output → packaged validator Stock 1192 PLGR READY → uninstall
  keeps settings/autosaves → operator profile untouched.
- Cleanup after run: `Clean-Build -Apply` removed `build/asset-test-*` and
  `build/test-*` (60.68 MiB); own acceptance temp dir and `V:/_TEMP_/nh10`
  removed; build contains only object-preview, releases, terrain_oracle;
  no Godot processes remain; external battlezone2 untouched.
- NOT VERIFIED/BLOCKED: canonical windowed GPU/PERFORMANCE/RELEASE and native
  GAME/Battlezone stages (operator desktop-focus request), strictReleaseReady
  false, Test-ReleaseIdentity CURRENT_IMPLEMENTATION_UNCERTIFIED until
  summary/checkpoint recertified, physical DPI/windowed visual, localization
  catalog (none), SliderField OS clipboard (in-editor buffer trade-off), remote
  publication pending; standalone `shader_graph.gd` recheck did not complete
  (174.4 CPU-seconds, 5.4 GB working set, no completed log/exit; stopped by
  PID 32736) and remains NOT VERIFIED outside the mandatory inventory.
