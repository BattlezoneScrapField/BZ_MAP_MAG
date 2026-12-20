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
