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
