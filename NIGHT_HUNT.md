# NIGHT HUNT log — stages 1–3 (2026-12-14, operator asleep)

Status key: SEEN RUNNING (executed this night) · PROVEN BY A TEST (oracle PASS this night on live tree) · NOT VERIFIED (why) · BLOCKED (by what).
Uncommitted by design this night; SAIPEN T-263 tracks the work. Intake note: stages 2–3 arrived with
`PENDING_AUTHORITY` (host ingress not sealed, BROKER_CLIENT_NOT_AUTHENTICATED) — original bytes preserved,
engineering continued on authorized work; no digest guessed, no start brute-forced.

## Stage 1 — Dusk: know the product (promises → implementation → proof today)

Product: BZ_MAP_MAG v0.0.1, Windows x64 Godot 4.7.2 terrain/map editor for BZCC 2.0.185.
User: a Battlezone map author. Morning test: open the product, not the report.

| Promise (doc) | Implements it | Proof today |
|---|---|---|
| Open native package, render TER 2D+3D, edit same heightfield, export validated native snapshot (README:5) | `app/editor.gd`, `app/core/map_document.gd`, `app/formats/map_package.gd` | PROVEN BY A TEST this night: terrain_workflow FAILURES: 0 (`V:/_TEMP_/bzmag-night-road/terrain.log` sha256 4db3d7ca…), zero SCRIPT ERROR |
| Unified docked DCC shell, 6 workspace presets, 11 tools, zero modal editing popups (README:17) | `app/ui/`, `app/editor.gd` | PROVEN BY A TEST (standing RELEASE PASS=38 on 4b000a9; this night gui-journey + close-guard FAILURES: 0) |
| Terrain Brush height/color/tile/coverage, mirror X/Z, undo (README:18-20) | `app/tools/brush_panel.gd`, `app/core/map_document.gd` | PROVEN BY A TEST (terrain_workflow, draft-safety) |
| Slope Studio / Shape Terrain / VRV shapes as one undoable edit (README:20) | `app/core/vrv_shapes.gd`, `app/tools/slope_studio_panel.gd` | PROVEN BY A TEST (draft-safety FAILURES: 0) |
| Paths: create/edit/remove/reorder, mission-reference check before removal (README:21) | `app/core/path_inspector.gd`, `app/tools/mission_studio.gd` | PROVEN BY A TEST (terrain_workflow, beginner_journey) |
| Objects/Browser/Water/Environment authoring; 13 VERIFIED_NEW_CLASS + TEMPLATE_CLONE_ONLY + PREVIEW_ONLY_UNSUPPORTED tiers (README:22) | `app/tools/object_browser.gd`, `app/formats/bzn_objects.gd` (VERIFIED_NATIVE_CLASSES: 21 entries) | PROVEN BY A TEST with a label defect — see Route #1. object_authoring FAILURES: 0 this night |
| SKY 8× `1YKS` surgical writes, strict sky-v1-7068 admission (README:23) | `app/formats/sky_env.gd`, `app/tools/environment_studio.gd` | PROVEN BY A TEST (env_and_mission via object_authoring chain; standing RELEASE) |
| BZMAG snapshot w/ SHA-256 source revisions; 3-slot autosave; Recover (README:27) | `app/core/autosave_store.gd`, `app/core/map_document.gd` | PROVEN BY A TEST (autosave stages in RELEASE; beginner_journey reopen) |
| New Map Stock-first TER v5 128–4096 m; Target Profile dry-run compat (README:28) | `app/tools/new_map_wizard.gd`, `app/core/compatibility_engine.gd` | PROVEN BY A TEST (beginner_journey create→export→reimport FAILURES: 0) |
| Export Native validates by re-opening; Playtest validates then launches 1192 natively / 1196 via converter (README:29) | `app/bridge/snapshots.gd`, `tools/Start-Playtest.ps1` | Synthetic PROVEN; native game launch NOT VERIFIED tonight (no opt-in; standing cert NATIVE_NOT_RUN) |
| Build/verify commands (README:34-43) | `tools/Build-Desktop.ps1`, `tools/Test-Acceptance.ps1` | SEEN RUNNING: root exe+pck sha256 match cert 4b000a9 exactly; Test-ReleaseIdentity FAILURES: 0 (649 assertions, IMPLEMENTATION_EQUIVALENT) |

Recent history: NS20 certified 4b000a9 (RELEASE PASS=38, run bzmag-accept-bcbd75a4…, master SHA B752DD1A…);
only delta since is docs-only f07367f. No uncommitted changes at night start. Parked operator items
(T-90/94/109/120/121/125/128/131, LOG-002 absent) unchanged — see docs/NIGHT_SHIFT_20_LEDGER.md.

## Stage 2 — First watch: the main road (walked in the running product)

Road: first start → open → edit → save → close → reopen. Walked headless via the product's own
journey harnesses (real editor scene, real document APIs) plus packaged-exe launch:

- beginner_journey (create→configure→sculpt→layers→bake→env→object→path→undo/redo→save→reopen→export→reimport): **FAILURES: 0**, 0 SCRIPT ERROR. SEEN RUNNING.
- gui_journey (real wizard activation→create→open→shell toggles): **FAILURES: 0**, 0 SCRIPT ERROR. SEEN RUNNING.
- terrain_workflow (Brave open→edit→export→reimport): **FAILURES: 0**. SEEN RUNNING.
- t80_close_guard (dirty→Save&Exit / failed-save-keeps-edits / Cancel / Discard / Node-draft route): **FAILURES: 0**. SEEN RUNNING.
- object_authoring (clean Stock map→Browser→place→move→undo→save→export→reimport): **FAILURES: 0**. SEEN RUNNING.
- Packaged `BZ_MAP_MAG.exe` first start (`--headless --quit-after 3`, no `--path` override — release template refuses it, correctly): starts and exits 0. SEEN RUNNING. `BZ_MAP_MAG.cmd --dry-run` prints the exe route.
- Draft-safety full suite: first run completed FAILURES: 0 (log sha256 73ef0ec0…); a second run under my own 120 s cap was killed by that cap at test ~39/100 (NOT a hang — confirmed by completion of run 1 and by profiled per-test times summing well past 120 s). Lesson recorded, no defect.

No road defect reproduced. The road's honest weak point is the capability label a user reads while placing objects (Route #1) — it does not block the road, it misleads on it.

## Stage 3 — Dark corners (empty / huge / malformed / duplicate / missing / wrong order / second click)

- Decoder fuzz (seed 20261212 × 300/target = 1800 mutants + truncation sweeps across Terrain/Water/Sky/Paths/Objects/Header): **FUZZ COMPLETE, FAILURES: 0, zero SCRIPT ERROR**. SEEN RUNNING via canonical `tools/Test-DecoderFuzz.ps1`.
- Draft-safety corrupt-input scenarios (null fields, oversized stores, stale locks): standing suite FAILURES: 0 (run 1 above).
- **Huge-input hole found by code inspection (Route #2):** `app/formats/map_package.gd` `_member_bytes`/`_member_text` live-folder fallbacks call `FileAccess.get_file_as_bytes/get_file_as_string` with no length check. At `open()` the scan bounds every member to MAX_MEMBER_BYTES (128 MiB) and retains bounded copies, so a same-size swap is bounded; but after open, `_observed_members` is cleared and later reads (export, merge, reference guards) re-read the live file unbounded. A member grown past 128 MiB after open (external writer, wrong file copied in) is materialized whole before any digest check can refuse it. `read_header(path)` has the same unbounded read (currently uncalled in production; fuzz uses `read_header_bytes`).
- Duplicate/second-click class: package open already refuses case-colliding members; close guard arms against state change while confirmation pending (editor.gd:1674-1714). No defect reproduced tonight.

## Tonight's route (ranked by hurt to the morning user)

1. **Capability label overstates verification (user-facing lie, small blast radius).** `VERIFIED_NATIVE_CLASSES` holds 21 builders: 13 ENGINE_LOAD_VERIFIED + 8 BINARY_DIFF_VERIFIED with engineLoad/gameplay NOT_RUN (mograss02 1196; ibgtow/ibgtoww1 + 5 wingman 1192). README/EDITOR_PARITY/COMPATIBILITY_MATRIX honestly say "13 verified … (+turret/wingman NOT_RUN)" in matrix prose, but the Object Browser stamps **all 21** `[NEW]` / `VERIFIED_NEW_CLASS` when placeable (object_browser.gd:433, legend:177 "verified native writer"), and README:22 names only the 13 under that tag. Details pane does print the honest tiers (object_browser.gd:890) — for NOT_RUN classes it shows `engineLoad=NOT_RUN` under a `[NEW] verified` tag. Fix the label, not the tiers: distinct tag for binary-verified/not-engine-witnessed classes everywhere the word VERIFIED_NEW_CLASS is user-visible, docs updated to match. Tests that assert ivscout/ivtank == CAP_NEW_CLASS must be updated to the new honest tag (they currently pin the overstatement).
2. **Unbounded live member re-reads (memory hole, needs post-open growth).** Bound `_member_bytes`/`_member_text` live fallbacks and `read_header(path)` by intrinsic file length before materializing (same pattern as `member_reference_text`); oversized → empty/refusal, never whole-file read. Callers already fail closed on empty (semantic_merge digest check, snapshots digest check) — verify each with the repair.
3. NOT VERIFIED tonight (no defect claim): native BZCC playtest of the 8 NOT_RUN builders; physical DPI/focus/multi-monitor; second Windows account slot. All stay tracked NOT_RUN in project docs — next stages need explicit operator opt-in for any game launch.

## Repairs tonight

1. **Capability label honesty (Route #1) — REPAIRED + PROVEN BY A TEST.**
   `app/tools/object_browser.gd`: new `CAP_BINARY_NEW_CLASS` (`BINARY_VERIFIED_NEW_CLASS`, tag `[BIN]`)
   for placeable builders whose `engineLoad != ENGINE_LOAD_VERIFIED`; `[NEW]` now reserved for the 13
   engine-witnessed builders. Legend + tooltip spell out both tiers. README, EDITOR_PARITY,
   COMPATIBILITY_MATRIX, ARCHITECTURE, LAYER_CAPABILITY_MATRIX name the 8 binary-tier builders
   with their NOT_RUN status. Placement behavior unchanged (BIN classes still write native records).
   Check: object_authoring now asserts ivscout/ivtank == CAP_BINARY_NEW_CLASS with engineLoad NOT_RUN,
   and the empty-index refusal also excludes the binary tag. RED without the browser repair
   (member CAP_BINARY_NEW_CLASS unresolvable, exit 1) → GREEN with it (object_authoring
   FAILURES: 0, log sha256 473e3e5b…). One self-inflicted indent slip during the edit was caught by
   `--check-only` parse check before any run relied on it; fixed, no witness weakened.
2. **Bounded live member reads (Route #2) — REPAIRED + PROVEN BY A TEST.**
   `app/formats/map_package.gd`: `_read_bounded_live()` refuses by intrinsic length
   (> MAX_MEMBER_BYTES → empty) before materializing; `_member_bytes`/`_member_text` live fallbacks
   use it; `read_header(path)` reads only the 256-byte head under the same length gate.
   Callers already fail closed on empty (semantic_merge/snapshots digest checks re-verified by the
   re-walk). Check: decoder_fuzz writes a sparse MAX+1 BZN in OS temp and asserts read_header
   refuses it. RED without repair (FAIL: oversized …, FAILURES: 1, exit 1) → GREEN with it;
   full fuzz seed 20261212 ×300/target FUZZ COMPLETE FAILURES: 0 on the repaired tree.

## Re-walk after repairs (Stage 2 road, repaired tree)

- beginner_journey FAILURES: 0 (log sha256 d2421077…), terrain_workflow FAILURES: 0 (eb02a30b…),
  t80_close_guard FAILURES: 0 (3c484a91…), object_authoring FAILURES: 0 (473e3e5b…) — all zero
  SCRIPT ERROR. SEEN RUNNING on the final tree. Full RELEASE recertification not re-run tonight:
  the tree now differs from cert 4b000a9 by these two repairs + tests + docs, so the certificate
  no longer describes HEAD — that is expected and stated, not hidden. First morning task below.

## Still open / first thing next stage

- **First thing next stage:** rebuild clean from the repaired tree (`Build-Desktop -RequireClean -ToRoot`),
  run canonical RELEASE (`Test-Acceptance -Level RELEASE -WithGpu -StageTimeoutMs 480000`) and regenerate
  the checkpoint certificate for the new subject; commit repairs (feat/docs separately) only after that
  boundary — tonight's tree intentionally carries no transferred certificate.
- Still NOT VERIFIED (unchanged, needs operator opt-in): BZCC engine-load witness for the 8 BIN-tier
  builders (mograss02, ibgtow/ibgtoww1, 5 wingman); physical DPI/focus/multi-monitor; second-account slot.
- Parked operator items (T-90/94/109/120/121/125/128/131) untouched tonight.

## Stage 4 — The power cut (interrupt / kill / race / restart)

Probes on throwaway data only (private temp stores, PIDs we started):
- Hard-kill Godot mid-autosave-oracle at 1.5 s / 4 s / 9 s: scratch holds 0/1/4
  valid slots, no staging dirs leaked as slots; fresh oracle after each kill
  FAILURES: 0. SEEN RUNNING (Probe-Kill.ps1, base V:/_TEMP_/bzmag-pc-probe/kill-*).
- RecoveryStore barrier interleaving (writer A paused after first blob,
  writer B completes, A resumes; and A hard-killed at barrier): loser returns
  existing=true exit 0 or dies clean, Verify ok, exactly one snapshot either
  way. SEEN RUNNING (Probe-Barrier.ps1).
- Standing oracles green this night: Test-AutosaveStore, Test-BuildPublication
  (hard-kill journal recovery fixtures), Test-AcceptanceLock (stale reclaim,
  concurrent refusal), Test-RecoveryStore 88 checks.

**Defect found + repaired: concurrent autosave publishers raced.**
Two threads publishing into one project dir both read next_sequence()=N,
shared the fixed manifest stage name, and pruned from stale snapshots:
one writer's returned slot could be refused at write or pruned by the other.
Reproduced until strict: without repair the durable race test fails
`concurrent publishers allocated distinct sequences (0000000012 vs 0000000012)`.
Repair (`app/core/autosave_store.gd`): per-project publish lock
(`.publish-lock`, owner handle held open, delete-probe reclaim, ownerless
grace sweep, read-back proof) serializing sequence+sweep+stage+manifest+
prune in one lexical section, with a bounded 240×25 ms wait so the second
writer completes instead of being refused. Race section folded into
`app/tests/autosave_store.gd` §10b (RED without lock → GREEN with, suite
FAILURES: 0 ×3 repeats). Throwaway probe file removed after promotion.

**Open, honestly unconfirmed:** one `A concurrent Add failed` from
Test-RecoveryStore under load at stage start; not reproduced in 9 oracle
runs, a 12-round same-artifact race probe and the barrier probe. Filed as
T-266 with a stress-harness verify — no invented root cause tonight.

Stage 4 declared suite: INTEGRATION PASS_PARTIAL PASS=35 FAIL=0 on rebuilt
artifact (run bzmag-accept-8e790d72…). Still local-only: no commit, no push.

**T-266 follow-up (same night):** the single concurrent-Add failure was
stress-hunted: 9 oracle runs + 12-round probe + barrier probes + 20-round
same-artifact stress, all green. Code inspection found the plausible window:
both manifest readbacks in Publish-Snapshot parsed a just-moved manifest with
one Get-Content|ConvertFrom-Json and no retry, so a name-visible-but-not-yet-
readable manifest could fail the losing Add. Repaired with bounded retry
(20×25 ms, fail-closed throw after budget) at both windows; identity checks
unchanged. Oracle 88 checks + stress 20/20 + declared suite PASS_PARTIAL
PASS=35 after. Honest bound: the original single occurrence was not reproduced
under capture, so the repair closes the named window class by construction,
not by observed red. Files: tools/RecoveryStore.ps1 only.

## Stage 5 — The quiet machine (measure first)

Packaged idle (Brave open, headless, 25 s windows, own PID):
- BEFORE: CPU delta 5.31 s / 25 s = **21.24% of one core**, WS flat 198 MB,
  1 process, 26 threads. Editor `_process` ran every frame at ~145 fps
  (300 frames / 2.07 s in-process probe) doing three polls + input checks.
- AFTER: `_process` sleeps when no live work (held keys / paint / drags /
  merge / pending drains / worker / playtest), 1 s housekeeping timer keeps
  watcher+autosave cadence, `_input` + focus-out + gray-toggle + cancel
  wake it same-frame, `Engine.max_fps = 30`. CPU delta 0.47 s / 25 s =
  **1.88% of one core**, WS flat 199.9 MB. In-process MAIN process_mode=false
  at idle. SEEN RUNNING (Probe-Idle.ps1 before/after).
- First suite attempt FAILed 3 GUI stages (focus-loss ×2, workspace-dock
  gray repaint): sleeping _process starved the missed-release fallback and
  the gray repaint. Each fixed by waking the exact event path (focus-out,
  gray toggle, cancel preview) — no stage skipped or loosened; all three
  stages green standalone, then full declared suite PASS_PARTIAL PASS=35
  FAIL=0 (run bzmag-accept-4625448f…). RED/GREEN witnessed per path with
  throwaway probes (focus/gray), probes deleted after.
- Already-gated systems verified, untouched: terrain_view LOD/wire/surface,
  top_view surface queue, thumbnail cache (all set_process(false) at empty).
  NodeStudio live preview timer is one-shot 0.25 s on edit only. No orphan
  processes: every probe kills only its own PID; Stop-OwnedProcesses clean.
- NOT VERIFIED: windowed (non-headless) idle with vsync on a physical
  desktop — headless fps cap is the number above; windowed vsync would
  only lower it. Long-session (hours) growth: WS flat over 30 s windows;
  no leak claim beyond that window.

## Stage 6 — Locks and doors (defensive sweep)

- Process execution: every OS.execute/create_process site uses argv arrays
  (flat-map helper, Find-Bzcc, playtest launcher, mesh adapter bridge with
  nonce temp output bounded by length). No shell-string concatenation found.
- **Hole closed: Workshop homepage gate was a string prefix check.**
  `https://steamcommunity.com@evil/` and suffix-host forms pass a prefix
  test while the real host differs. Both gate sites (button enable + shell
  open) now parse the host and require exactly `steamcommunity.com` over
  https (`is_trusted_workshop_url`, target_profile_dialog.gd). Asserted in
  compatibility_truth stage6 block (RED unresolved-function → GREEN).
- Destructive paths: export refuses existing target; remove_tree is
  containment + reparse checked with re-validation before final removal;
  playtest cleanup deletes only disposable files at top level and preserves
  run dirs with subdirs/unknown files. No new hole reproduced.
- Secrets: sweep found no credentials in code or logs (lock tokens are
  pid/nonce ownership records, never printed). Hardcoded host paths exist
  only as tool defaults with parameter overrides — documented, not a leak.
- Declared suite PASS_PARTIAL PASS=35 FAIL=0 (run bzmag-accept-769ffa96…).

## Stage 7 — The stranger's eyes (windowed audit, real screenshots)

Windowed interaction audit at 1280x720: 19 shots saved, FAILURES: 0.
Screens read by eye: boot-empty (clear first-run panel with Open/New/Recover),
New Map wizard (profile wall readable, summary honest), Object Browser
(BIN legend visible, [BIN] Tree row distinct from [NEW] rows — stage 1 fix
seen on screen), Mission Studio (validation warns plainly), 1120x690
(size matrix shot readable, docks scroll/clamp instead of clipping away).
**Defect found + repaired: dead grey primary buttons explained nothing.**
Before any map opens, Save/Export/Playtest sit disabled with their action
tooltip unchanged — a stranger cannot tell why. `_disabled_reason` now sets
"Open a map first…" / gesture / already-running reasons in-place; asserted
in interaction_audit S00 (RED 3 fails without → GREEN with). No layout change.
NOT VERIFIED: physical DPI/multi-monitor (audit doc tracks NOT_RUN);
headless state checks still run in routine suites.

## Stage 8 — Dead of night: the prosecution (mutation testing, scratch copies)

Every claim of stages 1–7 was attacked with a deliberate mutant; each mutant
was run against its owning check, then reverted byte-exact (LF verified):
- A BIN-tier collapse (all placeable → VERIFIED_NEW_CLASS): object_authoring
  FAIL ×2. KILLED.
- B bounded-read gate removed in _read_bounded_live: SURVIVED the old fuzz
  probe (it only exercised read_header, a sibling gate). **Gap pinned:**
  decoder_fuzz now also grows a copied TER member past MAX and asserts the
  live-fallback refusal empty (copy in OS temp; tracked TER sha256 verified
  unchanged fc0577c3…). RED with gate removed → GREEN with it restored.
- C publish-lock wait budget 240→1: autosave suite FAIL (second writer
  refused `Another autosave publisher owns…`, sequence/gesture cascades).
  KILLED.
- D host gate weakened to prefix match: compatibility_truth FAIL
  `stage6: suffix-host trick refused`. KILLED.
- E live-work predicate drops object drags: object_gestures FAIL ×3
  (focus-loss rotation + missed-release). KILLED.
- F Save disabled-reason wiring removed: interaction_audit FAIL ×1 (S00).
  KILLED.
- Cause-vs-symptom: A/D/E/F mutants break the exact mechanism, not a proxy
  string; B mutant proved the repair was real but under-pinned — now pinned.
- Tested build contains the change: after reverting all mutants, rebuilt
  ToRoot (pck sha256 3fae0b50…, buildRevision dirty) and declared suite
  PASS_PARTIAL PASS=35 FAIL=0 (run bzmag-accept-2590552b…). No certificate
  transferred across the dirty tree; morning RELEASE recertification still
  owed on the committed subject.

## Stage 9 — Before dawn: ready to ship (NS21 artifact road)

- Source request: `.saipen/cache/ingress/ing-8900ca95b4fdd362.json` /
  `queue_01a2759c-733c-76fd-867b-7f7734d631cf` (operator queue,
  `model_supplied` witness, `declared_by: host_ingress`). Exact text
  preserved; no request content invented.
- Clean build from committed subject `df45479`: artifact
  `df45479-df3e9f8911a4-clean-c8c203e8ff94`, pck `127e26c1…`.
- Artifact road, private APPDATA so the operator's profile is untouched:
  install older certified `4b000a9` → seed a real `editor.cfg` (camera,
  autosave, playtest sections plus an unknown `[upgrade_probe]` marker) →
  start exit 0 → upgrade by copying the clean artifact over the install →
  pck/exe hashes equal the manifest → start exit 0 → marker preserved →
  uninstall removed the app folder and left user settings. Probe
  `V:/_TEMP_/ns21-stage9-probe.ps1`; result
  `V:/_TEMP_/ns21-stage9-run/result.log` = PASS, FAILURES: 0.
- Documents reconciled: README launch authority + `[performance] max_fps`,
  ORACLE_REGISTRY (new stages/runners, repaired truncated table),
  WAVE_REGISTRY.json, AUDAPACK current-published vs certified wording,
  NS20 F85 mapping restored.
- Leftovers: generated `build/asset-test-*`, `test-*`, `BZMAG-*` folders
  pruned at shift close; the current release is kept.

## Stage 10 — Dawn: the hostile release review (NS21)

- Temporal review: one monotonic autosave authority; frame-policy hold and
  lock waits are the only remaining time decisions; a delayed wake fires
  once, never a catch-up burst. Camera motion finalizes at every boundary.
- Concurrency review: three-way in-process and three-process publication,
  dead-owner reclaim, ownerless grace, active-owner refusal, hard-killed
  owner reclaim; bounded reads snapshot the validated length.
- UX/performance review: active editing follows the display refresh in
  windowed sessions (policy), idle keeps the measured 30 fps + sleeping
  `_process` (packaged headless 1.95 % of one core); a foreign publisher
  costs at most ~100 ms on the UI thread. Headless is never presented as a
  windowed claim.
- Verification truth: two rejected RELEASE attempts are recorded in the
  NS21 ledger; the final gate is the third run (PASS=42). Six stage-8
  mutation witnesses intact.
- Main road walked once in the product: stage 9 install → start → upgrade →
  start → uninstall; GUI journey and interaction audit in the canonical
  RELEASE.

### Утренний отчёт (для оператора)

Худшее — первым.

1. **Публикации не было.** Всё локально: коммиты `ad07e4e`, `91f292d`,
   `df45479`; доковый коммит после сертификации готовится. Push, тег и
   деплой не делались — решение за тобой (старый тег `v0.0.1` стоит не на
   HEAD).
2. **Два первых RELASE были красными, и это хорошо.** Первый поймал
   engine ERROR: документ без пути доходил до автозейва, а пустой digest
   швырял HashingContext. Второй остановлен до конца: verdict-инвентарь
   не знал четыре новых stage. Оба дефекта исправлены; финальный прогон —
   третий: PASS=42 FAIL=0.
3. **Что до сих пор не проверено:** оконный idle с vsync на живом
   десктопе, физический DPI/мультимонитор, нативная загрузка BZCC
   (GAME-стадии пропущены по политике), исторический корень T-266
   (не воспроизведён; окно закрыто по конструкции).
4. **Что теперь работает:** автозейв по реальному времени, а не по
   кадрам; независимые камерные жесты через idle; активная правка без
   безусловного 30-fps; bounded-чтения без гонки длины; сериализация
   публикаций на 3+ процессах и восстановление после убитого владельца;
   явные маршруты запуска certified/candidate.
5. **Что требует твоего решения:** публиковать ли `df45479` и тег
   `v0.0.1`; запускать ли нативные GAME-стадии; нужен ли Rust-компонент —
   измеренного hotspot, оправдывающего bridge, нет.
6. **Состояние:** исходники `df45479`, артефакт
   `df45479-df3e9f8911a4-clean-c8c203e8ff94`, pck `127e26c1…`, RELEASE
   READY PASS=42, master `F98004F2…`, identity EXACT_HEAD_CERTIFIED до
   докового коммита и IMPLEMENTATION_EQUIVALENT после.

## Night Hunt 1/10 — Dusk: know the product (2026-12-20)

Status key: SEEN RUNNING · PROVEN BY A TEST · NOT VERIFIED (why) · BLOCKED (by what).
Work was done on clean `main`; commits `ee2583d`, `50d77ec`, `7298fb5`.
Operator later asked in chat to avoid focus-stealing windowed tests while the
desktop is in use; the interrupted RELEASE run was stopped (its own game and
Godot children killed by PID/run token) and further verification stayed headless.

### Promises → implementation → proof (current tree)

| Promise (README) | Implements it | Proof today |
|---|---|---|
| Open native package, render TER 2D+3D, edit same heightfield, export validated native snapshot | `app/editor.gd`, `app/core/map_document.gd`, `app/formats/map_package.gd` | PROVEN BY A TEST: headless `terrain_workflow` FAILURES: 0 after clipboard fix; packaged `50d77ec` opened Brave with saved profile and map arg (pre-focus-stop) SEEN RUNNING |
| Unified docked DCC shell, 11 tools, zero modal popups | `app/ui/`, `app/editor.gd` | PROVEN BY A TEST: windowed `interaction_audit` 19/19 shots FAILURES: 0 on repaired tree; headless `workspace_dock` FAILURES: 0 |
| Terrain Brush/color/tile/coverage, mirror, undo | `app/tools/brush_panel.gd`, `app/core/map_document.gd` | PROVEN BY A TEST: `terrain_workflow` headless FAILURES: 0; packaged single click/drag observed sculpting status (pre-focus-stop) |
| Paths/objects/water/sky/layers authoring | tool panels + format modules | PROVEN BY A TEST: full RELEASE stages passed through `game-playtest` before the run was interrupted (only `terrain-workflow` failed); standalone oracles below |
| Save Project `.bzmag` with source SHA-256 revisions; rolling autosave; Recover | `app/bridge/snapshots.gd`, `app/core/autosave_store.gd` | PROVEN BY A TEST: headless main-road probe writes, closes, reopens cold and verifies exact heights/edits |
| New Map Stock-first TER v5, Target Profile dry-run compatibility | `app/tools/new_map_wizard.gd`, `app/core/compatibility_engine.gd` | PROVEN BY A TEST: `gui_journey` + `main_road` PASS; default output now Documents/user folder, never install tree |
| Export Native / Playtest compatibility validation | `app/editor.gd`, `app/bridge/snapshots.gd`, `tools/Start-Playtest.ps1` | Export Native path PROVEN BY A TEST in headless main-road probe (reopen + height); native GAME launch previously NATIVE_VERIFIED at `9bf6794`; current revision NOT VERIFIED (pending quiet desktop) |
| Build/verify root artifact | `tools/Build-Desktop.ps1`, `tools/Test-Acceptance.ps1` | Clean root candidate `7298fb5-53417d0c369e-clean-f9178316702b` built and headless smoke passed; clean `d5d59e1-8ff4c872d436-clean-200a8fbce820` built after stage 2 |

### Defects found and repaired (in user-impact order)

1. **Release identity broken after late NS25 fix.** Pointer/root artifact had
   moved to `bab512f` while the certificate/summary/checkpoint stayed at
   `9bf6794`; `Test-ReleaseIdentity` failed 31 assertions and
   `verify_final_state.mjs` failed. This is still being reconciled — see open
   item below; no certificate was minted from an unrun tree.
2. **Workflow strip clipped and centered over the map.** It lived in a
   `CenterContainer` and its caption fixed a 564 px minimum width, so at
   1120×690 the `Layers`/`Playtest` steps escaped the 3D view and nothing was
   docked near the bottom. Fixed in `app/editor.gd` (host is `scene_view`,
   bottom anchor with min-size margin, wrapping button flow, concise caption).
   Regression: `workspace_dock.gd` `_workflow_strip_problems` added; RED 3
   failures (1120, 1280, 1920 not bottom-docked) → GREEN FAILURES: 0.
3. **Drag-and-drop/CLI map launch ignored the map.** `BZ_MAP_MAG.cmd` passed
   `"<map>"` without Godot's `--` separator; packaged exe opened with
   "No map loaded" (SEEN RUNNING: title stayed `BZ_MAP_MAG`; with `--` title
   became `BZ_MAP_MAG — VSR: Brave Lil Toaster`). Fixed start and dry-run
   paths; `Test-LaunchRoute.ps1` now asserts `--` forwarding and map launch
   args: 2 RED failures → 58 assertions FAILURES: 0.
4. **Closed Merge panel became a phantom tab under Attributes.** In a saved
   layout with 2D under Attributes (`placement_2d=right_bottom`), hidden
   `merge_dialog` was forced into a TabContainer with auto names
   `@VBoxContainer@3409` / `_PanelContainer_4502`; the tab stack also clamped
   the right dock and showed merge controls before any map open. Fixed via
   panel availability (`DockLayout.register_panel(..., available=false)`),
   human tab titles, tab-aware merge visibility/reconciliation, and preserving
   the merge preview when switching tabs (`app/ui/dock_layout.gd`,
   `app/ui/merge_dialog.gd`, `app/editor.gd`). Regression: `dock_layout.gd`
   2 RED failures → 0; `merge_ui.gd` 4 RED failures → 0 (including tab title
   and tab-switch preview checks).
5. **SliderField Copy/Paste depended on a bankable Windows clipboard.** One
   interrupted RELEASE stage failed with `ERROR: Unable to open clipboard` and
   `context menu Copy & Paste round-trips ...` when another process held
   `OpenClipboard`. The numeric readout copy/paste is now self-contained
   (`_fallback_clipboard`), with direct typing unchanged; headless
   `terrain_workflow` FAILURES: 0 after the fix.
6. **Stale `MapDocument.error` survived a later successful open.** `open()`
   now clears `error` on entry; `ns25_architecture.gd` RED (previous error
   remained after valid open) → GREEN FAILURES: 0.

### Open / blocked from stage 1

- **BLOCKED (operator desktop focus):** strict canonical RELEASE
  (`-Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000`)
  was stopped mid-run at `tile-texture-playtest` when the operator asked not
  to steal focus. Before interruption every stage through `game-playtest`
  passed except `terrain-workflow` (clipboard, now fixed). The certificate,
  `acceptance-summary.json`, checkpoint and `verify_final_state.mjs` still name
  `9bf6794`, while `BZ_MAP_MAG.release.json` names the current candidate; they
  are intentionally NOT updated without a clean full run.
- **NOT VERIFIED:** current-revision native game launch (GAME stages) and
  GPU-backed windowed suite on `d5d59e1`; VSR still unavailable (missing
  Workshop dependency 3627212766); physical DPI 125/150/200% and multi-monitor
  on this 96-DPI host; arbitrary new native classes remain gated.
- **Next:** when the desktop is free, run the canonical RELEASE on a clean
  commit, regenerate summary/certificate/checkpoint (`Update-ReleaseCheckpoint`),
  `Test-ReleaseIdentity`, `verify_final_state.mjs`, then continue the next stage.

## Night Hunt 2/10 — First watch: the main road (2026-12-20)

Walked in the packaged root candidate with a clean private APPDATA profile
(operator profile untouched), then continued headless after the operator asked
to avoid focus-stealing windows.

### SEEN RUNNING (packaged exe, clean profile, before focus-stop)

- First start at 1120×690: first-run panel with Open Map / New Map / Recover
  Autosave; no map loaded; primary actions disabled with reasons.
- New Map wizard: Stock 2.0.185, Stock mod profile, Blank/Sandbox, 2048 m,
  auto-selected Steam `PLGR/plgr.bzn`, summary `[OK] Native Stock BZCC template
  verified`; Create produced `plgr-stock-*` and opened `plgr` (stock · blank,
  BZN 1192, 2048×2048 m) with clean baseline, workflow strip and all tools.
- Single click in 3D viewport painted 1222 samples; a small drag raised more
  samples and marked title `plgr*`; Undo toolbar click restored the previous
  state and left the single dab. Autosave fired to `user://autosaves`.
- Found at first start: default New Map output was `<app>/build`, and Open /
  Save / Export dialogs opened in `res://` app tree; boot splash showed the
  default Godot logo. Screenshots/logs under `V:/_TEMP_/nh2/`.

### Defects repaired this stage

1. **Default New Map destination pointed into the install tree.** On a fresh
   packaged app `tool_root()/build` does not exist in a release folder; the
   wizard prefilled a non-existent folder and Create refused. Now uses the
   user's Documents directory (or `user://` fallback), regardless of any open
   game-install map. Regression: `gui_journey.gd` asserts the default exists
   and lies outside the app tree: RED 1 failure → GREEN.
2. **Open/Save/Export dialogs started in the app/install folder.** Headless
   probe showed `current_dir = .../_BZ_MAP_MAG/app` for all three. Added
   `_default_user_directory()` / `_ensure_dialog_dir()` and routed the first
   run Open button, File menu, toolbar Open and command through
   `_show_open_dialog()`; save/export use the same guard. Wizard Browse buttons
   now start from the field's current folder. Regression: `gui_journey.gd` RED
   3 failures → GREEN FAILURES: 0.
3. **Default engine logo splash on first start.** Set
   `application/boot_splash/show_image=false` and dark Wintage background in
   `app/project.godot`; first launch no longer advertises Godot instead of the
   product. Regression: `gui_journey.gd` RED → GREEN.

### Main road re-walked (headless production editor, real controls/signals)

Probe `V:/_TEMP_/nh2/main_road.gd` (headless, private scratch; no window) walked
first start → first-run New Map button → wizard auto-detection → Create Map →
sculpt dirty → Export Native (toolbar/FileDialog) → reopen exported TER →
Save Project (toolbar/FileDialog) → close code 0 → reopen via request_open →
dirty close guard Cancel → Save & Exit → cold start new editor → first-run
Open picker → reopen saved project:

- `MAIN_ROAD: PASS`, `FAILURES: 0`
  (`V:/_TEMP_/nh2/road-final/stdout.log`, SHA-256
  `6cdd030ca436919350e3e6563e47d114e58fb440054b54624933db258f0f81c9`).
- `gui_journey.gd`: `FAILURES: 0`
  (`V:/_TEMP_/nh2/gui-final/stdout.log`, SHA-256
  `d49840538b58b101540b25f793b457482d451e17a3db51bf99cdae295ed8cb26`).
- Clean headless build from `d5d59e1`: artifact
  `d5d59e1-8ff4c872d436-clean-200a8fbce820`, PCK
  `f753384a74edb6235cbe3e818294fb0b98ca0f788c08413fdf0145601a764a03`;
  build smoke passed (no visible window).

### Still open / first thing next stage

- **BLOCKED (operator focus request):** full GPU + mandatory-GAME RELEASE and
  the certificate reconciliation from stage 1 are still owed on a quiet
  desktop. Root pointer currently names `d5d59e1` candidate, certificate
  still `9bf6794`; `Test-ReleaseIdentity` / `verify_final_state` therefore
  fail until the real release run is recorded.
- Project save intentionally leaves a reclaimable `.name.bzmag.lock` folder
  next to a new snapshot (documented safety trade-off); user-visible clutter
  remains a known cost, no safe simplification was invented tonight.
- **First thing next stage:** once the desktop is free, run the canonical
  RELEASE on a clean commit, regenerate summary/certificate/checkpoint and
  re-run the post-build artifact road; then continue with remaining user roads
  (wizard validation errors, open-without-game, recovery and export/playtest).


## Night Hunt 3/10 — The dark corners (2026-12-20)

Headless only: no windowed GPU stage and no Battlezone launch were started
(operator asked not to steal desktop focus). External probes live in
`V:/_TEMP_/nh3/`; product regressions are in `app/tests/`.

### What was walked

- **Empty / huge / malformed input:** empty `.bzmag`, empty `.bzn`, a 64 MiB+
  `.bzmag` (rejected by declared length before reading), corrupt JSON, 45+
  malformed project field variants, corrupt/missing/oversized `.ter` templates
  and corrupt BZN templates. Refusals are visible; current document and output
  folders remain untouched.
- **Unicode / spaces:** new map into `карта 地図 テスト χάρτης`, project
  `проект 地図.bzmag`, Unicode map stem `карта.bzn` with `.TER/.TRN/.SKY/.WAT/.inf`,
  export into `экспорт`, Unicode settings file and favourites. Save, reopen,
  edit, export and re-import preserve bytes and values (probe `dark_unicode.gd`:
  `FAILURES: 0`, `V:/_TEMP_/nh3/uni2/stdout.log` SHA-256
  `dbfe6d5f8e0c2204d056bbc0c75fad0986f079b46f7f2ed50b0933a50cbd8287`).
- **Missing files / foreign state:** missing source BZN, missing output folder,
  missing or malformed linked asset profile, stale wizard template after the
  game registry changes, no-game wizard with an absent fallback template.
- **Wrong order / repeated action:** save during an active edit gesture
  (refused, edits kept), failed open while dirty (old document and edits kept),
  New Map Create while dirty, invalid TER template Create, and a second Create
  activation after the editor already opened the first map.
- **No permission:** an `icacls` write-deny probe still saved and exported in
  this session context, so a real ACL-denied write could not be reproduced.
  Probe removed; permission-denial behavior is NOT VERIFIED (see below).

### Defects repaired this stage

1. **Malformed project fields were silently dropped.** `tileTextureEdits` with a
   bad slot/type/array was ignored, and a non-dictionary `dependencies` block
   was accepted. `MapDocument.open()` now refuses both with explicit errors
   (`app/core/map_document.gd`). Regression: `ns25_architecture.gd` section 4d;
   project probe `mal4` (`FAILURES: 0`, SHA-256
   `f8ac41aaa4fcc077df0f014747637ca54a093e038b83399517e395cdfe1d60e9`).
2. **Malformed active-layer selection was ignored when its stack was empty or
   absent.** `activeSculptUid` was validated only inside a non-empty
   `sculptLayers` block (and `activeColorUid` only when `colorLayers` existed).
   Both fields are now validated whenever present, even without their stack
   key; explicit `-1` sentinels still open. Regression:
   `ns25_architecture.gd` section 4e; probe check `active_sculpt_wrong`
   RED → GREEN.
3. **Missing/malformed linked asset profile vanished from content validation.**
   `ModRegistry.resolve_content_environment()` silently skipped an absolute
   profile path that did not exist and a non-profile JSON payload. Both now
   appear in `unavailableRoots` with `dependenciesComplete=false`; a missing
   relative profile path in a portable project still lets it open and is
   reported at dependency resolution (`app/core/mod_registry.gd`). Regression:
   `ns25_export.gd` missing/malformed profile checks, FAILURES: 0
   (`V:/_TEMP_/nh3/export2/stdout.log` SHA-256
   `d02381b9562c5e5022a69027fe3fa8f1ad04f010f0eca31879e2d606eaa76267`).
4. **Engine ERROR noise on malformed input.** `JSON.parse_string` logged
   `ERROR: Parse JSON failed` for a corrupt `.bzmag`; `HashingContext.update`
   on an empty BZN member logged `Condition "len == 0" is true`. Switched the
   project parser to `JSON.new().parse()` and return the fixed empty SHA-256
   constant in `RecoveryState.sha256_bytes()`. Probe and test logs contain no
   non-exit-leak ERROR lines from these paths.
5. **Double Create activation minted a duplicate map folder.** `create_selected_map()`
   now ignores activation once the wizard is no longer visible (the editor
   switches to the created map after the first activation). Regression:
   `gui_journey.gd` section 9 (`V:/_TEMP_/nh3/gui-ter2/stdout.log` SHA-256
   `3fa1e1e809d94ea8e8d22dc63c26136e7335957e67eb6773d3f5883b7f94add5`);
   probe `dark_flow.gd` DF07 (`FAILURES: 0`, SHA-256
   `ff4430a80a1429b7e3dbdc101cccd93327225829d4a497e1e41802a6c360d7aa`).
6. **Dirty document Create wrote an orphan map folder.** Opening New Map stays
   non-destructive, but `editor.open_new_map_wizard()` calls
   `set_creation_blocked("Save or discard unsaved edits before creating a new
   map.")` when edits/gestures are pending; the button is disabled and the
   reason is visible. Regression: `gui_journey.gd` section 6b and probe DF06
   (no folder written for a dirty document).
7. **A stale auto-selected BZN template survived into a new wizard session.**
   `NewMapWizard.begin()` now clears the source field before the profile
   refresh, so a session without a Stock template shows the missing-source
   error instead of silently reusing a path from a previous game. Regression:
   `gui_journey.gd` section 7; `dark_unicode.gd`; `gui-ter2`.
8. **Wizard summary lied for corrupt/valid TER templates and invalid source
   BZNs.** Previously a truncated `.ter` displayed `2048 × 2048` plus `[OK]
   Native Stock BZCC template verified`, and a valid template displayed the
   selected preset size/height instead of the template's real dimensions and
   minimum height. Added bounded `Snapshots.inspect_ter_template()` (shared
   with `create_native_flat_map`), cached template probe in the wizard, blocked
   summary lines for invalid source/template, and an early Create check.
   Now bad templates show `[ERR] Blocked: Invalid TER template: ...` before
   Create and valid templates show their real size/height. Regression:
   `gui_journey.gd` section 8; probe `dark_wizard.gd` (`FAILURES: 0`, SHA-256
   `0e1320145836ca0ac20c7cf6985c8710fa894b2cfaecec701c3d56ba09f6ceb2`).

### Evidence (all headless; `FAILURES: 0`)

- Full `tools/Test-Terrain.ps1` chain: `SUITE_EXIT:0`; three chained stages all
  `FAILURES: 0`:
  - terrain workflow: `V:/_TEMP_/bzmag-terrain-b987f842cf094825a5e23d0a79b29f9a/godot.log`
    SHA-256 `a798bdb0e360b1cab8aa512110efd46c6a1f940761fa3439949cfef742db75d4`
  - layout: `V:/_TEMP_/bzmag-layout-5f40177dd70d4f848e2cc847cecfaf69/godot.log`
    SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - autosave injection: `V:/_TEMP_/bzmag-autosave-e97e9727a1dd4fcca2489954e9313d68/godot.log`
    SHA-256 `04f48f914794b6b32cadb110eefd30879e44dcd72cfb63652d633a08414febc0`
- `ns25_architecture.gd`: `V:/_TEMP_/nh3/arch3/stdout.log`, SHA-256
  `3947794b45028d298f8a606ed68af63899bfec988e1df8ff2959f82c5c3e1c14`.
- `ns25_export.gd`: `V:/_TEMP_/nh3/export2/stdout.log`, SHA-256
  `d02381b9562c5e5022a69027fe3fa8f1ad04f010f0eca31879e2d606eaa76267`.
- `gui_journey.gd` (sections 1–9): `V:/_TEMP_/nh3/gui-ter2/stdout.log`,
  SHA-256 `3fa1e1e809d94ea8e8d22dc63c26136e7335957e67eb6773d3f5883b7f94add5`.
- `draft_safety.gd` (includes `activeSculptUid` serialization matrix):
  `V:/_TEMP_/nh3/draft/godot.log`, SHA-256
  `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`.
- `ns24_shader_draft_safety.gd`: `V:/_TEMP_/nh3/shdraft/stdout.log`,
  SHA-256 `bb7c2ad9271bd6ffc8b935abe6caf45f2fde3f56d43368d6a981f59cadcf4c88`.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **PROVEN BY A TEST:** the eight repairs above through the named headless
  tests and probes; valid Unicode save/reopen/export; bounded refusal of empty,
  huge and malformed inputs; missing/malformed asset profile reporting;
  active-selection validation; TER summary truthfulness; dirty-create and
  double-create guards.
- **NOT VERIFIED:** real OS permission-denial behavior (ACL probe did not
  deny writes in this context); physical desktop/GPU and native Battlezone
  behavior on the current tree.
- **BLOCKED (operator desktop focus request):** full GPU + mandatory-GAME
  RELEASE run and the certificate reconciliation from stage 1 are still owed on
  a quiet desktop. `Test-ReleaseIdentity` / `verify_final_state.mjs` therefore
  still fail until a clean RELEASE is recorded; no fake certificate was
  written.
- **Next:** when the desktop is free, run the canonical RELEASE on the clean
  commit, regenerate summary/certificate/checkpoint, then continue with the
  remaining user roads (recovery/autosave restore UI, export/playtest setup and
  a real permission-denial check).


## Night Hunt 4/10 — The power cut (2026-12-20)

Headless interruption work only: no windowed GPU stage and no Battlezone launch
were started (the earlier operator focus request still applies). Probes use
real child processes killed at deterministic barriers and synthetic failure
injections; external probes live under `V:/_TEMP_/nh4/`.

### What was cut, raced and restarted

- **Real killed writers:** child processes entered `Snapshots.save_project`,
  `save_recovery_snapshot`, `export_native` and `create_native_flat_map`, then
  were killed at the `STAGE` barrier; recovery children were killed at the
  existing `BLOBS` and `ARTIFACT` barriers. Their partial staging folders,
  owner markers, target artifacts and next-operation cleanup were inspected.
- **Cancel / quit:** background autosave cancellation at lock, snapshot and
  verify phases; quit waiting for a committed publication; Save & Exit cancel;
  open/gesture cancellation (`t80_close_guard`, `t81_open_cancel`,
  `autosave_cadence` lifecycle witnesses).
- **Two at once:** three processes publishing autosaves, three-way target lock
  contenders, recovery writers with a live owner, sibling export beside a live
  staged writer.
- **Restart and damaged state:** recovery after a fresh store instance,
  corrupt/truncated slots and drafts, missing source folders, stale `.owner`
  markers and marker-less stages, settings temp-file collision and stale temp.
- **Long run:** 25 rolling publishes, rolling retention, abandoned stage sweep
  and manifest publication in the autosave store test.

### Defects repaired this stage

1. **Power-cut staging folders leaked into user folders.** A killed save,
   recovery, export or New Map left `.bzmag-<32hex>` / `.bzmag-new-<32hex>`
   folders (one concurrency scratch had both an empty stage and a partial
   `project.bzmag` stage) and the next operation never removed them. Stages now
   carry an open sibling `.owner` marker; `Snapshots.sweep_abandoned_stages()`
   probes liveness by marker deletion (Windows refuses while the holder is
   alive), sweeps dead stages/stale markers and leaves marker-less stages for a
   5 s grace window. Save, recovery, export and New Map call the sweep before
   staging. Regression: `autosave_store.gd` sections 16, 16b, 16c (four real
   killed writers reclaimed, live sibling export leaves the live stage intact,
   grace/foreign/stale-marker cases); `recovery_concurrency.gd` additionally
   proves the artifact-barrier kill is swept by the next write (empty leftover
   list; `conc3` FAILURES: 0).
2. **Recovery dialog pre-selected the wrong project's slot.** Slots were
   listed project-by-project in directory order and the last item was selected,
   although the dialog promises "newest is selected". In a two-project probe
   the newer slot in the first project was skipped in favour of an older slot.
   `recover_autosaves()` now merges all valid slots and sorts globally by UTC
   timestamp, sequence and leaf (`AutoSaveStore.slot_sort_key`), selecting the
   globally newest valid slot. Regression: `gui_journey.gd` section 10 and
   `V:/_TEMP_/nh4/recovery_ui_probe.gd` (RED 1 -> GREEN).
3. **First-run Recover Autosave count included corrupt slots.** The button used
   raw `slots()` names; with one corrupt newer slot it advertised `(3)` while
   the dialog listed 2. Added bounded structural `AutoSaveStore.quick_recoverable()`
   (JSON parse, schema, recovery/baseline metadata, sidecar member presence,
   live source check) and an editor mtime/size cache; the dialog still uses the
   full `Document.open` survey before offering a slot. Regression:
   `gui_journey.gd` section 10, `autosave_store.gd` section 10, probe button
   `(2)`.
4. **Damaged slots disappeared silently from the recovery dialog.** `survey()`
   now separates valid and damaged slots; `recover_autosaves()` appends a
   visible `[WARN] N damaged autosave slot(s) were skipped ...` naming the
   damaged labels, and the no-recoverables report includes the same note.
   Regression: `gui_journey.gd` section 10, probe `ui4`.
5. **Conflict-save fallback was invisible after restart.** When the chosen save
   folder was unwritable, the fallback wrote `user://autosaves/recovery-...bzmag`
   at the autosave root (ignoring a custom autosave root and all discovery
   directories), so Recover Autosave could never find it. Added
   `AutoSaveStore.publish_conflict_snapshot()` (same project identity, publish
   lock, stage owner, verification, blobs, manifest and retention as slots) and
   routed the editor fallback through `autosave_root()`. Regression:
   `autosave_store.gd` section 12c (embedded graph draft reopens) and
   `gui_journey.gd` section 10b (custom root, refused save target, discovered
   slot, edited state reopened).
6. **A vanished source folder produced engine ERROR spam during recovery.**
   `MapPackage.open()` called `DirAccess.get_files_at(folder)` without checking
   folder existence; opening old partial slots whose source vanished logged
   `ERROR: Couldn't open directory` (93 lines during one probe). Added
   folder-existence guards in `open()`, `package_members_for()` and the disk-mode
   metadata scan: `MapDocument.open()` now fails with
   `Source map folder does not exist: ...` and membership discovery answers
   empty. Regression: `autosave_store.gd` section 15b; `Test-AutosaveStore.ps1`
   now rejects `Couldn't open directory` lines; probe `miss` has zero
   non-exit-leak errors.
7. **Malformed JSON in recovery/lock/run metadata polluted engine logs.**
   Replaced `JSON.parse_string` with `JSON.new().parse()` helpers in
   `AutoSaveStore` (manifest, draft reader/verifier, blob index, slot readability),
   `Snapshots` (lock owner record, recovery verification) and `editor.gd`
   (recovery guard, playtest result, playtest cleanup marker). Regression:
   `autosave_store.gd` corrupt draft/slot/lock cases; `Test-AutosaveStore.ps1`
   now fails on any `Parse JSON failed` line (previously allowed two expected
   errors) and the suite log contains none.
8. **Startup recovery count could freeze on a big autosave profile.**
   `_sync_first_run_panel()` called `_refresh_recovery_affordance()` even while
   a document was open, and the first count change used full `Document.open`
   per slot (measured 9.9 s over 54 slots in the real profile). The panel now
   refreshes only when no document is loaded, uses the fast structural check
   with an mtime/size cache, and leaves full validation to the dialog.
9. **Oversized draft read leaked its handle.** `read_draft()` returned on a
   >64 MiB draft without closing the open `FileAccess`; now closes it.
10. **Autosave cleanup could delete a foreign file merely starting `stage-`.**
    The legacy stage-file sweep used `name.begins_with("stage-")`. Now only the
    exact legacy `stage-<32 lowercase hex>.bzmag` filename is owned; a
    user-authored `stage-user-notes.bzmag` survives, while an exact legacy
    stage is still swept. Regression: `autosave_store.gd` section 4a.
11. **Settings writes were not atomic.** All 13 editor `ConfigFile.save(settings_path)`
    sites (favorites, workspace layout, theme/compact/font, settings dialog,
    new-map default, camera, UI toggles, tool settings) now use
    `ConfigValues.save_atomic`: sibling temp file, parse verification, atomic
    rename, stale-temp sweep. A temp-file collision leaves the previous valid
    settings file intact instead of truncating it; a stale temp from an
    interrupted save is removed. Regression: `terrain_workflow.gd` section 3b
    (failed save preserves `keep-old` and theme, stale temp swept, no temp
    leftovers).

### Evidence (all headless; `FAILURES: 0`)

- Final `Test-Terrain.ps1` suite: `SUITE_EXIT:0`; all three chained stages
  `FAILURES: 0`:
  - terrain workflow: `V:/_TEMP_/bzmag-terrain-eed7267c6e234a709b3347e8b58ebb88/godot.log`
    SHA-256 `db7004269a2ce7dcedb123522ce3d8bda396f58839ac5f70576f45c8c9c4ec51`
  - layout: `V:/_TEMP_/bzmag-layout-823112dea8724a6b806d442d45ea85aa/godot.log`
    SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - autosave/conflict/staging: `V:/_TEMP_/bzmag-autosave-b97f1c06d5e546b999fb98f4cd75c7ba/godot.log`
    SHA-256 `9fa225e74353aded17c05f5a774cfbca5ec265537ae009ca31c5b6725f344048`
- `gui_journey.gd` (sections 1–10b): `V:/_TEMP_/nh4/gui5/stdout.log`, SHA-256
  `90a9e326817d0422dd5ceb42aea550c4591828ac13794dd972da2ad7bc9491fa`.
- `ns25_desktop_ux.gd`: `V:/_TEMP_/nh4/nu2/stdout.log`, SHA-256
  `8dc30c15614dbd60d3b66c040dd57ff7a788d5f0fbb58158fb1a9e9ef0769057`.
- `recovery_concurrency.gd` (with sweep assertion):
  `V:/_TEMP_/nh4/conc3/stdout.log`, SHA-256
  `2977c6ec8521229574c585bc888761d3b62a86323836a78be18781e59a88b620`.
- `recovery_lock_race.gd`: `V:/_TEMP_/nh4/lock2/stdout.log`, SHA-256
  `e7b92f7c3112b9f0df737499c06a107d66f54c16ba20e4fad4512fd89ca3603e`.
- `t81_open_cancel.gd`: `V:/_TEMP_/nh4/oc/stdout.log`, SHA-256
  `779900888de2cf102b97db3a51dfe6afdcf731db671eb2ab9a7a94ea592d8414`.
- `conflict_recovery.gd`: `V:/_TEMP_/nh4/cr/stdout.log`, SHA-256
  `d2df74071f1ab6f3a7421d71d96ca27e6bdf8b2b618bb1e4ae2c185259630287`.
- `t80_close_guard.gd`: `V:/_TEMP_/nh4/cg/stdout.log`, SHA-256
  `1ffa1158b880febfba230569ca61c2629f21d44f20ef6b13c1fbc3d3fd98bc05`.
- `ns25_architecture.gd` / `ns25_export.gd`: `arch4` SHA-256
  `3947794b45028d298f8a606ed68af63899bfec988e1df8ff2959f82c5c3e1c14`,
  `export4` SHA-256 `d02381b9562c5e5022a69027fe3fa8f1ad04f010f0eca31879e2d606eaa76267`.
- `recovery_validation.gd` / `merge_recovery.gd`: `rv` SHA-256
  `fa7b327141fb51c99d04cc3600c745264ee0982c04372bf5224d29fb28b23591`,
  `mr` SHA-256 `b062bb10e186449ca3cf781226d4ee8c4dcee67c423939e7081529ef2a06bd4a`.
- `draft_safety.gd`: `V:/_TEMP_/nh4/draft2/godot.log`, SHA-256
  `73ef0ec0e136ced36446202a15f0de3aeea781183d2a833c36d5b99b111db796`.
- `Test-AutosaveCadence.ps1` (`V:/_TEMP_/nh4-cadence3.log`) and
  `Test-AutosaveCrossProcess.ps1` (`V:/_TEMP_/nh4-cross2.log`): both
  `FAILURES: 0`.
- Recovery UI probe `ui4` SHA-256
  `8b0f836651620d53d9efde9836c5bd962e06fe3018856783754e97ccf0c58f5d`
  (newest globally selected, count `(2)`, damaged warning) and missing-source
  probe `miss` SHA-256
  `8423fd2197ac4bc37cb3917446b375f93f54575e3d20ec4910e6ee48cb0d7e9d`
  (no non-exit-leak errors).

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **PROVEN BY A TEST:** the 11 repairs above through real child kills,
  concurrency witnesses, failure injection, editor journeys and the full
  headless suite. Before-fix evidence: `conc` scratch showed abandoned
  `.bzmag-*` stages; recovery probe showed button `(3)`, list 2, older selected
  and no warning; missing-source probe logged 93 `Couldn't open directory`
  errors; settings collision overwrote/ignored the previous file under direct
  `ConfigFile.save`.
- **NOT VERIFIED:** a hard timeout for a background autosave worker blocked in
  an unresponsive OS/network filesystem call; cancellation is honoured at safe
  boundaries and quit remains responsive in tested phases, but a permanently
  hung syscall is not simulated. Real OS permission-denial remains unverified
  (Stage 3 ACL probe was inconclusive). Physical desktop/GPU/native Battlezone
  behavior was not launched.
- **STILL OPEN / DESIGN NOTE:** a conflict recovery snapshot written
  successfully beside the user's chosen save target (not the fallback) is still
  announced by path only and is not auto-listed by Recover Autosave after a
  restart; the fallback in the configured autosave store is now discoverable.
  Recent marker-less legacy stages intentionally wait 5 s before sweep.
- **BLOCKED (operator desktop focus request):** canonical GPU + mandatory-GAME
  RELEASE and the certificate reconciliation from Stage 1 remain owed on a quiet
  desktop; `Test-ReleaseIdentity` / `verify_final_state.mjs` still fail until a
  real RELEASE is recorded.
- **First thing next stage:** when the desktop is free, run the canonical
  RELEASE on this clean commit, regenerate summary/certificate/checkpoint, then
  re-run the post-build artifact road; decide whether adjacent conflict recovery
  files should also join Recover Autosave discovery.

## Night Hunt 5/10 — The quiet machine (2026-12-20)

Scope this stage: startup, idle, normal use and long use. Measured CPU, working
set, handles/threads, child processes, disk I/O and TCP connections, repeated
scans and unbounded growth before changing anything. All runs are headless on a
private copy of the real Brave Lil Toaster fixture with the installed BZ2R game
folder; no windowed GPU run and no Battlezone launch (operator desktop-focus
request remains in force).

### Baseline before repairs (SEEN RUNNING)

- Empty editor idle 8 s: 30 fps loop, 8 idle ticks, process working set
  ~240 MiB (static 125.5 MiB flat), 0.17% of one core.
- Map open (warm): `open_map` took 3.9–5.3 s; `EDITOR_OPEN` 4.49 s first / 4.19 s
  second. Breakdown: stock ODF index 1306 ms, layered index 2497 ms, profile
  detect 836 ms, Object Browser refresh 2244 ms, same-environment `begin()`
  2154 ms, explicit refresh 2353 ms, placement-click sync ~2154 ms. Full root
  stamps across active roots cost ~2.4 s (stock `bz2r_res` alone 720 ms;
  Workshop root 1325933293 381 ms).
- Tile thumbnail slot decode: 16 slots took 989 ms from disk on every map.
- Map open with an empty game folder: 7.17% of one core over the sample,
  child process peak 1 (PowerShell), working set 269–271 MiB.
- Long use (6 open/edit/save/autosave cycles): static memory 165.6 -> 165.9 MiB,
  peak 352.1 -> 352.6 MiB; 6 released `.target.bzmag.lock` folders left in the
  save folder (one per save version).
- 10 consecutive map opens: static memory settled at ~161.9–162.0 MiB after the
  first open, nodes 5391, resources 80, orphans 4 constant; ObjectDB monitor
  count oscillated 16302–16322 with no memory growth.

### Defects found and repaired

1. **Every map open, browser refresh and placement click re-statted the whole
   asset world.** `ObjectBrowser._sync_if_assets_changed()` always compared a
   live content stamp over Stock + Workshop roots; placement clicks paid the
   full ~2.1 s scan. Added a validated UI fast path in `AssetIndex`:
   `compute_root_tree_signature()` (directory shape + mtimes + tracked member
   names, no per-file stat), `get_root_index_fast()` (tree signature first;
   exact stamp only when the tree shape changes; `bypass_cache` forces exact)
   and `roots_tree_changed()`. `ModRegistry.use_fast_asset_cache` is enabled by
   the editor only; `ObjectBrowser` uses the fast layered index, checks tree
   shape on browser reopen/map switch, skips the scan on placement clicks and
   the explicit Refresh button bypasses the cache; saving playtest settings
   clears the cache. Standalone/headless compatibility and validation keep the
   exact fresh-stamp path. Design note: an external ODF added/removed while a
   map is already open is picked up by explicit Refresh or the next browser
   reopen/map switch (tree shape), not on the next placement click. Regression:
   `object_authoring.gd` section 10e (add ODF -> availability flips -> cheap
   placement -> remove ODF -> explicit Refresh sees it); `compatibility_truth`
   still passes.
2. **Failed Steam discovery spawned PowerShell repeatedly.** `_steam_autodetect_tried`
   was checked only in `_ensure_game_dir_discovered()`, while deferred tile
   thumbnails, asset scans, playtest and settings call `find_steam_game()`
   directly. Moved the one-shot flag ownership into `find_steam_game()` so an
   empty/unavailable Steam lookup runs Find-Bzcc.ps1 at most once per session.
   Regression: `gui_journey.gd` section 11.
3. **Tile slot images were decoded and resized from disk on every map open.**
   Added a bounded 64-entry static cache in `TerrainTextures` keyed by path +
   mtime + size + adapter; cached images are returned as independent copies so
   mipmap/panel mutation cannot corrupt the master. Regression:
   `t82_tile_thumbnails.gd` (16 misses first load, 16+ hits on second, pixel
   equality, bounded size).
4. **Released save-version target lock folders accumulated forever.** Each save
   version creates `.<target>.bzmag.lock`; `sweep_abandoned_stages()` now
   reclaims released/dead target locks (open owner handle keeps a live lock
   intact and foreign `.lock` directories are never touched). Regression:
   `autosave_store.gd` section 16d.
5. **New-map destination parent regression from the Stage 4 staging helper.**
   `create_native_flat_map()` needs to create a missing destination parent
   (`make_dir_recursive_absolute`); `_begin_owned_stage()` now accepts
   `recursive` and that caller passes `true`. Caught and proved by
   `object_authoring.gd`.

### Before / after (same machine, headless)

| Measurement | Before | After |
|---|---|---|
| Warm map open | 4.2–5.3 s | 1.38–1.45 s (cold first open 3.59 s) |
| Object Browser warm `begin()` | 2154 ms | 284 ms |
| Object Browser explicit refresh | 2353 ms | 738 ms |
| Placement-click sync | ~2154 ms | 0.047 ms |
| Tile slot decode, 16 slots | 989 ms every open | 708 ms first / 277 ms repeat (16 hits) |
| Map open with no game dir | 7.17% one core, 1 child, WS 269–271 MiB | 0.73% one core, 0 children, WS 261.6 MiB |
| Steady map idle (after thumbnail worker) | 0.84% one core | 0.43% one core, WS 295.8 MiB |
| Empty editor idle | 0.17% one core, WS ~240 MiB | 0.00% rounded (<0.1% one core), WS 240.4 MiB, 0 children, 0 TCP, 0 disk |
| Long use 20 cycles | 6-cycle baseline memory 165.6->165.9 MiB | 165.7->166.1 MiB, peak 352.2–352.4 MiB, nodes 5391/resources 80 constant, target locks 6 -> 1 |
| Worker-active map open idle | — | 3.89% one core while thumbnail worker decodes useful images (not throttled) |

External samples (`measure.ps1`) recorded: empty idle 11.38 s sample, 0.00 s CPU
delta, 0 children, 0 TCP, 0.00 MiB read/write; steady map 10.89 s sample,
0.05 s CPU (0.43%), 0 children, 0 MB I/O; map-nogame 10.64 s, 0.08 s CPU
(0.73%), 0 children. Handles peaked 302–311, threads 26–27 across runs.

### Evidence (all headless; `FAILURES: 0`)

- Final `Test-Terrain.ps1` suite (`V:/_TEMP_/nh5-terrain-final.log`, SHA-256
  `c144df908c507c47f8f05091c271937d17e2f561cc53bfdc121434f54b111915`):
  - terrain workflow `V:/_TEMP_/bzmag-terrain-759cb000a1a542fb8e672361ff12f411/godot.log`
    SHA-256 `73cd3918d13940cb198b60d999aa07537b166cc684253718f5bdc81ded9c69d8`
  - layout `V:/_TEMP_/bzmag-layout-60e5c7c05581494aad5db750acdaa65d/godot.log`
    SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - autosave/staging `V:/_TEMP_/bzmag-autosave-5ef7f7bb9b514e3fb1305e81ac753589/godot.log`
    SHA-256 `44b5c689419011edd314f243157ef2fb61aaf1e5c0ef78e30c4b0bf350064df1`
- `object_authoring.gd` (including 10e): `V:/_TEMP_/nh5/oa6/out.log`, SHA-256
  `b9bf1c299251d4509ec8b54d3100e72c5e9d5a7eedf4ea653050e96e3922e653`.
- `t82_tile_thumbnails.gd` (including slot cache): `V:/_TEMP_/nh5/t82f/out.log`,
  SHA-256 `75c4f5fd364df00492579170985d62d42011abf3c8df7a68cb9a16a1ce4c6ed0`.
- `gui_journey.gd` (including section 11): `V:/_TEMP_/nh5/gj2/out.log`, SHA-256
  `0c42e21a149899447c72dcb86ba175cab2f3fafbaeed9bc5ad6019455e384581`.
- `compatibility_truth.gd`: `V:/_TEMP_/nh5/ct2/out.log`, SHA-256
  `f8d50819015e454ec262a34b542be5cf44c2db86c38453a8e7934209a227115a`.
- `Test-AutosaveCadence.ps1` (`V:/_TEMP_/nh5-cadence.log`, SHA-256
  `2ef91f58992f335f70ee66cd5478db9a2acf6c92cff430a1f6f3d5baca014e9b`) and
  `Test-AutosaveCrossProcess.ps1` (`V:/_TEMP_/nh5-cross.log`, SHA-256
  `7bc769161ec3203d5c0660d0b12e69ee10849dbcd49b0a0e80fcc0269857e33a`).
- `t80_texture_thumb_cache.gd`: `V:/_TEMP_/nh5/thum/out.log`, SHA-256
  `d3076dcde860628d0d7390a291d8ad3c120063f5d3e19fedbfa9f376bd75ead4`.
- External idle/steady/no-game samples: `V:/_TEMP_/nh5/final-metrics/`
  (`idle-empty.out` `da660758...`, `idle-map.out` `6579dd07...`,
  `steady.out` `0340a2e2...`, `map-nogame.out` `83efc41a...`).
- Probe logs: baseline/after idle-map `V:/_TEMP_/nh5/base-idle-map/probe.log`
  (`67bbb146...`), `after-idle-map/probe.log` (`36def5a6...`); baseline/after
  idle-empty `029d4c0c...` / `fb2ec6f0...`; scan breakdown `sc1.out`
  (`8a179921...`), fast open `fast1.out` (`55b04ffd...`), fast browser
  `fb1.out` (`796168ba...`), long use `long1.log` (`4fb6ec20...`), `long2.log`
  (`86718c87...`), `long3.log` (`433dd46a...`).

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING:** external process sampling across empty idle, map idle,
  post-thumbnail steady idle, map-without-game-dir and 20-cycle long use; all
  child/probe PIDs were ours and are stopped.
- **PROVEN BY A TEST:** the five repairs above, including the fast-path add /
  remove / bypass behavior, single-shot Steam discovery, bounded tile cache
  pixel identity, target-lock reclaim with live/foreign protection, and the
  missing-parent new-map regression.
- **NOT VERIFIED:** the ~+1 per open ObjectDB monitor count drift seen in
  10-open probes is not classified as a leak: static memory, node count (5391),
  resource count (80) and orphan count (4) stayed flat; cause remains
  unexplained (possibly harness/timer/cache objects) and does not grow memory.
  Low-FPS (`Engine.max_fps=1`) headless CPU samples were invalid due to Godot
  headless timer distortion and are not used. Real GPU/Windows rendering idle
  cost and disk/network under a windowed session were not measured because the
  operator desktop-focus request forbids launching the window now.
- **BLOCKED (operator desktop focus request):** windowed GPU + mandatory GAME
  RELEASE and Stage 1 certificate/identity reconciliation on a quiet desktop
  remain owed; no Battlezone launch was attempted this stage.
- **First thing next stage (6/10 — Locks and doors):** sweep lock/ownership
  paths defensively; when the operator signals a free desktop, run the
  canonical RELEASE and update the certificates/checkpoint.

## Night Hunt 6/10 — Locks and doors (2026-12-20)

Scope: untrusted project/map/mod data, target-lock and ownership paths,
filesystem containment, process invocation, secrets in logs, dangerous defaults
and destructive cleanup. Defensive only; all verification headless (the
operator desktop-focus request still rules out windowed GPU and Battlezone).

### What was inspected and what holds

- Every runtime process invocation is an argv array: `Find-Bzcc.ps1`,
  `Start-Playtest.ps1`, `New-FlatTerrainSnapshot.ps1`, and the mesh-preview
  adapter (`OS.execute` / `OS.create_process`). No shell-string concatenation
  was found in the editor runtime; playtest mission filenames pass a strict
  regex before reaching PowerShell. Existing `is_trusted_workshop_url` host
  parsing (both enable and shell-open sites) still passes `compatibility_truth`.
- No credentials/API keys/passwords were found in app code, docs or logs. Lock
  tokens are per-generation ownership nonces (PID + random bytes) and are never
  printed. The validator cache HMAC key is DPAPI `CurrentUser`-protected and
  stored outside the cache directory; its file read is now length-bounded.
- No network APIs (`HTTPRequest`, TCP, WebSocket, curl/Invoke-WebRequest) exist
  in the editor runtime. `OS.shell_open` is used only for the gated Steam URL
  and the autosave folder; the latter now requires an existing directory.
- Existing Stage 3–5 containment protections were re-exercised: package member
  bounds, recovery baseline/name/digest validation, JSON size bounds, stage
  owner markers and reparse-aware recursive removal.

### Defects found and repaired

1. **Foreign lock directories were recursively deleted by target saves.**
   `Snapshots._acquire_target_lock()` and the Stage 5 `sweep_abandoned_stages()`
   loop treated any `.name.bzmag.lock` directory as ours: if an `owner` file
   existed they removed it and recursively deleted the whole tree (and old
   ownerless trees were also swept), even when it contained unrelated files.
   Fixed: only an exact single-owner-file directory with a valid schema-1
   owner record (or legacy PID-only record) is ours; acquisition removes only
   the owner file and then the now-empty directory, refuses foreign trees, and
   keeps the live-handle probe; sweep never recursively removes a lock tree and
   reclaims only valid owner-only released locks. Empty ownerless stale locks
   are still reclaimed by acquisition after the grace window.
2. **Foreign `.publish-lock` trees were recursively deleted by autosave.**
   `AutoSaveStore._acquire_publish_lock()` had the same flaw. Fixed with the
   same owner-shape/owner-record validation, empty-only directory removal and
   no recursive delete of a lock path; live-owner and split-reclaim witnesses in
   `autosave_store.gd` still hold.
3. **Mask preset library lock trusted a foreign `.library.lock`.**
   `MaskPresets._break_stale_lock()` now requires a single `owner.json` file
   (no extra data), validates `purpose == "preset-library"` and `root` when
   present, and retains legacy records written without those fields.
4. **Foreign lock/cleanup path names on Windows.** `RecoveryState` reserved
   device detection only stripped the last extension (`CON.tar.bzn` passed) and
   accepted Windows-illegal characters/control bytes in member names. Fixed to
   check the first dot-separated stem plus `<>:"|?*` and control characters.
5. **Untrusted BZN mission DLL path traversal.** `package.mission_dll` came
   straight from the binary and fed `map_folder.path_join(...)`, SHA-256 hashing,
   compatibility lookup and `ExportAssets` file copying (a crafted BZN could
   reference `..\xx\evil.dll` and make export copy a local file into the
   exported package). Added one canonical `BznObjects.valid_mission_dll_name()`
   (plain leaf, normal DLL syntax, <=127 chars), enforced in `MapPackage.open`,
   `CompatibilityEngine.evaluate_bzn_path`, `Snapshots._configure_mission_bzn`,
   `BznObjects.patch_mission_dll` and `MapDocument` (delegating to it).
6. **Image decode memory/integrity bomb.** `NativeAssets.read_image()` bounded
   file bytes (128 MiB) but not header dimensions, so a tiny PNG/TGA could
   expand into gigabytes on map open/thumbnail decode; unknown extensions also
   went to Godot's generic loader. Now only `dds`/`tga`/`png` are admitted,
   PNG/TGA headers are checked against a 4096 px per-axis bound (the measured
   maximum across 1,790 installed BCC assets), and PNG decodes from the same
   bounded buffer (no second read/TOCTOU). Object Browser disk thumbnails now
   use the bounded reader and require exact 72×72 cache dimensions.
7. **Project loader bypassed tile texture filename validation.**
   `set_tile_texture_slot()` rejected quotes/newlines/path separators, but
   `MapDocument.open()` stored `tileTextureEdits` raw from JSON. Those values are
   written verbatim into quoted TRN lines on export. Added shared
   `valid_tile_texture_name()` used by both setter and loader (also rejects
   `.`/`..`, colon, control bytes and length >128).
8. **Project loader bypassed base-label validation.** `read_object_label_edits()`
   checked only character count while the live setter required printable ASCII.
   A crafted `.bzmag` could inject control/newline/non-ASCII labels into the
   native BZN rebuild. Loader now uses `valid_object_label()`.
9. **PowerShell DOCP `.pak` parser: malformed entry crash + deflate bomb.**
   `Read-DocpPakEntry()` indexed `raw[1]` before checking the compressed payload
   had six bytes (one-byte compressed entry threw `IndexOutOfRangeException`),
   and both zlib branches used unbounded `DeflateStream.CopyTo(MemoryStream)` so
   a small archive could declare 1 KiB and expand arbitrarily. Added bounded
   streaming `Read-DocpBoundedDeflate()` that stops at the declared size and a
   pre-index length check.
10. **Recovery store path traversal through tampered manifests.**
    `RecoveryStore.ps1` `Export` joined `manifest.artifactName` into the
    destination stage without validating it (could write outside the stage),
    and `Retain` used an unvalidated manifest `artifactSha` in
    `retained/<sha>` (could write outside `retained/`). Export now validates
    digest/leaf name/storage/blobDir and every sidecar digest+size before any
    path join; Retain validates the digest before creating the marker;
    `Get-ArtifactSnapshot` also validates the source leaf filename.
11. **Destructive test hooks shipped in the production build.**
    `MapPackage._maybe_test_inter_read_mutation()` appended a byte to the user's
    source map if an inherited env var named a member, and
    `Snapshots._test_barrier()` honored inherited env vars to block saves in any
    build. Both now return immediately unless `OS.has_feature("editor")`; the
    editor/test build keeps the hooks and all recovery tests still pass.
12. **`Editor.open_autosave_folder()` shell-opened arbitrary settings paths.**
    A hand-edited `settings.cfg` could point `autosave.root` at an `.exe`/URL
    and the button would hand it to `OS.shell_open`. It now requires an existing
    directory and reports a refusal otherwise. `find_steam_game()` also bounds
    its answer-file read to 4 KiB before parsing/removing it.
13. **Empty `TEMP` produced relative temp/output paths.** `Editor.playtest()`
    and `NativeAssets.bridge_output()` used `"".path_join(...)` when `TEMP` was
    empty, writing under the process cwd. They now fall back to
    `OS.get_temp_dir()` (and bridge refuses to run without one).
14. **Unbounded reads in PowerShell helper tools.** Bounded
    `New-FlatTerrainSnapshot.ps1` TRN read (1 MiB), `Playtest-Assets.ps1`
    Workshop INI (1 MiB), ODF-index cache JSON (64 MiB) and DPAPI key file
    (4 KiB), and `RecoveryStore`/`Playtest` path guards above.
15. **Malformed palette/dock JSON logged engine errors.**
    `CommandRegistry.import_json_string()` and `DockLayout.load_from_config()`
    switched from `JSON.parse_string()` to `JSON.new().parse()`, so malformed
    user JSON becomes an ordinary error/fallback instead of an engine ERROR log.
16. **`Snapshots.discard()` cleaned stages without containment helpers.**
    Replaced direct top-level unlinks with containment/reparse-aware
    `remove_tree(stage, stage)` before releasing the owner marker.

### Decisions recorded

- 4096 px per-axis image cap preserves every installed BCC texture (max
  observed 4096×4096 DDS) while closing header bombs.
- Foreign lock trees are never reclaimed; a save to a target whose lock path is
  occupied by foreign data fails closed instead of deleting it. Ownerless empty
  lock directories still expire after the existing grace window on acquisition.
- Test-only env hooks are active only in editor builds; packaged builds ignore
  inherited test environment variables.
- Legacy pid-only target lock records and purpose/root-less preset lock records
  remain reclaimable so older sessions do not strand locks.

### Evidence (headless; `FAILURES: 0` unless stated)

- New boundary test before fixes (red): `V:/_TEMP_/nh6/run1/out.log` had 7
  failures (foreign locks, publish lock, oversized PNG, tile override, label);
  after fixes `V:/_TEMP_/nh6/final-locks/out.log`, SHA-256
  `e3b33fa5899020403ab32f2ecef2f7d2408b03bdb431c947633d456828a36a33`
  (30 PASS, including malicious BZN mission DLL traversal rejected by package,
  document and compatibility).
- New PowerShell boundary test: pre-fix tools (copied from HEAD) produced 4
  failures in `V:/_TEMP_/nh6/ps-old-final.out` (SHA-256
  `0b11b780e8348e248fb266b031d0872ad901c1bc78445e6895c78d7f27605b8c`); fixed
  output `V:/_TEMP_/nh6/final-ps.out`, SHA-256
  `f09fd09ee6b930ff62888314b5231393dc68b9eda1e13d68ba79fb34f0823b3e` (5 PASS:
  one-byte DOCP, deflate bomb, Export traversal, Retain traversal, no escaped
  file).
- Final `Test-Terrain.ps1` (`V:/_TEMP_/nh6/terrain.log`, SHA-256
  `e077cb67481b4085f57881655b2603321970ca9e0dd06dfa7f58c4104b915c82`):
  all three chained stages `FAILURES: 0`:
  - terrain `V:/_TEMP_/bzmag-terrain-fbd6cb64c3e9419aa55c94e5f912cade/godot.log`
    SHA-256 `68d6225221821ebe893d26df387a2d06695fc17412d8dd2e1c4914480768a39f`
  - layout `V:/_TEMP_/bzmag-layout-dfc26bb8f59744069d59e96463cdccc2/godot.log`
    SHA-256 `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`
  - autosave `V:/_TEMP_/bzmag-autosave-6f3f3070ee254951917e6045cb46cf73/godot.log`
    SHA-256 `7669e6891c1ad0a4447399250d94b7d14d23675680a42a2797197329f2acb810`
- `autosave_store.gd` standalone with foreign `.bzmag.lock` tree assertion:
  `V:/_TEMP_/nh6/as/out.log`, SHA-256
  `c1292cbb375ebe06bc7156e6febb61bfba4ad51ae7d5c08f1a643ad24106dd14`.
- `gui_journey.gd` (sections 1–12, autosave folder refusal):
  `V:/_TEMP_/nh6/gj/out.log`, SHA-256
  `cf10f2416e71bd8267bb838f7577ad5e987a3c62b96d6988ef4938236c143670`.
- `compatibility_truth.gd` (includes Steam URL gate checks):
  `V:/_TEMP_/nh6/ct/out.log`, SHA-256
  `f8d50819015e454ec262a34b542be5cf44c2db86c38453a8e7934209a227115a`.
- `ns25_architecture.gd`: `V:/_TEMP_/nh6/arch/out.log`, SHA-256
  `3947794b45028d298f8a606ed68af63899bfec988e1df8ff2959f82c5c3e1c14`.
- `recovery_lock_race.gd` (`e7b92f7c...`), `recovery_validation.gd`
  (`fa7b3271...`), `conflict_recovery.gd` (`603cf7fa...`),
  `recovery_concurrency.gd` (`2977c6ec...`), `object_authoring.gd`
  (`8125a992...`), `draft_safety.gd` (`73ef0ec0...`),
  `palette_manager.gd` (`12cae548...`), `t82_tile_thumbnails.gd`
  (`75c4f5fd...`): all `FAILURES: 0`.
- `Test-AutosaveCadence.ps1` (`V:/_TEMP_/nh6/cadence.log`, SHA-256
  `e1b2a25a...`) and `Test-AutosaveCrossProcess.ps1`
  (`V:/_TEMP_/nh6/cross.log`, SHA-256 `7bc76916...`): `FAILURES: 0`.
- `Test-RecoveryStore.ps1` (`V:/_TEMP_/nh6/recstore.log`, SHA-256
  `be2097e7...`): 88 checks PASS after Export/Retain/Get-ArtifactSnapshot guards.
- `Test-PlaytestAssets.ps1` (`V:/_TEMP_/nh6/playtestassets.log`, SHA-256
  `5f2caeff...`): PASS after bounded DOCP/INI/cache/key reads.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING:** focused boundary tests (GDScript and PowerShell) against the
  real Brave fixture, real installed BZ2R assets, and temp stores; all test
  processes were ours and are stopped; generated `build/asset-test-*` run was
  removed with `Clean-Build.ps1 -Apply -Keep 0` (60.57 MiB freed).
- **PROVEN BY A TEST:** all 16 repairs above; each new check was red on the
  pre-fix code (7 GDScript failures in `run1/out.log`, 4 PowerShell failures in
  `ps-old-final.out`) and green after repair, followed by the canonical suites
  above.
- **NOT VERIFIED:** an OS-level attacker running as the same or another user
  with ACL tampering, Windows reparse-point races against the new lock-shape
  checks, and untrusted third-party Steam Workshop content beyond local asset
  parsing were not exercised. `BZ_MAP_MAG.cmd` argument quoting for adversarial
  map filenames containing batch metacharacters was not exercised (runtime
  `OS.execute` argv paths are covered). The editor-only gate on test hooks is
  verified by the headless editor tests; the exported release binary carrying
  the gate has not been rebuilt/launched yet because the canonical RELEASE and
  desktop launch remain deferred.
- **BLOCKED (operator desktop focus request):** windowed GPU + mandatory GAME
  RELEASE and Stage 1 certificate/identity reconciliation on a quiet desktop
  remain owed; no Battlezone launch was attempted this stage.
- **First thing next stage:** if the desktop is free, rebuild and run the
  canonical RELEASE so the test-hook gate, fixed PowerShell helpers and manifest
  are certified in the artifact; then continue the next stage prompt.

## Night Hunt 7/10 — The stranger's eyes (2026-12-20)

Operator asleep; headless checks only (no windowed GPU window, no Battlezone
launch, no desktop focus taken). The older windowed Stage 7 section above is
preserved history; this is the current night's headless product pass.

### Found and repaired

1. **Resume parse break in `palette_strip.gd`.** A previous Stage 7 edit left
   four lines over-indented in `_make_cmd_button`; the first headless run failed
   before boot (`Parse Error ... palette_strip.gd`). Indentation repaired; the
   editor boots again.
2. **No-document actions were silent or crashed.** Opening Objects > Move / Edit
   Object or Paths > Move Path Points with no map hit
   `MoveObject.set_active` with a null document (`Invalid assignment ... Nil`,
   `move_object.gd:77`); other document actions did nothing. Added
   `_require_document()` refusals with a next step (File > Open Map or New Map),
   disabled document-only menu items with tooltips, and made
   `MoveObject.set_active` null-safe. Direct actions now report the reason and
   reset toggle state instead of throwing.
3. **Stale "Open a map first" tooltips stayed after a map opened.**
   `_disabled_reason` now keeps each action's original tooltip and restores it
   when the control becomes usable (Save/Export/Playtest/Merge and shelf tools
   tested); Undo/Redo say "Nothing to undo/redo yet." and disabled tooltips are
   put on the primary toolbar, shelf and menu items.
4. **Boot status was overwritten by the saved wire-grid announcement.** The
   initial status always began "Wireframe grid density: ..." instead of Ready.
   `set_wire_grid_step` gained an `announce` flag; `_ready` restores the saved
   step silently.
5. **Empty autosave Recover button looked live and did nothing.** With zero
   recoverable slots it was enabled and called a command that only reported
   nothing. It is now disabled, labelled "No Autosaves Yet", has an explanatory
   tooltip, and the zero-slot report explains that autosave is created while
   editing. The `(N)` state stays enabled for real slots.
6. **Palette tooltip duplicated shortcuts** (`(Shift+D) (Shift+D)`). Both
   `PaletteStrip` and `PaletteManager.build_palette_strip` append a shortcut
   only when the base tooltip does not already contain it.
7. **Disabled controls with no reason.** Reasons and restored descriptions were
   added to Object Attributes (rotation/tilt, grid snap, Place to Floor, Free Y,
   logical groups, action buttons), the Tools palette (map tools, water, objects,
   read-only paths, locked state), Textures panel (slots, lanes, load/set/clear,
   browse), Object Browser (pager, placement), Environment Studio (fog/sun
   fields, Apply/Reset/Swap/preview, read-only/writable gate), Mission Studio
   (path resize buttons and snap), New Map wizard (blocked Create), and Layers
   panel (all stack/sculpt/color/shader controls, including a boot
   `refresh()` so the empty Layers tab starts disabled with reasons). A visible
   disabled-control scan now reports `missing=0` on all 11 checked surfaces
   (pre-fix `disabled_scan.log` had 14 missing in Layers).
8. **Font 24 at 1120x690 expanded the editor past the window.** Opening
   Textures, Object Browser or Settings at accessibility font size pushed the
   root margin to 1169x940 / 1353x1049 / 1286x1049 because top/tool strips were
   plain HBox rows, left tab pages propagated huge minimums, and several rows
   could not wrap. Top and tool strips and palette rows are HFlow; Object
   Browser and Textures panels scroll inside their dock; rows in Layers and
   Texture lanes wrap; long labels/buttons were shortened or made ellipsis;
   scroll containers use horizontal AUTO. At font 24, 1120x690 the default view,
   Textures, Object Browser, Mission Studio, Environment Studio, Settings and
   New Map all keep top-level controls inside the window.
9. **Layers panel was 346 px wide inside a 160 px dock.** In the NODES preset
   the scrolled child extended over the 3D viewport rect and `interaction_audit`
   failed "layers panel must not overlap the 3D viewport". Long checkbox text
   was shortened, mask/opacity/shader rows became HFlow, `CollapsibleSection`
   headers clip with ellipsis, and the panel now measures 148 px <= 160 px; the
   audit passes again.
10. **Collapsible section headers were not keyboard reachable.** Header buttons
    now use `FOCUS_ALL` (they were `FOCUS_NONE`).
11. **History classifier labelled height transactions as material changes.**
    `MapDocument` puts an empty `"materials": {}` on normal height edits;
    `HistoryClassifier.domain` returned `terrain_material` before reaching the
    height branch, so `history_for_layer(0, "terrain_height")` was empty.
    Empty materials now fall through to `terrain_height`; populated materials
    still classify as `terrain_material`. `layer_history` went red -> green.
12. **Stage 7 became a canonical headless GUI stage.** New
    `app/tests/stranger_eyes.gd` (50 PASS checks) covers first-run clarity,
    menu truth, stale tooltip recovery, disabled reasons across studios and
    Layers, keyboard focus, palette tooltip dedup, and the 1120x690 font-24
    layout matrix including Node Graph. Registered as GUI stage `stranger-eyes`
    (headless by design, so GPU runs do not steal focus) in
    `Test-Acceptance.ps1`, `Acceptance-Verdict.ps1` and
    `Test-AcceptanceVerdict.ps1`: GUI 7 -> 8, RELEASE synthetic required
    48 -> 49, known identities 51 -> 52; verdict self-test remains 157
    assertions.
13. **Node Graph workspace still expanded root at font 24 under NODES.** The
    first narrow reproduction on the fixed tree failed with margin 1307x874:
    `v2_hint`/`v2_type_select` and vertically wrapped HFlow toolbars gave
    NodeStudio min height 558. Action/v2 bars now use one-row horizontal
    scroll wrappers, the selector is clipped, the channel row flows, and the
    output hint is single-line with the full text in its tooltip (commit
    `eb14f45`). Studio min height 558 -> 220; root inner min 624 <= 682; NODES
    + Textures stays in 1120x690. Narrow repro and quality evidence are
    recorded under `docs/acceptance-evidence/nh7-quality/`,
    `docs/nh7_quality_evidence.json` and `docs/NH7_QUALITY_EVIDENCE.md`.

### Evidence (headless; `FAILURES: 0` unless stated)

Final evidence logs are committed under `docs/acceptance-evidence/nh7-quality/`
and indexed by SHA-256 in `docs/nh7_quality_evidence.json`; the quality
obligations record is `docs/NH7_QUALITY_EVIDENCE.md`.

- Narrow repro `nh7_narrow_repro.gd` (base `18feead` vs fixed `eb14f45`):
  base exit 1, 6 failures (`docs/acceptance-evidence/nh7-quality/narrow-prefix.log`
  SHA-256 `a1b04d35762ecd09a50abae27cd248913a8085ea3b12fd74a4272883e1ad5841`);
  fixed exit 0, 0 failures (`narrow-fixed.log` SHA-256
  `4979f648c8848bef5b6bb39fdabf40018f47de878c6221f28686f1c44d9c51b2`).
  Single-defect escalation `narrow_single.gd` (no editor boot, only
  `HistoryClassifier.domain`): base `18feead` prints
  `DOMAIN=terrain_material`, exit 1 (`narrow-single-prefix.log` SHA-256
  `e65b49ca58510567356792c234641f9c720b985aaac48f317f538f2079b16b0e`);
  fixed `eb14f45` prints `DOMAIN=terrain_height`, exit 0
  (`narrow-single-fixed.log` SHA-256
  `270af745bc73ee416375fb1c338c1f02d42ce5218bf9d470403f2c84f93a52b2`).
- Final `stranger_eyes.gd` (Brave + installed BZ2R): 50 PASS,
  `docs/acceptance-evidence/nh7-quality/stranger-eyes.log` SHA-256
  `2b263ebca14ab4db2bf6bffb867ff15eab9c4e0455114889bc7764a826c6d125`.
- Final `interaction_audit.gd` (headless state checks, 19 scenarios):
  `docs/acceptance-evidence/nh7-quality/interaction-audit.log` SHA-256
  `4ccac31d974d094dca10cbc5f00a784f5dbde2944d291633c947255177de7b40`;
  pre-fix overlap failure `V:/_TEMP_/nh7/run/interaction_audit.out` SHA-256
  `5ded56673d98efa924d34e22ad786b0ab55032bcfd13710906befb4e1c030a8a`.
- Final `layer_history.gd`: `docs/acceptance-evidence/nh7-quality/layer-history.log`
  SHA-256 `2531e1ec5a2c68cfba2ddcc48f8727db124d34b79a8feca88577359fcddee681`;
  pre-fix failure `V:/_TEMP_/nh7/run/layer_history.out` SHA-256
  `9c2c4158a2d9e3ef37e7f95786771372c0292406697a5a411929bd50debea356`.
- Disabled-control scan: pre-fix `disabled-controls-prefix.log` (Layers
  missing=14) SHA-256
  `a2ed2542e05d3cdf27cef88737958e45d695e3a096767a5723dba61376e47339`;
  final `disabled-controls-final.log` (missing=0 on boot, after-open, mission,
  environment, slope, textures, browser, layers, tools-tab, settings, wizard)
  SHA-256 `f4feb1a4a34b471d8e347ac00247045b738e3d4babb1071c2d86e2b53a81f86c`.
- Layers geometry: before `layers-width-prefix.log` (panel 346 px vs dock
  160 px) SHA-256
  `9c20011232c117220d0c140c9e9cd03d64d032bc3d362d2a4104b03d61107160`;
  after `layers-width-final.log` (panel 148 px) SHA-256
  `cbb4a53a7f66f6e8f9a744acf0cece189654f134ffeac8a20b26497df94e5781`.
- Canonical `tools/Test-Terrain.ps1` final (exit 0, three chained FAILURES: 0):
  `docs/acceptance-evidence/nh7-quality/terrain.log` SHA-256
  `02937e8a8c50cea8734ef2728ff05130a3876996ce304db66f3834135d5cc9d3`;
  stage logs: terrain `51b3f79456e7f98de44c78bdb3e1a1c340ee52e265614066f88c0d07fbe35d22`,
  layout `a6ee4fdfe9f42d6af90f8f2da3bcf9d9006aba02abb26fc0dee2984ec960e19b`,
  autosave `2394f0f080be29bc1305bcdbc5f9156ceb2e0d7ddbd76c44042dc6e189dc7593`.
- Final `workspace_dock.gd` `workspace-dock.log` SHA-256
  `650e576cd2772d7d25994b714add035138996bd1a160b39f0c9ae7bd0ecbfb33`;
  `ns24-node-graph-v2.log` `b1f25544dd1ec661ee7c2c6a011ddb1aabe12b964843fa6676b7e26c0e689dbe`;
  `node-studio-ux.log` `7e873fde22fa88df162631b620eed830dfdd3c149e38e82595713768aaa71bae`;
  `node-onboarding.log` `b846e12650d5e2045637166247282c66e75c6682e288191d478634a4f05f0462`;
  `Test-AcceptanceVerdict.ps1` PASS (`verdict.log`
  `687ac88f9c4f9f5f2f0af2489fa0569d9408a0755c9af71d7ebf2fc0301abef2`);
  `Test-AcceptanceGraphics.ps1` PASS (`graphics.log`
  `23c05bb68fd03f59bd56214732fd3c3d45262b4e5499d989b237010fb8b84221`);
  `Test-ReleaseIdentity-Fixtures.ps1` PASS (`release-identity-fixtures.log`
  `c99e94bf4e9140e0a8f00ef597ae5d0e71bbb9539effa5c6e1f75eeea448b9ab`).
- Additional focused headless suites green on the tree (logs in
  `V:/_TEMP_/nh7/run/` and `final2/`): `palette_manager`, `object_groups`,
  `t80_dock_persistence`, `gui_journey`, `ns25_desktop_ux`, `t80_ui_and_ux`,
  `t82_dock_matrix`, `object_authoring`, `env_and_mission`,
  `t80_wire_static_geometry`, `t81_wire_progressive`, `layer_reversal`,
  `shape_layers`, `unified_layers`, `mask_continuity`, `shape_solo_groups`,
  `shape_blend`, `ns24_shader_draft_safety`, `ns25_architecture`,
  `ns24_node_graph_v2`, `node_studio_ux`, `node_onboarding`.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING (headless product):** editor boots to a disabled welcome panel
  with Recover Autosave explained, real map open via the production editor,
  and the 11-surface disabled-control and 1120x690 layout probes. No windowed
  screenshot was taken this pass.
- **PROVEN BY A TEST:** all 13 repairs above; red evidence exists for Layers
  overlap (`interaction_audit.out`), width (`layers-width-prefix.log`), missing
  disabled reasons (`disabled-controls-prefix.log`), height history
  (`layer_history.out`) and the narrow base run (`narrow-prefix.log` 6
  failures vs fixed 0), and each is green in final logs under
  `docs/acceptance-evidence/nh7-quality/` and `docs/nh7_quality_evidence.json`.
  All test processes were ours and stopped.
- **NOT VERIFIED:** real windowed visual re-check at 1120x690 and physical
  DPI/multi-monitor scaling (operator desktop focus request; old windowed shots
  are from an earlier tree). The repository has no localization catalog and
  UI strings are English-only, so missing-translation keys were not exercised;
  no localized resource was invented. No Battlezone launch was attempted.
- **BLOCKED (operator desktop focus request):** windowed GPU + mandatory GAME
  RELEASE and release-artifact certification remain deferred; this stage's
  verification is headless only.
- **First thing next stage:** when the desktop is free, rebuild clean and run
  canonical RELEASE with `-WithGpu -IncludeGame -RequireGame` so the new
  `stranger-eyes` stage and existing gates are certified in the artifact; then
  continue with the next stage prompt.

## Night Hunt 8/10 — Dead of night: the prosecution (2026-12-20)

Method: worked only in scratch copies under `V:/_TEMP_/nh8/` (built with
`git archive HEAD app` plus working-tree copies for the new checks); original
tree files were never broken. Fifteen deliberate mutants were run against
their owning tests, plus broader scans for the same defect classes across UI
surfaces; everything that survived or escaped was repaired and re-tested.

### Mutation wave (15 mutants; all killed after repairs)

| Mutant | File / change in scratch copy | Owning test | Result on mutant |
|---|---|---|---|
| m1 `require_document` | `editor.gd`: `_require_document` returns true without doc | `stranger_eyes.gd` | KILLED, 4 failures |
| m2 `tooltip_restore` | `editor.gd`: `_disabled_reason` no longer restores base tooltip | `stranger_eyes.gd` | KILLED, 4 failures |
| m3 `layers_boot_refresh` | `ui/layers_panel.gd`: remove boot `refresh()` | `stranger_eyes.gd` | KILLED, 1 failure |
| m4 `browser_scroll` | `tools/object_browser.gd`: panel scroll modes disabled | `stranger_eyes.gd` | KILLED, 7 failures (font 24 margins) |
| m5 `history_classifier` | `core/history_classifier.gd`: stop skipping empty materials | `layer_history.gd` | KILLED, 1 failure |
| m6 `node_studio_scroll` | `nodes/node_studio.gd`: v2 bar horizontal scroll disabled | `stranger_eyes.gd` | KILLED, 1 failure |
| m7 `palette_dedup` | `ui/palette_strip.gd`: always append shortcut suffix | `stranger_eyes.gd` | KILLED, 1 failure |
| m8 `collapsible_focus` | `ui/collapsible_section.gd`: `FOCUS_NONE` restored | `stranger_eyes.gd` | KILLED, 1 failure |
| m9 `move_object_null` | `tools/move_object.gd`: remove null document/top/scene guard | `stranger_eyes.gd` | **SURVIVED initially (0 failures)**; new direct `object_tool.set_active(true)` check added; m9b KILLED with 1 failure + script error |
| m10 `lockshape` | `bridge/snapshots.gd`: `_owned_target_lock_shape` returns true | `locks_and_doors.gd` | KILLED, 2 failures (foreign lock files deleted) |
| m11 `idle` | `editor.gd`: `_has_live_frame_work` returns true always | `runtime_responsiveness.gd` | KILLED, 4 failures (idle policy) |
| m12 `sound_editor` | revert `tools/sound_editor.gd` to HEAD | `stranger_eyes.gd` | KILLED, 1 failure (sound disabled reason) |
| m13 `merge_dialog` | revert `ui/merge_dialog.gd` to HEAD | `stranger_eyes.gd` | KILLED, 2 failures (merge disabled reasons) |
| m14 `collapsible_tooltip` | revert `ui/collapsible_section.gd` to HEAD | `stranger_eyes.gd` | KILLED, 1 failure (clipped header tooltip) |
| m15 `target_profile` | revert `tools/target_profile_dialog.gd` to HEAD | `stranger_eyes.gd` | KILLED, 2 failures (Target Profile/Mods reasons) |

### Found and repaired

1. **Surviving mutant exposed a test gap in MoveObject null-safety.**
   Stage 7's `stranger_eyes.gd` only called `_toggle_move_objects(true)`, which
   now returns at `_require_document()` before reaching
   `MoveObject.set_active()`. Reverting the null guard therefore produced 0
   failures (m9). Added a direct `editor.object_tool.set_active(true)` check
   (must stay inactive without a document); m9b now fails with the old
   `Invalid assignment ... move_objects ... Nil` error and FAILURES: 1.
2. **Clipped collapsible headers had no full-title tooltip.** Stage 7 clipped
   `CollapsibleSection` headers with ellipsis to fit narrow docks, but left the
   full title unreadable for long names. Added
   `header_button.tooltip_text = caption` and a 60-check assertion that every
   collapsible header keeps its full caption in a tooltip.
3. **Sound Editor disabled actions had no reason.** `Apply Sound Point` and
   `Duplicate` disabled without a valid sound point had empty tooltips (scan
   `SCAN sound missing=2`). Added base descriptions and
   `_set_tip_state` reason `Select a valid vrv_sndpoint sound point first.`;
   scan sound missing=0.
4. **Merge dialog disabled controls had no reason.** `Previous/Next Conflict`,
   `Keep Local Here` and `Take External Here` were disabled with empty
   tooltips (`SCAN merge missing=4`). Added base descriptions and reasons
   (`Only one conflict...`/`No conflicts...`/`Select a conflict...`/`No
   conflict selected...`); scan merge missing=0.
5. **Target Profile / Mods Manager disabled controls had no reason.**
   Boot scan found `Analyze Conversion` and `Convert Objects` empty
   (`target-profile-boot missing=2`), `Toggle On/Off` empty for Stock
   (`mods-manager-boot missing=1`); `Switch Environment` also lacked a
   no-document reason. Added base tooltips/reasons for Switch/Analyze/Convert/
   Toggle/Workshop; boot scans missing=0.
6. **Node Studio disabled controls had no reason.** Scan found `Bake to
   Terrain`, `Discard Draft`, `Undo V2`, `Redo V2` empty (`node-studio
   missing=4`). Added base descriptions and `_set_tip_state` across draft,
   preview/evaluation, invalidate, bake and V2 undo/redo transitions; scan
   missing=0.
7. **Shader Studio disabled Delete Node had no reason.** Scan found
   `Delete Node` empty when nothing selected (`shader-studio missing=1`).
   Added base description, `_set_tip_state` and restore; scan missing=0.
8. **Shader Graph workspace expanded past 1120x690 at font 24.** New layout
   witness in `stranger_eyes.gd` failed with
   `MarginContainer ... S: (1120.0, 792.0)` because the Shader toolbar
   `HFlowContainer` wrapped to 237 px at 24 px. Wrapped the toolbar in a
   one-row horizontal ScrollContainer + HBox (same containment pattern as
   Node Studio); witness now passes inside 1120x690. Red log:
   `V:/_TEMP_/nh8/logs/current_stranger4.out`; fixed log:
   `V:/_TEMP_/nh8/final2/stranger_eyes.log`.

### Build containment / artifact truth

`Test-SourceDigest.ps1` on the final tree fails one assertion:
pointer `sourceDigest 8ff4c872...` (manifest buildRevision
`d5d59e1-8ff4c872d436-clean-200a8fbce820`) vs live `v1=40954ae3...` /
`v2=79d214c3...` (`V:/_TEMP_/nh8/logs/source_digest.log`). The packaged
`BZ_MAP_MAG.exe/.pck` therefore does **not** contain the Stage 7/8 source
changes; all Stage 8 execution above ran the source `app/` through headless
Godot. Clean rebuild + RELEASE was not attempted (deferred operator desktop
focus; log must stay uncommitted), so the tested build-containment claim is
NOT VERIFIED for the artifact.

### Evidence (headless; `FAILURES: 0` unless stated)

- Final `stranger_eyes.gd` 60 PASS:
  `V:/_TEMP_/nh8/final2/stranger_eyes.log` SHA-256
  `6107f3ea1a28ef8a12bfd60c54cf2eeafc853b3c7611914f11a33fe595c5e762`;
  pre-fix Shader Graph layout failure `V:/_TEMP_/nh8/logs/current_stranger4.out`
  SHA-256 `157cb2a6bbcaeb37ae52db0346c527e1bfd33157d6295eb4dc2a665e3d1b15bd`.
- Final `Test-Terrain.ps1` exit 0, three chained `FAILURES: 0`:
  `V:/_TEMP_/nh8/final2/terrain.log` SHA-256
  `538873f752bef5d652e39540eb72d5b35fd87951a33cc74dfe4bc3338eed0b3b`.
- `merge_ui.gd` `V:/_TEMP_/nh8/final/merge_ui.log` SHA-256
  `06dc27d26c5fea6ddf4ec03cde1175f5900fa4b9cb7811545b770002390e995b`;
  `workspace_dock.gd` `650e576c...bcbfb33`;
  `locks_and_doors.gd` `868b9ca983d6ec982b5fec32facf20ec9d1e1688581b38cc50c3f4a4e25a945a`;
  `runtime_responsiveness.gd` `18f5b7e10b3250f4de3bf5e7fe9bae59bb7cfe90f01cd6b8206a076885d1db25`.
- Node/Shader focused suites PASS: `ns24_node_graph_v2.log`
  `d891a5aabce287200314c03c8f14287476dd315b48ed21b023605719c77bd4c5`;
  `node_studio_ux.log` `7e873fde...`; `node_onboarding.log` `b846e126...`;
  `ns24_shader_draft_safety.log`
  `8343ac6412878e86302dfad742aa57e005e46b5b49771c920e1730273d7297e9`;
  `shader_composition_audit.log`
  `487833050e494572d985a7fe778e76acd11b22f88448bbdc5cf888c20867d8fa`.
- Disabled-control scans: prefix `disabled_extra_brave.log` (sound=2, merge=4),
  `disabled_boot_extra.log` (target profile=2, mods=1),
  `disabled_centers.log` (node-studio=4, shader-studio=1); final
  `disabled_extra_brave2.log`, `disabled_boot_extra2.log`,
  `disabled_centers3.log` all `missing=0`.
- Mutation logs: `V:/_TEMP_/nh8/logs/m*.out` and
  `V:/_TEMP_/nh8/logs/m9b.out`; `m9_move_object_null` initially
  `FAILURES: 0`, m9b after direct check `FAILURES: 1` with old Nil script error.
- Commit: `a8a759d fix(nh8): close disabled-action gaps and contain Shader
  Studio at large fonts` (7 files, 146 insertions / 32 deletions).
- Standalone `shader_graph.gd` printed `FAILURES: 0` but its Godot process did
  not exit within the 300 s timeout and was stopped; not counted as green.
  `ns24_shader_draft_safety` and `shader_composition_audit` exited 0.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING (headless source app):** 15 mutation runs in scratch copies,
  3 broader disabled-control scans, 60-check `stranger_eyes`, merge/workspace/
  locks/idle/node/shader/terrain suites. Shot processes 792 and 18948 were our
  own stuck test runs stopped by PID; no Godot processes remain.
- **PROVEN BY A TEST:** m1–m15 killed after the new checks (m9 initially
  survived, then killed by direct `MoveObject.set_active` test); disabled
  reasons no longer missing on boot, 11 primary surfaces, Sound, Merge,
  Target Profile/Mods, Node Studio, Shader Studio; clipped headers have full
  tooltips; Shader Graph font-24 layout fits 1120x690; Stage 6 lock shape and
  Stage 5 idle claim mutants fail their oracles. Final `stranger_eyes` 60 PASS
  and `Test-Terrain` exit 0 with three `FAILURES: 0`.
- **NOT VERIFIED:** packaged `BZ_MAP_MAG.exe/.pck` is stale vs live tree
  (`Test-SourceDigest.ps1` 1 failure; pointer 8ff4c872... vs live v1/v2), so
  no artifact-containment claim; windowed GPU visual re-check and physical
  DPI/multimonitor remain deferred; no Battlezone launch; no localization
  catalog exists (UI English-only); standalone `shader_graph.gd` did not exit
  cleanly within timeout though assertions printed 0 failures.
- **BLOCKED (operator desktop-focus request):** clean rebuild + canonical
  RELEASE `-WithGpu -IncludeGame -RequireGame` and packaged-artifact
  certification remain deferred.
- **First thing next stage:** when the desktop is free, rebuild clean from the
  committed Stage 8 tree and run canonical RELEASE so `Test-SourceDigest`
  passes and Stage 7/8 fixes are in the packaged artifact; also re-check the
  standalone `shader_graph.gd` shutdown under a normal budget; then continue
  the next stage prompt.

## Night Hunt 9/10 — Before dawn: ready to ship (2026-12-20/21)

Method: followed the road from a clean detached worktree at HEAD to the built
portable artifact, then installed/upgraded/started/validated/uninstalled the
artifact itself in an isolated `APPDATA`. Work was headless only; no windowed
GPU or Battlezone launch was attempted under the operator desktop-focus
request. Every headless smoke/lifecycle start used a private profile so the
operator's live settings were never touched.

### Found and repaired

1. **Clean checkout could not build with `-RequireClean`.** HEAD `59c177c`
   lacked tracked Godot UID sidecars for `app/tests/locks_and_doors.gd` and
   `app/tests/stranger_eyes.gd`; `Godot --import` generated them, then
   `Build-Desktop.ps1` refused the tree as dirty. Tracked the two generated
   sidecars at `984bce6`; clean build then proceeded.
2. **Startup rewrote real user settings and build/test smoke touched the live
   profile.** `apply_camera_profile(camera_profile, false)` called
   `save_camera_settings()` unconditionally, so every start replaced
   `editor.cfg` (same bytes, new mtime); `Build-Desktop.ps1` and
   `Test-Acceptance.ps1` also launched the packaged artifact without a private
   `APPDATA`. Added a `persist` parameter (startup loads read-only; explicit
   camera changes still save) and `camera_views.gd` regressions for missing
   settings not created and seeded settings values/unknown section bytes kept.
   RED on pre-fix code: `FAILURES: 1` (`camera-views-red.out`); GREEN after:
   `FAILURES: 0` (`camera-views-green.out`). Both smoke launchers now use a
   private `APPDATA` and a bounded 30 s wait that stops only their own PID on
   timeout. Commits `90076fc`, `7f2cbfb`.
3. **Build failed under Windows PowerShell 5.1 because of a broken `py`
   launcher.** `Get-BzmagWorkingPython` invoked `py -3.11 --version`; the dead
   launcher wrote to stderr and PS 5.1 raised a terminating NativeCommandError
   under `ErrorActionPreference=Stop`, aborting the icon step before the next
   Python candidate. Added a safe probe (`Continue`, capture `2>&1`) for every
   candidate. `Test-BuildProvenance.ps1` failed P3 before, passed 10 assertions
   after; clean build passed under both PowerShell 5.1 and 7.7.1.
4. **Release-store oracle failed under pwsh 7 below the transaction barrier.**
   `Test-ReleaseStore.ps1` spawned `powershell.exe` (5.1) from pwsh 7; the
   child inherited PS7's `PSModulePath`, failed loading
   `Microsoft.PowerShell.Security` (`Get-Acl`) and exited with
   `SHARED_LOCK_UNAVAILABLE` before writing its barrier file. The oracle now
   launches the same PowerShell host that runs it; `FAILURES: 0` under both
   pwsh 7 and Windows PowerShell 5.1 (`ec6168a`).
5. **Documents did not describe shipping/install behavior.** README gained
   runtime/build dependencies, portable install/upgrade/uninstall steps,
   `%APPDATA%\Godot\app_userdata\BZ_MAP_MAG\` user-data location and the
   lifecycle oracle; CHANGELOG gained Night Hunt 7–9; ARCHITECTURE states the
   portable layout and startup-settings rule; ENGINE_LIMITATIONS documents
   headless `--quit` teardown diagnostics; ORACLE_REGISTRY now counts 34
   PowerShell runners and lists Stage 8–9 additions (`1a4006b`).

### Clean build and artifact road (tested artifact, not source)

- Clean detached worktree of `1a4006b` (`RequireClean`), Godot 4.7.2
  `--headless --import` + export, Python/Pillow icon patch/verify; live
  `editor.cfg` hash and mtime unchanged across the build smoke run.
- Artifact `1a4006b-660e36bfef40-clean-aae71e60ee55`: sourceDigest
  `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`,
  pck `a9a32128a4d3b0b45e95b37c75b0d1c4f4cea758f078577696ad1c2eac6ae682`,
  exe `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `87c200b78afe211a3caa84dc95dea705f44b793e97882f2b24faee82c0ad371e`,
  artifactDigest `aae71e60ee55c64f9d8c9301cc760a07541b8bfc30ad2077f5e5dc8eb15de222`.
  Root `BZ_MAP_MAG.exe/.pck/.manifest.json/.release.json` and immutable
  `build/releases/1a4006b-...` replaced the stale `d5d59e1` candidate.
- New `tools/Test-ArtifactLifecycle.ps1` (29 assertions, `FAILURES: 0`):
  installed older certified `9bf6794` bundle with seeded real `editor.cfg`
  (camera/playtest/autosave/ui plus unknown `[upgrade_probe]`) and an autosave
  sentinel in private `APPDATA`; old artifact start exit 0, values preserved;
  upgraded over it with current clean bundle; installed EXE/PCK/helper hashes
  matched current manifest; upgraded start exit 0 leaving settings bytes AND
  mtime unchanged; packaged validator admitted Stock 1192 PLGR with
  `playtestStatus=READY`; uninstall removed app folder and left settings +
  autosave sentinel; operator live `editor.cfg` hash/mtime untouched.
- `Test-SourceDigest.ps1` PASS (15 assertions); `Test-BuildPublication.ps1`
  PASS; `Test-BuildProvenance.ps1` PASS; `Test-ReleaseStore.ps1` PASS (both
  hosts); `Test-LaunchRoute.ps1` 58 assertions PASS; `Test-AcceptanceVerdict`
  157 assertions PASS; `Test-ReleaseIdentity-Fixtures` 54 assertions PASS;
  `BZ_MAP_MAG.cmd --dry-run` reports `UNCERTIFIED candidate 1a4006b-...` with
  root exe and `--certified` resolves `9bf6794` release-store exe.

### Leftovers removed (generated output only)

- `Clean-Build.ps1 -Apply`: removed six `desktop-*` staging dirs (from
  failed/provenance builds) and one `test-*` run, 312.52 MiB.
- Removed legacy generated scratch `build/ns17-ct` and `build/ns17-wm`
  (321 MiB, no references in docs/repo); `build/` now holds only
  `object-preview/`, `releases/`, `terrain_oracle.exe`.
- `Optimize-ReleaseStore.ps1 -Apply`: reclaimed 534.41 MiB logical across 42
  hardlink replacements; store is 443 MiB on disk with 118 releases retained
  (all cited in EVIDENCE are protected by `Clean-Releases.ps1 -Keep 3`, which
  planned 0 deletions). Inventory: 118 releases, 1225 files, 441.07 MiB unique
  blob / 12439.54 MiB duplicate logical.
- This turn's temp trees (`V:/_TEMP_/nh9`, our Test-Terrain run dirs, our failed
  store-test fixtures) removed; detached worktree removed; no Godot processes
  remain. An external `battlezone2.exe` not started by this session was left
  untouched.

### Evidence logs committed under `docs/acceptance-evidence/nh9/`

`artifact-lifecycle.log` SHA-256
`5b6d74ceaabe81ecb22748776551d151c11d36b0fe860d0a385b0359ccb0a6ae`;
`build-clean.log` `aa4422cf8010e24a64084f5902a085e3dedabf1f4039adb2d75c52fc1754b300`;
`build-clean-ps51.log` `0109955b540812f839a550cce8fa4a4a7764d7fc0b2ca4dc86221324b45648d0`;
`source-digest.log` `d6b8a91573f4a06c1a93b74d773851c5efe483be7817707b3b359958894624ce`;
`build-publication.log` `7b1144a61b7f31e6a0449d8bfde85ead09f6683ec3adedc82addc4b7de971e58`;
`build-provenance.log` `f78dfaf9bb49fd2645a5d6d30b1c8d90117cce77c8b62d5b0dcdf3cbb90a9adf`;
`release-store.log` `a6f89ada4bb976f2570e53de8ce471fa467ad210c44edbfd1facb8d3e085fae9`;
`launch-route.log` `8c457e253ff4625541bec4418f30efbfc8e7572008f2fd81f7f40f1e3c9b12f9`;
`acceptance-verdict.log` `687ac88f9c4f9f5f2f0af2489fa0569d9408a0755c9af71d7ebf2fc0301abef2`;
`release-identity-fixtures.log` `c99e94bf4e9140e0a8f00ef597ae5d0e71bbb9539effa5c6e1f75eeea448b9ab`;
`test-terrain.log` `9f8775a814e8ecc7d2d212d81080bdf974907ac21dfe61a084671ec392966b4c`;
`stranger-eyes.out` `24389fd379e197cc4a05a24b795e20af1006ab8aea6741ea8a133d96b9b75c9e`;
`camera-views-red.out` `0a21e51615c01c0da281170d7356942a19196fdf00a32e148a448a1b9f94a624`;
`camera-views-green.out` `952a202928905e61c92913326876c9efe5c02f03fce78f74da3740c6338199a7`;
`clean-build-apply.log` `df2511ae695627e65bed0837abfcfdcb7a4497022d57da9055576f0c738bfb4d`;
`optimize-release-store.log` `edac28b29c9d48cfe5d9a3e4c1abae851d3d716533853624b3502fa73e8ff331`;
`clean-releases-dry.log` `11727e3cf6e1638f000598f0096d6a84b6bd0b24db7dc369706b65834363514c`.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING:** older installed artifact and upgraded artifact both
  started headless with exit 0 in private `APPDATA`; packaged validator ran
  from the upgraded artifact and returned Stock 1192 PLGR `READY`; source
  `Test-Terrain` ran all three headless stages; `stranger_eyes` ran 60 checks;
  headless smoke during clean build ran with live profile untouched.
- **PROVEN BY A TEST:** clean checkout build (`984bce6`, `90076fc`); startup
  settings read-only behavior (red `FAILURES: 1` -> green `FAILURES: 0`);
  artifact lifecycle 29 assertions; publication graph and source digest;
  release-store oracle on both PowerShell hosts; launch policy; cleanup and
  dedupe; `Test-Terrain` exit 0 with three `FAILURES: 0`; `stranger_eyes`
  60 PASS; `Test-LaunchRoute` 58; verdict 157; identity fixtures 54.
- **NOT VERIFIED:** canonical RELEASE recertification with GPU/native stages
  (operator desktop-focus request); `Test-ReleaseIdentity.ps1` therefore still
  reports `CURRENT_IMPLEMENTATION_UNCERTIFIED` because the acceptance summary,
  checkpoint certificate and certified `9bf6794` artifact have not been
  regenerated for the new candidate `1a4006b`; windowed visual 1120x690/DPI/
  multi-monitor re-check and Battlezone launch were not run; no localization
  catalog exists; headless `--quit` prints Godot exit RID/ObjectDB teardown
  diagnostics identical to source Godot (exit 0; logs contain no SCRIPT
  ERROR/Parse Error); remote publication remains pending.
- **BLOCKED:** only the desktop-dependent windowed GPU/native RELEASE
  recertification is blocked by the operator desktop-focus request; the
  headless artifact road and release preparation completed.
- **First thing next stage:** on a free desktop, run the canonical RELEASE
  (with GPU/native gates when authorized) against the clean tree to recertify
  the new artifact, regenerate `docs/acceptance-summary.json` +
  `docs/ROADMAP_BZMAG_CHECKPOINT.md`, and confirm `Test-ReleaseIdentity.ps1`
  becomes valid; then hostile-review every Stage 9 change and the final
  artifact once. Root candidate `1a4006b-660e36bfef40-clean-aae71e60ee55` is
  built, identity-checked and ready, but holds no certificate of its own yet.

## Night Hunt 10/10 — Dawn: the hostile release review (2026-12-21)

Method: reviewed the full Night Hunt diff (`53c0d49..93ce565`) as the strictest
reviewer (contradictory repairs, workarounds, half-finished edges, slower
paths, forgotten processes), then ran the complete headless acceptance suite
once on the final state and re-walked the artifact road in the real product.
No product `app/` code changed in Stage 10; corrections are documentation,
evidence and the artifact lifecycle test contract. Work stayed headless under
the operator desktop-focus request (no windowed GPU, PERFORMANCE/RELEASE or
Battlezone launch).

### Review findings and repairs

1. **Stage 9 build claim overreached.** Docs said final artifact `1a4006b` was
   built under both PowerShell 5.1 and 7.7.1; the PS 5.1 clean build was at
   `e1d3beb` (same app sourceDigest `660e36bf...`) and final `1a4006b` was
   built under PS 7.7.1. Corrected `docs/EVIDENCE.md` and
   `quality_evidence/behavioral_verification.md` rather than churning the
   artifact; `Test-BuildProvenance.ps1` still proves PS 5.1 build tooling.
2. **README dependency claim was incomplete.** "No Python required" was true
   for launching/Stock 1192 validation, but optional 1196 conversion via
   `tools/bzn_compat.py` requires Python 3 (`BZMAG_PYTHON` or `python` on
   PATH). README now says exactly that; settings wording now says explicit
   settings/camera actions persist them (Back/Top/Insert also save camera
   profile).
3. **README/ARCHITECTURE tool count was wrong.** They said "11 editing tools"
   while listing 13; corrected to 13.
4. **ORACLE_REGISTRY counts were stale.** Corrected from 91 app tests / 34
   PowerShell runners to 100 / 37 (night start 97 / 35), added the missing
   `locks_and_doors.gd`, `Test-LocksAndDoors.ps1`, `stage_hold_child.gd`,
   `stranger_eyes.gd`, `Test-ArtifactLifecycle.ps1` and `Test-ReleaseStore`
   host entries.
5. **Artifact lifecycle log check was too loose.** `Get-LogProblems()` only
   rejected `SCRIPT ERROR`/`Parse Error`; it now whitelists only the Godot
   header and known `--quit` teardown lines and fails any unexpected
   `ERROR:`/`WARNING:`/other line; final rerun 29/29 PASS.
6. **SliderField Copy/Paste workaround was undocumented.** Since Stage 1 the
   value-ladder context Copy/Paste uses an in-editor buffer instead of the OS
   clipboard (restoring `DisplayServer.clipboard_get/set` produced Windows
   `OpenClipboard` engine errors under focus races and failed `terrain-workflow`).
   Documented this trade-off in `docs/ENGINE_LIMITATIONS.md`; direct numeric
   entry and in-editor round-trip work, OS clipboard integration remains open
   for the operator to request.
7. **Generated leftovers removed.** Full suite left
   `build/asset-test-073cd6ea...` and `build/test-93318c81...`; `Clean-Build
   -Apply` removed 60.68 MiB; own acceptance run dir and `V:/_TEMP_/nh10`
   removed; `build/` again contains only `object-preview/`, `releases/`,
   `terrain_oracle.exe`.

### Final full headless suite (one run)

`tools/Test-Acceptance.ps1 -Level INTEGRATION -Godot ... -Game ... -VrvSource ...
-StageTimeoutMs 480000` with private `APPDATA`, run
`bzmag-accept-5c79359c0d6342e5a379b7ae57703f24`:
`VERDICT=PASS_PARTIAL EXIT=0 PASS=45 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=7`
(4 PERFORMANCE stages omitted for INTEGRATION level; 3 GAME stages opt-in
skipped), `profileComplete=true`, `strictReleaseReady=false`,
`nativeVerification.status=NOT_REQUESTED`, `artifactVerified=true`, artifact
`1a4006b-660e36bfef40-clean-aae71e60ee55`, sourceDigest
`660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`,
sourceRevision `93ce565` (dirty only by uncommitted `NIGHT_HUNT.md` and
in-progress docs during the run), master `godot.log` SHA-256
`605788abebc2e4090ff8c84cd9240106e82fa19bd6caa947353586e18fed4cc7`.
Evidence copies: `docs/acceptance-evidence/nh10/acceptance-integration.log`
SHA-256 `25c5afb73086501a27bd031339451cfc4f18b6ffb257a6c16772f1e083e46bcc`,
`acceptance-report.json` `3604efc4810d6fa0ec15035ff1ce24de2bfe14e3034885e1db4053c88b673dd3`,
`master-godot.log` `605788ab...`.

### Main artifact road re-walked (final artifact)

`tools/Test-ArtifactLifecycle.ps1` 29/29 PASS, log
`docs/acceptance-evidence/nh10/artifact-lifecycle.log` SHA-256
`5bfb9df3063522c5a16e21beddf6620c47bcc082014393bd96604c78c1540720`:
older certified `9bf6794-a86032f8bf5c-clean-8b7f31920181` installed into a
private folder with seeded real `editor.cfg` (camera/playtest/autosave/ui plus
unknown `[upgrade_probe]`) and an autosave sentinel under private `APPDATA`;
older artifact started headless exit 0; upgraded with clean `1a4006b` bundle;
installed EXE/PCK/helpers matched manifest; upgraded start exit 0 left
settings bytes AND mtime unchanged and produced only expected log lines;
packaged validator admitted Stock 1192 PLGR with `playtestStatus=READY`;
uninstall removed app folder while settings + autosave sentinel stayed;
operator live `editor.cfg` hash/mtime untouched. Source headless GUI journeys
(`workspace-dock`, `beginner-journey`, `gui-journey`, `t80-ui-and-ux`,
`t82-dock-matrix`, `ns25-desktop-ux`, `interaction-audit`, `stranger-eyes`)
also passed inside the full headless suite.

### SEEN RUNNING / PROVEN BY A TEST / NOT VERIFIED / BLOCKED

- **SEEN RUNNING:** full headless canonical INTEGRATION suite (45 PASS / 7
  reason-coded skips) with private APPDATA; installed/upgraded artifact road
  (old install → upgrade → headless start → packaged PLGR validator →
  uninstall); live operator profile untouched; no Godot processes remain after
  cleanup; external `battlezone2.exe` not ours and untouched.
- **PROVEN BY A TEST:** all Stage 1–9 repairs on the resulting code; full
  headless suite `PASS=45 FAIL=0 TIMEOUT=0 BLOCKED=0`; tightened artifact
  lifecycle 29/29; Stage 10 doc/test-contract corrections; build artifact
  identity/publication/sourceDigest from Stage 9; cleanup 60.68 MiB + own
  temp dirs; store dedupe remains valid.
- **NOT VERIFIED:** canonical windowed GPU/PERFORMANCE/RELEASE
  (`-WithGpu`) and GAME/native Battlezone stages were not run because the
  operator desktop-focus request rules out stealing focus; `strictReleaseReady`
  is false, `nativeVerification=NOT_REQUESTED`, and
  `Test-ReleaseIdentity.ps1` remains `CURRENT_IMPLEMENTATION_UNCERTIFIED` because
  the acceptance summary, checkpoint certificate and certified artifact still
  name `9bf6794` until recertification for `1a4006b`; windowed visual
  1120x690/DPI/multi-monitor and localization (no catalog) remain unverified;
  SliderField OS clipboard integration is intentionally replaced by an
  in-editor buffer (documented trade-off); headless `--quit` still prints the
  engine's known teardown diagnostics identical to source Godot; standalone
  `shader_graph.gd` (outside the mandatory acceptance inventory) was rechecked
  with a private profile and did not complete (174.4 CPU-seconds, 5.4 GB
  working set, no completed log/exit; process stopped by PID 32736) — it stays
  NOT VERIFIED and is not claimed green; remote publication pending.
- **BLOCKED:** desktop-dependent windowed GPU/native RELEASE recertification
  is blocked only by the operator desktop-focus request (and strict RELEASE
  needs a clean tree, so uncommitted `NIGHT_HUNT.md` must be committed/stashed
  or built from a clean worktree at recertification time). Headless review,
  product check and artifact road are complete.

### Exact state (end of Stage 10)

- Source HEAD: `4683a9a` (`docs(nh10): record standalone shader_graph recheck
  as not verified`); previous `d7ac9ad` (final review evidence and quality
  records) and `729cf39` (tightened artifact log checks and release docs).
  Working tree: only `M NIGHT_HUNT.md` uncommitted as required; no other
  tracked/untracked leftovers.
- Built root artifact: `1a4006b-660e36bfef40-clean-aae71e60ee55` (clean from
  commit `1a4006b`; app sourceDigest `660e36bfef40b52225138d0cd91f12bd06ef4d99693b526105132f98255ef95a`,
  pck `a9a32128a4d3b0b45e95b37c75b0d1c4f4cea758f078577696ad1c2eac6ae682`,
  exe `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
  helpers `87c200b78afe211a3caa84dc95dea705f44b793e97882f2b24faee82c0ad371e`,
  artifactDigest `aae71e60ee55c64f9d8c9301cc760a07541b8bfc30ad2077f5e5dc8eb15de222`);
  root `.exe/.pck/.manifest.json/.release.json` and immutable
  `build/releases/1a4006b-...` deployed. Certified artifact remains
  `9bf6794-a86032f8bf5c-clean-8b7f31920181`; `BZ_MAP_MAG.cmd` default runs the
  uncertified `1a4006b` candidate and `--certified` runs `9bf6794`.
- Evidence added: `docs/acceptance-evidence/nh10/` (4 files), `docs/EVIDENCE.md`
  Stage 10 block, and `quality_evidence/` Stage 10 records (`729cf39`,
  `d7ac9ad`, `4683a9a`).
- **First thing next stage (11 or operator morning):** when the desktop is
  free, commit/stash `NIGHT_HUNT.md` (or use a clean worktree at the chosen
  implementation commit), run canonical `Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 480000` (add `-IncludeGame -RequireGame` only if a
  native Battlezone witness is wanted; an external `battlezone2.exe` session
  must be closed first), regenerate `docs/acceptance-summary.json`,
  `docs/ROADMAP_BZMAG_CHECKPOINT.md` and the EVIDENCE certificate for
  `1a4006b` (or its rebuilt successor), and confirm `Test-ReleaseIdentity.ps1`
  becomes valid; then decide publication/tag and whether to restore OS
  clipboard for SliderField.

### Утренний отчёт (для оператора)

**Худшее — первым.**

1. **Новая сборка `1a4006b` пока кандидат, а не сертификат.** Из-за твоего
   требования не забирать фокус десктопа я не запускал оконный
   GPU/PERFORMANCE/RELEASE и нативные GAME-этапы (Battlezone). Поэтому
   `strictReleaseReady=false`, сертификат/чекпоинт/`acceptance-summary.json`
   всё ещё описывают старый проверенный `9bf6794`, а `Test-ReleaseIdentity.ps1`
   честно красный (`CURRENT_IMPLEMENTATION_UNCERTIFIED`). Корневой
   `BZ_MAP_MAG.cmd` по умолчанию запускает новый непроверенный по сертификату
   `1a4006b`, а `BZ_MAP_MAG.cmd --certified` — старый `9bf6794`. Публикации,
   тега и push не было — это твоё решение.
2. **Что теперь работает, чего не было утром вчера:** исправлены надписи
   верификации классов объектов и ограничены чтения членов карты; прерванные
   записи настроек/восстановления атомарны и честно показывают повреждённые
   слоты; очистка/локи больше не удаляют чужие lock-деревья и соблюдают
   границы путей; старт больше не перезаписывает `editor.cfg`, а build/test
   smoke не трогают твой живой профиль; чистый checkout собирается под
   PowerShell 5.1 и 7 (исправлены пропавшие `.uid` и мёртвый `py` launcher);
   портативный artifact road (установка старого `9bf6794` → реальные
   настройки → апгрейд до `1a4006b` → headless-старт → встроенный валидатор
   Stock 1192 PLGR `READY` → удаление с сохранением настроек и автосейвов)
   проходит 29/29; `Test-ReleaseStore` проходит под обоими PowerShell;
   документация (README, ARCHITECTURE, ENGINE_LIMITATIONS, ORACLE_REGISTRY)
   приведена к фактическому поведению.
3. **Что проверено один раз на финальном состоянии:** полный headless
   `Test-Acceptance.ps1 -Level INTEGRATION` — `PASS=45 FAIL=0 TIMEOUT=0
   BLOCKED=0`, 7 пропусков по причине (4 PERFORMANCE вне уровня, 3 GAME
   opt-in), `artifactVerified=true`, `profileComplete=true`; отчёт и логи в
   `docs/acceptance-evidence/nh10/` (`acceptance-integration.log`,
   `acceptance-report.json`, `master-godot.log` SHA-256 `605788ab...`).
4. **Что осталось не проверено или ограничено простыми словами:**
   - оконный GPU/Performance/RELEASE и нативная загрузка Battlezone не гонялись
     (нужен свободный десктоп; строгий RELEASE ещё требует чистого дерева —
     закоммить/спрячь `NIGHT_HUNT.md` или собери из чистого worktree);
   - физический DPI/мультимонитор и реальный оконный визуальный проход не
     проверялись;
   - локализационного каталога в репо нет, UI английский;
   - копирование/вставка значений в Houdini Value Ladder работают через
     внутренний буфер редактора, а не системный буфер обмена — так убрали
     Windows-ошибку `OpenClipboard` в гонке фокуса; если нужен системный
     буфер, это отдельная задача с нативным helper;
   - headless `--quit` печатает известные teardown-строки движка (как исходный
     Godot, exit 0); проверка запрещает любые другие строки в логах artifact;
   - standalone `shader_graph.gd` (вне обязательного acceptance-набора) в
     контрольном прогоне не завершился: 174.4 CPU-секунды, 5.4 GB памяти,
     завершённого лога/выхода нет; процесс остановлен по PID 32736. Он
     остаётся NOT VERIFIED и в зелёный зачёт не идёт.
5. **Что нужно решить тебе:** (а) когда запускать каноническую
   пересертификацию — `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
   -StageTimeoutMs 480000` (и нужны ли `-IncludeGame -RequireGame`, учитывая
   что сейчас работает внешний `battlezone2.exe`); (б) публиковать ли
   `1a4006b` и ставить тег; (в) оставить ли внутренний буфер Copy/Paste у
   SliderField или заказать нативный системный clipboard helper.
