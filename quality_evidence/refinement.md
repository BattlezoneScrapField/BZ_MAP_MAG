# Refinement — Night Hunt 7/10 (The stranger's eyes)

The implementation was refined, revised, strengthened, tightened and simplified
across a follow-up second pass driven by failed runs, probes and test output —
not a cosmetic rewrite.

1. **Initial resume fix.** The first headless run caught a parse break left in
   `palette_strip.gd` by an earlier edit (four over-indented lines in
   `_make_cmd_button`). Indentation was repaired and the editor booted.
2. **Reason ordering was tightened.** The first expanded Stage 7 test exposed
   that `tools_panel.set_map_loaded()` checked `locked` before `not loaded`, so
   the no-document reason became "Finish the current edit gesture first." The
   branch order was revised so "Open a map first..." wins at boot, and the test
   passed.
3. **Layers overlap was refined away after `interaction_audit` failure.**
   `interaction_audit` failed "layers panel must not overlap the 3D viewport":
   the Layers panel's 346 px min width exceeded the 160 px dock after scroll
   AUTO. Rows were revised to HFlow, labels shortened, section headers clipped
   and the panel simplified to 148 px; `interaction_audit` was rerun PASS.
4. **Disabled-control evidence was strengthened.** A visible-control scan found
   14 missing reasons in Layers. Base-tooltip/reason helpers were added and
   `LayersPanel._ready` was revised to call `refresh()`; the follow-up scan
   reported missing=0 on all 11 surfaces.
5. **History classifier was tightened and simplified.** `layer_history` failed
   because `HistoryClassifier.domain()` treated empty `"materials": {}` on
   height transactions as `terrain_material`. The rule was simplified to skip
   an empty materials dictionary; `layer_history` and `ns25_architecture` were
   rerun PASS.
6. **Node Studio second-pass refinement.** The first narrow repro on the fixed
   tree failed the NODES+Textures font-24 case with margin 1307x874. Root-cause
   measurement showed NodeStudio min height 558 from wrapped HFlow toolbars
   (151+179), wide hint/selector (875/478) and wrapping output hint. The bars
   were revised into one-row horizontal ScrollContainers, selector clipped,
   channel row simplified to flow, and output hint tightened to one line with
   full tooltip; studio min 558 -> 220 and root min 962/692 -> 624 <= 682.
   Commit `eb14f45` includes this refinement and the Node Graph witness.
7. **Evidence was hardened in a follow-up second pass.** All logs were
   regenerated from post-fix runs on final tree `eb14f45`; narrow base-vs-fixed
   and single-defect logs were committed; `docs/nh7_quality_evidence.json` now
   records 24 indexed artifacts with 0 hash mismatches and
   `docs/NH7_QUALITY_EVIDENCE.md` mirrors the report. No checks were skipped,
   deleted or loosened; deferred windowed/DPI/Battlezone verification is
   explicitly recorded as NOT VERIFIED/BLOCKED.

## Stage 8 refinement (prosecution wave)

The Stage 8 prosecution refined, revised, strengthened, tightened and
simplified the implementation after deliberate mutation runs and broader UI
scans in scratch copies. A surviving `MoveObject.set_active` mutant showed the
Stage 7 test was too shallow; the check was refined to call the method directly
and strengthened against the old Nil failure. Clipped collapsible headers were
revised to carry full-title tooltips. Disabled-action reasons were tightened
across Sound Editor, Merge dialog, Target Profile/Mods Manager, Node Studio
and Shader Studio (all scans tightened from missing=2/4/1/4/1 to 0). The new
Shader Graph font-24 layout witness exposed a 1120x792 overflow; the Shader
toolbar was simplified to one-row horizontal scroll and HBox like Node Studio,
then re-tested. A follow-up second pass reran `stranger_eyes` (60 PASS),
`Test-Terrain` (exit 0, three FAILURES: 0), `merge_ui`, `workspace_dock`,
`locks_and_doors`, `runtime_responsiveness`, `ns24_node_graph_v2`,
`node_studio_ux`, `node_onboarding`, `ns24_shader_draft_safety` and
`shader_composition_audit`, all green; commit `a8a759d`; no checks skipped,
deleted or loosened. The packaged artifact remains stale (`Test-SourceDigest`
fails) because clean rebuild/RELEASE is deferred under the operator desktop
focus request.
