# BZ_MAP_MAG roadmap checkpoint

Updated: 2026-12-16 (NS23/T-273 procedural authoring, unified layers and responsive editor;
generated sections below are
the one authoritative current-state source — older prose is labeled history and never current
truth by inheritance).
Long form: `docs/ROADMAP_BZMAG_EXECUTION.md`; evidence ledger: `docs/EVIDENCE.md`; capability
matrix: `docs/LAYER_CAPABILITY_MATRIX.md`; parity ledger: `docs/EDITOR_PARITY.md`; metrics CSV:
`docs/ROADMAP_BZMAG_METRICS.csv`; current wave ledger: `docs/NIGHT_SHIFT_23_LEDGER.md`;
project audit contract: `.audapack/audit.json`.

## Live state

<!-- bzmag.release-certificate:{"sourceRevision":"7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e","buildRevision":"7b6ee88-aa6a88915d80-clean-6c6ce0e485a9","sourceDigest":"aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c","artifactDigest":"6c6ce0e485a9a1cf794139491d0d5661d532b966e1c9747b1db2f27cecf6e7d7","pckSha256":"8be3080f6f19231e88f37816151a7b446677310781585a9563a0911ffc506a99","exeSha256":"ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b","helpersDigest":"0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea","passCount":"42","runId":"bzmag-accept-969ab4d79ecb4117a16cf43b2ef8dff6","masterLogSha256":"FC7F30DA84C1D7256ADF49D0CCD3C1299203CA262C3E83E8BC952BC71ADD150C","uncertifiedDelta":[]} -->
<!-- bzmag.generated-current-state:begin -->
- **Latest source revision:** generated from git at validation time (HEAD begins 7b6ee88).
  **Latest certified implementation revision:** 7b6ee88 (7b6ee8825b5eb4bfbaeacae0e30642ec7095c09e).
  **Certified artifact:** 7b6ee88-aa6a88915d80-clean-6c6ce0e485a9 — sourceDigest
  aa6a88915d8099536a0b55e90772a3668884d7f743834551575aa93f22515f3c, artifactDigest
  6c6ce0e485a9a1cf794139491d0d5661d532b966e1c9747b1db2f27cecf6e7d7, PCK
  8be3080f6f19231e88f37816151a7b446677310781585a9563a0911ffc506a99, EXE
  ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b, helpers
  0ed257296d5adf60fa5a368afa27ce8d294ab549ab60db03a159251b9a8991ea (see BZ_MAP_MAG.release.json,
  bzmag.release-pointer/2).
  **Uncertified implementation delta past the certificate:** none — HEAD implementation equals the certified tree.
<!-- bzmag.generated-current-state:end -->
- Product version stays `0.0.1`. Remote publication is `PUBLICATION_PENDING`: local DONE is
  not publication and must not be inferred from completion.
- Verification kinds (historical certificate context, explicitly dated): the `e031245`
  certificate was **SYNTHETIC_VERIFIED** + **GPU_VERIFIED** (canonical RELEASE, PASS=34
  FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2) — superseded by the generated certificate above,
  which is the current truth. **NATIVE_NOT_RUN** for every tree since — no Battlezone
  process is launched without explicit opt-in; **AUDIT_INCOMPLETE** for SAIPEN protocol
  history (`PARTIAL_ACCEPTED`, sealed segment `.saipen/logs/LOG-002.md` genuinely absent —
  see NS14 ledger A2), while the project audit contract `.audapack/audit.json` is complete
  on its own terms. These statements are independent; none implies another.
- Recent history, newest first:
  - NS22 (T-272, `b8d56ed` + records): production launcher single-decision identity and exact
    artifact equivalence; background autosave from an immutable snapshot (heavy map UI block
    19.4 s -> 0.34 s); budgeted terrain dirty-region queues with stroke-parity witnesses;
    floating-panel focus policy and active-monitor refresh selection; sculpt preview ownership,
    Undo under previews, shader bake consumption, Node Studio real swatch and stale guards.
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
- **Current certificate (7b6ee88):** tools/Test-Acceptance.ps1 -Level RELEASE
  -WithGpu -StageTimeoutMs 480000 on clean 7b6ee88 →
  VERDICT=READY_FOR_RELEASE PASS=42 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=2 (the reason-coded
  opt-in GAME rows; nativeVerification.status=NOT_REQUESTED,
  syntheticReadiness.strictReleaseReady=true, artifact.verified=true, run
  bzmag-accept-969ab4d79ecb4117a16cf43b2ef8dff6, master godot.log SHA-256
  FC7F30DA84C1D7256ADF49D0CCD3C1299203CA262C3E83E8BC952BC71ADD150C). Older certificates are superseded history;
  full records in docs/EVIDENCE.md.
<!-- bzmag.generated-current-certificate:end -->
- **Historical NS14 additions (certified at `e031245`, superseded as current truth):** durable decoder fuzz harness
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
- **SAIPEN runtime home (NS19, live fact):** `.saipen/STATE.md` names
  `V:/___VAC/__K/__CODE/_AI_STUFF_AGENTIC/_SAIPEN` and the launcher path resolves there;
  `saipen continue --json` reports that same home as authoritative. The former
  `C:/ProgramData/SAI/SAIPEN/runtime/4826b5d10ff7a0ba` pin (and the
  `c0aa5c18ae6c1320`/`cca796768e359782` runtime directories) are historical prose
  from earlier shifts, kept here only as history — they describe no live route.
  The 216 s figure above remains the historical Playtest Assets stage floor,
  never the FAST suite duration (NS19 Wave D restates the same taxonomy).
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
