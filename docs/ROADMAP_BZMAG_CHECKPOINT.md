# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-12-12 (NS14/T-194: handoff 79 intake, Wave A audit integrity, Wave E test
maturity; this file is the one authoritative current-state source — older sections below and
in `docs/EVIDENCE.md` are the historical record, never current truth by inheritance).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability
matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV:
`docs/ROADMAP_BZMAG_METRICS.csv`; current wave ledger: `docs/NIGHT_SHIFT_15_LEDGER.md`;
project audit contract: `.audapack/audit.json`.

## Live state

<!-- bzmag.release-certificate:{"sourceRevision":"c08c87ddd523899d0fef380ba70634d2e3292a9a","buildRevision":"c08c87d-b0c214f593b2-clean-7fee66db83f0","sourceDigest":"b0c214f593b20e1f4f884b84a525e80c01298803111305a5ef92386ad6e9f895","artifactDigest":"7fee66db83f0065ae5051815f5c40128f297b1765501962001215388e2bd7bca","pckSha256":"ce18b88fcfddc7e9ef38c1482d228e6e57dfd5652b9ba69cc2378c343a867775","exeSha256":"ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b","helpersDigest":"84e0a361a999e117480afc8d7dba2bd69ebb73821d36cbb36c7274967f4e787f","passCount":"34","runId":"bzmag-accept-33549e41351a4642a5b9cb13fa638e2a","masterLogSha256":"DF05F18C3CC62A3E6889BC653B78FB6745D78CDCCF5863AC31B184E73B31FD41","uncertifiedDelta":["app/core/map_document.gd","app/core/semantic_merge.gd","app/editor.gd","app/render/terrain_view.gd","app/render/top_view.gd","app/tests/env_and_mission.gd","app/tests/unified_layers.gd","app/tests/workspace_dock.gd","tools/Acceptance-Graphics.ps1","tools/Acceptance-Verdict.ps1","tools/RecoveryStore.ps1","tools/Test-Acceptance.ps1","tools/Test-AcceptanceGraphics.ps1","tools/Test-AcceptanceVerdict.ps1","tools/Test-RecoveryStore.ps1","tools/Test-ReleaseCheckpoint.ps1","tools/Test-ReleaseIdentity-Fixtures.ps1","tools/Test-ReleaseIdentity.ps1","tools/Update-ReleaseCheckpoint.ps1"]} -->
<!-- bzmag.generated-current-state:begin -->
- **Latest source revision:** generated from git at validation time (HEAD begins 7683034).
  **Latest certified implementation revision:** c08c87d (c08c87ddd523899d0fef380ba70634d2e3292a9a).
  **Certified artifact:** c08c87d-b0c214f593b2-clean-7fee66db83f0 — sourceDigest
  b0c214f593b20e1f4f884b84a525e80c01298803111305a5ef92386ad6e9f895, artifactDigest
  7fee66db83f0065ae5051815f5c40128f297b1765501962001215388e2bd7bca, PCK
  ce18b88fcfddc7e9ef38c1482d228e6e57dfd5652b9ba69cc2378c343a867775, EXE
  ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b, helpers
  84e0a361a999e117480afc8d7dba2bd69ebb73821d36cbb36c7274967f4e787f (see BZ_MAP_MAG.release.json,
  bzmag.release-pointer/2).
  **Uncertified implementation delta past the certificate:** `app/core/map_document.gd`, `app/core/semantic_merge.gd`, `app/editor.gd`, `app/render/terrain_view.gd`, `app/render/top_view.gd`, `app/tests/env_and_mission.gd`, `app/tests/unified_layers.gd`, `app/tests/workspace_dock.gd`, `tools/Acceptance-Graphics.ps1`, `tools/Acceptance-Verdict.ps1`, `tools/RecoveryStore.ps1`, `tools/Test-Acceptance.ps1`, `tools/Test-AcceptanceGraphics.ps1`, `tools/Test-AcceptanceVerdict.ps1`, `tools/Test-RecoveryStore.ps1`, `tools/Test-ReleaseCheckpoint.ps1`, `tools/Test-ReleaseIdentity-Fixtures.ps1`, `tools/Test-ReleaseIdentity.ps1`, `tools/Update-ReleaseCheckpoint.ps1`.
<!-- bzmag.generated-current-state:end -->
- Product version stays `0.0.1`. Remote publication is `PUBLICATION_PENDING`: local DONE is
  not publication and must not be inferred from completion.
- Verification kinds in force: **SYNTHETIC_VERIFIED** at `e031245` (canonical RELEASE,
  PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2); **GPU_VERIFIED** at `e031245`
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

<!-- bzmag.generated-current-certificate:begin -->
- **Current certificate (c08c87d):** tools/Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 480000 on clean c08c87d →
  VERDICT=READY_FOR_RELEASE PASS=34 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2 (the two
  reason-coded opt-in GAME rows; nativeVerification.status=NOT_REQUESTED,
  syntheticReadiness.strictReleaseReady=true, artifact.verified=true, run
  bzmag-accept-33549e41351a4642a5b9cb13fa638e2a, master godot.log SHA-256
  DF05F18C3CC62A3E6889BC653B78FB6745D78CDCCF5863AC31B184E73B31FD41). Older certificates are superseded history;
  full records in docs/EVIDENCE.md.
<!-- bzmag.generated-current-certificate:end -->
- **NS14 additions (now certified at `e031245`):** durable decoder fuzz harness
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
