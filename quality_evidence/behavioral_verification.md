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
