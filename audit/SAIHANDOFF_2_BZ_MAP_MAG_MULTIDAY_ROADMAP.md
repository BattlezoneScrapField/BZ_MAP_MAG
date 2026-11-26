# SAIHANDOFF 2 — BZ_MAP_MAG
## MASTER AUTONOMOUS ROADMAP · Multi-day DCC Engineering Program

**Purpose:** one self-contained, actionable handoff for an autonomous coding agent. Execute over multiple work sessions and context resets, without requiring the operator to supply a new prompt after every ticket. **Quality > speed; correctness > a cosmetic green status.**

**Project root:** `V:\___VAC\__K\__CODE\_MISC\_BZ_MAP_MAG`  
**Observed checkpoint:** 26 November 2026, approximately 02:45 EET; last user-reported HEAD `894fb8b` (`main`), T-76 DONE. **The LIVE local repository is the sole execution authority.** Never check out this observed SHA merely to match this document.  
**Runtime:** Godot 4.7.2-stable, Windows; installed game Battlezone: Combat Commander 2.0.185+; native Stock/VSR/VRV/Custom targets.  
**Execution mode:** **2 / Night Shift**: independent investigation, implementation, review, tests, repair, follow-up, and honest reporting, continuing as far as the real environment safely permits.  
**Scope:** **28 direct user requests**, plus verification, regression, native compatibility, lifecycle, performance, accessibility and persistence requirements derived from those requests.  
**Presentation:** Golden Default Wintage by default, all existing Wintage themes supported; one docked main application; minimal modal disruption; Cinema 4D/Houdini/World Creator/Redshift references mean **interaction principles**, not copying proprietary source, assets or visual identity.  
**Evidence attachment:** 11 user screenshots in `reference/` beside this handoff. Relative links below work when the package is extracted together. Those screenshots are **user-reported observations**, not automated test results.  
**Publication:** never assume published or READY_FOR_RELEASE from a DONE ticket. The observed T-76 record includes RED 28 → GREEN 0 and three zero-failure Test-Terrain stages, **but not** current-source GUI, PERFORMANCE, canonical INTEGRATION, independent Native TER reimport, owned BZCC GAME or full RELEASE.  

> **Execution instruction:** Read all of this document once, extract a durable prioritized dependency queue into the LIVE repository, then work from that queue. Reconcile the repository at each new session; preserve all already-completed tasks and user changes. No need to ask the operator to approve a next phase when the task is safe and all preconditions already exist. If a specific destructive/external action requires real authority, do not counterfeit it; continue independent safe work instead.

---

# 0. WHAT SUCCESS LOOKS LIKE

A user can open a large BZCC map, see textured water and functioning fog, navigate without memorizing hidden tools, select and transform objects naturally, work in fast 2D+3D viewports, see stable wireframes and cutout foliage, edit shapes via responsive **Live** controls, build a useful node graph, organize changes in non-destructive layers and groups, reposition/personalize panels and commands, and export a valid Native game map without accidentally destroying source data. Both the user-visible result and its exact code/test provenance are required.

**Ten mandatory invariants:**

1. **One authoritative document** (`MapDocument`) and stable object/layer identities; no duplicated state after docking, drag or asynchronous preview.
2. **Non-destructive until explicit Apply/Bake/Export**; no preview may silently write Native originals. Keep BZMAG authoring state and native TER/BZN/WAT/SKY representations distinct.
3. **Every real mutation is atomic and undoable**; a failed operation changes neither document, UID counters, history nor foreign preview. Selection/view changes ordinarily create zero document Undo.
4. **Explicit preview ownership** (document ID, source revision, layer UID, tool owner, async generation); late worker results cannot overwrite newer state.
5. **Truthful native capabilities**: if an object field, shader effect, water texture, parent relation or blend mode cannot be exported to the verified game format, mark it editor-only/unsupported; do not invent native chunks.
6. **Real GUI usability**: no feature is DONE merely because a class, API, toolbar label or headless fixture exists.
7. **Measured responsiveness**: baseline and after for frame time, CPU/GPU, memory and change latency; do not optimize without measurement, do not let thumbnails or 2D redraw run unbounded.
8. **Exact-source evidence**: tests, build, asset fixtures and game run must refer to their actual source fingerprint, not an earlier successful build.
9. **Preserve user assets/evidence**; never destructively clean Git, `.saipen`, `.recovery`, map originals, Steam/VRV directories or unrelated processes.
10. **Continuous progress**: partial completion means record unfinished acceptance, add a repair task, keep processing independent queued work; do not interpret a single stage PASS as the end of the roadmap.

**Status vocabulary:** `NOT_STARTED`, `INVESTIGATING`, `RED_REPRODUCED`, `IMPLEMENTING`, `GREEN_FOCUSED`, `INTEGRATED`, `GUI_PROVEN`, `NATIVE_PROVEN`, `RELEASE_VERIFIED`, `BLOCKED_EXTERNAL`, `DONE`. Only `DONE` means **all applicable** acceptance criteria are met; `BLOCKED_EXTERNAL` documents a genuine missing permission/process/asset, with other work continuing. Never collapse `PARTIAL` into `DONE`.

---

# 1. USER REQUIREMENTS REGISTRY (28, PRESERVE IDS)

The user provided two groups of fourteen requirements. These IDs are stable for progress and testing. A task can implement several IDs, but each ID needs its own user-visible verification.

| ID | Requirement in user terms | Priority | Primary deliverable / exit check |
|---|---|---|---|
| R01 | Wireframe is incomplete and disappears in patches depending on camera | P0 | Continuous, readable terrain wire across angles, chunks and LOD; real screenshots |
| R02 | Make Terrain/Slope/Shape/Objects/Water/Paths etc independently manageable as layers; groups, Parent/Child, Solo/Mute, meaningful blends | P1→P2 architecture | Typed layer tree, safe per-domain semantics, editable non-destructive Shape, migration, export parity |
| R03 | Houdini MMB Value Ladder loses its selected rung during diagonal dragging | P1 | Captured gesture, stable rung/hysteresis, exact Commit/Cancel and Undo |
| R04 | Remove silly `(Docked)`-style implementation words from user-facing labels | P2 | Concise functional labels without loss of meaning |
| R05 | Object Browser needs visual Tiles with model thumbnails | P1 | Grid/List toggle, lazy thumbnails, cache and clear placeability status |
| R06 | Toolbar wastes space and stretches Path ComboBox absurdly | P1 | Balanced responsive actions, bounded combo width, readable narrow layouts |
| R07 | Object Select/Move/Edit/Delete workflow is confusing | P0 | Click/select, drag, rotate, duplicate, delete, inspector, history, native roundtrip |
| R08 | Foliage/grass alpha shows black rectangular backgrounds | P0 | Correct cutout/alpha transparency and depth across real assets |
| R09 | Better camera, RTS-style navigation; BZCC Foreground LMB and Background RMB painting parity | P1 | Input-context matrix with no RMB collision, verified navigation and brush modes |
| R10 | WASD camera movement by default, not only in Fly | P1 | Viewport-focused WASD movement, respects typing and shortcuts |
| R11 | Single-click choosing object should not leave Terrain Brush confusingly active | P0 | Discoverable, configurable quick-place and visible placement preview |
| R12 | FPS drops dramatically with many objects when 2D view enabled | P0 | Reproduce/profile 3D/2D/combined and fix measured hot path |
| R13 | Panels should dock anywhere; specifically 2D View beneath Attributes | P1 architecture | Persistent tab/split docking, 2D-under-Attributes first, no duplicate live viewport |
| R14 | Cannot remove a path from FileDialog Favorites | P2 | Clear safe Remove Favorite action, never delete directory |
| R15 | Replace endless `Show More` object list with pages | P1 | Stable pagination, total/page counts, first/prev/next/last, preserved selection/filter |
| R16 | Object names are obscure ODF codes instead of understandable game names | P1 | Human names from valid ODF/localized metadata, code visible as secondary identifier |
| R17 | Water editor shows barely usable flat decoration; water/texture choices not visible | P0/P1 | Textured visible 3D water, meaningful controls, 2D evidence, native WAT fidelity |
| R18 | Fog controls appear to do nothing | P0 | Live visible Fog preview with validation/errors and Game-vs-Approximate distinction |
| R19 | Palette Manager à la Cinema 4D: configure personal toolbars and command sets | P2 | User-defined palette sets, drag/drop, persistence/import/export and safe command registry |
| R20 | Important Tools are hidden; put primary tool buttons at the top | P1 | Discoverable top-level tool shelf, active-state cues and keyboard mapping |
| R21 | Powerful terrain Shader Graph: Ramp, Edge, Blur, Noise, Masks, mixes, ordering, procedural texturing | P2 major program | Typed DAG, realtime preview, deterministic bake to supported native RGB/tiles, graph persistence |
| R22 | Deep Houdini/C4D-like procedural layer system, individually reversible edits and interactions | P2 major program | Unified authoring model with safe layer-local history semantics, dependencies and native capability matrix |
| R23 | Shape Terrain preview disappears on parameter changes; prefer `Live [x]` | P0/P1 | Live-toggle reactive preview, debounced/cancellable, foreign preview preserved, Apply exactly once |
| R24 | Node Studio unclear: user selects a node but cannot tell what to do next | P1 | Actionable connect/select/inspect/preview/apply flow, meaningful onboarding/diagnostics |
| R25 | Selecting object should show all basic + valid extended attributes incl. X/Y/Z, tilt, angle, scale where supported, Snap/Place to Floor | P1 | Complete capability-aware inspector with live safe transforms and valid native export |
| R26 | Object Move unreliable; LMB move; modifier + hold rotates toward cursor; Shift+LMB 90° snapping | P0/P1 | Robust hit testing, click/drag thresholds, transform mode bindings, deterministic snapping |
| R27 | `Focus` button unclear: focus what, where? | P1 | Contextual target label, visible focus location, focus selected/last cursor and safe fallback |
| R28 | Insert should reset view; a nearby `Back` action should recover prior view | P1 | View camera reset + previous-view history, consistent Top/RTS/Orbit and shortcuts |

## Reference images

- R01 wireframe: ![Wire issue](reference/R01_wireframe.png)
- R06 toolbar: ![Toolbar issue](reference/R06_toolbar.png)
- R12 object-heavy 2D+3D performance context: ![Combined viewport](reference/R12_2d_fps.png)
- R13 dock layout: ![Dock layout](reference/R13_docking.png)
- R14 Favorites: ![Favorites](reference/R14_favorites.png)
- R15 pagination: ![Show More](reference/R15_pagination.png)
- R16 object codes: ![Object names](reference/R16_object_names.png)
- R17 water: ![Water editor](reference/R17_water.png)
- R18 Fog: ![Fog inspector](reference/R18_fog.png)
- R20 Tools exposure: ![Tools](reference/R20_tools.png)
- R24 Nodes: ![Node Studio](reference/R24_nodes.png)

Screenshots are **references**, not golden outputs. Capture fresh same-map screenshots during verification.

---

# 2. HONEST SOURCE BASELINE / KNOWN WORK ALREADY DONE

The source checkpoint has these actual components; **inspect current code before any implementation**:

| Area | Existing files | Known baseline, not a completion claim |
|---|---|---|
| Core document & history | `app/core/map_document.gd` | Native edit guards, document revisions, paint/preview ownership, Sculpt/Color/procedural data and Undo |
| Top/3D render | `app/render/top_view.gd`, `terrain_view.gd`, `terrain_textures.gd`, `terrain_surface.gdshader` | Chunked terrain LOD, 2D tile cache, object markers, 3D wire uses Godot `DEBUG_DRAW_WIREFRAME` |
| Objects/assets | `app/tools/object_browser.gd`, `move_object.gd`, `app/ui/object_attributes_panel.gd`, `app/render/native_models.gd`, `app/core/asset_index.gd` | Object placement API, selection, native capability tiers, ODF `unitName` parsing, inspector X/Y/Z/Yaw; UI is not sufficiently discoverable |
| Water & environment | `app/tools/water_commands.gd`, `environment_studio.gd`, `app/formats/water_v5.gd`, `sky_env.gd` | Water coverage/height editing; current 3D water mesh uses a flat unshaded accent-color material; Fog preview conditional on valid Start < End |
| Shape | `app/tools/slope_studio_panel.gd`, `slope_studio.gd`, `terrain_commands.gd`, `app/core/slope_shapes.gd`, `vrv_shapes.gd` | Preview/Apply exists; some controls invoke `mark_dirty()`, which clears previews; slider updates sometimes re-preview only when armed |
| Node authoring | `app/nodes/height_graph.gd`, `node_studio.gd` | Existing typed procedural height/color/tiles/mask graph, per-layer drafts, conflict handling, Preview/Bake; `MAX_LAYERS=8` in baseline; GraphEdit is not a complete artist-friendly node workflow |
| Docked UI | `app/ui/workspace_state.gd`, `scene_tree.gd`, `layers_panel.gd`, `tools_panel.gd`, `attributes_inspector.gd`, `app/editor.gd` | Three-column dock, limited center stacking and fixed tabs; not arbitrary docking; menus, panels and tools already exist |
| Input/components | `app/themes/slider_field.gd`, `app/render/terrain_view.gd`, `app/editor.gd` | MMB ladder, Orbit/Fly/Focus, WASD restricted by Fly; path selection combo uses expand-fill |
| Persistence | `app/formats/map_package.gd`, `app/bridge/snapshots.gd`, `app/core/autosave_store.gd` | BZMAG save/reopen and guarded Native export/reimport; game originals remain protected |
| Validation | `tools/Test-Terrain.ps1`, `Test-Acceptance.ps1`, `Build-Desktop.ps1`, `Start-Playtest.ps1`, `docs/EVIDENCE.md` | Existing robust scripts; **do not fake runs or replace skipped stages with old evidence** |

**Specific inspected source observations:**

- `terrain_view.gd:set_wireframe()` currently switches `Viewport.DEBUG_DRAW_WIREFRAME`; no dedicated validated terrain edge renderer was observed.
- `terrain_view.gd:build_water_mesh()` builds triangles per WAT tile, with an unshaded `accentTeal` `StandardMaterial3D`; this does **not** constitute textured, game-like water.
- `terrain_view.gd:apply_environment_preview()` disables Fog for nonfinite Start/End or `fog_start >= fog_end`. The pictured values approximately `Start 1265, End 865` satisfy this refusal condition. Whether another renderer limitation also contributes requires an actual runtime test.
- `object_browser.gd` uses `PAGE_SIZE=260`, `visible_limit`, and `Show More`; `displayName` falls back to the ODF stem when no verified `unitName` is available.
- `object_attributes_panel.gd` already edits X/Y/Z/Yaw and exposes basic Object actions, but does not offer the full requested capability-aware placement/orientation UX.
- `slope_studio_panel.gd:mark_dirty()` clears preview; `preview_shape()` is separate from a persistent `Live` checkbox.
- `app/editor.gd` only moves WASD in `_process()` when `Fly` button is active; `Focus` currently says "Focus 3D camera on last cursor" and lacks explicit user feedback about target.
- `height_graph.gd` and `node_studio.gd` already contain real processing and stable UID draft semantics. **Do not restart their implementation from scratch.**

**T-76** is completed at the reported checkpoint: short `.library.lock/` critical section, identity + capacity + publish, readback digest, safe Rename partial-result policy and multi-instance metadata stamp. Keep those changes and tests green; no new Preset Store epic unless a new defect is actually reproduced.

---

# 3. MULTIDAY OPERATING CONTRACT / NEVER END ON MEANINGLESS PARTIAL

## 3.1 Session bootstrap (run each time, autonomously)

1. Read `AGENTS.md`, this handoff, `docs/ARCHITECTURE.md`, `docs/EDITOR_PARITY.md`, `docs/ENGINE_LIMITATIONS.md`, `docs/EVIDENCE.md` and current SAIPEN STATE/BOARD.
2. Record LIVE Git HEAD, `git status --porcelain=v1 --untracked-files=all`, current source hashes, branch, working-tree owner, active processes and current game/mod availability.
3. Find the latest durable roadmap execution ledger in the repo (see §3.2); if absent, create it with stable requirement IDs R01–R28.
4. Reconcile every item that a later commit already completed. Do **not** re-implement old fixes, blindly replay patches, or revert later code.
5. Choose the highest-priority unblocked **dependency-ready** item; before changes, record expected outcome, test, evidence path and rollback plan.
6. Do not stop at "the queue is empty" while this roadmap still contains independently testable work. Admit new legitimate source-backed tickets through existing SAIPEN workflow, but avoid duplicate tickets.

## 3.2 Persistent on-disk continuation state

The executing agent (not the user) maintains small, durable files in its LIVE repo, for example:

- `docs/ROADMAP_BZMAG_EXECUTION.md`: master backlog; R-ID, epic, dependencies, owner, state, evidence, open questions.
- `docs/ROADMAP_BZMAG_CHECKPOINT.md`: **short current-state summary for context resets**: HEAD, active task, tests, remaining risks, exact resume action, blockers and why.
- `docs/ROADMAP_BZMAG_METRICS.csv`: measurable before/after results keyed to source hash, fixture, renderer, hardware, window, timestamp and run ID.

Use existing project/SAIPEN conventions if they already define equivalent canonical files; do not produce competing sources of truth. These are **future runtime artifacts created by the coding agent**, not additional prompts the operator must manage. Keep archival evidence in the established `docs/EVIDENCE.md` and SAIPEN paths.

On every completed atomic change, update the ledger **in the same working session**. On context exhaustion, checkpoint and resume directly from these files; never rely on previous model context alone. If unable to write, report exact storage blocker and continue safe read-only investigation.

## 3.3 Task granularity and dependency discipline

- Split giant epics into vertical, testable tasks: UI interaction → model action → Undo/Redo → BZMAG → Native reimport → GUI evidence.
- Each ticket should be independently reviewable; typical target is one behavior or one subsystem boundary, not "redo entire editor".
- State `GREEN_FOCUSED` does **not** imply `DONE`. A visual bug requires screenshot/interaction evidence; a format mutation requires independent decode; a release requires matched build and all required stages.
- When a task is blocked by missing licensed mod assets, OS permissions, an external player process, or historical SAIPEN provenance, do not forge access or suppress gates. Record `BLOCKED_EXTERNAL`, run other ready tasks, and leave the source safe.
- Never repeatedly run an unchanged `saipen continue`, a known failing ship gate, or a full multi-hour suite without a changed prerequisite and a clear reason.
- A partially completed change is a **new repair/continuation task** with what is still unverified, not a reason to end the multiday shift.
- Preserve user's mid-turn append requests as deferred requirements; don't abort an active safe test/build due to an appended comment. Incorporate them at the next safe task boundary.

## 3.4 Agent concurrency and ownership

When multiple coding agents can work, use a bounded pool (up to four **if supported and verified**), splitting by file/domain to avoid collisions. Example independent queues: (A) renderer/performance, (B) Object UX/inputs, (C) Water/Fog/Shape, (D) UI/docs/testing. **Only one writer owns each Git file or shared Godot/import/game resource at a time.** A Director/reviewer may audit multiple workstreams but must not race the editor, build cache or SAIPEN logs. Merge/reconcile with actual current Git evidence; never assume a worker succeeded because it announced completion.

## 3.5 Honesty and safety

- Never invent tests, screenshots, tags, commits, BZCC logs, `CURRENT_PASS`, GAME results, operator receipts or published releases.
- Historical E-134 and `v0.0.1` tag conflicts are **not** reasons to rewrite provenance, loop forever or halt unrelated work. Preserve exact statuses. Do not create duplicate E-134 tickets without new authentic evidence.
- Never delete map originals, `.saipen` durable evidence, `.recovery/`, `build/object-preview/`, `build/terrain_oracle.exe`, installed game, VRV checkout or user-owned assets.
- Use official scripts for bounded cleanups; dry run first; protect owner tokens. Do not terminate foreign Battlezone/Godot/Steam processes by executable name.
- Commit in reviewable increments following `AGENTS.md` trailer/branch rules. Preserve uncommitted concurrent changes.

---

# 4. ORDER OF WORK: DEPENDENCY GRAPH AND EPICS

Work is **dependency-driven**, not scheduled by arbitrary calendar promises. Large features run through successive vertical slices over as many sessions as needed.

```mermaid
flowchart TD
 A[W0 Baseline & instrumentation] --> B[W1 Critical rendering/2D performance]
 A --> C[W2 Object edit & camera input]
 A --> D[W3 Water/Fog & Live Shape]
 A --> E[W4 Discoverability/UI/Browser]
 C --> F[W5 Object Attributes/Hierarchy]
 D --> G[W6 Practical Node Studio]
 E --> H[W7 Palette Manager & Dock layout]
 F --> I[W8 Typed unified authoring layers]
 G --> I
 I --> J[W9 Terrain Shader Graph]
 B --> K[Continuous PERF/GUI gates]
 C --> K
 D --> K
 E --> K
 F --> K
 G --> K
 H --> K
 I --> K
 J --> K
 K --> L[Release hardening, Native & BZCC acceptance]
```

**W0:** forensic baseline, reproduction, instrumentation, stable visual fixtures.  
**W1:** R01, R08, R12 critical render and 2D FPS; cross-check Fog/Water visual instrumentation.  
**W2:** R07, R09, R10, R11, R26, R27, R28 Objects and controls.  
**W3:** R17, R18, R23 Water/Fog/Live Shape.  
**W4:** R03, R04, R05, R06, R14, R15, R16, R20 discoverability and browsers.  
**W5:** R25, first R02/R22 layers/attributes.  
**W6:** R24 Node Studio UX and typed graph usability.  
**W7:** R13, R19 flexible docking and user palettes.  
**W8:** R02/R22 robust independent non-destructive authoring, group/Solo/Mute, layer-local history safety.  
**W9:** R21 original Shader Graph architecture and successive field/math/mask/color material nodes.  
**WG:** cross-cutting tests, performance, native compatibility, release; run appropriate gates after every vertical slice rather than waiting until the final epic.

**Immediate sequence:** W0 → reproduce high-impact W1/W2/W3 failures → fix visible P0 before launching the largest W8/W9 architecture work. Independent P1 improvements may run concurrently when file ownership is safe.

# 5. W0 — BASELINE, DIAGNOSTIC TOOLS AND TRUSTWORTHY REPRODUCTIONS

**Goal:** establish objective evidence before changing rendering, input, filesystem or architecture. **No premature cause claims.**

## W0.1 Baseline repository and native capability inventory

- Read live code and docs; determine supported BZN 1192/1196/other layout, TER v5, WAT v5 and verified SKY `1YKS` write fields; classify Stock/VSR/VRV separately.
- Record current renderer (Godot Compatibility/forward renderer where actually running), driver/GPU, map resolution, object count, 2D/3D viewport dimensions, 3D LOD settings, loaded mod assets, window/DPI scale and theme.
- Use safe fixture maps. Include: (a) empty 512²; (b) loaded Stock map; (c) object-heavy 1024²; (d) large 2048² if supported by hardware; (e) foliage with known alpha; (f) native water, known WAT; (g) fog `Start < End`, `Start >= End` and a no-fog control; (h) steep/flat terrain for Wire.
- Record source revisions, relevant export layout IDs, exact fixture hashes and native companion identities. Preserve every source file without in-place edits.

## W0.2 Performance probes

Instrument **rather than guess**:

- Frame time P50/P95/P99, CPU main-thread, render thread/GPU time, object count, 2D redraw count, `_draw()` elapsed, texture upload count/bytes, 3D chunk/LOD updates, renderer mesh counts and memory.
- Separate **idle** (no pointer movement) from hover/mouse motion, camera movement, resize, brush strokes and object transforms; report hot/warm asset caches.
- Compare 3D-only / 2D-only / 3D+2D with exactly the same map, view scale, renderer and object visibility; repeat multiple times to avoid one-time import effects.
- Record whether a 2D redraw actually rebuilds cached image tiles or merely repaints lightweight markers. Measure per-stage; don't blame `TopView._draw()` just because it traverses objects.
- Store concise CSV results keyed by hardware and source hash. Put units on all numbers. **Never invent baseline FPS or promise an unsupported percentage improvement.**

## W0.3 Visual/oracle evidence

- Screenshot same camera pose near/far/overhead for Solid, Wire, alpha foliage, water, fog, 2D+3D, Object Select, Node Studio, Shapes and docking.
- For render regressions, supplement screenshots with geometry/material/asset checks. Screenshot similarity alone is insufficient for a native data-format claim.
- For input interactions, generate event-trace tests (press, move, release, focus lost, Esc) and inspect final tool state and Undo.
- For source content, distinguish user observations from runtime reproductions and source-level hypotheses: `REPORTED`, `SOURCE_RISK`, `RED_REPRODUCED`, `FIXED_AND_GREEN`.

## W0.4 Acceptance checkpoint

- All 28 R-IDs on durable board, with baseline state and dependencies.
- At least one real reproduction per urgent user-visible problem, or explicit reason why reproduction environment is unavailable.
- Fresh compile/parse + focused existing suites GREEN before modifying code.
- No surprise Git/source mutation from profiling. Any measurement tool is temporary/bounded and documented.

---

# 6. W1 — VISUAL CORRECTNESS AND 2D/3D PERFORMANCE (R01, R08, R12)

## W1.1 R01: wireframe investigation and stable rendering

**User symptom:** Wire appears only in patches depending on camera angle; triangles/edges seem to disappear.

**Existing entrypoints:** `app/editor.gd` initializes wireframe generation; `app/render/terrain_view.gd:set_wireframe()` uses `Viewport.DEBUG_DRAW_WIREFRAME`, 3D terrain is chunked/LOD.

**Work packages:**

1. Reproduce from identical camera poses with 3D-only and combined view, near/far, low/grazing angle, steep hill, chunk boundary, solid/wire. Save real images.
2. Determine root cause: engine debug wire limitations vs unsupported renderer/backend, depth test/Z-fight, backface/culling, chunk/LOD seam, wire visibility, transparent/overlay material, near/far clipping or geometry data. Test hypotheses separately.
3. If engine debug visualization is unreliable, implement **terrain-specific wire overlay** instead of forcing every object to render in debug wire. Generate unique edges from the same terrain chunk topology; avoid duplicate shared edges and wrong LOD-border diagonals. Respect chunk ownership/caching.
4. Define view modes `Solid`, `Wire`, optionally `Solid+Wire`; choose visible contrast and depth policy (depth-aware, slight polygon offset or dedicated edge pass if supported) without floating black halos.
5. Preserve hit testing, brush cursor, selection outlines, vertex/color/material views, 2D/3D, theme contrast and camera orbit. Wire must not mutate terrain or create Undo.
6. Measure edge count, new mesh allocation, frame time with 512²/1024²/2048² and LOD switching. Build incrementally; no full-map line rebuild on camera motion.

**RED:** same stable terrain produces missing topology on current Wire under a reproducible camera angle or mismatched visible edge/triangle count.  
**GREEN:** continuous grounded edge visualization in multiple camera/LOD poses with no detached chunks or z-fight; overlays remain aligned after terrain sculpt and 3D+2D resizing.  
**DONE:** actual framebuffer screenshots and profiler comparison plus regression tests for topology/chunk seam invariants.

## W1.2 R08: alpha textures and foliage

**Entry:** `app/render/native_models.gd:material_for()`, asset decode/adapter and texture caches.

1. Identify true alpha in source pixel data (PNG/TGA/DDS, packed assets) and verify the converter preserves channels. Record source RGBA bounds/hash, not just visual guess.
2. Classify material policy: opaque, alpha-cutout (grass/leaves/fences), translucent. Select the supported `StandardMaterial3D` transparency/depth/cull behavior per class. Avoid global transparent blending.
3. Test alpha scissors/cutoffs, mipmap halos, premultiplied-alpha interpretation, lighting and two-sided foliage. Verify black backgrounds are not baked into source texture; if black is actual RGB with alpha=0, correct the material/render path rather than altering game assets.
4. Add a small asset oracle with known alpha cutout, semitransparent asset and fully opaque model. Include at least one real representative foliage model.
5. Compare Solid, Wire+Solid if available, low/high camera distances, game/editor target profiles, Godot Compatibility renderer and independent BZCC render where assets permit.

**RED:** black/opaque rectangle or wrong alpha at known transparent source pixels.  
**GREEN:** foliage cuts out correctly, opaque remains opaque, correct depth/occlusion and no sorting disaster.  
**DONE:** exact asset identities, screenshots, material-state assertions and acceptable performance; no asset modified in place.

## W1.3 R12: high object count + 2D FPS drop

**Source suspects to verify:** `top_view.gd:_draw()` draws object/path markers, `editor.gd` queues redraw on cursor, tile image/texture refresh, visible SubViewport, object index lookups, duplicated 2D/3D rendering, unnecessary repaints.

1. Run W0 benchmark matrix with 0/100/500/2000 safe objects, 512²/1024²/2048², idle/hover/camera/selection/paint. Report *frame time*, not only FPS.
2. Count 2D redraws and exact time spent in markers, paths, cursor, tile cache and GPU upload. Determine whether data traversal, CanvasItem draw calls, texture upload, repeated viewport resize or GPU composition dominates.
3. Implement one measurable optimization at a time: dirty-bit event routing, cached marker positions/metadata, batched draw where supported, separate cursor overlay from static raster, culling, throttled hidden-view refresh, zero-cost idle path, bounded texture upload.
4. Ensure brush pressure/selection and active preview updates are **not delayed** by a coarse global redraw throttle. Split cheap dynamic overlays from expensive static tiles.
5. When 2D hidden, suspend its expensive rendering/updates without dropping document changes; on reveal, reconstruct exact current state from authoritative document revisions.
6. Inspect resize/layout transitions to ensure there is never a second hidden live 3D render tree or duplicate object cache after moving a pane.
7. Validate object markers and paths after edits, document switch, undo/redo, scroll/zoom, selection and mod profile change.

**RED:** statistically reproducible combined-view regression with source/hardware details and isolated dominant stage.  
**GREEN:** measured reduction in **identified** unnecessary work, consistent marker accuracy and stable frame times without 3D-only regression.  
**DONE:** before/after P50/P95/P99 CPU/GPU/VRAM/RAM for the same fixture; no unsupported numerical performance claims.

## W1.4 Cross-cutting rendering gates

- No crashes when switching Solid/Wire while an object is selected, water visible or fog live.
- No native terrain/objects modified by any render-only operation.
- BZMAG and TER/BZN untouched for Wire/alpha-only source changes.
- Real GUI screenshots at 1280×720 and 1920×1080, representative high-DPI layout; actual gameplay proof reserved for changed native data or release milestones.

---

# 7. W2 — OBJECT AUTHORING AND CAMERA/INPUT (R07, R09–R11, R25–R28)

## W2.1 R11 + R07: obvious object selection, placement, inspection and deletion

**Existing:** Object Browser has `item_selected`→detail and `item_activated`→request place; `Editor.start_place_object`, Place at cursor, `move_object.gd`, `ObjectAttributesPanel`, native object writer capability tiers. Reuse these.

1. Define an explicit `Object Select`, `Object Place`, `Object Move/Transform` triad with active tool badge, cursor state, button/shortcut and Escape behavior. Terrain Brush cannot silently consume object-click gestures.
2. On **single-click asset selection**, update a prominent preview and show contextual `Place on Map`; offer configurable `Select → Place` fast mode (default can be intuitive Auto Place if it does not disrupt browsing/selection). Keep double-click placement and normal Place button as supported alternatives.
3. Show ghost/outline at valid terrain ray-cast sample, with team, ODF, template cloning/native writer availability and no-false-placeable badge. Explicitly refuse `PREVIEW_ONLY_UNSUPPORTED`, `MISSING_ASSET` or unverified native record cases.
4. LMB place, Shift+LMB continuous placement if the chosen mode uses that contract, Esc cancel, selection after successful place; consider Ctrl+Z immediately reversing exactly one placement.
5. Select object via 3D raycast **and** 2D markers with consistent stable document object identity (base vs added objects). Multi-select via well-documented modifier; keep Scene Tree/Viewport/Attributes synchronized.
6. Expose Delete, Duplicate, Move, Rotate from selected-object context menu, toolbar, shortcuts and Inspector. Disable or explain unsupported native actions instead of showing a button that silently does nothing.
7. Make error reporting useful: missing native writer, asset, collision, invalid target or stale selected UID; keep source map and Undo untouched on refusal.

**Required user journey:** browse → select visible item → enter Place → see ghost → click map → select it → drag → rotate → duplicate → delete → Undo/Redo → Save BZMAG → independent BZN reimport. Must work from a fresh session without hidden setup.

## W2.2 R26: reliable Move Object gestures and precise orientation

**Reported controls:** plain LMB move; a modifier-plus-LMB hold rotates to cursor direction; Shift+LMB rotates in 90° increments toward cursor. The user's string `Left + LButton` is not a standard modifier key name. **Do not silently invent an undocumented `Left` modifier.** Implement a coherent, configurable default, for example **Alt+LMB rotate to cursor**, **Shift+LMB 90° snapped rotate in Transform mode**, and expose/reconcile this with actual BZCC behavior after inspection. Preserve Shift multi-select in Select mode to avoid conflict.

- Create deterministic object hit testing and pick priority, including overlapping objects, camera angle, 2D/3D, transparent foliage and narrow props.
- Distinguish click/drag threshold in pixels scaled by DPI; no ghost drag from a normal click. Start valid transform only after threshold and proper owner admission.
- During Move use raycast-to-height/terrain plane and chosen Snap/Free mode; do not reconstruct Y unexpectedly. Show transform gizmo or visual guides with before/current values.
- Rotation-to-cursor must choose stable pivot and angle (`atan2` plane axis conventions), avoid jumps at 0°/360°, handle camera projection and insufficient displacement. Snap 90° deterministically using standard tie rounding.
- Commit once on mouse release, Cancel on Esc/right-click if appropriate, restore original transform on document switch or focus loss. No multiple Undo records for per-frame drag updates.
- For multi-select, define group pivot/centroid and preserve relative offsets; move/rotate through existing atomic batch operation where possible.
- Test object transforms with real BZN serialization constraints; show unsupported pitch/roll/scale rather than writing fake fields.

**RED:** first attempt to drag a selected object loses hit or unexpectedly stays in Brush/Move tool; drift/jump and missing Undo recorded.  
**GREEN:** first attempt works reliably across 2D/3D, exact drag/rotation states; safe native roundtrip and Undo.

## W2.3 R25: full, capability-aware Object Attributes

**Existing inspector** has X/Y/Z, Yaw, Label, Duplicate/Remove, Team/Class selection and Native Metadata. Extend it, don't replace it.

- Always show selected object identity (human name, ODF, team, native class, source/profile, UID), stable selection count and current tool.
- Transform: X, Y, Z, Yaw; add Pitch/Roll/Scale only if verified storage/preview and native writer support exists. For unsupported fields show explicit disabled/read-only reason, not pretend they export.
- `Place to Floor`/`Snap to Terrain` uses canonical terrain height sampling, optional configurable vertical offset and live preview. Toggle `Free Y` for airborne/bridge objects; validate compatibility with object class.
- Allow transform in local/world coordinates where meaningful; expose pivot and snapping without breaking native transforms.
- Show extended fields *by capability*: object label, faction/team, class, object-specific ODF parameters only when safely parsed and writable. Provenance/read-only fields must remain read-only; do not blindly expose every ODF key as a map-specific runtime setter.
- Multiple selection: show mixed values, batch-edit only supported common fields, one atomic Undo.
- Editor-only groups/parent constraints must not be written as unsupported native parent fields.
- Keep selection stable across table sort, browser pagination, layer reordering, document switch and async model loads.

## W2.4 R09 + R10: RTS camera and paint/navigation mouse contracts

**Current:** Orbit/Pan/Zoom/Fly exist; WASD only when Fly toggle is ON. User expects normal WASD and RTS-style view.

1. Add explicit camera profiles: **Orbit**, **RTS**, **Fly** (preserve current Fly). RTS should pan on horizontal plane relative to camera yaw, keep pitch/height consistent, clamp sensibly to map bounds and use frame delta. Optional edge scroll only with bounded config and no unexpected motion outside viewport.
2. Default WASD moves the active 3D camera in an editor-friendly standard mode; Q/E altitude or rotation only if mode clearly documents it. Normalize diagonal speed; Shift speed modifier configurable.
3. Do not capture keyboard input while LineEdit/TextEdit, preset dialogs, comboboxes or graph text fields own focus. Prevent shortcut collisions with Ctrl/Alt modifier actions.
4. Build **input arbitration table** by active tool/mode: `LMB` selected Foreground/paint in Brush, `RMB` Background in Paint where real game-editor parity confirms, RMB Orbit in Navigation or with modifier, MMB Pan, Wheel Zoom, Alt+LMB Object Rotate in Transform, Shift+LMB 90° Snap in Transform. No binding may invoke both camera and terrain changes.
5. Research official in-game editor semantics against available manuals/game runtime; original BZ2 LMB Foreground/RMB Background brush behavior is a useful reference but should not be asserted as tested BZCC 2.0.185 behavior without a game/original-editor check.
6. Persist camera profile and speed in user settings, not map native data. Preserve per-document saved camera view if already part of BZMAG policy.
7. Test with animation/hold painting, active opacity ladder, modal dialog, focus loss, 2D-only mode and FPS measurement.

**Deliverable:** one readable key-bindings table in help/UI and regression event traces proving zero camera/paint gesture conflicts.

## W2.5 R27 + R28: contextual Focus and reliable Reset/Back view

- Replace ambiguous `Focus` label/tooltip with clear context: `Focus Selected Object`, `Focus Selected Path`, `Focus Cursor`, `Focus Terrain`, or a menu with the current target shown. Provide target position in status/overlay when focusing. If selection missing, use last valid terrain cursor or document center, visibly explained.
- `Insert` resets camera to canonical **Top** or documented default view as requested, with stable center/pitch/yaw/zoom for current map. Test keyboard conflicts and viewport focus.
- Add adjacent `Back` action: restores previous camera view (camera position, target, yaw, pitch, zoom, projection and active mode). Preserve a bounded history, deduplicate tiny pointer movement, avoid pushing every frame, and define behavior across document change.
- Make `Reset View` different from editor `Reset Layout` and from Undo document changes. Zero map Undo for camera actions.
- Test Top→Orbit→Insert→Back, RTS→Fly→Back, selection focus→Back, zoom/resize and focus while typing.

## W2.6 Release acceptance for object and input work

- Test newly created native objects only for verified writer/layout/capability; use `TEMPLATE_CLONE_ONLY` where actually available and reject otherwise.
- Independent BZN decode before/after checks class/team/position/yaw and untouched bytes where required; Game launch on supported Stock 1192 fixture.
- Real GUI captures selected object, ghost placement, Move gizmo/indicator, rotated object, Attributes and camera view history; do not close W2 with only headless `object_authoring.gd`.

---

# 8. W3 — WATER, FOG AND LIVE TERRAIN SHAPING (R17, R18, R23)

## W3.1 R17: real visible textured water workflow

**Current source fact:** `terrain_view.gd:build_water_mesh()` creates WAT-tile triangles with `accentTeal` unshaded material; this is an editor visualization, not verified textured game water. `water_v5.gd` supports admitted native occupancy/height edits; simulation fields remain opaque.

**Work packages:**

1. Reproduce user confusion: toggle `Show Water`, paint coverage, change WAT layer height, screenshot 2D/3D and verify no silent hidden-view condition. Check whether water plane is actually under terrain, clipped, culled or blocked by another layer.
2. Introduce a clear **Water layer/Water Paint mode** with visible coverage and selected WAT layer, brush radius, paint/erase, water height, chosen preview texture/material, opacity and meaningful status. Show which fields are editor-only versus native-writable.
3. Read genuine water material/texture references via installed Stock/VSR/VRV assets when available; never invent native WAT texture field semantics. If the game derives water appearance elsewhere, select an **editor-preview material preset** but label it Approximate, with native export continuing to write only supported WAT coverage/height.
4. UV tiling: world-anchored scale, consistent across tiles, no seam across WAT blocks; use alpha blend/depth/normal and reasonable low-cost surface motion only if the game/editor context supports it. Avoid assuming physically-based water output can be preserved in native game format.
5. Fix draw order/terrain intersection so water is visible at and above relevant terrain; optional water surface outline and 2D filled coverage preview. Distinguish occluded areas from missing WAT data.
6. Ensure WAT editing changes actual supported coverage/height, one Undo per stroke, no source modification until Save/Export. Validate `water_layers_effective()` and `rebuild_water()` on undo, document switch and toggles.
7. Include a default texture fallback when asset unavailable, but show a warning rather than blank/invisible water. Preview must remain responsive on many tiles; cache shared mesh/material/UVs.

**RED:** user can edit coverage but no meaningful water surface/texture appears; numeric WAT record changes while visualization remains unintelligible.  
**GREEN:** water surface and material clearly visible, 2D/3D agree, selected WAT layer identifiable, height changes live, native WAT decoded/reimported correctly.  
**Native scope:** unknown water simulation/animation bytes stay opaque. Never claim game texture parity solely from editor preview.

## W3.2 R18: Fog controls visibly affect the viewport

**Source fact:** `apply_environment_preview()` enables fog only for finite `fog_start < fog_end`; otherwise it silently sets `env.fog_enabled=false`. The screenshot shows a Start value larger than End. `EnvironmentStudio` calls its mode `Approximate Editor Preview` and has a Preview checkbox.

1. Reproduce live fog with `Preview ON`, Start 100/End 700, far terrain, controlled camera and two distinct fog colors. Verify real renderer settings and scene environment assignment.
2. Reproduce invalid Start>=End explicitly. Replace silent disable with inline validation: show `Fog Start must be below Fog End`; retain last valid preview or use an explicit disabled-state indicator. Do not silently reorder authored values unless user selects a clear `Swap/Repair` action.
3. Wire live changes to `fog_start`, `fog_end`, fog color and visibility so sliders update 3D preview during drag with a bounded debounce; preserve Cancel/Undo and one history commit on Apply.
4. Verify differences across Compatibility/other supported Godot renderer paths, Camera near/far and environment override. If renderer cannot support exact effect, show an honest Approximate mode with meaningful fallback rather than falsely claiming native parity.
5. In preview, visually indicate fog range (optional subtle near/far overlay) and disabled/unsupported state. In Native export, write only verified `1YKS` fields via guarded SKY route; read-only layouts stay read-only.
6. Test `fogStart==fogEnd`, start>end, NaN/∞ admission, extreme but valid range, document switch, selected profile and game-time day/night conditions. Validate source SKY untouched outside admitted offsets.

**DONE:** controlled same-camera screenshots show visible near/far Fog change, invalid ranges produce an explanation, native SKY reimport matches admitted values, BZCC similarity characterized honestly.

## W3.3 R23: Shape Terrain `Live [x]` and preview lifecycle

**Source fact:** `SlopeStudioPanel.mark_dirty()` currently clears preview on many parameter changes; preview mode is an explicit button. Slider callbacks re-preview only when `_preview_armed` is true. User expects consistent Live mode rather than a preview that disappears.

1. Create a single, obvious **`Live [✓]`** toggle (default configurable/preserved), plus distinct **`Apply`** and **`Cancel`**. Avoid button states that look active yet have no preview.
2. On input change while Live is ON: capture current source revision, validate parameters cheaply, debounce expensive graph evaluation, compute from **committed/source baseline**, cancel/supersede stale jobs, update only the owned Shape Preview. Never incrementally distort an already previewed terrain.
3. On invalid values, retain last valid visualization if possible and show inline error; don't clear a foreign Sculpt/Color/Grayscale/Node preview without explicit consent. If Live OFF, changes update only parameters and show a clear `Preview unavailable until Live enabled` state.
4. Preserve preview across tweaks to profile, angle, height, width, falloff, mask min/max, symmetry and batch count. Eliminate arbitrary differences between slider and text-field callbacks.
5. `Apply` commits exactly one document transaction (or one non-destructive shape layer in the later W8 stage); `Cancel` restores original committed heights/materials. Tool switch/new map/Undo/Redo must close or preserve preview by documented owner policy.
6. Show live computation state non-blockingly (queued/updated/error) without flashing panels or stealing focus. Use bounds/dirty regions; throttle huge work without hiding the user's typed value.
7. Deterministic A → B → A and A → A checks for Slope and VRV Smooth/Rough/Relief. Test rapid parameter changes, case where an async worker finishes after document switch, and explicit ownership refusers.

**RED:** active preview disappears after changing profile/mask field, or repeat applies input to already previewed heights.  
**GREEN:** `Live [✓]` shows the latest valid preview, no cumulative drift, no false success, exact Cancel and one-Undo Apply.  
**DONE:** real GUI slider/choice/mask-input tests, BZMAG/Native TER after Apply, full terrain regression.

---

# 9. W4 — DISCOVERABILITY, ASSET BROWSER, TOP TOOLS AND NUMERIC INPUT (R03–R06, R14–R16, R20)

## W4.1 R15: real pagination instead of `Show More`

**Current:** `object_browser.gd` `PAGE_SIZE=260`, `visible_limit += PAGE_SIZE`, `Show More`. User wants pages, not a continuously appended mega-list.

- Replace progressive list with page-aware model: `page_index`, `page_size`, `total_filtered`, `page_count`, current filtered sort and stable selected asset ID. Navigation: First/Previous/Next/Last, page indicator `Page 3 / 17`, optionally page size 50/100/200 and direct page entry.
- Filter/search/faction/category/profile change resets to page 1 (or the page containing preserved selected asset if deliberately configured); selection must never silently move to the first unrelated ODF when changing pages.
- Virtualize only the visible page, with bounded UI construction. Keep search filter debounced for massive catalogs and ignore stale async asset scan results.
- Keyboard PageUp/PageDown, Home/End if no text field is focused; preserve scroll and focus. An asset may be selected by stable key across page changes; Place must act on that asset, not a reused local row index.
- Handle 0, 1, `PAGE_SIZE-1`, `PAGE_SIZE`, `PAGE_SIZE+1`, thousands of entries, deleted assets, profile switch and rapid search changes. Report filtered count and total count separately.

**DONE:** no `Show More` button; paging behaves predictably and memory/UI latency scale with visible page, not total entries. See `reference/R15_pagination.png`.

## W4.2 R16: understandable in-game Object names while preserving identifiers

**Current:** `_parse_odf_light` uses `unitName` from readable ODF when available; otherwise `displayName=stem`. Plenty of entries still look like cryptic ODF codes.

1. Inventory actual source of reliable names: ODF `unitName`, safe text fields, verified game/localization tables and installed mod metadata. Respect mod load order and file precedence. Do not invent a pretty name for an unknown mod asset.
2. Define the display policy: **`Human Name`** large, **`ODF filename`** secondary, optional Faction/Class/Native status; fall back visibly to ODF when no verified human name exists.
3. Build localization-capable name resolver with a bounded cache keyed by ODF + source asset hash + active profile + language. Handle duplicate names by showing distinct ODF IDs and source mod.
4. Search both names and codes, categories, team and mod profile. Sorting stable across pagination; corrupt/packed ODF parser failure does not crash UI.
5. For in-map objects, use actual native ODF identity to avoid confusing same names from two different mods. Display name must **not** be written into the BZN as a substitute for ODF path.

**DONE:** common Stock and loaded-mod objects show validated game-facing names where available; all entries always expose the exact ODF identity and capability tier. See `reference/R16_object_names.png`.

## W4.3 R05: Object Browser Tiles mode and thumbnails

- Add List/Tiles toggle in the existing Assets/Object Browser, not a new modal app. Tile includes thumbnail, readable name, ODF, faction/category and clear availability/serializability badge.
- Reuse `NativeModels`/asset adapter for preview. Generate thumbnails off the critical interaction path with a bounded per-frame queue; use small thumbnail viewport/mesh caches; don't instantiate thousands of full-size 3D models at once.
- Cache by source file hash, ODF + mesh/material refs, mod profile, renderer and thumbnail version. Invalidated when asset changes, not on every list refresh. Keep absolute resource limits and LRU/pruning policy.
- Fallback: explicit `No Preview` rather than an apparently valid substitute mesh; preserve text-only selection and placement where native writer exists but preview mesh is missing.
- Let users preview 360° or focus an asset in a compact panel if supported; no huge continuous render load for offscreen tiles.
- Test packed `.pak` assets, missing dependencies, transparency, cache warm/cold, cancellation during profile switch and 1000+ entries; pair with R12 profiler.

## W4.4 R20: promote Tools to the top

- Add a **primary tool shelf** to the top row: Brush, Sculpt/Shape, Object Select, Object Place, Move, Path, Water, Node/Graph where context valid. Show selected tool accent and useful tooltip/hotkey; no need to dig through Tools tab for basic actions.
- Use the existing `WorkspaceState.Tool` as the **single source of truth**. Clicking a top tool, Tools panel, menu, shortcut or viewport action must update the same state and Inspector context. Avoid duplicate toggle state.
- Show incompatible/disabled tool explanation; do not enable native mutation for unsupported object or map layout. Keep custom palettes (W7) able to mirror these actions later.
- Test rapid switching with active preview/stroke, document switch, missing map, theme changes, keyboard navigation, narrow screen and layout restore. See `reference/R20_tools.png`.

## W4.5 R06 + R04: responsive toolbar and readable labels

- Bound `path_list` ComboBox width (`Control.SIZE_EXPAND_FILL` is observed in source), use ellipsis/tooltip for long path names and a useful dropdown width; do not fill the whole toolbar with a single path selector.
- Define visual priority groups: Main commands; Tools; View; Paint/Path; Playtest. Use responsive overflow/secondary row instead of tiny buttons or enormous empty spaces.
- Test 1120×690, 1280×720, 1920×1080, 2560×1440 and 100/125/150/200% DPI; ensure path controls remain discoverable, no clipping.
- Audit all user-facing strings: replace `(Docked)`, `(No Modal Popup)`, internal version-like excuses with task-oriented names. Preserve developer documentation and precise errors where those terms are relevant.

## W4.6 R03: Houdini MMB Value Ladder stabilization

**Current:** `slider_field.gd` computes rung change from `round((screen_pos.y-anchor.y)/LADDER_STEP_PIXELS_Y)`. Slight accidental vertical drift changes precision.

- On MMB begin, capture input owner, original value, active rung, document field/UID, pointer origin and undo transaction. Use relative pointer motion where reliable; handle mouse leaving field/window and DPI.
- Introduce a deliberate-rung transition threshold/hysteresis and optional axis lock: small accidental diagonal motion changes horizontal value without switching precision; large intentional vertical motion selects a new rung. Once selected, maintain it until another deliberate threshold crossing, rather than re-evaluating it chaotically each frame.
- The display must show active precision, current value and gesture state. Clamped values should not generate spurious Undo.
- MMB release commits one change; Esc cancels to original value; loss of focus/closing editor resolves the staged gesture safely. Prevent overlap with viewport MMB Pan by GUI hit ownership.
- Test `SliderField` standalone and real Sculpt/Color Opacity, Fog, Water Height, Object X/Y/Z/Yaw, tool parameters; ensure cross-domain gesture guards remain GREEN.

## W4.7 R14: Remove from FileDialog Favorites

- First identify whether the active picker is Godot's embedded `FileDialog` or a native OS dialog. Test actual API behavior in Godot 4.7.2 before designing custom controls.
- Provide discoverable `Remove Favorite` on selected favorite (context menu or button) where the app controls that list; show confirm/cancel only as needed, without modal clutter.
- **Removing a favorite is not deleting the file/directory.** Never call filesystem delete for favorite-list manipulation.
- For OS-native dialogs, defer to supported OS behavior or clearly expose app-owned favorites separate from OS favorites; do not claim control over OS shell entries when unavailable.
- Verify persistence across dialogs/restart, long Unicode paths, missing folders, duplicate paths and failure to write app settings. See `reference/R14_favorites.png`.

---

# 10. W5 — OBJECT ATTRIBUTES AND FIRST UNIFIED LAYERS (R02, R22, R25)

This stage bridges quick object fixes to the large W8 document architecture.

## W5.1 Stable selected-entity model

- Audit `SceneTree`, `WorkspaceState`, `ObjectAttributesPanel`, `MapDocument` stable identifiers (`obj:base:*`, `obj:add:*`, layer UID, path ID, selected node, water layer). Define one selected-entity token independent of transient array row.
- Selected asset in Browser ≠ selected placed object; separate states clearly. Selection across Scene/2D/3D/Attributes uses stable identities, can survive redraw, sorting, undo and project reopen.
- Any async browser thumbnail or Graph job must validate document ID and generation before updating selection/Inspector. No ghost references or UI writing to previous document.

## W5.2 Object groups and safe floor placement (early architecture slice)

- Implement BZMAG-side **logical groups** for objects with stable group UID and parent group UID, but do **not** invent native BZN parent pointers. On export, compute verified world transforms for individual native objects and preserve existing object records/identity.
- Group rename, expand/collapse, group selection, batch move/rotate (if supported) and group visibility **in editor**. Distinguish hide in editor from suppress in Native Export; the latter needs explicit semantics and warnings.
- `Place to Floor` uses terrain height sample and optional offset, class-aware restrictions and Undo. Verify placement inside/outside map, roads/platforms, steep terrain and non-ground-based objects.
- Test native object pool references and mission scripts that depend on object identity; don't claim any arbitrary grouping can be exported as game hierarchy.

## W5.3 First layer-capability matrix

For each domain (Terrain/Height/Color/Procedural/Slope/Shape/Objects/Water/Paths/SKY/Mission), document:

- native representation and verified write capability,
- preview-only vs commit/bake data,
- stable identity and ordering,
- what Enable/Disable/Mute/Solo means,
- whether blend/combine is valid and mathematical semantics,
- legal parent/group relationships,
- export outcome (supported, bake-to-native, editor-only, blocked),
- Undo/Redo ownership and byte-level preservation requirements.

**Do not create a single universal Blend Mode enum and apply it to Objects, Paths and SKY.** Height ADD/MIN/MAX, Color opacity/compositing, water occupancy and object group visibility have different semantics.

---

# 11. W6 — NODE STUDIO THAT AN ARTIST CAN ACTUALLY USE (R24)

**Source reality:** `node_studio.gd` has an actual GraphEdit, layer stack, typed connection validation, COMMITTED/DRAFT/PREVIEW/BAKED lifecycle, async revision guards and a Bake path. The user sees nodes but doesn't understand what to connect, edit or expect. Solve the **onboarding and observable outcome**, preserving the backend.

## W6.1 First useful node walkthrough in the UI

Provide a guided, optional built-in example that works on a safe map:

1. `Add Noise` or existing procedural source.
2. Connect to Height Delta/Mask/Color output as supported.
3. Select the node; its tunable parameters appear clearly in Attributes (with units, sliders, descriptions, preview swatch).
4. Adjust a value; a visible, bounded `Live` preview updates on the map.
5. Show what the output affects (height, RGB, tile ID, mask) and which Layer receives it.
6. `Apply/Bake` commits exactly one undoable mutation, or stores a non-destructive procedural layer in W8.
7. `Undo`, change settings, re-preview, Save/Reopen and Native Export.

Put visible labels/actions: `Add Node`, `Connect`, `Preview / Live`, `Apply`, `Reset`, `Examples`, `Problems`. Show connection port types rather than hidden arbitrary colors.

## W6.2 Graph interaction

- Searchable add-node menu with categories and human descriptions, sane placement near cursor, keyboard selection, connected-port drag, multi-select, duplicate/copy/paste, align/arrange, zoom-to-fit and `F` focus selected node where no key conflict.
- Selecting a node highlights its graph location, upstream/downstream links, active output and matching Attributes. Clicking empty canvas does not silently destroy draft state.
- Invalid socket type/cycle, missing output, unsupported sample domain and stale async preview must produce actionable inline diagnostics. No silent no-op graph.
- Make graph previews explicit: selected node thumbnail/region preview, upstream result where useful, full graph output and native-bake difference. A graph that outputs nothing must say **why**.
- Preserve existing draft merge semantics across tab switch, document switch and other layer edits; warn honestly on conflicts.

## W6.3 Deterministic evaluation and proof

- Input graph schema version, stable node UID/edge IDs, deterministic seeds, strict finite param validation, type checking, cycle detection, bounded work and dirty propagation.
- Golden fixture with a simple graph: Constant Height → Mask → Add; verify predictable sample values, result fields and one Undo after Apply. Save/reopen graph and re-evaluate exact outputs.
- Rapid slider changes: asynchronous generation token prevents late older result from overwriting a newer one; foreign Sculpt/Color/Grayscale preview is not silently replaced.
- Measure graph evaluation cost and cache reuse for small/large regions; do not update full 2048² graph on every pointer pixel movement.

**DONE:** an uninstructed tester can create one node chain, predict the effect, see it live, edit, apply, undo and reopen without asking what the node canvas is for. See `reference/R24_nodes.png`.

---

# 12. W7 — PERSONAL PALETTES AND FLEXIBLE SINGLE-WINDOW DOCKING (R13, R19)

## W7.1 R13: 2D viewport under Attributes (first vertical slice)

**Current:** fixed left/center/right split and optional center 2D stack; the user specifically wants 2D View at the right under Attributes.

1. Assign stable panel IDs (`scene`, `layers`, `assets`, `tools`, `viewport3d`, `viewport2d`, `attributes`, `node-studio`, diagnostics). Panel instance identity must survive moves.
2. Build minimal drag/drop docking targets for `viewport2d`: right bottom under Attributes as a vertical split; restore to center; swap with tab if supported. **Do not duplicate `SubViewport` renderers on move.**
3. Persist split orientation, relative sizing, tabs and active panel in versioned `WorkspaceState` user config; load safely, migrate old 3-column presets and recover corrupt layout to Golden Default.
4. While moving panel, freeze conflicting mouse painting safely but do not cancel underlying independent compilation/SAIPEN work. Reattach input handlers without duplicate signal connections or preview loss.
5. Check 2D interaction, selection, brush coordinates, grayscale, object markers and FPS after docking/resize; compare renderer creation count before/after.

## W7.2 Generalize the docking tree

- Use a versioned tree of split nodes and tab groups; valid leaves reference stable panel IDs, not path-dependent Control names. Accept left/right/top/bottom, split horiz/vert, tab into group, reorder tabs and collapse/restore.
- Document rules for non-reparentable runtime nodes; where Godot Control reparent requires care, move only actual view `Control` and preserve existing SubViewport state, signal owners and active camera.
- Constrain minimum sizes and reachable drag targets; avoid flickering, hidden sidebar, infinite splitting or lost panes after DPI/monitor changes.
- `Reset Layout` recovers one good arrangement; `Save Workspace`/`Load Workspace` persist user choices. Existing six Workspace Presets remain available, can use new layout representation.
- Save user layout separately from map native content; project-specific workspace persistence only if explicitly supported and migration-safe.

## W7.3 R19: Palette Manager

**Goal:** customize visible command buttons and sets like DCC applications, not copy any proprietary palette UI code.

- Create a **central command registry**: stable command ID, localized label, icon/theme token, shortcut, category, applicable tool/document context, enabled predicate and audited action. Reuse the same registry for main toolbar, Tools shelf, menu and custom palettes.
- Palette Manager can create/rename/delete user palettes, drag commands onto palette, reorder/group/remove buttons, choose layout (row/column/grid), icon/text size and placement in docked workspace. Support `Reset to Default` without destroying saved palettes.
- Store a versioned JSON/user config per profile with migration, atomic write, bounds and invalid-command fallback. Export/import palette configurations with strict validation; **never execute arbitrary imported scripts/shell commands**.
- A custom button is a view of an existing action, never a duplicated implementation. Enabled/active status must match `WorkspaceState` and document capability gating.
- Handle missing command ID after upgrading app: show disabled placeholder and repair options; don't crash or silently invoke another command.
- Keyboard accessibility/tooltip/focus order preserved; test Gold Default and all existing themes and DPI scales.

**DONE:** user can put Brush/Water/Object Move/Preview/Playtest buttons into a new palette, rearrange, save, restart and invoke identical verified commands from the customized location. No separate Electron window.

---

# 13. W8 — UNIFIED NON-DESTRUCTIVE AUTHORING LAYERS (R02, R22)

**This is a major architectural epic, not one ticket.** It starts after core selection, preview ownership and persistence probes are stable. The goal is *predictable separate editability*, not pretending every native map field is a Photoshop pixel layer.

## W8.1 Domain capability and semantics contract

Define a typed authoring layer abstraction, with versioned serialization and a capability table. Example conceptual fields (adapt to existing code instead of replacing it):

```text
LayerRecord {
  uid: stable per-document ID
  kind: SCULPT | COLOR | PROCEDURAL | SLOPE_SHAPE | OBJECT_GROUP |
        WATER_GROUP | PATH_GROUP | ENVIRONMENT_REFERENCE | ...
  name: string
  parent_group_uid: optional stable group
  order: integer within compatible domain
  enabled_for_composition: boolean, where supported
  editor_visible: boolean
  solo_preview: boolean (editor-side; not automatically export)
  opacity/mask/blend: only for supported layer kinds
  payload: typed versioned data / linked existing layer UID
  revision: monotonically advancing identity for invalidation
}
```

**Critical distinctions:**

- `editor_visible`: controls GUI drawing/selection; not automatic Native Export deletion.
- `enabled_for_composition` / Mute: whether an authoring contribution participates in composed map; changing export output requires explicit visible status and Undo.
- `solo_preview`: temporary analysis of one or multiple layer contributions, **must not silently change native export target** unless an explicit `Export Solo` operation is designed and confirmed.
- `blend`/`opacity`: valid for scalar heightfields and color/masks with tested math. Not generic for BZN objects, WAT occupancy, mission DLL or SKY layout.
- Editor Group/Parent: metadata organizing independent entities. Native object transforms/relations need separate verified writer semantics.

## W8.2 Separate data lanes and evaluation order

Create an explicit composition graph ordering within compatible domains:

- Terrain base → Sculpt deltas → Shape/Slope operators → procedural heightfield → material masks/colors/tiles, with **documented** configurable ordering where meaningful.
- Water coverage and elevation reference the composed terrain for display but are serialized to admitted WAT fields only.
- Objects and paths reference world coordinates / authored groups; do not become height samples, and group visibility does not imply native deletion.
- Environment/Mission metadata use verified field writers; preview and authoring layers are bounded, not generic freeform bytes.
- Cyclic dependencies and cross-domain references must be rejected or resolved by documented DAG order. No infinite graph evaluation.

Define preview evaluator that can answer: `what would this layer contribute?`, `what would map look like with layer muted?`, `what is exportable?` with cached revisions and dirty-region propagation.

## W8.3 First complete vertical slice — Slope/Shape as a layer

Start with one supported Shape operation (e.g. Slope Plane/Shape Terrain), not every algorithm at once:

1. User creates `Slope Shape Layer` from Slope Studio rather than baking directly into native heights.
2. Layer stores schema, stable UID, parameters, target region, source/reference revision, enabled state, preview owner and deterministic seed if needed.
3. Layer can be selected in Scene/Layers; Attributes shows parameters; **Live** editing recomputes contribution without mutating base native terrain.
4. Reorder within documented compatible group; toggle Mute/Solo; rename; duplicate; parent under a logical group; each commit has exact Undo/Redo.
5. Composition above/below another Sculpt Layer must have deterministic math and clear bounds. Source sampling must not accidentally compound a previously displayed preview.
6. Save BZMAG → close/reopen → same parameter values, UID/order/mute state, exact composed sample heights; previous BZMAG versions migrate or load with safe defaults.
7. Native TER export stages a *composed* heightfield, reimports decoded samples, keeps originals byte-identical and makes no custom unsupported native layer chunks.
8. If a map exceeds validation bounds or operation cannot be serialized, show explicit failure without partial mutation.

Only after this slice passes: add VRV smooth/rough/relief authoring layers and other Slope/Shape variants, with bounded work/perf tests.

## W8.4 Solo/Mute and logical groups

- **Solo** selects an editor preview subset; should not destructively reorder history or surprise Native Export. Visible `SOLO PREVIEW` banner with `Exit Solo` and accurate commit/export warnings.
- **Mute** explicit composition toggle, undoable if it changes effective map output; no-op zero Undo.
- Parent/Child supports stable group UID, cycle rejection, duplicate/reparent, cross-group order and group rename; expanded/selected states stored in user workspace/BZMAG as appropriate.
- Group of Objects is a transform/selection convenience; group of terrain authoring layers is an evaluation group. Preserve domain semantics; no `object.opacity` nonsense.
- Test nested groups (depth limits), group deletion/reparent (children policy), UID reuse after Undo, reorder while async graph evaluating, partial map load and recovery.

## W8.5 Layer-specific Undo without rewriting history backward

The user requests independent change history per layer. Do **not** implement this by blindly removing an old `Undo` event from a global stack: later layers may depend on that event.

Safe staged approach:

1. Keep global chronological authoritative journal, with every change annotated by `layer_uid`, `domain`, `transaction_id`, `source_revision`, old/new payload and dependent layer revisions.
2. Provide an inspector **history filter** ("changes affecting this layer") as a read-only first slice. An operation can be focused/reverted **only when dependency-safe**.
3. For true layer-local Undo, implement validated inverse operation or compensating transaction at the current head, with a checked dependency graph and one normal global history entry; otherwise explicitly refuse with reason and offer global Undo/duplicate-as-new-layer. Never silently rewrite another layer's contribution.
4. Save/reopen authoring history if supported by BZMAG version; otherwise document scope (session-only vs persisted) clearly. Prevent unbounded journal growth and preserve crash recovery.
5. Test: interleaved A-edit, B-edit, A-edit; locally undo A's last change; B unaffected; global undo order remains coherent; save/reopen and export exact.

**DONE:** user can separately inspect, enable/disable, edit and safely revert layer contributions with predictable effects; not necessarily arbitrary historic timeline surgery for native operations.

## W8.6 Migration and native-compatibility contract

- BZMAG schema migration must be additive and versioned; old projects (without new groups/layers) open correctly, save without data loss and retain current map id/version.
- Preserve existing `color_layers.gd`, `sculpt_layers.gd`, `height_graph.gd` data models unless refactoring has an explicit migration gate. Prefer adapters and stable references instead of duplicating layer payloads.
- Keep native export a **staged separate destination** with byte-checked independent reimport; user-owned source maps never edited in place by layer previews.
- Build a per-layer exported-effects report: baked heightfields, RGB/tiles, WAT coverage/height, objects and paths, read-only SKY fields. Unsupported authoring effects must show `PREVIEW_ONLY` / `NOT_EXPORTED` instead of fake GAME parity.
- Benchmark 8, 32, 128 authoring items where permitted and 2048² terrain; no full material/height recomputation when toggling an unrelated object group if a cached dependency graph can avoid it.

---

# 14. W9 — FULL PROCEDURAL TERRAIN TEXTURING / SHADER GRAPH (R21)

**Long-horizon major feature.** User wants a creatively powerful, node-based terrain shading/compositing workflow analogous in *function* to modern DCC procedural graphs (Ramp, Edge, Blur, Noise, Masks, blend operations and order). Implement original algorithms and UI, **not** copies of proprietary Redshift/Maxon code, shader assets, node artwork or branded UI.

## W9.1 Clarify two output tiers from the first prototype

**Tier A — Editor/GPU visual preview:** sophisticated textures, normals, triplanar mapping, procedural shading and filters may render only in MAP MAG's Godot viewport.

**Tier B — Game-compatible Native Export:** verified BZCC TER RGB/Tile data has finite resolution and supported fields. Only baked/composited values representable by the native format are exported. Unsupported preview effects are clearly marked `EDITOR PREVIEW ONLY`; do not claim that custom GPU shader graphs run in BZCC without a separately verified game shader/asset pipeline.

Every node shows its supported target output: Height, Scalar Mask, Color/RGB, Tile Weights/IDs, Shader Preview, or Editor-only. The export report tells the user which nodes are baked, approximated or blocked.

## W9.2 Typed graph IR and schema

- Reuse and extend `GraphEdit` UX and existing `height_graph.gd` infrastructure where practical; evaluate whether a separate `TerrainShaderGraph` model is needed to avoid overloading height-layer syntax.
- Versioned nodes with stable UID, type ID, named typed sockets, defaults, parameter units/ranges, deterministic seeds, embedded serialized data references, position and group metadata. Connections validate compatible types.
- Recommended socket types: `Float/ScalarField`, `Vector2Field`, `Vector3Field`, `ColorField`, `MaskField`, `HeightField`, `SlopeField`, `CurvatureField`, `Texture2D`, `Material/TileWeights`, optional geometry context. Explicit conversions, no silent coercions.
- Coordinate spaces: terrain sample XY/XZ, world meters, normalized UV, texture UV; document gradients, falloffs, wrap and edge policies. Tests at boundaries/negative origin and differing map resolutions.
- DAG validation, cycle rejection, unreachable-node diagnostics, topological evaluation, subgraph caching, dirty-region propagation and request cancellation using `document_id`/graph UID/revision/generation.
- Hard finite/input validation, bounded resources and safe loading from untrusted project data; no arbitrary shell/script execution from graph files.

## W9.3 Vertical-slice node library (implement in dependency order)

**Slice 1 — inspectable scalar/color graph**

- Constant Float / Constant Color.
- Input Terrain Height / Slope / Normal.
- Remap/Range and Clamp.
- Gradient/Ramp with draggable stops, interpolation modes and precise numeric values.
- Add/Multiply/Min/Max and Mix/Blend with opacity/mask.
- Output Mask / Output Color (with deterministic native-bake route).

**Acceptance:** create height-based color ramp with mask → preview → compare sample RGB → Native TER bake → independent reimport. All parameters visible in Attributes; Undo/Redo and Save/Reopen.

**Slice 2 — noise and procedural sources**

- Noise with deterministic seed, scale, octaves, persistence/lacunarity, optional domain warp; start with original open algorithms (simplex/value/FBM) and verify performance; no proprietary Maxon Noise cloning.
- Voronoi/cellular where useful, random per-tile/stamp, gradient noises.
- Domain transforms: Translate/Rotate/Scale/Triplanar sampling as supported.
- Height/Slope masks, curvature/convexity and blend masks.

**Acceptance:** identical seed + coordinates yields identical result across sessions/hardware within documented tolerance; masked noise affects selected terrain without full-map per-frame overhead.

**Slice 3 — image filters and edge operators**

- Blur (separable Gaussian/box/bilateral as justified), Edge Detect (Sobel/terrain derivative), Sharpen, Erode/Dilate (morphological masks), Levels/Contrast/Gamma.
- Each node defines kernel radius, boundary policy, units and maximum resource cost. Prefer tile/dirty-region scheduling with halo margins rather than recomputing every output for a small brush edit.
- GPU preview and CPU deterministic reference must match within specified tolerance. For native RGB quantization use exact reference compositing oracle.

**Slice 4 — artistic color/tiles/materials**

- Gradient/Ramp colorization, texture-splat inputs, RGB compositing, mask combine, multi-texture allocation within actual runtime slot budget, tile weight/output nodes.
- Preset materials and saved subgraphs (user data, versioned, strict validation); shared node groups/macros only once core serialization is stable.
- Node thumbnails, mini histogram/preview, contextual parameter inspector, search favorites, duplicate/copy/paste, optional graph auto-layout.

**Slice 5 — scaling and compositing**

- Subgraph references and reusable graph instances, `Layer Input`/`Layer Output`, stable evaluation order, cross-layer connections with explicit dependency UI, cancellation/revision rules and safe dependency cycles rejection.
- Shader graph integrates into W8 layer tree as a non-destructive authoring layer with Solo/Mute/opacity/masks as permitted. No independent second document model.

## W9.4 Preview evaluation model

- Use deterministic CPU evaluator as a correctness oracle (vectorized arrays/packed buffers, bounded memory), with GPU material/shader accelerated preview where practical; runtime performance and fidelity comparison decide whether GPU processing is needed for large graphs.
- Dirty-tile/region cache keyed by graph fingerprint, node revision, source material/height revision, domain/seed and sample resolution. Invalidate downstream only.
- Show preview at coarse/final quality with explicit resolution indicator; asynchronous progressive refine under a per-frame work budget, never freeze UI for a 2048² graph while a slider is dragged.
- Preview of selected node separate from final graph output; toggling node Solo displays only an analysis view, not an unintended permanent Native Export change.
- Explicit Bake button with transaction preflight and one history entry or a W8 non-destructive output layer. Error/Cancel preserves previous foreign preview and committed data.
- Document topological limit: baseline `height_graph.gd` has `MAX_LAYERS=8`. Do not simply delete safety bounds; replace hard arbitrary limits with measured, configurable resource budgets and migration tests when scaling is proven.

## W9.5 Shader Graph validation and parity tests

- Golden graphs: Constant → Ramp → Mask → RGB, Slope → Edge → Mix, Height → Noise → Blur → Color, multi-layer combined graph, malformed graph with cycle, invalid domain and missing resource.
- Per-node mathematical oracles (RGB quantization, blur impulse response, edge on known plateau, noise determinism, min/max algebra) and near-boundary tests.
- Graph with 10/50/200 nodes as resources permit, repeated previews, rapid parameter updates, viewport resize, low memory conditions, slow asset load, stale async generation and Undo/Redo.
- Save BZMAG/reopen exact graph topology, parameters, linked asset identities and UUIDs. Missing texture should produce recoverable placeholder, not silently swap an unrelated asset.
- Independent Native TER RGB/tile decode for supported outputs; game launch on Stock fixture. Explain preview-only effects where no native representation exists.

**DONE criterion:** user can construct a genuinely useful procedural texturing network, see intermediate and final outputs, edit in real time, persist it, bake/export representable results, recover from failure and understand limitations. A pretty GraphEdit canvas alone is not completion.

---

# 15. CROSS-CUTTING QUALITY / ACCEPTANCE PYRAMID

## 15.1 Correct verification level for each change

| Gate | Required for | Standard |
|---|---|---|
| G0 Static/parse | Every source change | Godot GDScript parse/import and lint check; no syntax errors |
| G1 Focused behavioral RED/GREEN | Every reported defect/feature contract | Same oracle before/after, expected assertion, actual exit codes/hashes |
| G2 Unit/integration | Every atomic feature | Existing `Test-Terrain.ps1` family and relevant dedicated tests; no regressions |
| G3 Real GUI/GPU | Visual, docking, input, camera, panels, node, Water/Fog, object workflow | Actual visible Godot window, simulated/real input, screenshots and framebuffer oracles |
| G4 Data roundtrip | Any BZMAG/Native edit | Save/reopen, independent TER/BZN/WAT/SKY reimport, exact supported bytes/samples |
| G5 Performance | W1, W7 docking render, W9 graph; any hot-path change | Before/after under same fixture, P50/P95/P99 CPU/GPU, RAM, cache cold/warm |
| G6 GAME | Native exporter change or release milestone | Owned Stock 1192, MISSION/RUN/normal shutdown, no SAVEGAME CORRUPT |
| G7 Full canonical RELEASE | Major integration checkpoint and final release | Exact clean source/build identity, mandatory selected stages all PASS, no fabricated SKIPPED coverage |

**Efficiency rule:** do not run full GAME and performance suites after changing a tooltip; do run source parse + focused GUI. Run G6 for native semantic changes and at milestone release gates. Use targeted tests to keep cumulative test time reasonable.

## 15.2 Source and evidence binding

Each evidence record includes: R-ID/WP-ID, Git SHA, working-tree/source fingerprint (dirty/clean separately), test code hash, exact fixture/hash, command/arguments, run ownership token, timestamp, renderer/hardware if visual/perf, exit code, PASS/FAIL/SKIP/BLOCKED, log path and SHA, screenshots/raw sample values, and changed-state proof.

Do **not** cite a T-76 development build as evidence that new Wire/Water/Graph changes passed. Do **not** call `12 PASS / 2 SKIPPED` a full release.

## 15.3 Script/harness baseline

Godot: `V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe`  
Game: `V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R`  
References: `V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv` when required; existing project references take precedence.

Reference commands **after confirming current parameters in AGENTS.md/scripts**:

```powershell
# Focused terrain/path/autosave family; expected three FAILURES: 0 sections.
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Terrain.ps1 -Godot 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe'

# Selected integration, report actual SKIPPED rather than claiming full release.
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level INTEGRATION -StageTimeoutMs 420000

# Requires documented clean-source policy. Inspect generated manifest.
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Build-Desktop.ps1 -Godot 'V:/__STORE_V/_SOFT/Godot/4.7.2-stable/Godot_v4.7.2-stable_win64.exe' -ToRoot -RequireClean

# Only when game/GUI ownership and prerequisites genuinely available.
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 420000
```

Avoid long repeated suites for unchanged tree. Preserve script log output and run token. Use a smaller targeted test before full acceptance. For source research use `py -3.11` on the Windows host if needed; do not assume Bash or generic `python` is supported there.

## 15.4 Native compatibility truth matrix

Maintain independent rows for:

- Stock BZN 1192 with verified native launch and terrain/objects/water.
- VSR/VRV BZN 1196 using **actual** converter/asset sources when available.
- Other layouts accepted only under existing `CompatibilityEngine` support, never inferred by visual success.
- TER v5 height + RGB + tiles + untouched lane bytes, including game quantization (`granularity`, frequently 0.1m).
- BZN objects/path tables including class-specific native new-object writer cases and template-clone-only restrictions.
- WAT v5 occupancy/height (opaque simulation fields preserved).
- SKY `1YKS` only for verified layout/field slots; unsupported `.SKY` layouts remain read-only.

For each changed native field, **independent decoder** reimport is mandatory. Game MISSION/RUN does not prove byte-level correctness. Editor screenshot does not prove in-game shader/water parity.

## 15.5 GUI matrix and accessibility

- Window sizes: 1120×690, 1280×720, 1920×1080, 2560×1440; DPI scales: 100/125/150/200% as supported.
- Themes: Golden Default, Vintage Dark, Vintage Classic, Nord.
- Input: mouse LMB/RMB/MMB/wheel, keyboard with focus, multi-select modifiers, focus lost, resize, tab switch, selection stale, document switch, Esc, Undo/Redo.
- Tool combinations: 2D-only, 3D-only, combined, relocated 2D, full-screen, Wire/Solid, Fog/Water, 100/500/2000 object fixtures.
- Usability acceptance: visible tool state, no hidden click sequence, actionable errors, contrast/tooltip/keyboard focus and no dock-induced sidebar flicker.

## 15.6 Definition of DONE

For each R-ID, record:

1. Affected files and pre/post source identity.
2. User symptom/final workflow in natural language.
3. Behavior/oracle proving bug before change or why no safe RED is possible.
4. Actual implementation with bounded scope and reviewer audit.
5. Focused GREEN + relevant regression suites.
6. Real GUI screenshot/interaction for user-visible changes.
7. BZMAG/Native proof if semantics changed.
8. Performance measurement if hot paths touched.
9. Remaining limitations/unsupported profiles; truthful SKIPPED/BLOCKED.
10. Clean/recoverable Git and next queued task.

No work package is DONE merely because a new checkbox or command exists. A broad W8/W9 epic may remain `IN_PROGRESS` through many successful independent slices; this is normal and not grounds to stop.

# 16. DETAILED EXECUTABLE BACKLOG / SEED TICKETS

These are **work-package identifiers**, not pre-existing SAIPEN ticket numbers. Create or associate legitimate local tickets with them through the existing workflow; don't force-match a nonexistent SAIPEN ID. Dependencies refer to package IDs. After each verified package, choose another dependency-ready package autonomously.

| WP | R-IDs | Depends | Concrete work item | Minimum completion proof |
|---|---|---|---|---|
| WP-001 | ALL | none | Live Git/SAIPEN/format capability inventory, preserve T-76 | Current hashes, status, no lost files |
| WP-002 | R01/R08 | WP-001 | Deterministic Wire and foliage alpha test fixtures | Actual screenshots, alpha/mesh oracles |
| WP-003 | R12 | WP-001 | 2D/3D/combined profiler with object-count matrix | Same-hardware P50/P95/P99 CSV |
| WP-004 | R01 | WP-002 | Wire root-cause experiment and first correct edge overlay if needed | Reproduction → verified rendering fix |
| WP-005 | R08 | WP-002 | ODF/mesh/texture alpha decode and material policy | No black matte on real foliage |
| WP-006 | R12 | WP-003 | Identify exactly one 2D frame-time hot path | Stage profiler evidence |
| WP-007 | R12 | WP-006 | Optimize 2D idle/cursor redraw path | Same-fixture before/after, correct overlays |
| WP-008 | R12 | WP-006 | Optimize object marker or texture upload bottleneck if measured | Scaling test, no missing markers |
| WP-009 | R07/R11 | WP-001 | Object tool state and selection-to-place RED | Click traces, stable tool state |
| WP-010 | R07/R11 | WP-009 | Single-click/quick-place/ghost placement UX | Native admitted object + GUI proof |
| WP-011 | R26 | WP-009 | Reliable Select/Move drag threshold + hit testing | First drag works, one Undo |
| WP-012 | R26 | WP-011 | Rotate-to-cursor and 90° snap with conflict-free bindings | Angles/3D/2D event tests |
| WP-013 | R25 | WP-010 | Object Attributes capability matrix and Place to Floor | Exact positions, editor/native statuses |
| WP-014 | R07/R25 | WP-011 | Batch object selection/group transforms | Multi-object atomic undo/native reimport |
| WP-015 | R09/R10 | WP-001 | Input-context matrix, keybind audit and camera baseline | No RMB paint/orbit double action |
| WP-016 | R10 | WP-015 | Default viewport-focused WASD | Real input, typing unaffected |
| WP-017 | R09 | WP-015 | RTS camera navigation profile | Motion/orientation/bounds proof |
| WP-018 | R09 | WP-015 | Foreground/Background brush parity under explicit input contexts | LMB/RMB actions tested, camera unaffected |
| WP-019 | R27/R28 | WP-017 | Contextual Focus, Insert Reset, Back view history | Consistent camera snapshot restoration |
| WP-020 | R17 | WP-001 | WAT fixture and water visibility diagnosis | WAT occupancy + 2D/3D screenshots |
| WP-021 | R17 | WP-020 | Textured water visual with UV/depth/fallback | Water clearly visible, native untouched |
| WP-022 | R17 | WP-021 | Water Attributes and WAT native export verification | Known height/coverage independent reimport |
| WP-023 | R18 | WP-001 | Fog `Start>=End` reproduction, invalid-state messaging | Visible valid Fog and explicit refusal |
| WP-024 | R18 | WP-023 | Live Fog preview and SKY `1YKS` serialization tests | Screenshots + verified native fields |
| WP-025 | R23 | WP-001 | Shape Live ownership/clear-before-validation RED | Existing preview preserved on invalid edit |
| WP-026 | R23 | WP-025 | `Live [x]` controls, debounce and generation guards | Rapid A/B/A same-result tests |
| WP-027 | R23 | WP-026 | Shape Apply/Cancel/Undo + Native TER oracle | One Undo; no preview data serialized |
| WP-028 | R15 | WP-001 | Object Browser page model and buttons | Stable selection/page+filter tests |
| WP-029 | R16 | WP-028 | ODF + localized display-name resolver | Human name and raw code visible |
| WP-030 | R05 | WP-028 | Lazy Object Tiles preview renderer and cache | Visible tiles without catalog stall |
| WP-031 | R20 | WP-001 | Main top tool shelf tied to WorkspaceState | Tool sync/active states/mode safety |
| WP-032 | R06/R04 | WP-031 | Responsive toolbar and functional UI labels | Multiple viewport/DPI screenshots |
| WP-033 | R03 | WP-001 | MMB Ladder gesture capture/hysteresis RED/GREEN | Stable rung, exactly one Commit/Cancel |
| WP-034 | R14 | WP-001 | Favorites add/remove + persistence, native dialog distinction | Folder never deleted |
| WP-035 | R24 | WP-001 | Node Studio usability first-flow GUI fixture | Create/connect/inspect/preview/apply |
| WP-036 | R24 | WP-035 | Node search/typed socket indicators/example templates | Invalid graph explains why |
| WP-037 | R24 | WP-036 | Async preview cancellation/revision tests, graph Save/Reopen | No stale result, one Undo Bake |
| WP-038 | R13 | WP-001 | Stable panel registry; 2D under Attributes | Same live viewport, no duplicate signals |
| WP-039 | R13 | WP-038 | Versioned split/tab tree, drag docking, Reset/Save | Layout restored after restart |
| WP-040 | R19 | WP-031 | Central command registry and safe palette schema | Same action from all entrypoints |
| WP-041 | R19 | WP-040/WP-039 | Palette Manager UI, storage, import/export | User palette persists and invokes commands |
| WP-042 | R02/R22 | WP-001 | Typed capability matrix by native/editor domain | Written audited matrix + refusals |
| WP-043 | R02/R22 | WP-042/WP-013 | Stable Group/Parent IDs, object logical grouping | No fabricated BZN parent pointers |
| WP-044 | R02/R22 | WP-042/WP-027 | Non-destructive Slope/Shape layer proof-of-concept | BZMAG+TER heights exact |
| WP-045 | R02/R22 | WP-044 | Reorder/Mute/Solo + composition graph | Sample values and no silent export change |
| WP-046 | R22 | WP-045 | Layer-specific history filter and dependency-safe local reversal | Interleaved A/B/A test |
| WP-047 | R02/R22 | WP-043/WP-046 | Schema migration/recovery/compatibility suite | Old BZMAG opens; source unchanged |
| WP-048 | R21 | WP-035/WP-042 | Shader Graph typed IR, persistence, slots | Graph DAG/type/cycle tests |
| WP-049 | R21 | WP-048 | Constant/Height/Slope/Clamp/Ramp/Mix/Color Output | Native RGB graph oracle |
| WP-050 | R21 | WP-049 | Noise, Transform, deterministic masks | Seed and coordinates stable |
| WP-051 | R21 | WP-049 | Blur, Edge/Curvature, morphology, filter budgets | Known-image impulse/edge oracles |
| WP-052 | R21 | WP-050/WP-051 | GPU preview vs CPU reference + dirty-region cache | P95 large-map graph update |
| WP-053 | R21/R22 | WP-045/WP-052 | Graph as non-destructive authoring layer | Solo/Undo/BZMAG/native bake |
| WP-054 | ALL | WP-004/WP-005/WP-007 | Rendering/performance milestone acceptance | GUI/PERFORMANCE, no stale native claim |
| WP-055 | R07–R11/R25–R28 | WP-010/WP-012/WP-016/WP-018/WP-019 | Objects/input milestone acceptance | GUI, Native BZN, game where needed |
| WP-056 | R17/R18/R23 | WP-022/WP-024/WP-027 | Water/Fog/Shape milestone acceptance | SKY/WAT/TER decode + GUI |
| WP-057 | R03–R06/R13–R16/R19–R20 | WP-030/WP-032/WP-033/WP-034/WP-039/WP-041 | UI and workspace milestone acceptance | Responsive real GUI/full restart |
| WP-058 | R02/R21/R22/R24 | WP-037/WP-047/WP-053 | Procedural architecture milestone acceptance | Graph+Layers+Bzmag+native fidelity |
| WP-059 | ALL | All implemented milestone gates | Clean/authorized exact source and full selected RELEASE/GAME | Complete report, actual source/build/game hashes |
| WP-060 | ALL | Each completed milestone | Deep adversarial Improve cycle, next-wave intake | New findings prioritized, not duplicated |

**Queue behavior:** items WP-002, WP-003, WP-009, WP-015, WP-020, WP-023, WP-025, WP-028, WP-031, WP-033, WP-034, WP-035, WP-038 and WP-042 can be researched in parallel after WP-001, if file/resource ownership allows. Subtasks and their RED/GREEN proofs are **real** future records; do not pre-mark them complete.

---

# 17. RISKS, SCOPE CONTROL AND NON-NEGOTIABLE SAFETY

| Risk | Why this roadmap is vulnerable | Required mitigation |
|---|---|---|
| False `DONE` | Headless tests PASS while actual UI unusable | Require GUI screenshots and click/drag workflow per R-ID |
| Huge rewrite | W8/W9 lead to breaking working editor | Typed adapter-first migration, one vertical slice at a time |
| Native data corruption | Editor-only graph/layer outputs written as unsupported chunks | Capability matrix, staged export, independent reimport |
| Performance regression | Dual 2D/3D, thumbnails, shader nodes may multiply work | P50/P95/P99 baseline, bounded caches, dirty regions, asynchronous generation |
| Cross-tool gesture conflict | RMB orbit/background, MMB ladder/pan, Shift selection/rotation | Input-context registry and focused event traces |
| Stale async output | Node, shape, thumbnails or asset loading completes after project switch | Document ID/revision/UID/generation, atomic publish |
| Silent loss of source data | Preview, group visibility, Save/Export or native writer mutates original | Immutable source + staged new-path export + hash/reimport |
| UI duplicates | Docking reparents panels, twice-connected signals or SubViewport copies | Stable panel instance IDs, reparent tests, no duplicate nodes |
| Wrong object capabilities | Preview thumbnail looks valid but BZN writer unsupported | Native capabilities visible and enforced in model/GUI |
| Unbounded graph | Arbitrary user graph freezes 2048² maps | Typed DAG, resource budget, progressive preview, cancellation |
| Faulty layer-local Undo | Removing old event from history rewrites later dependent state | Global journal + safe inverse/compensation or refusal |
| E-134 repetitive loop | SAIPEN keeps proposing old source provenance issue | Preserve historical facts, skip duplicate no-new-evidence work |
| Remote/game access | Steam/VRV assets or existing BZCC process is unavailable | Record exact external blocker, work on independent stages |
| User append mid-run | New request accidentally kills active agent/test | Deferred append at safe turn boundary, don't reset queue |

## Exit criteria for legitimate external blockers

Pause only the exact destructive/publishing/privileged action that lacks authority. Do not say the entire program is complete. Preserve source and status. Continue another independent task when feasible. Avoid blindly bypassing source gates or claiming success when the tool refuses.

---

# 18. ROADMAP AUDIT AND REPORTING CONTRACT

At the end of **each autonomous work session**, write a small durable checkpoint; only send a concise user-facing summary when there is a natural stopping point or external blocker. No repeated "please type cc" loop.

## 18.1 Durable checkpoint template

```text
BZ_MAP_MAG ROADMAP CHECKPOINT
UTC/EET time:
LIVE Git SHA / branch:
Tracked modifications / untracked & ignored evidence:
SAIPEN state and exact ticket lifecycle:
Current WP + R-IDs:
Product change summary:
Files touched:
Current preview/document/native capability risks:
RED/GREEN: exact test subject, oracle, exit codes:
GUI: actual screenshot/log identifiers:
Native: TER/BZN/WAT/SKY decode evidence or NOT_APPLICABLE:
PERF: before/after, hardware, fixture or NOT_RUN:
GAME: actual log/ownership or NOT_RUN/BLOCKED:
BUILD: exact source/PCK/EXE identity or NOT_BUILT:
Existing regressions verified:
Open defects/partial steps:
External blockers (do not fabricate):
NEXT EXACT SAFE ACTION:
```

## 18.2 User-visible executive report

Summarize in practical terms:

- `DONE`: R-ID and concrete user action that now works, with evidence.
- `IN PROGRESS`: R-ID, implemented portion and what still fails.
- `BLOCKED`: exact reason, whose action is required (if anyone), and independent next step.
- `PERFORMANCE`: before vs after under same circumstances.
- `NATIVE`: what was decoded and game-tested, not just editor-rendered.
- `NEXT`: first independent dependency-ready WP.

If no new finding exists, do not invent one to fill a report. If no current working tree available, perform read-only audit and be explicit about the limitation.

## 18.3 Review/Improve loops

After each milestone:

1. Reopen changed source and review it critically as a separate reviewer mindset.
2. Audit call sites, error paths, input combos, memory and native serialization, not just happy paths.
3. Classify findings P0/P1/P2 by user impact, repro and data-loss risk.
4. Add only genuine source-backed new work; do not recreate already-closed tickets.
5. Fix real high-priority findings and retest, then continue to next wave.
6. Keep test runtime efficient: focused before full; never run identical multi-hour suite merely to move a journal generation counter.

---

# 19. IMMEDIATE AUTONOMOUS LAUNCH ORDER

**No operator command needed beyond supplying this document to the coding agent.**

1. **Reconcile** the actual repo and T-76; read `AGENTS.md`, SAIPEN, architecture and evidence. Protect `.recovery/`, local `.saipen`, installed game and source maps. Never try to reconstruct historical E-134 markers.
2. **Create the durable WP ledger** using §16 and status vocabulary from §0; avoid duplicating existing tickets.
3. **Reproduce** R01 Wire, R08 alpha, R12 dual-view performance and R07/R11 Object Placement on a controlled visible GUI fixture. Capture actual screenshots and exact P95 frametimes.
4. **Prioritize the dominant P0** among those based on evidence. Repair with behavioral RED/GREEN; do not rewrite `terrain_view.gd` solely based on an unverified guess.
5. Independently test **R18 Fog Start/End** and **R17 Water visibility**, then implement visible validated live controls; preserve native WAT/SKY source integrity.
6. Implement **R23 Shape Live** with deterministic preview and explicit Apply/Cancel; test rapid parameter churn and stale async publication.
7. Complete **Object Select/Place/Move**, **WASD/RTS controls**, **Focus/Insert Reset/Back**, the MMB Ladder and a single source of truth for input modes.
8. Fix **Show More pagination**, **readable game names**, **Tiles**, **Tools top shelf**, toolbar widths, Favorites and labels.
9. Make **Node Studio** useful before building Shader Graph: guide one complete node chain and bake successfully.
10. Build **2D-under-Attributes** docking vertical slice, then generalize split/tab registry and customized palettes.
11. Construct the **typed layer capability matrix**; deliver one complete non-destructive Shape/Slope layer with BZMAG/native output and safe history before expanding groups/Solo/Mute/local history.
12. Develop the **Shader Graph as successive node slices** with strict native-versus-preview output tiers, deterministic evaluators and performance controls.
13. At every milestone, execute applicable G0–G7 gates, preserve evidence, perform adversarial Improve cycle, and advance to the next safe task.
14. Do not call the overall program DONE until each R01–R28 meets its own full acceptance with no silent unsupported behavior. Continue across sessions/context resets using the written execution ledger and current live Git, not the remembered conversation.

**FINAL MISSION:** make BZ_MAP_MAG an editor that is **fast, visually truthful, intuitive, procedural, non-destructive, native-compatible, and reliably autonomous to develop**. Do not substitute ticket counts for a working tool. Do not stop at `PARTIAL` when independent useful work remains. Keep every claimed result backed by exact-source evidence.

**END — SINGLE SELF-CONTAINED SAIHANDOFF 2 / BZ_MAP_MAG MULTIDAY MASTER ROADMAP.**
