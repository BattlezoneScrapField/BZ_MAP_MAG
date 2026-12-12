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
