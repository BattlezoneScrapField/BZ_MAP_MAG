# NS16 FAST/RELEASE stage-duration attribution (T-235)

Sources (existing acceptance reports, no new runs):
`V:/_TEMP_/bzmag-fast-b1.json` (early NS16), `V:/_TEMP_/bzmag-fast-ns16.json`
(final FAST), `V:/_TEMP_/bzmag-release-ns16.json` (final RELEASE).
Host: Ryzen 7 5800X, Godot 4.7.2. Summed stage durations are not wall clock
(stages run serially under the checkout lock, so summed ≈ wall minus
runner overhead).

## FAST final (18 PASS, summed 1020.8 s, CPU 728.4 s)

| Stage | Wall s | CPU s | Class |
|---|---:|---:|---|
| playtest-assets | 211.8 | 93.0 | wait/service-bound (validator service polls + many short engine starts; PS-wrapper CPU excludes Godot children) |
| merge-ui | 190.8 | 179.0 | compute-bound Godot oracle |
| semantic-merge | 142.2 | 135.8 | compute-bound |
| draft-safety | 132.5 | 119.1 | compute-bound |
| object-merge | 73.5 | 67.8 | compute-bound |
| decoder-fuzz | 57.8 | 0.6 | child-engine-bound (PS CPU excludes the fuzz Godot process) |
| t81-open-cancel | 57.0 | 54.1 | compute-bound |
| autosave-store | 53.8 | 3.6 | child-engine-bound |
| conflict-recovery | 29.5 | 26.9 | compute-bound |
| run-hygiene | 23.9 | 6.9 | filesystem-scan-bound |
| t80-close-guard / mask-continuity / t81-focus-loss | 13.6 / 13.4 / 12.7 | ~11 each | compute-bound |
| acceptance-verdict / t80-texture-thumb-cache / t81-asset-truth / bzn-layouts / external-change | 2.1 / 2.0 / 2.0 / 1.4 / 0.9 | small | negligible |

Early-to-final FAST summed: 1151.3 s -> 1020.8 s (-11%), same 18 stages,
same witnesses; variance is host load (merge/preview timings moved ±10%
run-to-run in the C3 measurements).

## RELEASE final (34 PASS, summed 1599.6 s)

Top costs: merge-ui 244.3 s, playtest-assets 221.4 s, semantic-merge
145.4 s, draft-safety 120.9 s, terrain-workflow (GPU) 111.4 s,
workspace-dock (GPU) 103.3 s, object-merge 74.7 s, compatibility-truth
73.8 s, perf-and-ui-battery (GPU) 61.1 s. No stage exceeded half its
explicit cap at the restored 480000 ms budget (B2).

## Attribution conclusions (for the parked T-128 decision)

1. **Fixture preparation / engine starts** dominate the PS-wrapper stages
   (`playtest-assets`, `decoder-fuzz`, `autosave-store`: ~324 s combined
   wall in FAST-final with <100 s attributed PS CPU). Reusing one engine
   process is already done inside playtest-assets (validator service);
   the remaining cost is per-subject engine validation work, not staging.
2. **Compute** dominates the Godot-oracle stages (merge family +
   draft-safety ≈ 550 s of FAST-final). C2/C3 removed the only proven
   redundant copies; the rest is real oracle work over 1M-sample fixtures.
3. **Environment scanning** is minor: run-hygiene 23.9 s, bzn-layouts
   1.4 s, acceptance-verdict 2.1 s.
4. No witness reduction is proposed by this ticket. The T-128 operator
   choice (accept the floor / authorize a named reduction / fund a
   redesign) stays exactly as parked; this attribution only prices each
   option: a 180 s FAST target would require removing ~840 s of mandatory
   witness work, which no measured redundancy in the current tree covers.
