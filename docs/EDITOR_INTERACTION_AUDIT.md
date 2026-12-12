# Editor interaction audit (NS14 B1, T-200)

Real-editor evidence, not isolated test helpers: `app/tests/interaction_audit.gd`
boots the production `editor.tscn` on a real GPU window (`--resolution 1280x720`,
never `--headless`), stages the genuine Stock 1192 `plgr.bzn`, and walks every
workflow surface named by SAIHANDOFF-79 §B1. Run 2026-12-12, log SHA-256
`b54c6ca92a69441ae83acaa43706263c59b0c5a299e022d7f7df243e89a3d26c`, report
SHA-256 `65fcb21506aaba5165631319b57a27220d55d941ac2f43c38681435b8e5de99f`,
18 screenshots (1280x720 + 1120x690 + 1920x1080 matrix), zero SCRIPT ERROR.
Four geometric findings below are real defects, ticketed — not audit noise.

## Workflow coverage

| # | Workflow (B1 list) | Surface | Verdict |
|---|---|---|---|
| 00 | Boot / empty workspace | startup → editor shell | OK: titled menus, tool shelf, preset combo, diagnostics drawer affordance all visible before any map loads. |
| 01 | Open existing map | Stock 1192 `plgr.bzn` | OK: 3D+2D viewports, Scene Tree (73 objects, 0 paths), status line `plgr | stock · lua | BZN 1192`. First-frame terrain renders flat-shaded sand colour (no textures until assets resolve; honest `[MISSING_ASSETS]` status). |
| 02 | New map | New Map wizard (center workspace) | **F1 below.** Wizard replaces center view; engine/mod/mission-mode/size choice, blank-BZN + TER template paths, live `[OK]` summary. Confirms zero-VRV Stock path. |
| 03 | Terrain sculpting | Terrain Brush Attributes | OK: Height/Color/Tile/Blend surfaces, Raise/Lower/Blend/Paint/Spray/Pick, shapes, sizes 4–128, pressure ladder, symmetry. One undo transaction per gesture is proven by FAST oracles, not this audit. |
| 04 | Texture painting | Textures (0–15) dock tab | OK: 9/16 slots assigned with real `duneN.tga` thumbnails, lane tabs (0 Base/1–3 Blend), FG/BG slot model (`LMB = Paint FG · RMB = Set BG`), slot editor + Browse. Clear and discoverable. |
| 05 | Slope/shape (brush family) | Slope Studio Attributes | OK: live preview contract stated in-panel (“Apply commits one undo step”), Masks/Batch/Symmetry collapsed — good progressive disclosure example. |
| 06 | Color layers + shape layers + shader layers (Layers tab) | Unified Layers panel | **F2 below (audit sequencing).** Panel itself is sound: procedural stack (Add/Del/Up/Dn, `[ON] Layer 1 · 100% · H`), Sculpt Layers, Color Layers, opacity, Edit Graph/Preview/Bake. See F2 for why the audit shot missed it. |
| 07 | Node Studio | Node Graph (center) + Attributes mini-inspector | **F3 below.** Graph renders typed sockets, `[OK]`/`[IDLE]`/`[UNCONNECTED]` states, `[COMMITTED]` marker; left dock correctly switches to Layers. |
| 08 | Shader layers | Shader Graph Studio (center) | OK: “Tier B: Native TER · Tier A: OutputShaderPreview is Editor-Only” stated honestly; preview/Live/Solo/Bake Native TER controls present. |
| 09 | Water editing | Terrain Tools → Water surface | PARTIAL: `world.water`/`toggle_water_edit` affordances exist but the audit’s terrain-tools shot shows the slope-plane toolset; water-specific controls were not isolated in a capture. Follow-up in F6. |
| 10 | Environment settings | Environment Studio Attributes | OK: `.SKY plgr.SKY (7068 B, sky-v1-7068) · RUNTIME_VERIFIED`, fog start/end/visibility, sun period/angle/colour, “Apply to .SKY (Undoable)”, honest “Approximate Editor Preview” labelling. Unknown-chunk preservation is proven by format oracles. |
| 11 | Mission configuration | Mission Studio Attributes | **F4 below.** Profile & Validation: DLL identity (`LuaMission.dll 230 KB, SHA-256 b197f15b…`), `[OK] required paths valid`, `[WARN] edge_path absent` — exemplary honest reporting. |
| 12 | Object placement | Object Browser (left dock) + Asset inspector (right) | OK with F5 notes: 1479 ODFs, List/Tiles, `[NEW]`/`[VIEW]`/`[CLONE]` capability tags, per-asset writer/runtime verification block, dependency chain. |
| 13 | Path editing | `paths.move` command surface | OK: Move Obj / Move Pt / Path overlay controls; empty-path state reported honestly (`No paths in map`). |
| 14 | Playtest preparation | `file.playtest` → Settings page | OK: Profile/Mods detection evidence (non-destructive, hash-verified ODF count), engine/mod/mission profile pickers. Audit did **not** launch BZCC (no process started). |
| 15 | Recovery | autosave affordances | PARTIAL: entrypoints exist (`open_autosave_folder`, `open_recovered_autosave`); audit deliberately did not shell out to Explorer. Recovery lifecycle itself is proven by `merge_recovery`/`recovery_validation` oracles. |
| 16 | Window sizes | 1120×690, 1280×720, 1920×1080 | OK: viewports + docks survive all three; no clipped controls observed at 1120×690 in the boot shot. DPI scaling (125/150%) not exercised — needs a desktop pass (manual, see registry). |

Native export was exercised by the audit indirectly (Stock package opened and
staged copy written) and is proven end-to-end by `compatibility_truth` /
`object_authoring` FAST+INTEGRATION stages; the audit adds no new export claim.

## Findings (filed as tickets, not silently fixed in the audit)

- **F1 — New Map wizard and Node/Shader studios intentionally replace the center
  viewport.** The audit’s no-overlap check flags them because they occupy the
  center workspace by design (and the viewport is hidden behind them, which is
  correct full-screen-workspace behaviour, cf. “Back to Viewport”). Misleading
  only in that nothing in the wizard says the 3D view is one click away —
  `Back to Viewport` button does exist. **Disposition: by-design;** record the
  rule in the audit harness (center-workspace surfaces exempt from the overlap
  check) when the harness is promoted to an oracle. No product change.
- **F2 — Layers tab visibility is sequence-dependent.** After
  `apply_workspace_preset(DEFAULT)` from the Slope context, the left dock showed
  Scene Tree, not Layers (`06` shot), so `layers_panel` was not
  `is_visible_in_tree()`. The panel appears correctly once its tab is active
  (shots 07–12). **Ticket:** T-203 — preset application should surface the
  Layers tab when the preset/context implies layer editing, or the audit must
  activate the tab explicitly; either way the behaviour must be pinned by an
  oracle, not discovered by screenshots.
- **F3 — Node Studio replaces the 3D viewport in the center workspace** (same
  class as F1). Graph itself is complete and readable at 1280×720; the
  Attributes mini-inspector works. No change requested beyond F1’s harness rule.
- **F4 — Mission Studio content extends past the bottom of the 1280×720 window**
  (`11` shot: `Custom DLL` row clipped at the status bar). The Attributes dock
  scrolls (scrollbar visible), so content is reachable, but the primary profile
  choices push validation output below the fold. **Ticket:** T-204 — collapse
  the profile button wall into a selector or move validation summary above the
  fold; verify at 1120×690.
- **F5 — Object Browser capability tags are cryptic.** `[NEW]` (verified native
  writer), `[VIEW]` (read-only inspection), `[CLONE]` (clone-from-existing)
  are explained only in the right-hand inspector of the *selected* asset
  (`Writer: VERIFIED_NATIVE_WRITER …`). A first-time user sees tags with no
  legend. **Ticket:** T-205 — add a one-line legend/filter explanation in the
  browser header; keep the tags (they are the honest capability signal C3 needs).
- **F6 — Water editing surface not isolated.** Capture the Water toolset
  explicitly (toolbar `Water` + `world.water` command) in the promoted audit
  oracle. **Ticket:** T-206 (fold into T-203’s harness promotion).

## What already matches the handoff’s intent (do not rebuild)

- Wintage design language is consistent across every surface (dark golden,
  Verdana, fine rules) — preserved.
- Command registry is single-sourced (45 commands, palette-editable); the audit
  drove surfaces through `command_registry.execute()` where a command exists.
- Progressive disclosure already works in Slope Studio (collapsed Masks/Batch)
  and Environment Studio (collapsed read-only data). B2’s job is extending this
  pattern (see F4/F5), not a workspace redesign.
- Honest-status culture is strong: MISSING_ASSETS, UNKNOWN DLL, `[WARN]`,
  Approximate Editor Preview, Tier A/B shader labelling. Nothing found claims
  capability it does not have.

## Evidence pointers

- Screenshots + `audit-report.json`: run output dir of `interaction_audit.gd`
  (log SHA-256 above); not committed (generated evidence, per E4 retention).
- Harness: `app/tests/interaction_audit.gd` (Extended class in
  `docs/ORACLE_REGISTRY.md`). Promotion to a wired GUI oracle is T-203 scope.

## NS15 B/F status map (2026-12-12, T-215 scoping)

NS15 Wave B (beginner experience) and Wave F (Node Studio/layers) audits
start from the F1–F6 dispositions above, not a blank slate. Current state:

| Finding | NS14 disposition | NS15 state |
|---|---|---|
| F1 center-workspace replacement (wizard/studios) | By-design; harness exemption (T-203) | Closed as design. Beginner affordance: "Back to Viewport" exists; no further change ticketed unless the NS15 desktop pass shows first-run confusion. |
| F2 Layers tab after Slope | T-203 contract pins (DEFAULT preset pins Scene tab; NODES pins Layers) | Verified in the promoted GUI oracle. Layer operations (selection/visibility/solo/grouping/opacity/masks/reorder/preview/bake) audited under Wave F against `docs/LAYER_CAPABILITY_MATRIX.md`; unsupported operations must stay explicit. |
| F3 Node Studio replaces viewport | Same class as F1 | Closed as design; discoverability/diagnostics/typed-connection scope is Wave F, driven by `node_onboarding`/`node_studio_ux` oracles, not new chrome. |
| F4 Mission Studio validation below fold | T-204 dropdown; GPU witness at 1120×690 | Closed. `env_and_mission.gd` + audit shot are the standing witnesses. |
| F5 Object Browser cryptic tags | T-205 legend | Closed (static legend + tooltip). No tag/gating change. |
| F6 Water surface not isolated | T-203 explicit Water capture (`09b-water-editor.png`) | Closed in the promoted oracle; water layer semantics stay editor-preview vs native WAT v5 honest. |

**Still genuinely open (no evidence yet, so no claims):** real-desktop
matrix beyond the audit's three window sizes — DPI 125%/150%, multi-monitor,
focus loss during gestures, resize during active tools, dock restoration
across restart. These are `Manual interaction` class
(`t82_focus_desktop.gd`); headless stand-ins do not satisfy them and they
are reported **NOT_RUN** until a desktop pass exists. Progressive
disclosure follows the existing pattern only (Slope Studio collapsed
sections, Environment collapsed read-only data, Mission dropdown): no
second command registry, palette system or configuration architecture may
be introduced. Each product change that emerges from the desktop pass
lands as its own ticket with a headless or GPU witness.
