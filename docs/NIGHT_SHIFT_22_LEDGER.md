# NIGHT SHIFT 22 ledger — SAIHANDOFF-BZ_MAP_MAG-87 (MODE 2)

Subject: T-272 (SRC-100, full source `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-87.md`,
SHA-256 `f0a5e6a0129466e939d6bb1bfd8d31cfdbfa142233c6689d2f41592ecb879473`,
21,703 bytes). Entry certified implementation `df45479`
(artifact `df45479-df3e9f8911a4-clean-c8c203e8ff94`). Entry publication
`PUBLICATION_PENDING`; policy QUALITY > TIME; autonomous recursive convergence.
NS21 and the ten Night Hunt stages remained closed; no exhausted investigation
was reopened.

## Wave dispositions

| Wave | Content | Status | Witness |
|---|---|---|---|
| A (F87-01..03) | Production launcher consumes ONE resolver decision; mandatory identity fields; exact artifact equivalence | VERIFIED | `BZ_MAP_MAG.cmd`, `tools/Get-LaunchRoute.ps1`, `tools/Test-LaunchRoute.ps1` 12 fixtures / 57 assertions FAILURES: 0, including real CMD dry-run and isolated compiled-stub launches with no-start refusal evidence; single-call Plan median 0.98 s vs legacy two-call 2.13 s (fixture), real-repo dry-run 1.6–2.1 s vs 3.4–3.6 s before |
| B1 (F87-04) | Deterministic stale-generation reclaim proof | VERIFIED SAFE on supported Windows/NTFS | `autosave_store.gd` §10g/10h barrier hooks + fixtures; direct probe: an open owner file cannot be deleted and its lock directory cannot be removed by `DirAccess.remove_absolute` while the handle is open. Reclaimer paused after ownership observation → contender fully reclaims and owns the successor generation → successor attempt refused → delayed reclaimer resumes and fails closed; owner record/generation survive; later publisher succeeds. Second fixture covers pause between owner-file deletion and directory removal. Assumption documented in code (no destructive experiments in live recovery dirs) |
| B2 (F87-06) | Full autosave transaction cost profiled and moved off the UI thread from an immutable snapshot | MEASURED + FIXED | `app/tests/autosave_cost.gd`; before: clean 1554 ms / light 1392 ms / heavy 19,373.6 ms UI blocking, phase breakdown in `docs/PERFORMANCE_METRICS.md`; after: UI prepare 82.0 / 83.6 / 339.5 ms, worker 1533.7 / 1554.2 / 14825.4 ms, reopened state fingerprint identical (save/recovery parity); `autosave_cadence.gd` W12 proves non-blocking tick, immutable captured revision and next-job capture |
| B3 | Newly created pathless documents | DETERMINED: not reachable by real users; refusal preserved | New Map wizard writes a native package into a chosen target folder before opening; Open/Recover require a path; only synthetic `Package.new()` test fixtures are pathless. No fabricated source path or recovery folder |
| C (F87-05, F87-07) | Floating-panel focus keeps the editor active; refresh follows the active window's monitor | FIXED (policy witnesses); PHYSICAL_DESKTOP measurements NOT_RUN | `camera_views.gd`: floating focus policy, deferred check with/without focused panel, unfocused 10 FPS, focus return, 100/50 Hz monitor selection, missing-rate fallback, 30/240 clamps, explicit cap override, 750 ms hysteresis; physical three-monitor/GPU/CPU/disk sweep NOT_RUN (no physical desktop capture session; synthetic input never promoted) |
| D1 | Brush responsiveness: bounded dirty scheduling, coalescing, incremental chunk/tile invalidation, frame-rate-independent hold strokes | IMPLEMENTED + VERIFIED | `TerrainView`/`TopView` coalesced dirty queues drained under 4000/2500 µs budgets; editor passes exact dirty rectangles; hold painting accumulates full elapsed time with 5 ticks/frame worst case + release debt flush. `terrain_workflow.gd::test_stroke_parity`: hold 0.04/0.02/0.01 s cadences and motion 1..65 events with/without housekeeping produce byte-identical edit maps and one undo |
| D2 | Dirty-region correctness and dependencies | IMPLEMENTED + VERIFIED | `test_dirty_region_updates`: border brush at chunk corner, map-edge brush, overlapping/repeated edits, interrupted partial drain, plus water guide outline dependency; incremental output equals complete reference rebuild for 3D vertices/normals/colors, wire overlays, 2D tiles and water outline. Materials remain region-incremental in `refresh_material`; wire is rebuilt inside each dirty chunk |
| D3 | Large-map scaling benchmark and memory amplification | MEASURED | `terrain_dirty_cost.gd` on 256²/1024²/2048²: half-map sync 42.1/106.4/164.7 ms in one frame vs 8/23/37 budgeted steps worst 5.5/6.4/6.3 ms; TopView sync 1.5/24.1/89.4 ms vs 1/9/33 steps worst 1.2/2.8/2.9 ms; total work equal; geometry/tile/preview arrays and state JSON sizes recorded in `docs/PERFORMANCE_METRICS.md`; no hidden native format restrictions added |
| E | Layers workflow corrections and inventory | PARTIAL → corrected inventory in `docs/LAYER_CAPABILITY_MATRIX.md` | Fixed: sculpt preview no longer steals a foreign preview; Undo/Redo under node/shape/slope/vrv/layer preview clears stale preview instead of silently refusing; shader Layers-panel reorder/rename/opacity; shape groups dirty tracking + own `shape_group` local-reversal domain; node layers export report row EDITOR_ONLY; shader bake consumes active saved layer atomically | Residual gaps listed below (masks only sculpt/color; grouping only shape + object groups; solo UI only shape; selection fragmented; no full sculpt/color duplicate; shader studio draft persistence absent; shape groups not drawn in Scene Tree) |
| F | Node Studio / Shader Graph usefulness and correctness | PARTIAL → concrete fixes verified | Fixed: NodeStudio stale guard covers color/sculpt/shape revisions + material hashes and refuses active gestures; preview requests during a running worker coalesce into one latest retry; selected-node mini preview evaluates the real upstream graph (`height_graph.evaluate_layer`) and names incomplete inputs; ShaderGraph validator refuses empty and output-less graphs after cycle/type checks; ExistingTile normalized scalar socket is connectable; ShaderGraphStudio bake mutes active saved layer (no double export) and history restores it | Residual gaps: NodeStudio remains a fixed 17-slot singleton template (not free-form multi-instance graph); node layers require explicit Bake (not auto-composed at export; reported EDITOR_ONLY); ShaderGraphStudio evaluation remains synchronous on the UI thread with no cancellation; no in-canvas draft undo/redo or draft autosave/conflict recovery for shader studio; ColorRamp stop removal UI absent |
| G | Object and environment authoring boundaries | PRESERVED (audit) | Existing witnesses in acceptance (`object-authoring`, `object-gestures`, `object-groups`, `object-merge`, `object-preview`, `env-and-mission`) remain in RELEASE; NEW vs BIN tiers, 8 admitted `1YKS` SKY slots, byte-preserved unknown chunks, no invented ObjectSpawn/WpnPower/SoundPoint/compound layouts, no new native corpus search |
| H | Real user journeys and maturity labels | PRESERVED + run by RELEASE with GPU | `beginner_journey` (create→profile→terrain→layers→bake→env→object→path→undo/redo→save→reopen→export→reimport), `gui_journey` (real wizard activation→open→shell), `interaction_audit`, `workspace-dock`, `t80/t82` window matrices (1120×690, 1280×720, 1920×1080), `terrain_workflow`; labels kept separate: MODEL_VERIFIED / SYNTHETIC_GUI_VERIFIED / GPU_RENDER_VERIFIED / PHYSICAL_DESKTOP_VERIFIED (NOT_RUN) / NATIVE_ENGINE_VERIFIED (NOT_RUN/NOT_REQUESTED) |
| I | Performance measurement | RECORDED (new RELEASE summary below) | NS19/NS20/NS21 observed summed PASS 1828.8/1505.4/1448.1 s remain historical observations, not causal acceleration; NS22 measurements above; headless idle gains preserved in code (no runtime-idle change beyond the autosave worker); long-session memory trend NOT_RUN (no extrapolated leak-free claim) |
| J | RUST FIRST | DISPOSITIONED — no admission | Consulted maintained record (`_SAIPEN/tools/rust_anything_update.py`, prior NS17–NS21 decisions; rust-anything present, no GDExtension surface in this project). Measured costs are Godot `ArrayMesh`/scene/stage orchestration + GDScript dictionary conversion; a Rust kernel would need a new GDExtension packaging/FFI surface and parity proof with no measured hotspot clearing that cost. GDScript retained; re-entry needs measured hotspot + bridge parity plan |
| K | Certification and release identity | VERIFIED — see Certification boundary | Implementation commits in local history; clean build from the intended clean subject; mandatory INTEGRATION; canonical RELEASE with `-WithGpu -StageTimeoutMs 480000`; certificate regenerated; no remote push/tag move; NS21 certificate kept as history |
| L | Independent recursive reviews I–V | COMPLETED — summaries below | Confirmed findings repaired; affected suites re-run; complete final gates executed |

## F87 finding dispositions

| ID | Finding | Disposition |
|---|---|---|
| F87-01 | Production launcher checked only EXE/PCK existence and could start a candidate the resolver classifies CORRUPT; missing candidate silently fell back to Godot dev | FIXED (Wave A): `BZ_MAP_MAG.cmd` consumes one `Get-LaunchRoute.ps1 -Plan` decision; default candidate / `--certified` / explicit `--dev` routes; refused candidate exits 3 (missing/unavailable) or 4 (corrupt/integrity) with bounded diagnostics and never starts or falls back; dry-run + map argument preserved; startup overhead measured |
| F87-02 | Mandatory identity fields were optional (`-not hash` passed absent/empty hashes); malformed/incomplete/unsupported-historical metadata could launch or certify | FIXED (Wave A): every mandatory `build-manifest/5`, `release-pointer/2` and `acceptance-summary/1` field required with format checks; artifact digest recomputed; helper map, helper files and helper digest verified with canonical `Publication.ps1`/`Playtest-Assets.ps1` helpers; contained-path/safe-leaf reused; historical schemas rejected for current launch/certification |
| F87-03 | `AVAILABLE_CERTIFIED` depended on matching `buildRevision` after independent checks; a label was not byte equivalence | FIXED (Wave A): exact artifact equivalence requires both individually verified sides and equality of actual EXE/PCK SHA-256 plus every mandatory identity field; equal-label/different-bytes fixture is never `AVAILABLE_CERTIFIED` and `sameBuild`/`sameArtifact` are false |
| F87-04 | Separate owner-file deletion and directory removal during reclaim risked a stale observer removing a successor generation | VERIFIED SAFE (Wave B1) with executable evidence: Windows refuses delete/rename of the open owner record (direct probe) and of its lock directory; deterministic barrier fixtures (10g/10h) pause a reclaimer at the exact phases, let a contender complete reclaim and hold the active generation, attempt a successor acquisition (bounded refusal), resume the stale reclaimer (fails closed), and prove owner record/generation survive while the successor publishes and a later publisher succeeds after release |
| F87-05 | Focus on floating panels (real HWND `Window`s) could leave the application in the unfocused 10 FPS policy | FIXED (Wave C): `_editor_app_focused()` counts a focused floating palette plus the main window; child focus handler restores focused policy; deferred focus check recomputes and only cancels gestures when no editor window is foreground; `camera_views.gd` witnesses added |
| F87-06 | Only lock waits were bounded; the full autosave transaction (serialization, fingerprint, baseline, JSON, writes, two reopen verifications, parse/classify, retention) blocked the UI thread | MEASURED + FIXED (Wave B2): full phase profile on 1024² clean/light/heavy; immutable `RecoveryState.state_record` + prepared snapshot split; UI-thread `prepare()` now 82/84/340 ms; `publish_prepared()` runs lock/write/verify/publish/draft/manifest/prune on a worker thread; editor periodic autosave uses it and feeds the monotonic clock on completion; parity fingerprint identical |
| F87-07 | Active refresh rate was selected from an implicit screen rather than the monitor hosting the active window | FIXED (Wave C): `_active_display_screen()` selects the focused floating window's screen else the main window's screen through `DisplayServer.window_get_current_screen(window_id)` and `screen_get_refresh_rate(screen)`; 30–240 clamp, unavailable-rate active-cap fallback, explicit `frame_fps_cap` override preserved; tests cover 100/50 Hz selection, move to other monitor, clamps |

## Handoff clause map (§0–§15)

- §0 execution priorities / preservation / no remote publish, tag move, native launch, recovery mutation:
  all honored; no native game launch, no push, no tag move, no live recovery data touched; all
  prior suites retained; actual editor/layers/nodes/correctness/perf work carried (Waves A–J).
- §1 baseline: local git history verified HEAD `2f3942d` (certified implementation `df45479`);
  source digest equivalence accepted from handoff; no historical rewrite.
- §2 Wave A: F87-01..03 fixed and regression-tested (A1–A4 above).
- §3 Wave B: B1 proven safe with barriers; B2 profiled + background worker; B3 pathless user maps not reachable.
- §4 Wave C: F87-05/F87-07 fixed; policy defaults kept (10/30/refresh or cap/750 ms); physical
  desktop scenario telemetry NOT_RUN; headless policy evidence kept independent.
- §5 Wave D: D1 dirty queues/budgets + hold parity; D2 partial==complete tests + water dependency;
  D3 scaling/memory numbers.
- §6 Wave E: corrections + honest inventory; residual gaps listed below.
- §7 Wave F: corrections + real node swatch + validation/socket fixes; residual gaps listed below.
- §8 Wave G: boundaries preserved, no invented layouts, no repeated exhausted corpus search.
- §9 Wave H: journeys in RELEASE; maturity labels kept separate; physical desktop NOT_RUN.
- §10 Wave I: measurements recorded; historical durations treated as observations; idle preserved
  in code; long-session trend NOT_RUN.
- §11 Wave J: Rust no-admission disposition with re-entry condition.
- §12 Wave K: see Certification boundary (certificate immutable per NS21; new verification for new commits).
- §13 Wave L: reviews I–V below; confirmed defects repaired and re-verified.
- §14 Protocol continuity: NS21 Wave Registry authority preserved then superseded by NS22 entry;
  corrected F85/F86 dispositions retained; LOG-002 not fabricated; SAIPEN_HISTORY_PARTIAL_ACCEPTED
  independent of product readiness; BZNTools exclusion untouched; no central-engine replacement.
- §15 Deliverables: all listed files updated; no scratch left in repo root; build/test folders
  pruned per AGENTS.md hygiene.

## Reviews I–V

- **Review I — document and terrain correctness.** Dirty-region updates are coalesced per chunk/tile
  and rebuild from current heights at execution time; border halo `MAX_STEP+1` preserved; tests
  compare incremental output against a complete rebuild for 3D geometry/normals/colors, wire, 2D
  tiles and water outline; hold strokes use deterministic elapsed-tick count with release debt
  flush; undo remains one entry per stroke; native export unchanged. Layer fixes keep one document
  authority; shader bake muting is recorded in the same undo entry; shape groups have their own
  history domain and dirty tracking.
- **Review II — runtime performance.** Terrain per-frame worst step ≤6.4 ms (3D) / ≤2.9 ms (2D)
  on half-map regions vs 106–165 ms synchronous; autosave UI prepare 82–340 ms vs 1.6–19.4 s;
  background worker uses immutable detached snapshot (no mutable document access); editor keeps
  `_process` alive while views drain or an autosave worker is in flight; idle path unchanged
  (sleeping process when no live work); no long-session claim made.
- **Review III — launcher and recovery safety.** Single resolver decision per launch; mandatory
  identity and companion checks; exact bytes + fields equivalence; historical metadata cannot
  certify or launch current artifacts; corrupt/missing candidate refuses without dev fallback;
  autosave lock generation safety proven on Windows/NTFS with documented assumption (open
  owner-file handle blocks unlink/rmdir); background publish never touches the live document.
- **Review IV — user experience.** Visible improvements: shader layer reorder/rename/opacity
  controls; real selected-node Node Studio swatch with incomplete-input feedback; stale previews
  no longer block Undo/Redo; uncertified candidate launches print an explicit notice; refusals name
  the reason (missing/corrupt/uncertified, lock owned, incomplete connection, invalid graph).
  Residual UX gaps are recorded in the capability matrices rather than hidden.
- **Review V — verification truth.** New tests are real oracles (no loosened assertions); existing
  mutation witnesses retained; launcher tests exercise the actual CMD entrypoint and compiled stub
  launch; parity tests compare full arrays/pixels/fingerprints; measurements distinguish headless
  from physical desktop; physical desktop/native game/long-session/long-term memory claims remain
  NOT_RUN; historical NS21 certificate remains untouched as history.

## New / changed user-visible features

- Root launcher: authoritative single-call decision with distinct candidate / `--certified` /
  `--dev` routes, explicit refusal messages and exit codes, uncertified notice, dry-run and map arg.
- Terrain editing: smooth frame-budgeted 2D/3D refresh for brush strokes and large previews;
  frame-rate/event-frequency independent continuous hold output; water guide updates with height
  edits; live content updates stay incremental.
- Autosave: periodic recovery publication no longer freezes the editor on large maps (immutable
  snapshot on UI thread, full transaction in background; same recovery artifact format/parity).
- Layers panel: shader layer Up/Down, Rename, Opacity; honest export effects row for unbaked node
  layers; shape group edits now dirty-tracked/reversible.
- Node Studio: real selected-node output swatch, incomplete input diagnostics, stale-preview
  rejection, coalesced preview retry, gesture-safe preview; existing example/problems/bake/undo
  workflow retained.
- Shader Graph: bake-to-TER consumes the active saved layer atomically (no double application),
  usable ExistingTile scalar socket, empty/output-less graphs refused clearly.

## Residual capability & verification limitations

- PHYSICAL_DESKTOP_VERIFIED: NOT_RUN for the three-monitor 100 Hz sweep and all real input/GPU/CPU/
  disk telemetry; headless/synthetic evidence is separate and never promoted.
- NATIVE_ENGINE_VERIFIED: NOT_REQUESTED (no Battlezone launch).
- Long-session memory/leak trend: NOT_RUN.
- Layers/workflow residuals: masks only sculpt/color; grouping only shape + object groups;
  solo UI only shape (document APIs exist for sculpt/color/shader); selection state fragmented;
  no full-layer duplicate for sculpt/color/shader; shader studio draft persistence/conflict merge
  absent; shape groups not yet rendered in Scene Tree; Color layers have no separate bake action
  (compose on export).
- Node Studio residuals: fixed 17-slot template (not free-form multi-instance graph); full-map
  node layer composition is not automatic on native export (explicit Bake writes a preview region;
  unbaked layers are reported EDITOR_ONLY); mini preview evaluates selected node upstream chain
  on a 48×48 swatch (not a full composited frame).
- ShaderGraphStudio evaluation is synchronous on the UI thread (no worker/cancellation); large
  radius filters can stall; ColorRamp stop removal UI absent.
- Background autosave heavy record verification remains CPU/disk heavy (14.8 s worker for the
  synthetic 262k-edit heavy map); no UI blocking, parity proven.
- Historical SAIPEN conformance red (E-134 / LOG-002 absent) unchanged; independent of product.

## Certification boundary

- **Implementation commits.** `407d428` (Wave A launcher), `6dfe8a0` (Wave B
  autosave), `1af73d7` (Wave C focus/refresh), `30c6957` (Wave D terrain),
  `91906f6` (Waves E/F layers & nodes), `b8d56ed` (Publication SHA-256
  fallback; final implementation HEAD; generated `.uid` sidecars for the two
  profilers were committed in `d195546` then superseded before build).
- **Clean build.** `tools/Build-Desktop.ps1 -RequireClean -ToRoot` from clean
  HEAD `b8d56ed` -> artifact `b8d56ed-bcac5d30109e-clean-5d257b82d483`
  (PCK `fdb027dc6f51b9c639b3843aa2c3d3fad82718e672dd9d08066c965ceb172a35`,
  EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  sourceDigest `bcac5d30109ee02dc31ab5d0ce4686e710ac1b004815c35da0750e433b25beec`,
  artifactDigest `5d257b82d4831cddaa71f1e6c5f03d846994fa953a3ba65cc0cf89d58d7e1871`,
  helpersDigest `0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea`).
- **Mandatory INTEGRATION.** `Test-Acceptance.ps1 -Level INTEGRATION
  -StageTimeoutMs 480000` on clean `b8d56ed` -> `PASS_PARTIAL EXIT=0 PASS=39
  FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5`, run
  `bzmag-accept-1e269f607f5749c2ab2c32aeab3a3c6f`, master SHA-256
  `7D2443CBCE2ED20BEC6880C74F7BF84D1E2D2DE9E6D30381A51473587864C891`.
  (A first attempt failed only because PowerShell 7 hosts resolved a 5.1 child
  session without `Get-FileHash`; fixed in `b8d56ed` by the .NET SHA-256
  fallback and re-run to PASS.)
- **RELEASE (canonical, GPU).** `Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 480000` -> **READY_FOR_RELEASE PASS=42 FAIL=0
  TIMEOUT=0 BLOCKED=0 SKIPPED=2**, run
  `bzmag-accept-a7f5f0ae5a80476d8677996ef2897f44`, master SHA-256
  `136DF88862AB2962506B6FE1A77C8C722480292C1A4F614519F0CB7FB3E9BF89`,
  summed PASS 1522.7 s, `strictReleaseReady=true`, `artifact.verified=true`,
  `nativeVerification.status=NOT_REQUESTED`, `graphics.gpuFailedStages=[]`.
- **Identity.** Pointer, manifest, checkpoint certificate block and
  `docs/acceptance-summary.json` name `b8d56ed`; NS21 artifact `df45479`
  remains immutable history. The records commit (docs-only) follows the
  certified subject; `Test-ReleaseIdentity.ps1` must report
  IMPLEMENTATION_EQUIVALENT after it.
- **Status.** SYNTHETIC_VERIFIED + GPU_VERIFIED at `b8d56ed`; NATIVE_NOT_RUN;
  PHYSICAL_DESKTOP NOT_RUN; PUBLICATION_PENDING (no remote push, no tag move).

## Evidence ledger entries

- `docs/EVIDENCE.md` — NS22 section appended with test/measurement log hashes and final
  certificate tuple.
- `docs/PERFORMANCE_METRICS.md` — NS22 autosave and terrain dirty-region sections appended.
- `docs/WAVE_REGISTRY.json` — NS22 current; NS21 marked `CERTIFIED_DF45479`.
- `.audapack/audit.json` — execution-ledgers includes `docs/NIGHT_SHIFT_22_LEDGER.md`.
- `docs/ORACLE_REGISTRY.md` — NS22 additions recorded.
- `docs/LAYER_CAPABILITY_MATRIX.md`, `docs/EDITOR_PARITY.md` — updated for Wave E/F/D truth.
