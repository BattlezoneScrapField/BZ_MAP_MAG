# Implementation evidence — Night Hunt 7/10

Commits:
- `954f7c49d3819b865332b9b4456e676cda809ea5` `fix(nh7): repair stranger-view UI reasons, layout and history domain` (20 files, 1032 insertions; adds `app/tests/stranger_eyes.gd`).
- `ddba05be1159b752c899202e1d016bdde5bbefb3` `docs(nh7): register stranger-eyes stage and record Stage 7 proofs`.
- `eb14f45de6f6c744227ceb55854e60a6b57e6712` `fix(nh7): keep Node Graph workspace inside the large-font window`.
- `4954a0032a1dbe4a3dbc18565998233271656d81`, `51b9a45` quality evidence, logs and single-defect narrow reproduction.

Changed implementation:
- `app/editor.gd`: `_menu_entries` document gating, `_require_document`, `_action_base_tooltips` restoration, silent `set_wire_grid_step` boot, empty autosave state/tooltip, HFlow top/tool bars, AUTO scroll containers.
- `app/tools/move_object.gd`: null-safe `set_active`.
- `app/tools/object_browser.gd`, `textures_panel.gd`, `environment_studio.gd`, `mission_studio.gd`, `new_map_wizard.gd`: panel scroll wrappers, base tooltips and disabled reasons.
- `app/ui/layers_panel.gd`: boot `refresh()`, HFlow rows, shorter labels, base tooltip/reason helpers for stack/sculpt/color/shader controls.
- `app/ui/object_attributes_panel.gd`, `tools_panel.gd`: action/control reasons and restoration.
- `app/ui/collapsible_section.gd`: `FOCUS_ALL`, clipped ellipsis header.
- `app/ui/palette_strip.gd`, `palette_manager.gd`: shortcut suffix deduplication.
- `app/core/history_classifier.gd`: empty `materials` falls through to `terrain_height`.
- `app/nodes/node_studio.gd`: horizontal scroll action/v2 bars, clipped selector, flow channel row, compact output hint.
- `app/tests/stranger_eyes.gd`: new 50-check headless GUI test stage.
- `tools/Test-Acceptance.ps1`, `tools/Acceptance-Verdict.ps1`, `tools/Test-AcceptanceVerdict.ps1`: `stranger-eyes` GUI stage; GUI 8, RELEASE required 49, known 52, verdict 157 assertions.

All files and evidence hashes are in `docs/nh7_quality_evidence.json`
(`implementation_details`, `evidence_index` 24 entries / 0 mismatches);
raw logs are committed under `docs/acceptance-evidence/nh7-quality/`.

## Stage 8 implementation (commit a8a759d)

- `app/tests/stranger_eyes.gd`: direct `MoveObject.set_active` no-document
  check; full-title tooltip check for collapsible headers; disabled-reason
  checks for Target Profile/Mods, Sound Editor, Merge dialog, Node Studio and
  Shader Studio; Shader Graph font-24 layout check (60 PASS total).
- `app/ui/collapsible_section.gd`: header tooltip = full caption.
- `app/tools/sound_editor.gd`, `app/tools/target_profile_dialog.gd`,
  `app/ui/merge_dialog.gd`, `app/nodes/node_studio.gd`,
  `app/nodes/shader_graph_studio.gd`: base tooltips + `_set_tip_state` reasons
  for every observed disabled control; Node Studio `_update_v2_undo_buttons`,
  draft discard, preview/evaluate/invalidate/bake transitions restored.
- `app/nodes/shader_graph_studio.gd`: one-row horizontal ScrollContainer + HBox
  for the Shader Graph toolbar at font 24.
- Commit `a8a759d` (7 files, 146 insertions / 32 deletions); mutation and test
  logs under `V:/_TEMP_/nh8/`.

## Stage 9 implementation (commits 984bce6..be28cfd)

- `984bce6`: tracked generated `.uid` sidecars for `locks_and_doors.gd` and
  `stranger_eyes.gd`.
- `90076fc`: startup `apply_camera_profile(..., persist=false)` in
  `app/editor.gd`; `camera_views.gd` startup-settings regressions;
  `Build-Desktop.ps1` safe Python probe; `Test-Acceptance.ps1` smoke profile.
- `7f2cbfb`: bounded 30 s smoke waits with PID-scoped kill in
  `Build-Desktop.ps1` and `Test-Acceptance.ps1`.
- `e1d3beb`/`4539404`: `tools/Test-ArtifactLifecycle.ps1` portable install →
  real-settings upgrade → start → packaged PLGR validator → uninstall oracle.
- `ec6168a`: `Test-ReleaseStore.ps1` launches barrier child with current host.
- `1a4006b`: README dependencies/install/upgrade/uninstall/user-data,
  CHANGELOG Night Hunt 7–9, ARCHITECTURE portable layout, ENGINE_LIMITATIONS
  `--quit` teardown note, ORACLE_REGISTRY 34-runner inventory.
- `18b7c7c`/`be28cfd`: docs/EVIDENCE Stage 9 block and 17 evidence logs under
  `docs/acceptance-evidence/nh9/` (artifact lifecycle, builds, tests, cleanup).
- Clean artifact `1a4006b-660e36bfef40-clean-aae71e60ee55` deployed to root
  `BZ_MAP_MAG.exe/.pck/.manifest.json/.release.json` and immutable
  `build/releases/1a4006b-...`.

## Stage 10 implementation (review corrections, no app code)

- `tools/Test-ArtifactLifecycle.ps1`: strict artifact log allow-list (only
  engine header and known `--quit` RID/ObjectDB/resource teardown lines;
  unexpected lines fail) and clearer assertion labels.
- `README.md`: Python 3 required for optional 1196 `bzn_compat.py` conversion;
  explicit settings/camera actions persist settings; 13 editing tools.
- `docs/ARCHITECTURE.md`: 13 editing tools; portable layout wording.
- `docs/ENGINE_LIMITATIONS.md`: SliderField in-editor clipboard trade-off;
  tightened `--quit` log policy.
- `docs/ORACLE_REGISTRY.md`: 100 app test scripts / 37 PowerShell runners,
  added locks_and_doors / Test-LocksAndDoors / stage_hold_child /
  Test-ArtifactLifecycle / Test-ReleaseStore host entry.
- `docs/EVIDENCE.md`: Stage 9 PowerShell-version correction and Stage 10
  review/full-suite/artifact-road evidence; `docs/acceptance-evidence/nh10/`
  contains integration log, acceptance report, master godot.log and final
  artifact lifecycle log.
