# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-12-12 (NS14/T-194: handoff 79 intake, Wave A audit integrity, Wave E test
maturity; this file is the one authoritative current-state source — older sections below and
in `docs/EVIDENCE.md` are the historical record, never current truth by inheritance).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability
matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV:
`docs/ROADMAP_BZMAG_METRICS.csv`; current wave ledger: `docs/NIGHT_SHIFT_15_LEDGER.md`;
project audit contract: `.audapack/audit.json`.

## Live state

<!-- bzmag.release-certificate:{"sourceRevision":"1febb257dc0688f32e75e5c14da2f0d78598b9b1","buildRevision":"1febb25-f308033af859-clean-f0938d71180a","sourceDigest":"f308033af859c0e95f6e8a1b405014415827980d3faa24f2c5c149eacde33f17","artifactDigest":"f0938d71180ab35ae5fad235f9d175186ea2cf75d7a9215172a9a329c977b56c","pckSha256":"a13846419b60a1592ff5a8c45d176b9f6f77c880603261a73419372973f4a063","exeSha256":"ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b","helpersDigest":"455036ae71a618d590a585fc49000fd5f5e7d8a38449d9ef59fa19239992b790","passCount":"34","runId":"bzmag-accept-b5dc3e177a8d40e2a20bf0228753d5c5","masterLogSha256":"2B31D7E68FC3EE9333838340371B60DC7F71A5986EEDDF1652C656AB6346E8AB","uncertifiedDelta":[]} -->
- Branch `main`. **Latest source revision:** generated from git at validation time (HEAD begins `1febb25`).
  **Latest certified implementation revision:** `1febb25` (`1febb257dc0688f32e75e5c14da2f0d78598b9b1`).
  **Certified artifact:** `1febb25-f308033af859-clean-f0938d71180a` — sourceDigest
  `f308033af859c0e95f6e8a1b405014415827980d3faa24f2c5c149eacde33f17`, artifactDigest
  `f0938d71180ab35ae5fad235f9d175186ea2cf75d7a9215172a9a329c977b56c`, PCK
  `a13846419b60a1592ff5a8c45d176b9f6f77c880603261a73419372973f4a063`, EXE
  `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`, helpers
  `455036ae71a618d590a585fc49000fd5f5e7d8a38449d9ef59fa19239992b790` (see
  `BZ_MAP_MAG.release.json`, `bzmag.release-pointer/2`).
  **Uncertified implementation delta past the certificate:** none — HEAD implementation equals the certified tree.
  Prior certificates `be9d389` (artifact `be9d389-f308033af859-clean-f0938d71180a`, PASS=34),
  `4ceedfa` (artifact `4ceedfa-3ef7b815c6ee-clean-ca61acbc4305`, PASS=32)
  and `b9ee7f3` (artifact `b9ee7f3-3ef7b815c6ee-clean-08f4c927796d`) are superseded
  as current truth and kept as history. Any further source change needs its own
  rebuild + canonical RELEASE.
- Product version stays `0.0.1`. Remote publication is `PUBLICATION_PENDING`: local DONE is
  not publication and must not be inferred from completion.
- Verification kinds in force: **SYNTHETIC_VERIFIED** at `1febb25` (canonical RELEASE,
  PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2); **GPU_VERIFIED** at `1febb25`
  (gpu-merge-metrics stage PASS in that certificate); **NATIVE_NOT_RUN** for every tree since —
  no Battlezone process is launched without explicit opt-in; **AUDIT_INCOMPLETE** for SAIPEN
  protocol history (`PARTIAL_ACCEPTED`, sealed segment `.saipen/logs/LOG-002.md` genuinely
  absent — see NS14 ledger A2), while the project audit contract `.audapack/audit.json` is
  complete on its own terms. These five statements are independent; none implies another.
- Recent history, newest first:
  - T-88 (`0d4275a` and the two fix commits `7566396`/`0d4275a`'s parents): one machine-wide game
    slot for acceptance, standalone Playtest and the TileTexture witness with delegation-aware
    nesting; lock token identity, fail-closed liveness, no delete race, junction keys; cleanup tools
    refuse foreign live owners; `build-manifest/4` separates source, environment and artifact
    identity; `artifact.verified` gates RELEASE.
  - T-87 `2a96cba`: E-134 provenance finding closed as an immutable historical artifact
    (`finding_invalidated`), sealed bytes unchanged.
  - T-84..T-86: concurrent acceptance refusal, named holders, per-checkout lock identity, paired
    slot release, foreign-holder naming.
  - T-83: budgeted asynchronous 2D Top View repaint, with drain paths for tests.
  - T-82 `d7c94f2`: RELEASE + GPU + GAME 27/27 READY_FOR_RELEASE, TileTexture witness PASS,
    SRC-036 55/55 VERIFIED.
  - T-80 `42dc294` and earlier: the Waves A–I feature baseline (release-verified at the time).
- T-81 remains `BLOCKED` on an external authority gate, not on product work: its requested behavior
  was delivered through T-82, but `inherited_verified` closure needs committed release evidence
  naming the implementation source and the installed runtime offers no local path to mint it. The
  scope is verified; the administrative closure is not fabricated.

## Verification snapshot

- **Current certificate (`1febb25`, NS15 Wave J):** `tools/Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 600000` on clean `1febb25` →
  `VERDICT=READY_FOR_RELEASE PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2` (the two
  reason-coded opt-in GAME rows; `nativeVerification.status=NOT_REQUESTED`,
  `syntheticReadiness.strictReleaseReady=true`, `artifact.verified=true`, run
  `bzmag-accept-b5dc3e177a8d40e2a20bf0228753d5c5`, master `godot.log` SHA-256
  `2B31D7E68FC3EE9333838340371B60DC7F71A5986EEDDF1652C656AB6346E8AB`). The same artifact
  also certifies `READY_FOR_RELEASE` without `-WithGpu` (run
  `bzmag-accept-782489171c13433188175544f4cd3e4b`, master
  `3D55EDBF48CF7377AD0AB88A474A9C660F9E7D1643115F86E2E7A221F1D65899`). Prior certificates
  `be9d389`, `4ceedfa` and `b9ee7f3` are superseded history; full records in
  `docs/EVIDENCE.md` T-193, T-202, T-206, T-211 and T-214 entries.
- **NS14 additions (now certified at `1febb25`):** durable decoder fuzz harness
  (`app/tests/decoder_fuzz.gd`, `tools/Test-DecoderFuzz.ps1`; seed 20261212 × 300/target =
  1,800 mutants, zero SCRIPT ERROR, log SHA-256
  `5142ab88c252c0dd36c6775a7b43b4c41b8247562210f96e321a045dcb03a159`) and false-green guards
  on the secondary PowerShell entrypoints (`Test-RecoveryBundle`, `Test-RecoveryStore`,
  `Start-Playtest` validator path). Performance taxonomy and hotspot profiling are tracked
  as T-199; the 216 s figure is the historical Playtest Assets stage floor, never the FAST
  suite duration (T-146: FAST wall 1084.8→1004.2 s).
- **Historical (superseded as current truth, kept as record): T-88 canonical release:** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -IncludeGame -RequireGame -StageTimeoutMs 480000` on clean `0d4275a` →
  `VERDICT=READY_FOR_RELEASE PASS=27 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`, run
  `V:/_TEMP_/bzmag-accept-07f275640d8d42c48723527c6d3a0db8`, master `godot.log` SHA-256
  `550f848c47fd5f5f4011d01f4a3b33c83dba9e148cf3b52b32d588bc4ae5bfa4`.
  - Artifact `0d4275a-3b388f6f38ac-clean`, `build-manifest/4`: `sourceDigest 3b388f6f38ac…`,
    `pckSha256 b356b1f74809f4d7…`, `exeSha256 ae29b51b12e607fe…`, `helpersDigest 1665923a4980…`,
    `artifact.verified=true` in the acceptance report.
  - Real BZCC 2.0.185 `game-playtest` PASS: `Battlezone 2026-11-29 08.30.34.3328.log` SHA-256
    `47a98447811458f34fd793c915fd642da6ad513b5fefc530b6f169bc93721e6f`, `colorLayerRgb=FF8080` at
    sample `102600`, `reachedRun=True`, `normalExit=True`, zero `SAVEGAME CORRUPT`,
    `System shutdown normally`.
  - `tile-texture-playtest` PASS: control reproducibility 0.09 %, painted 0.02 % inside the 3.00 %
    ceiling, painted change 46.75 % against the 6.00 % requirement.
  - `build-integrity` PASS runs the packaged `Start-Playtest.ps1 -ValidateOnly` without `-Godot`.
- **Concurrency evidence:** `tools/Test-AcceptanceLock.ps1` `FAILURES: 0`
  (`V:/_TEMP_/t88-evidence/lock-oracle.log` SHA-256
  `9aaa415bf30f837312d689d2edd2f96e894430b177912d4207c85004e0dfc658`), including five independent
  process contenders, live-delete refusal, token release, junction keys, orphaned-game slot,
  repeated delegation, and cleanup refusal. RED comparison against the T-87 module is recorded in
  `V:/_TEMP_/t88-lock-red/{red,green}.log`.
- **PCK identity:** main-tree warm exports are byte-identical; a worktree and a cold re-import
  differ only in two exported scenes' `node_ids`. Equal source does not imply equal PCK bytes; the
  manifest and acceptance report carry the three identities separately, and RELEASE requires the
  exact artifact.

## Honest open gaps

- **Conformance red that needs the operator:** `saipen validate` still reports the pre-mechanization
  provenance finding on `E-134` (`.saipen/logs/LOG-001.md:135`). T-87 closed it as an immutable
  historical artifact; repair would need an operator-carrier Decision B capsule or rewriting sealed
  history. `saipen recover` is CLEAN. DONE does not equal CONFORMANCE_PASS.
- **SAIPEN runtime home:** `.saipen/STATE.md` names
  `C:/ProgramData/SAI/SAIPEN/runtime/4826b5d10ff7a0ba`, which no longer exists; the installed runtime
  directories are `c0aa5c18ae6c1320`/`cca796768e359782` and the launcher used
  `C:/Users/vacster/AppData/Local/saipen/scheduled-source`. The route works, the pinned home is
  stale; rebinding is an engine-side decision, not product code.
- **Cross-account slot:** both locks live in `C:\ProgramData\BZ_MAP_MAG` with a `BUILTIN\Users:Modify`
  inheriting ACE, and same-account process races are proven. A literal second Windows account was not
  available to execute the end-to-end case.
- **PCK reproducibility:** not achievable without normalizing engine scene state after export; the
  release is bound to the tested artifact instead. A pck hash is never transferred between builds.
- **Desktop-only interaction** (OS close button, Alt+Tab during every gesture, DPI/monitor changes,
  dock layout drift) is covered headlessly (`t82-dock-matrix`, `object_gestures`, focus-loss oracles)
  but not yet by a real multi-monitor desktop pass.
- **Native parity gaps** stay documented in `docs/EDITOR_PARITY.md`: `vrv_sndpoint` from scratch and
  VRV runtime sound playback, non-`1YKS` SKY/weather chunks (read-only), arbitrary unverified BZN
  classes, Pitch/Roll/Scale serialization, external map change detection and three-way merge,
  Playtest hot reload.
- **Suite cost:** a full RELEASE run still takes ~10–15 minutes and stages ~3.8 GiB; caching and
  footprint reduction remain an engineering opportunity, not a correctness gap.
- **Protected assets untouched:** `.recovery/`, `.saipen/` (mutated only through the CLI),
  `build/object-preview/`, `build/terrain_oracle.exe`, `map_references/`, the installed BZ2R game
  and the VRV checkout.
