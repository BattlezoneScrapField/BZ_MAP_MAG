# NS19 Waves D–L dispositions (2026-12-14)

Wave D (FAST acceleration): target 180 s stands as an objective, never a
witness cut. The summed FAST duration is 778.7 s (NS18 certified);
216 s is the historical playtest-assets stage floor (see
PERFORMANCE_METRICS taxonomy), never the suite. This shift adds no
parallel route: a safe acceleration route requires a full witness-
inventory comparison against the canonical route, and the tree-CPU
instrumentation landed this shift (Wave C2) is the measurement basis
that route needs. No stage was parallelized, no witness removed, no
game-slot ownership touched. The 180 s objective remains on parked
T-128 (operator decision a/b/c unchanged).

Wave F (native object authoring): maturity vocabulary is now applied
per class in docs/COMPATIBILITY_MATRIX.md terms (read/clone-only,
writer + binary-diff + engine-load verified classes, wingman
synthetic-verified with engineLoad NOT_RUN). T-258's searched corpus
and negative result stand as recorded (no second genuine Factory
record in the authorized corpus; pointer-word semantics unresolved);
the identical census is not rerun this shift. ObjectSpawn/WpnPower
remain 0 genuine records (NS17 census, unchanged) — discovery stays
DISCOVERED-at-best with no synthesized records. Turret builders
(`ibgtow`/`ibgtoww1`) already carry BINARY_DIFF_VERIFIED +
ENGINE_LOAD_VERIFIED (1192-only, engineLoad witnessed NS15); no new
turret claim is made. Sound Point creation from scratch has no
genuine-record evidence and stays unwritten rather than invented.

Wave G (environment/terrain): SKY field inventory stands at 8
writable `1YKS` fields with individual round-trip witnesses
(docs/NS16_SKY_FIELDS.md); the other 11 chunks stay READ_ONLY and
byte-preserved. No new isolating chunk pair was sought by repeating
the exhausted NS17 census; admission precondition (genuine pair or
engine-side witness) unchanged. Water remains the separate WAT
pipeline; approximate-preview vs engine boundary stays labeled in the
compatibility matrix.

Wave H (Node Studio/layers): witnessed this shift through the
beginner journey (Examples chain → preview → bake is exactly one Undo
step, preview cleared) plus the standing suites (node_onboarding 20
checks, node_studio_ux, unified_layers 81, shape_layers 66,
layer_history). Tier A `OutputShaderPreview` classification is
EDITOR_ONLY in export_effects_report and muted/preview-only layers
never alter native TER exports -- that boundary is witnessed in
unified_layers (pre-NS19), NOT by the journey, which asserts no Tier A
claim. Solo/grouping/mask/undo semantics are covered by the standing
suites; empty-result states (invalid scale named exactly) stay
witnessed in node_onboarding.

Wave I (recovery): isolated oracles stand (Test-RecoveryStorage 41,
Test-RecoveryStore 92, Test-RecoveryBundle 105 throw/check sites);
no live recovery data was touched to make any test green. T-120 live
migration authority remains parked independently; COMPLETE is never
reported with absent dependencies.

Wave J (Rust-first): candidates weighed against measured hotspots.
The dominant costs are GDScript whole-array lanes (merge compose:
~5-12 ms/call at 256x256 on a loaded host, variant deltas inside
variance envelopes) and PowerShell orchestration. rust-anything's
bridges cover TS/Python/C/Go/Ruby/Java/Kotlin/PHP/C#/PowerShell/
Swift — no GDScript bridge exists, so the editor-inline candidates
(binary decoding, sparse merge, procedural compute) cannot be
admitted through the maintained dependency without hand-rolled FFI
the policy does not sanction unmeasured. The one native computational
component already in-tree is the C++ terrain oracle
(tools/terrain_oracle.cpp via Build-TerrainOracle.ps1). No-admission
decision for NS19: no measured hotspot clears the FFI+packaging cost
with exact-parity fixtures; re-entry requires a quiet-host profile
showing a GDScript lane dominating stage wall. Fallback/rollback is
the untouched GDScript path (no migration started, nothing to roll
back).

Wave L (evidence): durable records added this shift —
Test-SourceDigest (A3), Test-BuildProvenance (A2), Test-MergeAB +
merge_ab_bench (C3), stall-calibration stage (C1), beginner-journey
stage (E), PERFORMANCE_METRICS NS19 sections, and this file. The
T-259 V:/_TEMP_ bench is replaced by the committed harness; transient
run logs stay external with hashes in docs/EVIDENCE.md at
certification.
