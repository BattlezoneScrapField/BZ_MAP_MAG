# Root-cause research — Night Hunt 7/10 (The stranger's eyes)

## Failure mechanisms and why they happened

The headless product runs, narrow reproductions and failed checks exposed concrete
source mechanisms rather than cosmetic symptoms:

1. **No-document actions could crash or stay silent.** Menu callbacks reached
   `MoveObject.set_active()` while `document == null`; `move_object.gd:73`
   dereferenced `top.move_objects` on `Nil` (`Invalid assignment ... Nil`).
   `editor.gd:3631` now provides `_require_document()` refusals, `editor.gd:334`
   records document-only menu entries so `sync_actions()` disables them with
   tooltips, and `move_object.gd:73` is null-safe.
2. **Stale refusal tooltips.** `editor.gd:3610` `_disabled_reason()` overwrote
   `tooltip_text` with a refusal and had no original tooltip store, so enabled
   actions kept "Open a map first...". `_action_base_tooltips` now records base
   tooltips and restores them when an action becomes available.
3. **Boot status overwritten.** `editor.gd:3328` `set_wire_grid_step(...)` calls
   `report()`; `_ready` called it for the saved value and replaced `Ready` with
   "Wireframe grid density: static 8 m...". The `announce` flag lets `_ready`
   restore the saved step silently.
4. **Empty Recover Autosave button looked live.** `editor.gd:7256`
   `_refresh_recovery_affordance()` left the button enabled at zero slots and
   `recover_autosaves()` only reported nothing. It is now disabled, labelled
   "No Autosaves Yet" with a reason tooltip, and the zero-slot report explains
   automatic autosave.
5. **Duplicated palette shortcuts.** `palette_strip.gd:152` and
   `palette_manager.gd:433` always appended ` (shortcut)` even when the base
   tooltip already contained it; suffix is appended only when absent.
6. **Disabled controls had no reason and Layers was uninitialised at boot.**
   Panels changed `.disabled` without updating tooltips; `LayersPanel._ready`
   never called `refresh()`. Base-tooltip/reason helpers were added across
   Attributes, Tools, Textures, Object Browser, Environment/Mission Studio, New
   Map and Layers (`layers_panel.gd:493,535,1185`), including a boot `refresh()`.
7. **Font 24 expanded the editor past 1120x690.** HBox top/tool strips,
   non-scrolling tab content and disabled scroll modes propagated large minimum
   widths/heights (margin reached 1169x940 for Textures, 1353x1049 for Object
   Browser, 1286x1049 for Settings; narrow base measured 1859x751). Flow bars,
   auto-scroll wrappers for Object Browser/Textures and wrapping rows fixed the
   mechanism.
8. **Layers panel overflowed the 160 px dock.** Long checkbox/label text and
   HBox rows gave `layers_panel.gd` a 346 px minimum width; the scrolled child
   rectangle crossed the 3D viewport in `interaction_audit`. HFlow rows, shorter
   text and clipped section headers reduced it to 148 px.
9. **Collapsible headers were a keyboard trap.** `collapsible_section.gd:28`
   used `FOCUS_NONE`; changed to `FOCUS_ALL` and clipped ellipsis headers.
10. **Height history was misclassified as material history.**
    `HistoryClassifier.domain()` (`history_classifier.gd:60-68`) returned
    `terrain_material` for any `"materials"` key, but normal height edits
    produced by `MapDocument` attach empty `materials: {}`
    (`map_document.gd:4156`). The empty dictionary now falls through to
    `is_terrain_height()`; populated dictionaries remain `terrain_material`.
11. **Node Studio overflowed at font 24 under NODES (caught by narrow repro on
    the first fixed tree).** `v2_hint` min width 875, `v2_type_select` min width
    478 and vertically wrapping action/v2 HFlow bars (151+179 px) gave
    `NodeStudio` min height 558 and root min 962. One-row horizontal scroll
    wrappers around HBox bars, a clipped selector, a flow channel row and a
    one-line hint with full tooltip reduced studio min to 220 and root to 624
    <= 682 (`node_studio.gd:113,142,203,250`).

## Narrow reproduction

The broad narrow script is `docs/acceptance-evidence/nh7-quality/narrow_repro.gd`
(SHA-256 `a80265d213b3d0f590ab8c7fac222fa149d0b3659588d2daa800649b82be7ae9`).
It was copied to `app/tests/nh7_narrow_repro.gd` in each tree for the run.

```text
Godot_v4.7.2-stable_win64.exe --headless --path <tree>/app \
  --log-file <log> --script res://tests/nh7_narrow_repro.gd -- \
  map_references/Brave Lil Toaster/braveliltoaster.bzn <scratch>
```

Observed output on base `18feead` (`narrow-prefix.log`, SHA-256
`a1b04d35762ecd09a50abae27cd248913a8085ea3b12fd74a4272883e1ad5841`):

```text
FAIL: empty materials height transaction classifies as terrain_height
FAIL: boot status is not overwritten by wire-grid report: Wireframe grid density: static 8 m (fixed across zoom).
FAIL: boot Layers panel explains disabled Add before a map opens
FAIL: boot Object Attributes explains disabled rotation before selection
FAIL: blocked Create Map puts the reason on the disabled button
FAIL: font 24 Textures stays inside 1120x690 editor ([P: (0.0, 0.0), S: (1859.0, 751.0)] vs [P: (0.0, 0.0), S: (1120.0, 690.0)])
NH7_NARROW_REPRO: FAIL
FAILURES: 6
```

Fixed tree `eb14f45` (`narrow-fixed.log`, SHA-256
`4979f648c8848bef5b6bb39fdabf40018f47de878c6221f28686f1c44d9c51b2`):

```text
PASS: scratch settings saved
PASS: empty materials height transaction classifies as terrain_height
PASS: populated materials classifies as terrain_material
PASS: boot status is not overwritten by wire-grid report: Ready
PASS: boot Layers panel explains disabled Add before a map opens
PASS: boot Object Attributes explains disabled rotation before selection
PASS: blocked Create Map puts the reason on the disabled button
PASS: Brave fixture opens
PASS: Layers panel fits inside the left dock ((148.0, 1112.0) <= (160.0, 420.0))
PASS: font 24 Textures stays inside 1120x690 editor ([P: (0.0, 0.0), S: (1120.0, 690.0)] vs [P: (0.0, 0.0), S: (1120.0, 690.0)])
NH7_NARROW_REPRO: PASS
FAILURES: 0
```

Single-defect escalation `docs/acceptance-evidence/nh7-quality/narrow_single.gd`
(SHA-256 `a3dbe489c74961e408d0287e60255729d5b24ca733b2a9a57641f7b2cac4838a`)
isolates `HistoryClassifier.domain` with no editor boot:

```text
base 18feead: DOMAIN=terrain_material; FAIL: empty materials height transaction got terrain_material   (exit 1)
fixed eb14f45: DOMAIN=terrain_height; PASS: empty materials height transaction is terrain_height       (exit 0)
```

## Regression protection

- `app/tests/stranger_eyes.gd` (50 PASS checks) locks first-run, menu, tooltip,
  disabled-reason, keyboard-focus and 1120x690 font-24 layout behavior,
  including the Node Graph workspace.
- `interaction_audit.gd` (19 scenarios), `layer_history.gd`, `ns24_node_graph_v2.gd`,
  `node_studio_ux.gd`, `node_onboarding.gd`, `workspace_dock.gd` and canonical
  `Test-Terrain.ps1` (exit 0, three `FAILURES: 0`) all pass on final tree.
- Every evidence log and hash is indexed in `docs/nh7_quality_evidence.json`
  (24 entries, 0 mismatches) and committed under
  `docs/acceptance-evidence/nh7-quality/`.

## Stage 8 prosecution (2026-12-20)

A mutation wave in scratch copies (`V:/_TEMP_/nh8/`) turned against the
Stage 7 claims and older lock/idle claims:

- **Surviving mutant m9 (test gap).** Reverting the null guard in
  `app/tools/move_object.gd` produced 0 failures in the Stage 7 test because
  `editor._toggle_move_objects()` returned at `_require_document()` before
  reaching `MoveObject.set_active()`. Root cause: the test exercised the
  editor guard, not the method's own contract. Added a direct
  `editor.object_tool.set_active(true)` assertion; the mutant now fails with
  `Invalid assignment ... move_objects ... Nil` and the check remains green.
- **Clipped headers without a full-title tooltip.** Stage 7 clipped
  `CollapsibleSection` headers with ellipsis but did not keep the full caption
  discoverable; `header_button.tooltip_text = caption` was added and pinned.
- **14 disabled controls with empty tooltips across five surfaces.**
  Scans found Sound Editor Apply/Duplicate (2), Merge dialog
  Previous/Next/Local/External (4), Target Profile Analyze/Convert/Switch and
  Mods Stock Toggle (3), Node Studio Bake/Discard/Undo V2/Redo V2 (4), and
  Shader Studio Delete Node (1). Each received a base description and a
  state-specific reason via `_set_tip_state`; final scans are `missing=0`.
- **Shader Graph font-24 overflow.** The new Shader layout check failed with
  `MarginContainer ... S: (1120.0, 792.0)` because the HFlow Shader toolbar
  wrapped to 237 px. A one-row horizontal ScrollContainer + HBox reduced it
  inside 1120x690 (same containment mechanism as Node Studio).
- **Older done claims tested:** mutating `Snapshots._owned_target_lock_shape`
  to return true kills `locks_and_doors.gd` (2 failures, deleted foreign lock
  files); mutating `Editor._has_live_frame_work` to return true kills
  `runtime_responsiveness.gd` (4 failures, idle policy). All 15 mutants were
  killed after the repairs (m9 initially survived, then killed by m9b).

## Stage 9 artifact road (2026-12-20/21)

- Clean checkout `-RequireClean` failed because Godot import generated
  untracked `app/tests/locks_and_doors.gd.uid` and `stranger_eyes.gd.uid`;
  they were missing from git (`984bce6` tracks both). A dead `py -3.11`
  launcher produced terminating PS 5.1 NativeCommandError during Python
  candidate probing in `Build-Desktop.ps1`; `Get-BzmagWorkingPython` now
  probes candidates under `Continue` (`90076fc`).
- Startup settings churn: `editor.gd` called `apply_camera_profile(..., false)`
  which unconditionally called `save_camera_settings()`, rewriting
  `editor.cfg` on every start with identical bytes/new mtime. `persist=false`
  is passed on the read-only startup load; explicit camera changes still save.
  `camera_views.gd` regression asserts a missing settings file is not created
  and existing bytes/unknown sections are preserved; RED on old code
  `FAILURES: 1`, GREEN after `FAILURES: 0`.
- Build/acceptance headless smoke starts previously ran the packaged artifact
  against the operator's live `APPDATA` (build smoke moved live `editor.cfg`
  mtime); both now set a private `APPDATA` and use a bounded 30 s timeout with
  PID-scoped cleanup.
- `Test-ReleaseStore.ps1` barrier child used `powershell.exe` (5.1) even when
  the oracle ran under pwsh 7; the child inherited PS7 `PSModulePath`, failed
  loading `Microsoft.PowerShell.Security` (`Get-Acl`) and exited with
  `SHARED_LOCK_UNAVAILABLE` before the barrier. It now runs the current host
  executable and passes under both hosts (`ec6168a`).

## Stage 10 hostile release review (2026-12-21)

Strict review of the complete Night Hunt diff (`53c0d49..93ce565`) found and
repaired documentation/test-contract gaps, with no product `app/` code change:
README now states that optional 1196 conversion via `tools/bzn_compat.py`
requires Python 3 and that persisted settings are written by explicit
settings/camera actions; README/ARCHITECTURE corrected "11 editing tools" to
the actual 13 listed tools; ORACLE_REGISTRY corrected from stale 91/34 counts
to 100 app test scripts and 37 PowerShell runners (night start 97/35), adding
the new lock/stage/stranger/lifecycle oracles; ENGINE_LIMITATIONS documents
the SliderField in-editor Copy/Paste buffer trade-off (OS DisplayServer
clipboard produced Windows `OpenClipboard` engine errors under focus races)
and the known `--quit` teardown log policy; docs/EVIDENCE and quality_evidence
correct the Stage 9 build claim (Windows PowerShell 5.1 clean build was at
`e1d3beb`, same app sourceDigest `660e36...`; final `1a4006b` built under
PowerShell 7.7.1). `Test-ArtifactLifecycle.ps1` log checker was tightened from
only SCRIPT ERROR/Parse Error matching to rejecting any line outside the known
Godot `--quit` teardown set, and rerun 29/29.
