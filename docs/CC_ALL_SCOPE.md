# Objective `cc all` — NS25 / T-275 final state

This checkout closed **Night Shift 25 (T-275)** and handoff
`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-92.md` (SHA-256
`0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838`).

## Certificate

- **Certified implementation:** `9bf6794573ca8c78e98ba5e29e326a812b2ae2bf`
  (`0bac582` feature, `c95381d` docs intake/ledger, `15c33b3`/`5792c31`
  build tooling + uid sidecars, `628b4f4` portable profile/path fix,
  `9bf6794` tile witness .NET reference fix).
- **Artifact:** `9bf6794-a86032f8bf5c-clean-8b7f31920181` (pointer
  `BZ_MAP_MAG.release.json`, manifest `BZ_MAP_MAG.manifest.json`, release copy
  under `build/releases/9bf6794-a86032f8bf5c-clean-8b7f31920181/`).
- **Canonical RELEASE (GPU + mandatory GAME):**
  `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu -IncludeGame -RequireGame -StageTimeoutMs 480000`
  on clean `9bf6794` -> `VERDICT=READY_FOR_RELEASE, PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`,
  run `bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0`, master `godot.log`
  SHA-256 `398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2`,
  summed PASS 2094.4 s.
- **Native verification:** `nativeVerification.status=PASS`; real Battlezone
  2.0.185 launched the same self-contained exported map (Node Graph v2 Bake +
  Shader Graph) in Stock, VRV and custom Workshop mod `custom:ws-1603658658`
  (MISSION/RUN reached, normal shutdown, zero `SAVEGAME CORRUPT`). VSR was not
  launchable: installed Workshop profile missing dependency `3627212766`;
  VRV updated Workshop DLL signatures (2026-12-17) are not claimed — the
  witness places verified Stock `LuaMission.dll` beside the map using VRV's
  explicit inheritance rule.
- **Stage inventory:** FAST 24, INTEGRATION 13, PERFORMANCE 4, GUI 7, GAME 3 =
  51 known identities. Ledger: `docs/NIGHT_SHIFT_25_LEDGER.md`; work state:
  `docs/WORK_REGISTER.json`; summary: `docs/acceptance-summary.json`; GAME
  evidence: `docs/ns25_native_game_evidence.json`; performance comparison:
  `docs/ns25_performance_comparison.json`; certificate evidence: `docs/EVIDENCE.md`
  (`### T-275`).
- **Quality evidence artifact:** `docs/ns25_quality_evidence.json` (readable
  report `docs/NS25_QUALITY_EVIDENCE.md`) records root-cause research,
  alternative evaluation, behavioral verification and refinement with narrow
  base-vs-fixed reproduction logs under `docs/acceptance-evidence/ns25-quality/`.
  Pre-fix `5e26a83` failed 3 checks; fixed `9bf6794` tree passed all; direct
  stage rerun log hashes match canonical stage logs.

## Scope implemented

- **A Native compatibility:** export closure of user ODF/mesh/material/texture/
  sound/DLL/Lua assets; relative portable `.bzmag` paths preserving legacy
  absolute spelling; full-map Shader Graph Bake; WAT invalid-height refusal and
  line-surgical TRN; weight-lane export verification; real GAME witness across
  Stock/VRV/custom mod; honest VSR/VRV boundaries.
- **B Desktop UX:** dock floating focus/screen tracking, debounced geometry
  persistence and quit save, dialog fit/autowrap, DPI-aware defaults, human
  recovery labels/count, guarded Undo/Redo + shortcuts, water/native
  tool-switch settlement, multi-monitor clamp.
- **C Performance:** owned-preview single-pass diff admission (Shader 512 m
  total 2440.5 -> 2183.0 ms, admission 1405.1 -> 1191.4 ms; raw logs
  committed), cooperative cancel token in
  Node/Shader evaluators with bounded one-worker coalescing, 4096 m map/edit
  metrics, RSS/CPU/VRAM telemetry, 100-cycle soak.
- **D Architecture:** `DocumentCheckpoint` (fixes weight-lane dirty tracking),
  `HistoryClassifier` (domain/unknown refusal), `MapDocument._reset_session_state`,
  no mass rewrite.
- **E Automation:** `Acceptance-Lock.ps1` PowerShell 7 DateTime UTC fix for
  nested game-slot delegation; new FAST/INTEGRATION/PERFORMANCE/GUI/GAME
  stages and focused oracles.

## Fast deterministic checks (non-mutating)

```bash
node docs/verify_final_state.mjs
# -> FINAL_STATE_OK cert=9bf6794 artifact=9bf6794-a86032f8bf5c-clean-8b7f31920181 ...

pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-ReleaseIdentity.ps1
# -> CERTIFICATE_IDENTITY_VALID; IMPLEMENTATION_EQUIVALENT after docs-only records

pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-AcceptanceVerdict.ps1
# -> 157 assertions, FAILURES: 0

pwsh -NoProfile -ExecutionPolicy Bypass -File tools/Test-RunHygiene.ps1
# -> PASS (17 byte-bound handoff sidecars)
```

On this host use `pwsh` (PowerShell 7); the `py -3.11` launcher points at a
missing SAIPEN Python path, while `C:\Users\vacster\AppData\Local\Programs\Python\Python314\python.exe`
and `Python311\python.exe` are present.

## Residual boundaries

- VSR real launch unavailable: installed VSR Workshop profile missing dependency
  `3627212766`; recorded as `SKIPPED_WITH_REASON`, never claimed.
- VRV updated Workshop DLL binaries (2026-12-17) do not match the old
  maintained signature table or installed `vrv-build-manifest.json`; witness
  uses verified Stock `LuaMission.dll` explicit inheritance and claims no
  updated-binary signature.
- Physical OS DPI 125/150/200% could not be measured on this 96-DPI host;
  real multi-monitor (3×1920×1080) is exercised and content-scale/font matrices
  cover layout behavior.
- Remote publication: `PUBLICATION_PENDING` (no remote push/tag).
