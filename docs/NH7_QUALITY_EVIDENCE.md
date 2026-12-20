# Night Hunt 7/10 — Quality Evidence (The stranger's eyes)

Machine-readable copy: `docs/nh7_quality_evidence.json`.
Committed raw evidence: `docs/acceptance-evidence/nh7-quality/`.
Night log (uncommitted as required): `NIGHT_HUNT.md`.

Objective: `cc all` closure of Night Hunt 7/10 for `BZ_MAP_MAG` — leave the
product working and the night log up to date (found, repaired, proof, still
open, first thing next stage), verified headlessly while the operator's desktop
focus is reserved.

Feature commits: `954f7c4` (UI/history/stage repairs, 20 files, adds
`app/tests/stranger_eyes.gd`), `ddba05b` (registry/evidence docs), `eb14f45`
(Node Studio large-font refinement + Node Graph witness). Base for the narrow
reproduction: `18feead7545c8ef08c3b0a0b0397555452315d67`. Fixed tree:
`eb14f45de6f6c744227ceb55854e60a6b57e6712`.

## Root-cause research

Every defect was traced to source and reproduced before/after; no issue was
written off as test noise.

| Defect | Mechanism found | Repair mechanism | Witness |
|---|---|---|---|
| No-document actions silent / MoveObject crash | Menu callbacks could reach `MoveObject.set_active` with `document == null`; `top.move_objects` on `Nil` raised `Invalid assignment ... Nil` | `_require_document()` refusals with next step; document-only menu entries disabled with tooltip via `_menu_entries`; null-safe `set_active` resets drag state | `stranger-eyes.log`; `.gd` guards |
| Stale refusal tooltips | `_disabled_reason` overwrote `tooltip_text` with no original value to restore | `_action_base_tooltips` stores base tooltip and restores on enable; same helper pattern on panels | `stranger-eyes.log` pre/post-open assertions |
| Boot status overwritten | `_ready` called `set_wire_grid_step(saved, false)` which reported saved density | `set_wire_grid_step(..., announce=false)` used at boot | `narrow-prefix.log` FAIL vs `narrow-fixed.log` PASS |
| Empty Recover Autosave button | Button enabled with zero slots; command only reported no slots | Disabled "No Autosaves Yet" with tooltip; zero-slot report explains automatic autosave | `stranger-eyes.log` first-run assertion |
| Palette duplicate shortcut | Strip/manager appended shortcut even when base tooltip already had it | Append only when `not base_tip.contains(sc)` | `stranger-eyes.log` tooltip assertion |
| Disabled controls lack reasons; empty Layers tab | Panels changed `.disabled` only; `LayersPanel._ready` never called `refresh()` | `_set_tip_state` / `_set_action_enabled` with base metadata and reasons; Layers boot `refresh()` | `disabled-controls-prefix.log` (missing=14) vs `disabled-controls-final.log` (missing=0 across 11 surfaces) |
| 1120x690 font-24 overflow | HBox top/tool strips and non-scrolling tab content propagated huge minimums (margin 1169x940 / 1353x1049 / 1286x1049; narrow base 1859x751) | HFlow outer bars/palette rows; auto-scroll wrappers for Object Browser/Textures; wrapping rows/ellipsis; horizontal AUTO inspector scroll | `stranger-eyes.log` 7-surface layout matrix; `narrow-fixed.log` |
| Layers overflowed left dock/3D | Panel min width 346 px in 160 px dock from long text + HBox mask/opacity rows | HFlow rows, shorter checkbox text, label wrap, clipped section headers; measured 148 px <= 160 px | `layers-width-prefix.log` (346>160) vs `layers-width-final.log` (148<=160); `interaction-audit.log` PASS |
| Collapsible headers keyboard trap | `header_button.focus_mode = FOCUS_NONE` | `FOCUS_ALL` | `stranger-eyes.log` focus assertion |
| Height history misclassified | `HistoryClassifier.domain` matched empty `"materials": {}` on every height edit before height branch | Skip empty `materials` Dictionary, fall through to `is_terrain_height`; populated materials stay `terrain_material` | `layer-history.log`; narrow prefix/fixed |
| Node Graph font-24 overflow (refinement) | `v2_hint` min 875 px, `v2_type_select` min 478 px, wrapped bars 151+179 px -> studio min height 558, root min 962/932 | One-row horizontal scroll wrappers around action/v2 bars, clipped selector, flow channel row, compact one-line hint with full tooltip; studio min 220, root min 624 <= 682 | First narrow repro failure; `narrow-fixed.log`; `ns24-node-graph-v2.log`, `node-studio-ux.log`, `node-onboarding.log` PASS |

## Narrow reproduction (base vs fixed)

Script: `docs/acceptance-evidence/nh7-quality/narrow_repro.gd`
(SHA-256 `a80265d213b3d0f590ab8c7fac222fa149d0b3659588d2daa800649b82be7ae9`).
It was copied to `app/tests/nh7_narrow_repro.gd` in each tree for the run.

```text
Godot_v4.7.2-stable_win64.exe --headless --path <tree>/app \
  --log-file <log> --script res://tests/nh7_narrow_repro.gd -- \
  map_references/Brave Lil Toaster/braveliltoaster.bzn <scratch>
```

| Tree | Exit | Failures | Result | Log / SHA-256 |
|---|---:|---:|---|---|
| base `18feead` | 1 | 6 | history domain FAIL; boot wire-grid status FAIL; boot Layers Add reason FAIL; boot Attributes rotation reason FAIL; blocked Create Map tooltip FAIL; font-24 Textures margin 1859x751 FAIL | `narrow-prefix.log` / `a1b04d35762ecd09a50abae27cd248913a8085ea3b12fd74a4272883e1ad5841` |
| fixed `eb14f45` | 0 | 0 | all 10 checks PASS; Layers 148<=160; font-24 Textures margin 1120x690 | `narrow-fixed.log` / `4979f648c8848bef5b6bb39fdabf40018f47de878c6221f28686f1c44d9c51b2` |

Single-defect escalation: `narrow_single.gd` (SHA-256
`a3dbe489c74961e408d0287e60255729d5b24ca733b2a9a57641f7b2cac4838a`) boots
no editor and only exercises `HistoryClassifier.domain` on
`{before:{0:100.0}, after:{0:101.0}, materials:{}}`:

| Tree | Exit | Output | Log / SHA-256 |
|---|---:|---|---|
| base `18feead` | 1 | `DOMAIN=terrain_material; FAIL: empty materials height transaction got terrain_material` | `narrow-single-prefix.log` / `e65b49ca58510567356792c234641f9c720b985aaac48f317f538f2079b16b0e` |
| fixed `eb14f45` | 0 | `DOMAIN=terrain_height; PASS: empty materials height transaction is terrain_height` | `narrow-single-fixed.log` / `270af745bc73ee416375fb1c338c1f02d42ce5218bf9d470403f2c84f93a52b2` |

## Alternative evaluation

| Decision | Options compared | Chosen | Evidence / trade-off |
|---|---|---|---|
| Font-24 layout | raise window min; hide controls; flow outer bars + auto-scroll panels/toolbars | flow outer bars + auto-scroll panels/toolbars | Base margin up to 1859x751 and NODES studio min 558; fixed 1120x690 and studio min 220; no controls removed |
| Disabled tooltip state | mutate tooltip text only; per-control base metadata; global theme patch | per-control metadata | Stale refusal text eliminated; action descriptions preserved; scan 14 -> 0 |
| Layers width | widen default dock; shrink content; hide labels | shrink via HFlow/ellipsis/short label | 346 -> 148 px inside 160 px dock; default viewport geometry preserved |
| History materials | strip empty materials from every payload; classifier rule | classifier skips empty `materials` | One authority; populated materials still `terrain_material`; layer_history PASS |
| Node Studio bars | keep vertical wrapping; remove controls; one-row horizontal scroll + compact hint | horizontal scroll + compact hint | All buttons retained; studio min 558 -> 220; full hint kept in tooltip |
| Canonical stage | append to interaction_audit; dedicated GUI stage | dedicated `stranger-eyes` headless GUI stage | Focused 50 checks in RELEASE without GPU focus; verdict GUI 8 / required 49 / known 52, 157 assertions |

## Implementation

- `app/editor.gd`: `_menu_entries` document gating, `_require_document`,
  `_action_base_tooltips` restore, silent `set_wire_grid_step` boot, empty
  autosave state/tooltip, HFlow top/tool bars and AUTO scroll containers.
- `app/tools/move_object.gd`: null-safe `set_active`.
- `app/tools/object_attributes_panel.gd`, `tools_panel.gd`,
  `environment_studio.gd`, `mission_studio.gd`, `new_map_wizard.gd`,
  `textures_panel.gd`, `object_browser.gd`, `ui/layers_panel.gd`: base tooltip
  metadata, disabled reasons, wrapping/scroll layout, Layers boot refresh.
- `app/ui/collapsible_section.gd`: `FOCUS_ALL` header and clipped ellipsis.
- `app/ui/palette_strip.gd`, `palette_manager.gd`: shortcut dedup.
- `app/nodes/node_studio.gd`: horizontal scroll action/v2 bars, clipped
  selector, flow channel row, compact hint; studio min height 558 -> 220.
- `app/core/history_classifier.gd`: empty `materials` falls through to
  `terrain_height`.
- `app/tests/stranger_eyes.gd`: 50-check focused GUI stage (headless-friendly).
- `tools/Test-Acceptance.ps1`, `tools/Acceptance-Verdict.ps1`,
  `tools/Test-AcceptanceVerdict.ps1`: `stranger-eyes` GUI stage, headless by
  design; GUI 8, RELEASE synthetic required 49, known 52, 157 assertions.

## Behavioral verification

All runs were real Godot 4.7.2 headless executions on the final tree; all
created processes were stopped.

| Check | Result | Log (under `docs/acceptance-evidence/nh7-quality/`) | SHA-256 |
|---|---|---|---|
| `stranger_eyes.gd` | 50 PASS; `FAILURES: 0` | `stranger-eyes.log` | `2b263ebca14ab4db2bf6bffb867ff15eab9c4e0455114889bc7764a826c6d125` |
| `interaction_audit.gd` | 19 scenarios; `FAILURES: 0` | `interaction-audit.log` | `4ccac31d974d094dca10cbc5f00a784f5dbde2944d291633c947255177de7b40` |
| `Test-Terrain.ps1` | exit 0; three `FAILURES: 0` | `terrain.log` (stages `terrain-stage.log`, `layout-stage.log`, `autosave-stage.log`) | `02937e8a8c50cea8734ef2728ff05130a3876996ce304db66f3834135d5cc9d3` |
| `workspace_dock.gd` | `FAILURES: 0` | `workspace-dock.log` | `650e576cd2772d7d25994b714add035138996bd1a160b39f0c9ae7bd0ecbfb33` |
| `layer_history.gd` | `FAILURES: 0` | `layer-history.log` | `2531e1ec5a2c68cfba2ddcc48f8727db124d34b79a8feca88577359fcddee681` |
| `ns24_node_graph_v2.gd` | `FAILURES: 0` | `ns24-node-graph-v2.log` | `b1f25544dd1ec661ee7c2c6a011ddb1aabe12b964843fa6676b7e26c0e689dbe` |
| `node_studio_ux.gd` | `FAILURES: 0` | `node-studio-ux.log` | `7e873fde22fa88df162631b620eed830dfdd3c149e38e82595713768aaa71bae` |
| `node_onboarding.gd` | `FAILURES: 0` | `node-onboarding.log` | `b846e12650d5e2045637166247282c66e75c6682e288191d478634a4f05f0462` |
| `Test-AcceptanceVerdict.ps1` | PASS 157 assertions | `verdict.log` | `687ac88f9c4f9f5f2f0af2489fa0569d9408a0755c9af71d7ebf2fc0301abef2` |
| `Test-AcceptanceGraphics.ps1` | PASS 25 assertions | `graphics.log` | `23c05bb68fd03f59bd56214732fd3c3d45262b4e5499d989b237010fb8b84221` |
| `Test-ReleaseIdentity-Fixtures.ps1` | PASS 54 assertions | `release-identity-fixtures.log` | `c99e94bf4e9140e0a8f00ef597ae5d0e71bbb9539effa5c6e1f75eeea448b9ab` |
| Disabled-control scan | pre-fix Layers missing=14; final missing=0 on 11 surfaces | `disabled-controls-prefix.log`, `disabled-controls-final.log` | `a2ed2542...47339`, `f4feb1a4...1f86c` |
| Layers geometry probe | 346 px in 160 px dock -> 148 px | `layers-width-prefix.log`, `layers-width-final.log` | `9c200112...07160`, `cbb4a53a...e5781` |
| Narrow repro | base 6 failures; fixed 0 | `narrow-prefix.log`, `narrow-fixed.log` | `a1b04d35...d5841`, `4979f648...c51b2` |

Additional focused suites green on the tree (`FAILURES: 0`):
`palette_manager`, `object_groups`, `t80_dock_persistence`, `gui_journey`,
`ns25_desktop_ux`, `t80_ui_and_ux`, `t82_dock_matrix`, `object_authoring`,
`env_and_mission`, `t80_wire_static_geometry`, `t81_wire_progressive`,
`layer_reversal`, `shape_layers`, `unified_layers`, `mask_continuity`,
`shape_solo_groups`, `shape_blend`, `ns24_shader_draft_safety`,
`ns25_architecture`.

Deferred / NOT VERIFIED (operator reserved desktop focus): real windowed
visual re-check at 1120x690/font 24, physical DPI and multi-monitor scaling,
Battlezone launch and RELEASE artifact certification. No localization catalog
exists (UI is English-only), so missing-translation keys were not exercised.

## Refinement

1. Initial headless resume caught a `palette_strip.gd` parse break from an
   earlier edit; indentation fixed before boot.
2. First full Stage 7 iteration exposed tools-palette no-document/locked reason
   ordering; corrected so no-document reason wins.
3. `interaction_audit` found the Layers panel 346 px child overlapping the 3D
   viewport after scroll AUTO; HFlow rows/short labels/ellipsis fixed it
   (148<=160) and the audit reran PASS.
4. Disabled-control scan found 14 missing reasons in Layers; base-tooltip
   helpers and boot `refresh()` removed them (final scan 0).
5. `layer_history` found empty `materials` misclassification; classifier fixed
   and `layer_history`/`ns25_architecture` reran PASS.
6. A narrow repro on the first fixed tree failed the NODES+Textures font-24
   case (margin 1307x874); Node Studio bars/hint were fixed (studio min
   558 -> 220, root min 624 <= 682) and node/UI suites + Test-Terrain reran PASS.
7. Final feature commit `eb14f45`; all evidence logs regenerated from post-fix
   runs; no checks skipped, deleted or loosened. `NIGHT_HUNT.md` remains
   uncommitted as required.
