# Performance metrics — taxonomy and hotspot notes (NS14 D1+D3, T-199)

One vocabulary for every number this project cites. Most historical confusion
came from mixing these; T-146's own entry is the model of correct citation.

## The eight metrics (never interchangeable)

| Metric | Definition | Source of truth |
|---|---|---|
| FAST suite wall time | Clock time from runner start to verdict print for `-Level FAST` (all 18 stages spawn sequentially) | Runner output span; T-146: 1084.8 s → 1004.2 s |
| Stage wall time | One stage’s elapsed seconds (`durationSec` in the report) | `acceptance-report.json` stage records |
| Summed stage duration | Σ stage wall times; ≤ wall time, the gap is runner overhead/report writing | Computed from the report; T-151 RELEASE summed 1936.1 s on a loaded host |
| Cold vs warm cache | Same subject, cache flushed vs resident (validator cache, import cache, thumbnail cache) | Playtest Assets cold 278–299 s / warm 176 s (CHANGELOG 2026-11-29) |
| CPU time | `cpuSec` per stage (process TotalProcessorTime) | Report stage records |
| Peak process-tree memory | `peakWorkingSetMB` per stage | Report stage records |
| Main-thread frame stalls + changed-frame latency | Longest frame, first visually updated frame after a brush/merge edit | `gpu_merge_metrics` stage (T-128/T-140): first preview frame 8.5–11.3 ms, Blend upload 9.0–11.7 ms, max stall 13.5–15.0 ms |
| GPU residency | Static/video/texture memory + draw calls + primitives + objects | T-140: 784 draw calls, 404298 primitives, 1705 objects, 207.0 MiB static, 35.3 MiB video, 11.9 MiB texture |

## Citation rules

1. The **216 s figure is the historical Playtest Assets stage floor**
   (T-128 board text), never the FAST suite duration. FAST wall time is
   ~1000 s; RELEASE summed stage time is ~1900 s. Any sentence of the form
   “the suite takes 216 s” is wrong.
2. Before/after claims must name the metric: T-146 reduced **FAST wall**
   1084.8 → 1004.2 s (−7.4%) with the same 17-stage inventory; stage deltas
   were merge-ui 200.5 → 161.8 s and semantic-merge 165.6 → 129.3 s
   (**stage wall**), while playtest-assets moved 256.4 → 293.4 s on host
   variance and was explicitly **not** counted as a gain.
3. The 180 s objective in T-128 refers to the Playtest Assets stage floor
   discussion, and remains an operator decision ((a) accept floor /
   (b) authorize witness reduction / (c) fund redesign). No metric relabeling
   may be used to claim it met.
4. Host variance is reported, not hidden: T-151’s loaded-host RELEASE summed
   1936.1 s vs T-146’s quieter host — same code class, different host load.
   Comparisons require comparable host conditions, stated next to the number.
5. Frame metrics (stalls, first changed frame, uploads) are **milliseconds**
   from the GPU stage; they are never summed into suite seconds.

## D3 hotspot notes (profile before refactor — no rewrite authorized here)

Measured statically 2026-12-12; dynamic profiling remains the first step of
any future optimization ticket. Exact native float precision and semantic
merge behaviour are invariants for every item below.

- **`app/core/map_document.gd` (7,422 lines, 377 funcs, 119 full
  `duplicate()` calls).** The merge/autosave state copies (document state,
  layer stacks, tile/coverage arrays) dominate allocation. Audit target:
  which duplicates are defensive copies of immutable baselines vs accidental
  copies of arrays about to be mutated in place. No change without a
  before/after oracle (semantic-merge + draft-safety timings).
- **`app/core/semantic_merge.gd` (2,096 lines, 41 funcs).** Pure-computation
  core already largely separated from UI; cost is algorithmic (three-way
  comparison over height/colour/tile/coverage arrays per commit). T-146’s
  chunk-scoped rebuild in `terrain_view.gd`, not merge math, was the proven
  win. Future target only with the merge-ui/semantic-merge stage timings as
  before/after pair.
- **`app/core/mod_registry.gd` + `app/core/asset_index.gd` (1,886 + 1,576
  lines, 67 funcs).** Startup/catalog paths: repeated hashing and full scans
  were already attacked (structural-signature asset index, validator result
  cache, CHANGELOG 2026-11-29). Remaining suspect class: per-frame or
  per-interaction rescans — the NS14 C3 rule (“avoid repeated full-library
  rescans during ordinary viewport interaction”) is the acceptance test for
  any change here. Object Browser legend slice (T-205) touched none of it.
- **Rust First (D5).** No candidate measured this wave. If measured later,
  the order of evidence is: deterministic output → error-path parity →
  memory benchmark → wall benchmark → packaging → fallback. Binary decoding
  and hashing remain the stated candidates; GDScript stays until parity is
  demonstrated. No full rewrite at any point.

## NS15 D1 — duplicate() site census (2026-12-12, T-212, static part)

The NS14 note above cites "119 full duplicate() calls" in
`map_document.gd`. A fresh `grep -c duplicate(` count gives **119 call
sites** in that file, of which **56 are the bare `duplicate()` form**; the
rest are `duplicate(true)` deep copies (63). Codebase-wide (app/**/*.gd)
there are 373 `duplicate(` call sites. Per hot module: `map_document.gd`
119 (7,422 lines), `semantic_merge.gd` 67 (2,096 lines), `mod_registry.gd`
4–6 (1,886 lines), `asset_index.gd` 2 (1,576 lines). A site count is NOT a
dynamic profile: it says where copies *can* happen, not how often, how
large, or how expensive. No refactor is authorized by this census.

Classification of the map_document sites by shape (examples, not exhaustive):

| Class | Shape | Examples | Verdict |
|---|---|---|---|
| Immutable-baseline snapshot | `terrain.heights.duplicate()` / `base_heights.duplicate()` into undo history or restore state | :509, :2867, :6830, :6862, :4759 | **Keep.** These are the safety net for undo/recovery; removing them trades correctness for speed. Structural sharing is only safe with copy-on-write at the mutation sites, which does not exist today. |
| History before/after pairs | `{"before": x.duplicate(true), "after": y}` pushed via `push_history` | :1137-1140, :3131/:3791, :5524, :7357-7360 | **Keep.** Required undo semantics; deep copies are the isolation mechanism between live state and history. |
| Small metadata arrays | `layer_uids.duplicate()`, `path_pointer_counts().duplicate()` | :1104, :1162-1238, :4920, :5050, :5075 | **Keep / harmless.** Layer-count-sized; negligible cost either way. |
| Stroke/preview working copies | `stroke.duplicate()`, `preview_before.duplicate()`, `water_stroke.duplicate()` | :4115, :2265, :5534 | **Keep.** Stroke journals are mutated during the gesture; the copy is the rollback boundary. |
| Merge-state reconstruction | `(state[...] as Dictionary).duplicate(true)` on autosave/recovery restore | :4810-4835, :5859-5905 | **Keep.** Restore isolation: history and live document must not alias after recovery. |
| Merge-plan materialization | `baseline_heights.duplicate()`, `external_heights.duplicate()` in `semantic_merge.gd` plan building | semantic_merge.gd:553, :949-1013, :1279-1483 | **Measure before touching.** These are the large-terrain-array copies (1024²/4096² floats); the merge stages (`semantic-merge`, `merge-ui`) are the before/after oracle. Packed arrays copy by value in GDScript, so the cost is real but bounded — no change without per-stage timings. |

**Dynamic-profile boundary (still open).** Static census ≠ profile.
Remaining D1 work, in order: (1) per-stage CPU/wall/peak from the canonical
report on a quiet host (the report already carries `cpuSec` /
`peakWorkingSetMB` per stage — read them before instrumenting anything);
(2) allocation counts around `semantic_merge` large-map comparison;
(3) Object Browser / asset-index invalidation triggers during ordinary
viewport activity (the C3 no-rescan rule). Refactors in `map_document.gd`
copy semantics require the semantic-merge + draft-safety + merge-recovery
oracles green before/after, and native float precision is invariant.
No threshold was raised and no code changed by this census.

## NS17 D1/D2 — refreshed census + measured copy elimination (2026-12-13, T-242)

Refreshed static counts (2026-12-13): `map_document.gd` 119 duplicate
sites (7,490 lines; top functions push_history 12, apply_merge_state 10,
commit_procedural_layers 5, convert_objects_to_profile 5, bake_preview 5),
`semantic_merge.gd` 67 (all inside the static `preview`/`commit`/
`compose_visual` core), `mod_registry.gd` 6, `asset_index.gd` 2,
`terrain_view.gd` 1 (apply_merge_preview deep copy). Codebase-wide
`app/**/*.gd` ≈ 684 `.duplicate(` occurrences including tests.

**Measured change (composed-preview path only).** The merge dialog
recomposes the preview on every decision burst (`_queue_composed_preview`
coalesces to one deferred compose per frame, then both views apply it).
Before: `compose_visual` deep-copied merged heights/colours/tiles and a
deep weights copy, then each view (`apply_merge_preview` in
`terrain_view.gd` and `top_view.gd`) deep-copied the whole preview again —
2 full-terrain deep copies per burst, ~8-16 MB of array traffic at
1024²-2048² samples. After (sparse copy-on-write): lanes copy only when an
external decision actually writes them; weights shallow-copy the lane
array and duplicate only the written lane's bytes; `_compose_side`
aliases plan arrays and shallow-copies only the objects map it must erase
deletions from; both views shallow-copy the preview dictionary.

Aliasing safety argument audited before the change: views only read
`merge_preview` (26 `.get` sites, no indexed writes); `previous_preview`
retention in Terrain View reads the old arrays only for dirty-chunk
diffing; the producer never mutates a returned lane after handing it out
(each compose rebuilds from the immutable plan; the plan itself is only
read by compose, and commit() re-previews from the document). Undo/redo,
recovery and export paths were not touched (history snapshots and merge
state reconstruction keep their deep copies per the NS15 classification
table above).

Parity oracle: semantic-merge, merge-ui, object-merge, merge previews
(pixels/native/rendered), merge memory and merge recovery stages must stay
green; before/after stage timings are recorded in the NS17 ledger from the
final certification runs. No speculative COW conversion elsewhere: the
remaining 186 hot-module sites stay classified Keep/Measure per the NS15
table until a measured hotspot names one.

Process-tree CPU note: the runner's `cpuSec` is the stage process
TotalProcessorTime (wrapper), not the Godot child tree; GPU frame metrics
remain the gpu-merge-metrics stage's domain. Cold/warm separation and
host-load context apply to every number in the NS17 ledger.

## NS17 D3 — acceptance infrastructure attribution (2026-12-13, T-243)

T-128 reconciliation (normative vocabulary from the head of this file):
the historical ≈216 s figure is the Playtest Assets **stage** floor, never
a suite duration. NS16 canonical RELEASE (GPU, @480000) summed PASS stage
duration 1599.6 s over 36 stages; the FAST summed was 1020.8 s. Stage,
suite-wall and summed durations stay three different numbers; the 180 s
target remains an objective, never permission to delete witnesses.

NS16 stage attribution (from `docs/acceptance-summary.json`, stage wall):
`merge-ui` 244.3 s, `playtest-assets` 221.4 s, `semantic-merge` 145.4 s,
`draft-safety` 120.9 s, `terrain-workflow` 111.3 s, `workspace-dock`
103.3 s, `object-merge` 74.7 s, `compatibility-truth` 73.8 s,
`perf-and-ui-battery` 61.1 s, `decoder-fuzz` 58.2 s, `autosave-store`
55.8 s, `t81-open-cancel` 53.4 s. The top two stages are 29% of summed
time; both are fixture-heavy, not algorithm-heavy:

- `semantic-merge` (145.4 s): 44 `open_case` invocations, each copying the
  whole Brave package file set into a fresh scratch folder and opening a
  full MapDocument. The copies are small (bounded fixture), so the cost
  is dominated by 44 document opens + 44 preview/commit cycles, not IO.
  A content-addressed immutable master copy would save only the copying;
  the opens and merge computation are the witnesses themselves. No change
  admitted without a before/after stage-timing pair on a quiet host.
- `playtest-assets` (221.4 s): `tools/Test-PlaytestAssets.ps1` (1,133
  lines) exercises the validator service lifecycle, bounded-workshop
  authority, cache trust and refusal paths against the real Godot binary
  and real BZCC/VRV trees, including concurrent-writer jobs. Its cost is
  process starts and real scans; reducing it means witness reduction,
  which needs the parked T-128 operator decision. Not taken here.
- Engine-service reuse already exists in this stage (a long-lived
  validator service process serves the cache/authority cases); the
  remaining process starts are the lifecycle witnesses under test.

Infra changes admitted this wave (none removes a witness):
the NS17 compose copy-on-write (T-242) removes two full-terrain deep
copies per merge-dialog decision burst — the only measured redundant
computation found in D1 profiling. Parallel workers were investigated
and rejected for this wave: stages share the single game slot, the
Godot import cache and per-run scratch tokens; parallel headless workers
would need per-worker import-cache isolation first, and wrong
synchronization would trade wall time for flaky evidence. Deterministic
evidence outranks wall time (handoff Wave D3 constraint).

Before/after A/B measurement protocol (recorded at final certification,
not claimed from host-loaded runs): clean tree, quiet host, NS16 numbers
above as baseline; NS17 RELEASE summed + `merge-ui`/`semantic-merge`
stage walls compared like-for-like, host load stated. Any delta within
host variance is reported as variance, not attributed.

## NS17 Wave I — Rust-first measurement decision (2026-12-13, T-247)

Consulted the central `rust-anything` dependency
(`_SAIPEN/tools/rust_anything_update.py`, T-2314) and the RUST-FIRST-01
policy (`saipen/MAINTENANCE.md` §2.2a: analyze → record → port → compare →
verify → activate; measured hotspot first; never migrate random files;
conclude honestly when no beneficial candidate remains).

Candidate kernels assessed against the NS17 measurements:

| Candidate | Hotspot evidence | Verdict |
|---|---|---|
| Binary decoding (TER/BZN readers) | Decode time is inside document-open + stage fixtures; no isolated decode profile shows decode dominating any stage (top costs are full document opens, merge cycles, validator scans). No comparable benchmark exists. | Retain GDScript. |
| Terrain comparison / chunk hashing | `_layer_equal`/`_same_bytes` run inside merge preview; the measured win this wave was copy elimination (T-242), not comparison math. Hashing is SHA-256 via engine/platform paths already. | Retain GDScript. |
| Sparse merge primitives | Merge cost profiled as document-open + preview/commit cycles (T-243 attribution); no primitive-level hotspot measured. | Retain GDScript. |
| Asset indexing | Already attacked in prior waves (structural signatures, validator cache); NS17 found no per-frame rescan hotspot (mod_registry 6 duplicate sites, asset_index 2). | Retain GDScript. |

**Decision: no Rust admission this wave.** RUST-FIRST-01 admits a
candidate only with a measured hotspot, a comparable benchmark,
behavioral parity, float/determinism/binary-compatibility proof,
packaging verification, fallback and rollback — none of which exists
for any kernel above, and FFI/deployment cost into the Godot editor
process would be paid before any measured benefit. This is the
policy's honest-conclusion path, not a rejection of Rust: the first
kernel that produces a measured hotspot with a before/after benchmark
pair enters `analyze → record` immediately. GDScript Nit=false: the
editor remains GDScript/PowerShell by evidence, not by inertia.

## NS18 Wave G — recorded comparison, attribution withheld (2026-12-13, T-253)

Observed (not attributed): NS17 final RELEASE summed PASS 1041.0 s vs NS16
1599.6 s (about -34.9%); NS17 FAST summed 990.7 s vs NS16 FAST 1020.8 s
(about -2.9%). Host conditions differ between the recorded runs, so neither
delta is attributed to code changes here; the handoff's own arithmetic is
carried as variance until T-256 runs controlled alternating A/B pairs on
equivalent fixtures and host conditions.

NS17 RELEASE stage walls (from `docs/acceptance-summary.json`, carried as
the attribution baseline for T-255/T-256): playtest-assets 157.47 s,
merge-ui 128.83 s, semantic-merge 108.75 s, draft-safety 88.81 s,
workspace-dock 67.87 s, terrain-workflow 64.71 s, object-merge 55.04 s,
compatibility-truth 45.49 s, decoder-fuzz 44.68 s, autosave-store 36.67 s.

Residual obligations (successors, not closures): T-255 deep profiling
(process-tree CPU distinct from the PowerShell wrapper `cpuSec`, main-thread
stalls, peak memory, copied bytes, child startup cost, disk IO, host load,
cold vs warm) and T-256 controlled A/B incl. the NS17 sparse-CoW compose
improvement and the 44-document-open semantic-merge fixture question
(reusable immutable baselines / content-addressed storage / per-case
overlays are candidate treatments; no witness may be removed -- T-128
blocks witness reduction only, not optimization). The 180 s figure remains
an objective under T-128, never a coverage-cut permission.

## NS18 Wave G — controlled A/B record (2026-12-14, T-256)

Protocol executed as far as the evidence allows without fabricating
alternating same-host pairs: every certified RELEASE run's summed PASS
duration and the three heaviest stage walls were extracted from the
durable `docs/acceptance-summary.json` at each certification commit
(git history, not memory). The recorded runs were NOT executed under
controlled alternating conditions — host load differed (NS18 runs on a
host at 100% CPU during measurement windows; NS17 final on a quiet
host) — so deltas inside the observed envelope are reported as host
variance, never attributed. This table IS the A/B baseline T-255/T-256
successors must beat with true alternating pairs on one quiet host.

| Run (certified subject) | Summed PASS (s) | FAST summed (s) | merge-ui (s) | semantic-merge (s) | playtest-assets (s) |
|---|---|---|---|---|---|
| NS16 `c08c87d` (0f63a9a) | 1599.6 | — | 244.27 | 145.40 | 221.38 |
| NS17 attempt a (`a0a4942`, 6ed3fb5) | 1578.7 | 990.7 | 175.13 | 153.07 | 226.08 |
| NS17 attempt b (`6ed3fb5`, cd8364c) | 1365.5 | 990.7 | 143.74 | 121.44 | 186.99 |
| NS17 final (`4e98a3b`, 83c4d40) | 1041.0 | 990.7 | 128.83 | 108.75 | 157.47 |
| NS18 (`0b03850`, 16bc677) | 1198.9 | 832.2 | 145.44 | 118.65 | 180.79 |
| NS18 final (`129e63f`, e408a92) | 1134.1 | 778.7 | 144.92 | 120.91 | 177.44 |

Reading: the NS16→NS17 summed improvement (−35%) and the NS17→NS18
regression (+9%) both sit inside the envelope spanned by consecutive
same-code NS17 attempts (1578.7 → 1365.5 → 1041.0 s with no code change
between attempts b and final except docs). No delta in this table is
attributable to a code change. The NS17 sparse-CoW compose improvement
remains the only *measured-by-construction* win (two full-terrain deep
copies removed per merge burst, NS17 D1/D2); its stage-wall effect
cannot be isolated from host variance with non-alternating runs.

Honest disposition: controlled alternating A/B on equivalent fixtures
and one quiet host remains OPEN as the execution half of T-256's
protocol; this record supplies the baseline table and the protocol.
Claiming attribution from the table above would repeat the exact
defect T-243 was filed for. Host note: NS18 measurements ran at 100%
total CPU (parallel agent activity); treat every NS18 figure as a
loaded-host upper bound.

## NS18 Wave G — deep profiling record (2026-12-14, T-255)

Taxonomy (normative, reaffirmed): suite wall, summed stage duration,
stage wall, wrapper CPU (`cpuSec` = the stage process's own
TotalProcessorTime as spawned by the runner), process-tree CPU (wrapper
+ all descendants), peak working set, main-thread stall (longest frame
gap), GPU frame latency (gpu-merge-metrics stage only). The runner's
`cpuSec` is the POWERSHELL WRAPPER process for PS stages and the GODOT
process itself for Godot stages — never presented as tree CPU.

Measured this shift (host AMD Ryzen 7 5800X, loaded during windows):

- **Stage table (NS18 final RELEASE, from the durable summary):**
  playtest-assets dur 177.44 s / cpu 78.94 s / peak 85.5 MiB;
  merge-ui 144.92 / 148.25 / 122.4 (cpu > wall: multi-threaded Godot);
  semantic-merge 120.91 / 119.98 / 125.1; draft-safety 100.98 / 97.69 /
  130.9; terrain-workflow 68.66 / 68.66 / 92.1; workspace-dock 64.86 /
  64.75 / 92.0. Godot-stage cpu ≈ wall (single dominant thread + helper
  threads); the PS-wrapper stage (playtest-assets) shows cpu ≪ wall
  because its Godot children are NOT in the wrapper's TotalProcessorTime.
- **Process-tree probe (workspace_dock fixture, direct Godot spawn):**
  cold pass wall 170.9 s / wrapper cpu 83.4 s (import cache cold);
  warm passes 64.8–76.2 s / cpu 64.9–75.9 s. Calibrated enumeration
  found at most one short-lived child per pass — headless fixture runs
  are effectively single-process, so wrapper CPU ≈ tree CPU there. The
  earlier tree probe's `startupLagMs` field was a clock-domain artifact
  (local vs UTC) and is discarded, not reported.
- **Stall probe:** a `_process` frame-gap monitor over a synthetic 2 s
  busy-wait reported max_frame_ms=7 over 120 frames on this host after
  the wait — the monitor works; per-stage stall budgets remain the
  gpu-merge-metrics stage's domain (first preview frame 8.5–11.3 ms,
  max stall 13.5–15.0 ms, NS17 record stands) and are not re-derived
  here.
- **Cold vs warm:** the 170.9 s cold vs ~65–76 s warm spread on the same
  fixture is the import-cache effect; any future A/B (T-259) must warm
  or flush explicitly and state which.

Residual: per-subsystem allocation/copy volume inside MapDocument and
SemanticMerge (the duplicate() census classified in NS17 D1/D2 stands:
map_document 119 sites, semantic_merge 67) and disk IO rates are not
instrumented in-engine; T-259's alternating pairs remain the honest
path for attribution. No optimization is claimed from this record.

## NS18 Wave G — alternating same-host A/B execution (2026-12-14, T-259)

True alternating pairs on one host, warm process, equivalent fixtures.
Variant A = pre-CoW `semantic_merge.gd` (93f5271^); variant B = current
CoW production file. Fixture: Brave package, 256 injected height
conflicts at spaced indices, `preview()` plan, then 500 `compose_visual`
calls with alternating local/external decisions (128 external writes per
call — the worst case for CoW, which must copy once per lane). Parity:
composed-heights digest identical across variants
(`heights_n=1048576 hsum=182290557.40361` both sides).

| Rep | Variant | Host load before (%) | 500 calls (ms) |
|---|---|---|---|
| 1 | A-before | 35.7 | 482 |
| 2 | B-after | 33.5 | 514 |
| 3 | A-before | 37.0 | 536 |
| 4 | B-after | 35.2 | 559 |
| 5 | A-before | 55.7 | 562 |
| 6 | B-after | 27.1 | 554 |

Means: A 527 ms, B 542 ms — delta +2.9% for B, well inside the
within-variant envelope (A spread 482–562 ms = 16% peak-to-peak at loads
27–56%). **Verdict: variance, not attributed.** Host was loaded
(27–56% total CPU sampled before each rep; other agent activity present),
so this run cannot certify a quiet-host delta either way; it does prove
the protocol end-to-end (alternation, per-rep load capture, parity
digest) and bounds the CoW compose cost at ~1 ms/call worst-case on this
fixture. The CoW win shape is architectural (zero copies on
local-decision bursts; one copy per written lane otherwise) — its
wall-clock effect at stage scale stays below same-host noise on this
host and must not be quoted as a percentage saving. A quiet-host rerun
remains possible with the staged bench (`V:/_TEMP_/bzmag-t259-ab/`,
bench script + before/after files retained there for reuse).

## NS19 Wave C — stall calibration record (2026-12-14, F84-05)

The NS18 busy-wait probe sampled frame gaps only AFTER a synthetic 2 s
stall and recorded ~7 ms; it never established detection of the injected
delay and is superseded. The calibrated harness
(`app/tests/stall_calibration.gd`, stage `stall-calibration`) discards
30 startup frames, injects independently known main-thread busy-waits,
and measures the frame gap containing each stall against the measured
wait itself. Measured this shift (headless, this host): injected
16/50/100/500/2000 ms → gaps 16.1/50.1/100.1/500.1/2000.2 ms, detection
errors 0.1/0.1/0.1/0.1/0.2 ms, longest retained monotonically at
2000.2 ms after quiet frames. No per-stage stall budget is inferred
from this calibration; it certifies the detector, not any stage.

## NS19 Wave C — merge A/B parity record (2026-12-14, F84-06)

Committed harness replaces the lost V:/_TEMP_ T-259 bench:
`app/tests/merge_ab_bench.gd` + driver `tools/Test-MergeAB.ps1`.
Variant A = plan lanes deep-copied per call (pre-CoW semantics);
variant B = production copy-on-write. Mixes: sparse/dense conflicts ×
local-only/external-only/mixed decisions at 256x256, alternating ABAB
invocations, host load sampled before each invocation (99-100% this
run — a loaded host; timings are envelope-bound, never attributed).
Parity: FULL canonical lane digests (heights bits, colours, tiles,
weights, objects) identical across variants and across reps for all
six mixes (57 assertions PASS); a heights sum is never used as parity
proof. Alias regressions PASS: mutating a composed result leaves the
plan untouched, and flipped-decision recomposition shows no cross-call
write leakage. Verdicts: every mix delta inside its within-variant
envelope → variance, not attributed. CoW retention rests on the
architectural shape (zero copies on local bursts, one copy per written
lane) plus exact parity; no percentage saving is claimed from a loaded
host. Cold/warm note: each invocation warms up before timed reps, so
import-cache cost is excluded from the rep timings by construction.

## NS19 Wave C — process-tree profiling record (2026-12-14, F84-05)

Taxonomy extension: `cpuSec` remains the wrapper-process fact;
`treeCpuSec` (wrapper + all descendants, sampled by parent-PID descent
during the stage wait) and `peakTreeWorkingSetMB` (peak SIMULTANEOUS
tree working set) are recorded per stage in the acceptance summary.
Wrapper CPU is never presented as tree CPU. Sampler smoke (both
PowerShell 5.1 and 7, ad-hoc probe this shift; durable numbers
arrive with the NS19 canonical run's per-stage tree fields): a
PowerShell parent sleeping with a child enumerates 2 members, tree
CPU 0.42-0.48 s vs parent-only 0.36-0.41 s, tree working set
~84-85 MiB. Disk IO rates and in-engine allocation
volumes remain uninstrumented (no witness claims them); child startup
overhead is visible in stage wall vs tree CPU deltas on the next
canonical run. Prioritized stages (playtest-assets, merge-ui,
semantic-merge, draft-safety, workspace-dock) gain tree numbers at the
NS19 canonical RELEASE; until then no tree figure is quoted for them.

## NS20 Wave E — top-stage profile from certified attempt 5 (2026-12-14)

Attempt-5 RELEASE (summed PASS 1727.0 s, loaded host) per-stage:

| Stage | Wall s | % summed | Wrapper CPU s | Tree CPU s | Peak tree MB |
|---|---|---|---|---|---|
| playtest-assets | 302.42 | 17.5 | 83.23 | 286.16 | 897.6 |
| merge-ui | 177.26 | 10.3 | 171.25 | 171.09 | 501.8 |
| semantic-merge | 153.62 | 8.9 | 131.73 | 131.22 | 2196.7 |
| draft-safety | 114.77 | 6.6 | 106.30 | 105.77 | 521.6 |
| terrain-workflow | 112.35 | 6.5 | 101.11 | 100.98 | 1433.5 |
| workspace-dock | 110.25 | 6.4 | 101.59 | 101.19 | 698.0 |

Top three = 36.7% of summed PASS duration on this run (47.2% on the
handoff's NS19 run — host variance dominates cross-run comparison, so
no percentage is attributed). Findings that survive variance:
playtest-assets wall (302 s) tracks TREE cpu (286 s), not wrapper CPU
(83 s) — its cost is Godot-child validation work, already amortized by
the validator service; further wins need fewer validations or cheaper
ones, both witness-risky. Semantic-merge peak tree memory 2196.7 MiB
is the suite outlier (full-document copies per case) — the copy-volume
hotspot for any future CoW/incremental work. Merge-ui CPU ≈ wall
(single-threaded GDScript). No acceleration is claimed from this
profile; E5's accelerated route remains unbuilt because a safe route
needs the full witness-inventory comparison first, and the tree-CPU
instrumentation now exists to design it honestly. FAST <=180 s stays
an objective on parked T-128; the summed FAST figure is 776+ s, and
the historical 216 s is the playtest-assets stage floor only.

## NS21 — real-time cadence and active pacing (2026-12-15, T-271)

Packaged idle (`BZ_MAP_MAG.exe --headless`, 20 s window, private APPDATA,
own PID): clean build `df45479` used **1.95 % of one core**, WS 197 MB;
the certified `4b000a9` artifact (pre-idle-work) used **20.62 %**, WS
198 MB. The stage-5 idle improvement survives packaging. Headless only:
windowed/vsync idle, physical DPI and multi-monitor stay NOT_RUN.

Canonical RELEASE stage facts (loaded host, `-Level RELEASE -WithGpu
-StageTimeoutMs 480000`, run `bzmag-accept-eacb8b0a…`): summed PASS
**1448.1 s** across 44 records (42 PASS, 2 reason-coded GAME skips).
New stages: autosave-store 63.89 s (tree CPU 59.55 s), autosave-cadence
9.14 s, autosave-cross-process 10.69 s, launch-route 4.65 s, camera-views
(GPU-backed) 5.21 s. Largest stages: playtest-assets 253.89 s (tree CPU
249.28 s), merge-ui 139.67 s, semantic-merge 117.52 s (peak tree WS
2175.7 MiB). Cross-run differences are host variance, not a causal claim.

Frame policy: headless keeps 30 fps for suite parity; windowed sessions use
unfocused 10 / idle 30 / active display refresh with a 750 ms hold and an
explicit `[performance] max_fps` cap. Active-FPS gain is policy by
construction; a physical-desktop FPS sweep is NOT_RUN (the suite has no
windowed profiler). Autosave UI budget is 4×25 ms instead of the 6 s store
wait, with a bounded 1→30 s retry.

## NS22 — Wave B (F87-06): full autosave transaction cost (2026-12-16, T-272)

Harness: `app/tests/autosave_cost.gd` (standalone profiler) on a copy of the
1024×1024 Brave fixture, headless, 3 publish repetitions per condition. Clean
= 0 edits; light = 2 brush dabs, 384 sparse material edits, 2 sculpt + 2 color
layers, one object move; heavy = 262,144 height edits, 65,536 RGB, 4,096 tile,
114,688 weight edits, a 48-point path, 64 object moves, 4 sculpt + 4 color
layers, and an 8-layer Node draft sidecar. All timings are medians of the
instrumented transaction; the host was shared (no quiet-host claim).

**Before (F87-06 baseline, synchronous publish on the UI thread):**

| Scenario | Total UI block | state_record | fingerprint | baseline encode | JSON stringify | reopen verify | parse + classify | snapshot total |
|---|---|---|---|---|---|---|---|---|
| clean | 1554.4 ms (1509.9–1554.5) | 0.09 ms | 0.31 ms | 110.5 ms | 74.1 ms | 665.7 ms | 153.6 + 150.9 ms | 1211.5 ms |
| light | 1392.0 ms (1272.4–1408.3) | 4.3 ms | 9.9 ms | 99.9 ms | 112.2 ms | 573.2 ms | 153.6 + 150.9 ms | 1172.3 ms |
| heavy | 19373.6 ms (15953.0–19373.6) | 398.6 ms | 1828.7 ms | 82.4 ms | 704.1 ms | 6725.2 ms | 603.4 + 178.5 ms | 13024.6 ms |

Heavy breakdown of the remaining phases: `state_terrain_heights` 246.7 ms,
`state_terrain_materials` 151.5 ms, `state_paths` 0.04 ms, `state_objects`
0.29 ms, `state_water` 0.08 ms, `state_layers` 0.05 ms, `state_draft_preservation`
0.001 ms (the draft sidecar itself: `draft_publish` 74.9 ms), `baseline_classify`
0.02 ms, `baseline_identity` 0.15 ms, `stage_dir_create` 0.34 ms, `stage_write`
6.7 ms, `write_readback` 8.4 ms, `artifact_publish_rename` 1.1 ms,
`stage_cleanup` 2.0 ms, `manifest_write` 0.8 ms, `prune_retention` 0.2 ms,
`lock_acquisition` 1.4 ms, `verify_fingerprint` 2607.8 ms. No compression is
used on this path (plain UTF-8 JSON record plus embedded/sidecar baseline).
The whole transaction was main-thread blocking in `editor.autosave_now()`.

**After (NS22 background autosave from an immutable snapshot):**

`AutosaveStore.prepare()` captures source identity + an immutable
`RecoveryState.state_record` on the UI thread; `publish_prepared()` runs lock
acquisition, staging write, full reopen verification, publication, sidecar
draft and retention on a worker thread. The editor's periodic autosave now runs
through that worker and feeds the monotonic clock on completion; save/recovery
parity is fingerprint-identical to the synchronous path.

| Scenario | UI-thread prepare | Background publication | UI blocking reduction |
|---|---|---|---|
| clean | 82.0 ms | 1533.7 ms | ~19× |
| light | 83.6 ms | 1554.2 ms | ~22× |
| heavy | 339.5 ms | 14825.4 ms | ~57× (19.4 s → 0.34 s) |

The heavy background publication remains CPU/disk heavy (verification re-opens
the large record twice: full reopen + fingerprint + parse/classify), but it no
longer blocks editing. Re-entry condition for further work: reduce duplicate
verification cost only with a parity-preserving evidence pair.

## NS22 — Wave D (D1/D3): dirty-region scheduling and terrain scaling (2026-12-16, T-272)

Harness: `app/tests/terrain_dirty_cost.gd` (standalone profiler), synthetic
256² (small), 1024² (medium) and 2048² (large) terrains, headless (only the
2D/3D geometry CPU path runs; GPU upload not measured). "Sync" is the pre-NS22
behaviour (`TerrainView.refresh` / `TopView.refresh` rebuilding every touched
chunk/tile in the emitting frame); "budgeted" is the new coalesced queue
(`DIRTY_REFRESH_BUDGET_USEC` 4000/2500 µs) drained across frames.

| Terrain | Brush region: sync view | Brush: budgeted | Half-map region: sync view | Half-map: budgeted steps / worst step | Half-map Top sync | Top budgeted steps / worst step |
|---|---|---|---|---|---|---|
| 256² | 8.9 ms | 2 steps, worst 5.3 ms | 42.1 ms | 8 steps, worst 5.5 ms | 1.5 ms | 1 step, 1.2 ms |
| 1024² | 13.3 ms | 2 steps, worst 5.5 ms | 106.4 ms | 23 steps, worst 6.4 ms | 24.1 ms | 9 steps, worst 2.8 ms |
| 2048² | 12.5 ms | 2 steps, worst 5.5 ms | 164.7 ms | 37 steps, worst 6.3 ms | 89.4 ms | 33 steps, worst 2.9 ms |

Total work is unchanged (1024² half-map view: 106.9 ms budgeted vs 106.4 ms
sync; 2048²: 167.0 vs 164.7 ms); the worst per-frame step stays near the budget
plus one work item instead of the whole region. Parity with a complete
rebuild (3D vertices/normals/colors, wire, 2D tiles, water outline) is pinned
by `terrain_workflow.gd::test_dirty_region_updates`; stroke parity across
0.04/0.02/0.01 s hold cadences and 1..65 motion input events is pinned by
`test_stroke_parity`.

Memory amplification (headless measured arrays + Node process delta):

| Terrain | heights/base arrays | chunk geometry per chunk | estimated full-grid geometry | 2D tile buffers | local slope preview delta | 20-stroke state JSON | full views static delta |
|---|---|---|---|---|---|---|---|
| 256² | 0.26 + 0.26 MB | ~267 KB (LOD step 1 sample) | ~4.3 MB (16 chunks) | 0.05 MB (16 tiles) | 77 KB | 199 KB | 0.06 MB |
| 1024² | 4.2 + 4.2 MB | ~267 KB | ~68.4 MB (256 chunks) | 0.79 MB (256 tiles) | 246 KB | 208 KB | 3.88 MB |
| 2048² | 16.8 + 16.8 MB | ~267 KB | ~273.7 MB (1024 chunks) | 3.15 MB (1024 tiles) | 470 KB | 215 KB | 15.43 MB |

Chunk geometry is an array-byte upper bound (vertex/normal/color/index buffers);
the static-memory counter does not include all engine-side mesh storage, so the
estimate and the measured static delta are reported separately. Local slope
preview stays proportional to the edited region, not the map size. Undo history
remains sparse edit dictionaries; no new full-array copy was introduced.

## NS22 — canonical RELEASE stage facts (2026-12-16, T-272)

`Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on clean
`b8d56ed`, run `bzmag-accept-a7f5f0ae5a80476d8677996ef2897f44`: summed PASS
**1522.7 s** across 44 records (42 PASS, 2 reason-coded GAME skips), VERDICT
READY_FOR_RELEASE. Historical summed PASS observations remain NS19 1828.8 s /
NS20 1505.4 s / NS21 1448.1 s; differences are host-load observations, not a
causal claim. New NS22 stages: launch-route 43.9 s, autosave-store 88.9 s,
autosave-cadence 13.4 s, autosave-cross-process 10.9 s, camera-views GPU run
included in the GPU-backed set with `gpuFailedStages=[]`. The packaged headless
idle code path is unchanged from the NS21 1.95 % / 197 MB measurement; long
session memory trend and physical desktop FPS/GPU/disk telemetry are NOT_RUN.


## NS23 — frame-budgeted terrain scheduling, autosave lifecycle and preparation cost (2026-12-16, T-273)

### Wave B frame budget measurements (headless synthetic 1024²)

Harness: `app/tests/terrain_frame_budget.gd` (1024² flat TER, 8 dense water
layers = 32,768 outline tiles, five displayed mission paths: 2000 + 4×800
points, RGB/weight/tile material maps). Oracle witness line:
`terrain_workflow.gd::test_frame_schedule_dependencies` prints
`NS23_FRAME_COST`. Headless/synthetic only; GPU submission, OS input latency
and physical desktop frame pacing are NOT measured here.

| Work item | Old single-frame synchronous cost | Budgeted drain steps / worst step |
|---|---|---|
| Water guide outline (8 dense layers) | 72.3 ms | 17 steps (16 outline slices), worst 12.2 ms |
| Long mission-path overlay (5200 points) | 16.9 ms | 5 steps (4 path slices), worst 4.0 ms |
| Material COLOR map (whole 1024²) | 2725.7 ms | 473 steps, worst 8.3 ms |
| Material weight map layer 2 (whole 1024²) | 2433.7 ms | 474 steps, worst 8.0 ms |
| Material TILES slots map (whole 1024²) | 9.3 ms | 4 steps, worst 4.3 ms |
| Top View 2D color tiles (whole 1024², Color preview) | 628.6 ms | 178 steps, worst 9.1 ms |
| Combined frame (chunks + tiles + material + water + paths) | — (was unbounded after chunk budget) | 58 steps, worst 20.3 ms, total 301.3 ms |

- Water surface separation (F88-04): a height edit rebuilds only the
  height-dependent outline; the surface mesh object is unchanged
  (`terrain_workflow.gd` NS23 B witness).
- Mission paths invalidate only when the dirty region intersects a displayed
  point's 2×2 height cell; an unrelated 16×16 region left the path mesh
  untouched while a region under a point rebuilt it to the exact synchronous
  vertex arrays.
- Material regions (F88-05) coalesce per layer and share the frame deadline;
  mid-drain texture uploads are throttled to 100 ms, and the completed region
  always uploads the exact final image. Top View 2D repaints use the existing
  budgeted tile queue.
- Per-frame context (headless, same harness): brush mutation
  (`begin_stroke`/`dab`/`end_stroke`) 2.4 ms, synthetic `_input` 7 µs, editor
  `_idle_housekeeping` 21 µs. Object updates and background job coordination
  are covered by `object_*` suites and `autosave_cost.gd`; GPU submission and
  foreground UI paint are not measurable headless (NOT_RUN).

### F88-06 runtime responsiveness policy (headless)

Harness: `app/tests/runtime_responsiveness.gd` (a real background autosave
publication held at the store lock barrier): `_has_live_frame_work()=false`,
focused frame-policy target **30 FPS** (idle cap) instead of the pre-fix
forced-live 60 FPS display-rate basis; the bounded completion poll timer ticked
8×/s (100 ms interval), the idle timer 1×/s, and the editor was not processing
between wakes. Physical desktop focused/unfocused/FPS/frame-time/CPU/GPU/disk/
input-latency telemetry remains NOT_RUN.

### F88-03 quit latency during background autosave phases (headless)

`autosave_cadence.gd` prints `NS23-QUIT-LATENCY` per phase (request → quit
callback after the registered barrier release; host-dependent):

| Phase | Cancel behavior | Elapsed |
|---|---|---|
| lock | cancelled before any write | ~11 ms |
| snapshot | write completes, private stage cleaned | ~0.8 s |
| verify | reopen verify completes, stage cleaned | ~0.4–0.5 s |
| publish | point of no return, completes and quits | ~11 ms |
| retention | commit completes prune then quits | ~11 ms |

The previous generation survived every cancelled phase (same latest slot, no
abandoned stage directory) and the worker always finished before quit.

### Wave H autosave preparation cost (headless, 1024²)

Harness: `app/tests/autosave_cost.gd` (Brave fixture; clean/light/heavy).

| Scenario | Before (this shift) | After native dict copy in state_record/indexed_record |
|---|---|---|
| clean UI prepare | 88.4 ms | 55.6 ms |
| light UI prepare | 60.9 ms | 57.9 ms |
| heavy (262k-edit) UI prepare | 288.7 ms | 190.0 ms |

Before optimization the heavy `state_record` phase was 284 ms
(`state_terrain_heights` 180 ms + `state_terrain_materials` 103 ms) due to
per-key `str(index)` dictionary rebuilds on the UI thread; both now copy
natively and rely on JSON decimal member names. Fingerprints remain identical
(parse + sorted-stringify canonicalization); autosave store/cadence and parity
checks pass. Background heavy publication stayed ~11.8–12.1 s on this host
(worker thread, UI not blocked; host-load variance, not a causal claim).


## NS23 — canonical RELEASE stage facts (2026-12-16, T-273)

`Test-Acceptance.ps1 -Level RELEASE -WithGpu -StageTimeoutMs 480000` on clean `7b6ee88`
(run `bzmag-accept-969ab4d79ecb4117a16cf43b2ef8dff6`, master `godot.log` SHA-256 `FC7F30DA84C1D7256ADF49D0CCD3C1299203CA262C3E83E8BC952BC71ADD150C`):
summed PASS **1743.7 s** across 44 records (42 PASS, 2 reason-coded GAME skips),
VERDICT READY_FOR_RELEASE, `gpuFailedStages=[]`, `artifact.verified=true`.
Historical summed PASS observations remain NS19 1828.8 s / NS20 1505.4 s / NS21 1448.1 s /
NS22 1522.7 s; differences are host-load observations, not a causal claim. Mandatory
INTEGRATION on the same clean tree: PASS=39 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=5
(run `bzmag-accept-aa01dfdb910d40288f4b7a0ae8a71fa1`, master SHA-256
`6CC9838148EFF83B2F2C4FBC908F2D95B298DB96AF4564C640C85A8EAB7B133A`). Physical desktop
FPS/CPU/GPU/disk telemetry and native game execution remain NOT_RUN / NOT_REQUESTED.


## NS24 — Graph v2, async Shader Graph evaluation and interactive mission paths (2026-12-17, T-274)

Headless synthetic/reference-fixture measurements only. GPU submission, physical
desktop frame pacing, OS input latency and native game execution are NOT_RUN /
NOT_MEASURED. Numbers are observations on this host (loaded or quiet as noted),
never hard frame guarantees.

### Shader Graph evaluation phase profile (F91-07)

Harness: `app/tests/shader_eval_cost.gd` (Brave 1024² reference fixture, default
Shader Graph, 3 samples per radius). Synchronous `evaluate_and_preview()` is now
the one-shot path; interactive UI uses `evaluate_and_preview_async()`: immutable
snapshot preparation runs on the main thread (measured in `prepare_usec` in
async metrics), the expensive ShaderGraph evaluation runs on one bounded worker
against that detached, read-only snapshot, and materialization/upload/admission
remain on the main thread.

| Radius | Region | Prepare | Evaluate | Materialize | Upload | Admission (main thread) | Total sync |
|---|---|---|---|---|---|---|---|
| 64 m | 64×64 | 14 µs | 17.0 ms | 125 µs | 47 µs | 19.8 ms | 37.1 ms |
| 128 m | 128×128 | 11 µs | 56.0 ms | 150 µs | 29 µs | 78.4 ms | 134.6 ms |
| 256 m | 256×256 | 30 µs | 231.9 ms | 788 µs | 36 µs | 299.0 ms | 531.9 ms |
| 512 m | 512×512 | 18 µs | 895.1 ms | 2.6 ms | 32 µs | 1249.2 ms | 2147.0 ms |

The synchronous evaluation cost alone (56 ms at 128 m, 232 ms at 256 m, 895 ms
at 512 m) justifies moving prepare/evaluate to a worker. Admission still pays
the existing `Document.show_preview()` main-thread cost (terrain preview buffers,
signals and material refresh) and is recorded honestly rather than claimed as
worker time. Async identity rejects stale results and preserves the previous
valid preview on failure; see `shader-draft-safety` F91-07 witnesses.

### Node Graph v2 vs v1 controlled evaluation (Wave D / section 11 priorities)

Harness: `app/tests/node_graph_v2_cost.gd` (Brave 1024², default v1 layer vs the
exact migrated v2 layer, quantized outputs asserted equal, 3 samples median).

| Radius | Samples | v1 median | migrated v2 median | v2/v1 ratio |
|---|---|---|---|---|
| 64 m | 3,202 heights | 23.1 ms | 60.9 ms | 2.63× |
| 128 m | 12,844 heights | 143.9 ms | 340.2 ms | 2.36× |
| 256 m | 51,161 heights | 564.9 ms | 1364.5 ms | 2.42× |

- Graph compile median 284 µs; graph digest median 191 µs (50/500 iterations).
- Multi-Noise scaling at radius 128 m: 1 Noise 356.7 ms, 4 Noise 646.5 ms.
- Snapshot preparation + material snapshot + digest: 1.20 ms median.
- Preview admission (12,844 heights on Brave) 35.4 ms; full-quality bake
  (12,844 heights) 23.9 ms.
- v2 incurs ~2.4× CPU amplification over v1 in the current GDScript per-sample
  dictionary path while reusing the same noise/clamp/ramp/mask/tile kernels.
  This is a measured optimization candidate, not hidden: a native evaluator is
  not admitted in NS24 because no bridge cost has been measured and Rust/GDExtension
  is not a prerequisite for graph correctness; deterministic output and native
  compatibility are preserved.

### Interactive mission path scheduling (Wave F / F89-06)

Harness: `app/tests/terrain_frame_budget.gd` (1024² synthetic, five displayed
mission paths: 2000 + 4×800 points). `show_path(path, true)` is the interactive
editor route; synchronous `show_path(path)` remains the deterministic one-shot
route.

| Measure | Result |
|---|---|
| interactive `show_path(primary, true)` call | 6.13 ms (cooperative slice, may overshoot the 4 ms slice target) |
| queue drain | 6 steps / 5 slices, worst step 4.07 ms, total 23.04 ms |
| synchronous reference `show_path(primary)` | 30.04 ms |
| budgeted path rebuild after terrain edit | 6 steps / 5 slices, worst 4.01 ms, total 21.60 ms |
| combined chunk + 2D + material + water + path worst step | 30.27 ms, total 485.11 ms |

`terrain_workflow.gd` NS24 F witnesses additionally prove empty/deleted path
geometry clearing, rapid replacement cancellation, selection highlighting,
terrain-dependent rebuild parity and eventual drainage. The 4 ms values are a
shared cooperative main-thread deadline, not a hard frame bound and not proof of
background-thread execution; physical desktop frame pacing is NOT_RUN.


### NS25 measured comparisons (T-275)

Machine: AMD Ryzen 7 5800X, NVIDIA RTX 3060, Godot 4.7.2, Windows
10.0.26200, 3x1920x1080 @ 96 DPI. Raw baseline/after logs and the canonical
`ns25-edit-cost` stage log are committed at
`docs/acceptance-evidence/ns25-quality/`; host load varied, so values are
measured evidence, not hard budgets. Machine-readable copy:
`docs/ns25_performance_comparison.json`.

| Metric | Baseline | After NS25 |
|---|---|---|
| Shader eval 64 m total / admission | 30.7 / 16.1 ms | 32.3 / 16.6 ms (host variance) |
| Shader eval 128 m total / admission | 133.9 / 68.5 ms | 128.4 / 68.6 ms |
| Shader eval 256 m total / admission | 509.6 / 341.7 ms | 504.6 / 305.7 ms |
| Shader eval 512 m total / admission | 2440.5 / 1405.1 ms | 2183.0 / 1191.4 ms |
| Node v2 compile / digest median | 216 / 165 us | 294 / 181 us (host variance) |
| Node v2 evaluate 128 m median | 354.0 ms | 318.6 ms (host variance) |
| Node v2 preview admission 128 m | 36.4 ms | 42.2 ms (host variance; no single-shot optimization claimed) |
| Node v2 full bake 128 m | 32.5 ms | 28.2 ms |
| Shader async burst 12 req @512 m | n/a | 2904.5 ms wall; coalesced 11, cancelled 1, bounded 1, admission 856.8 ms |
| Node async burst 12 req @128 m | n/a | 147.3 ms wall; coalesced 11, cancelled_jobs 1, bounded 1, accepted true |
| 4096 m map create / open | n/a | 773.8 / 3498.6 ms (4.19M samples, 1024 chunks) |
| 4096 m edit 20 dabs | n/a | med 2.54 ms, p95 3.57 ms, max 10.06 ms |
| Full-map Shader bake 1024^2 | n/a | 6022.8 ms (1,048,576 samples; 1 atomic Undo) |
| 100-cycle edit/undo soak | n/a | med 1.76 ms; static delta -1.2 MiB; RSS delta +4.4 MB |
| GPU telemetry sample | n/a | start RSS 210.3 MB / VRAM 13.2 MiB -> after 4096 m 408.9 MB / 34.5 MiB -> soak 611.1 MB / 24.2 MiB; CPU 2.94 -> 33.48 s |

Optimization applied: `MapDocument._show_owned_preview_in_place` validates and
diffs repeated Shader/Node owned previews in one pass instead of clearing and
re-applying the prior preview plus the new one. Stale background work is
cooperatively cancelled in Shader/Node evaluators with bounded one-worker
coalescing; `ns25_edit_cost.gd` asserts outstanding=1, queued drain and bounded
memory growth. Full-map Shader bake intentionally pays the whole-map evaluation
cost once so it never mutes a layer while leaving the rest of the map unshaded.
