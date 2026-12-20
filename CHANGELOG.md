# Changelog

## Unreleased (2026-12-20) — Night Hunt 7–9

- Stage 7 “The stranger's eyes”: first-run clarity, menu truth and action
  disabled reasons, stale-tooltip recovery, keyboard-focusable collapsible
  headers, palette shortcut dedup, Layers dock width and 1120×690 font-24
  containment across docks/studios; empty-materials height history
  classification; new headless GUI stage `stranger-eyes`.
- Stage 8 “Dead of night: the prosecution”: mutation wave over earlier claims;
  direct `MoveObject.set_active` null-safety check; disabled-action reasons for
  Sound Editor, Merge dialog, Target Profile/Mods, Node Studio and Shader
  Studio; full-title tooltip for clipped collapsible headers; Shader Graph
  toolbar horizontal containment at font 24.
- Stage 9 “Before dawn: ready to ship”: tracked generated `.uid` sidecars so a
  clean `-RequireClean` checkout builds; startup loads `user://editor.cfg`
  without rewriting it until a persisted setting changes; build and
  acceptance headless smoke runs use a private `APPDATA` with bounded timeout;
  `Build-Desktop.ps1` tolerates a broken `py` launcher when resolving Python;
  new `Test-ArtifactLifecycle.ps1` portable install → upgrade with real
  settings → start → packaged validator → uninstall oracle; README documents
  dependencies, portable install/upgrade/uninstall and user-data location;
  root artifact rebuilt clean from HEAD (remote publication remains pending).

## Unreleased (2026-12-17) — Night Shift 24 (T-274)

- Shader Graph draft user-data safety: dirty-state gates across every save/quit/
  open/new/reload path; per-document/generation/layer draft slots that survive
  layer, panel and workspace switches; explicit one-uncommitted-new-graph policy;
  shader-only and combined Node+Shader autosave/recovery records with complete
  fingerprints; transactional restoration, unavailable-payload preservation and
  malformed history pruning; conflict-aware commit (Keep Draft / Save as New /
  Discard Draft) and a document-wide draft commit decision with atomic batch
  Shader Undo and Save & Exit cancellation while unresolved drafts remain.
- Node Graph v2 (server-side schema 2): 17 typed node types, stable per-instance
  IDs, repeated node instances with independent parameters, explicit one-active-
  output-per-channel authority, canonical parameter schema and finite-value
  admission (numbers, colors, tile indices 0–15), required-input/active-closure
  evaluation, malformed/unsupported raw preservation with explicit refusal of
  v1 fallback, deterministic v1→v2 migration fixtures with exact quantized
  parity, and a GUI vertical slice (preview, Keep Layers, save/reopen, mixed
  v1/v2 stacks, bake, Undo/Redo).
- Asynchronous Shader Graph (F91-07) and Node Studio evaluation on one bounded
  worker with immutable detached snapshots, document/generation/edit/layer/draft/
  focus/range/solo/v2-digest/preview-identity stale rejection, coalescing,
  foreign-ownership protection and preservation of the previous valid preview
  on failure. Shader Graph evaluation phase costs measured on the Brave fixture;
  interactive UI uses the async route while synchronous evaluation remains for
  one-shot callers.
- Interactive mission paths: editor `show_path(path, true)` time-slices long
  path overlays under the shared frame deadline, clears geometry for empty/
  deleted paths, handles rapid replacement and selection highlighting, and
  matches the deterministic synchronous route; measurements recorded in
  `docs/PERFORMANCE_METRICS.md` without claiming a hard 4 ms frame bound.
- Verification: mandatory `shader-draft-safety` (FAST) and `node-graph-v2`
  (INTEGRATION) stages, mutation witness script, updated ORACLE_REGISTRY,
  graph schema documentation, capability matrix, performance evidence and
  audit contract paths.

## Unreleased (2026-12-12) — Night Shift 14 (T-194/SRC-086)

- Durable decoder fuzz harness replaces the deleted T-189 probe:
  `app/tests/decoder_fuzz.gd` mutates the real Brave fixture (seeded RNG, truncation
  sweeps, 1–6-edit mutants) against the production Terrain, Water, Sky, BznPaths,
  BznObjects and MapPackage decoders; `tools/Test-DecoderFuzz.ps1` applies the canonical
  predicate (exit 0 + `FUZZ COMPLETE` + `FAILURES: 0` + zero SCRIPT ERROR). Failing seeds
  regenerate the exact mutant; no generated fixtures are committed.
- False-green guards on secondary entrypoints (T-193 lesson): `Test-RecoveryBundle.ps1`
  and `Test-RecoveryStore.ps1` now check their template-oracle Godot runs against the
  canonical predicate, and `Start-Playtest.ps1` fails closed when the validator log
  contains any SCRIPT ERROR line even if it exited 0 with a response file.
- Project audit contract `.audapack/audit.json`: six evidence contracts (acceptance
  definition + runs, artifact identity, capability matrices, execution ledgers, oracle
  inventory, current-state) validated against the installed AUDAPACK producer.
  `source_review` reporting zero test-oracle files is correct classifier behaviour
  (`app/tests` is itself the oracle directory; its scripts sit at its root) — the
  contract declares the inventory explicitly instead of moving files.
- `docs/ROADMAP_BZMAG_CHECKPOINT.md` is now the single authoritative current-state source
  (latest source `5c9471e` vs certified `b9ee7f3` vs artifact identity vs synthetic/GPU/
  native/publication/audit status kept separate); `docs/NIGHT_SHIFT_14_LEDGER.md` maps
  every handoff-79 clause to a disposition. The sealed segment `.saipen/logs/LOG-002.md`
  is genuinely absent on this checkout (AUDAPACK `sealed_segment_missing` is truthful);
  no history was reconstructed or rewritten.

## Unreleased (2026-11-30)

- Real BZCC stages in `tools/Test-Acceptance.ps1` are opt-in: `-Level RELEASE` no longer
  acquires the machine-wide game slot or launches Battlezone. Use `-IncludeGame`,
  `-RequireGame` or `-Level GAME` only for an explicitly requested native witness;
  otherwise both game stages are reason-coded SKIPs that cannot block READY_FOR_RELEASE.
- Gray View builds its mask overlay from a quantized bulk fill plus sparse sample writes instead of
  traversing every terrain sample (`app/core/map_document.gd`). The profiled `draft_safety` oracle
  dropped from 169,426 ms to 120,338 ms overall and from 86,071 ms to 40,633 ms across the 37
  mask/grayscale scenarios, with `FAILURES: 0` before and after.
- The opt-in validator result cache now keys every sidecar, rejects malformed or tampered responses,
  reaps old owned staging files and repairs rejected entries by staged replacement
  (`tools/Start-Playtest.ps1`). The 5 MiB timestamp-preserving sidecar RED case and tampered-verdict
  case pass in `tools/Test-PlaytestAssets.ps1`.

## Unreleased (2026-11-29)

- The editor detects changes another tool made to the open map package: BZN, TER, INF and tracked
  sidecars are compared by content identity, a write the editor itself performed is adopted silently,
  and a candidate is reported only after it stays stable for a debounce window. Reload is an explicit
  File-menu action that refuses while a gesture or unsaved edits exist (`app/core/external_change.gd`,
  24-case oracle in `app/tests/external_change.gd`).
- The playtest asset index is keyed by a structural signature instead of hashing every tracked file in
  every root, one compatibility evaluation stamps each root once, and `Start-Playtest` accepts an
  opt-in content-keyed validator result cache; the measured FAST `playtest-assets` stage dropped from
  311-358 s to 278-299 s cold (176 s warm), with the remaining cost being 14 genuinely distinct
  validator processes.
- `draft_safety` prints per-scenario time under `BZMAG_PROFILE_TESTS` and releases its per-test
  fixtures, which were 3.3 GiB of staging per acceptance run.
- Publication containment is physical, not lexical: a junction inside the store that resolves outside
  it is refused, a reparse point that cannot be resolved fails closed, and release tree walks never
  traverse one. The publication graph now requires every current-schema identity field, the helper
  map and the build environment instead of comparing only fields that happen to exist.
- `Clean-TempEvidence.ps1` parses `docs/EVIDENCE.md` into evidence records instead of matching one
  physical line, accepts a `bzmag.evidence-receipt/1` receipt only when it matches the folder, the run
  record bytes, the verdict and the actual log hash, and has a 26-case `-SelfTest`. Acceptance runs
  write that receipt.

- `build-manifest/5` adds an `artifactDigest` over PCK+EXE+helper bytes and a
  `publicationId`; release directories are content-addressed, reused only after a full byte
  re-verification, and the release pointer is published last inside a journaled transaction with
  rollback and crash recovery (`tools/Publication.ps1`, `tools/Test-BuildPublication.ps1`).
- `build-integrity` now verifies the complete publication graph (root manifest, pointer, referenced
  release directory, its manifest, PCK/EXE bytes and packaged helper hashes) instead of only the root
  files.
- Standalone `Build-Desktop.ps1` acquires the checkout lock for its whole lifetime; destructive
  cleanup reserves the checkout and game-slot locks for the entire deletion, and an unreadable record
  held by a live process fails closed.
- A game-capable operation requires the shared ProgramData lock root (SID-based `BUILTIN\Users`
  ACE); an unavailable shared root refuses with `SHARED_LOCK_UNAVAILABLE` instead of falling back to
  a per-account lock. Delegated launch siblings are serialized by an exclusive launch gate, and a
  live different game PID is never overwritten.
- The release store is deduplicated with read-only hardlinked blobs under `build/releases/.blobs/`
  (`tools/Optimize-ReleaseStore.ps1`, `tools/Test-ReleaseStore.ps1`); the measured store dropped
  from 4 132.14 MiB logical / 4.1 GiB on disk to 276 MiB physical while every release folder and byte
  remains readable. `tools/Get-ArtifactInventory.ps1` reports logical, unique and duplicate bytes plus
  current/evidence/active/reconstructable status.
- Acceptance stage results now record CPU seconds and peak working set alongside wall time.
- Canonical `RELEASE -WithGpu -IncludeGame -RequireGame` on clean `0d4275a`: `READY_FOR_RELEASE`
  with 27/27 PASS, real BZCC MISSION/RUN, normal exit, zero `SAVEGAME CORRUPT`, and both the Color
  Layer and TileTexture pixel witnesses passing.
- One machine-wide game slot now covers the acceptance runner, standalone Playtest and the
  TileTexture witness, with delegation-aware nesting, token ownership, fail-closed liveness and a
  cross-account ProgramData location; destructive cleanup refuses a foreign live owner.
- Concurrent acceptance runs refuse with a named holder instead of deleting each other's staged
  scratch; the lock reclaim path no longer deletes a live file.
- `build-manifest/4` separates source, build-environment and artifact identity, and RELEASE requires
  the exact verified PCK/EXE; the PCK's import-cache dependence is documented rather than hidden.
- Budgeted asynchronous 2D Top View repaint (T-83) and its test drain paths; asset truth, focus-loss
  gesture cancellation and non-destructive Open/Cancel oracles remain green.
- `Clean-Build.ps1` now matches every generated folder shape (`obj-playtest`, `t71-focused-*`,
  `duel_map_*_autosave_*-stock`, fixed `T-60-probe`/`bzn-probe-obj`), and loose scratch files are no
  longer kept in `build/`.

## 0.0.1

- First versioned release of the native Battlezone Combat Commander terrain editor.
- Sculpt and Color Layer authoring with sparse data, live 2D/3D composition, one-undo gestures, mask brushes, BZMAG persistence and validated native export.
- Empty-composition preview ownership fixed for Color Preview, Sculpt Opacity and Color Opacity; behavioral RED/GREEN regressions and canonical INTEGRATION evidence recorded in `docs/EVIDENCE.md`.
- Canonical acceptance: focused `draft_safety.gd` `FAILURES: 0`; `tools/Test-Acceptance.ps1 -Level INTEGRATION` `VERDICT=PASS_PARTIAL PASS=12 FAIL=0`.
