# NS25 / T-275 Quality Evidence

This artifact records the four quality obligations for the `cc all` closure of
Night Shift 25 (handoff `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-92.md`, SHA-256
`0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838`):

- **Root-cause research:** mechanisms were traced to source and reproduced on
  base `5e26a83`, then re-run on fixed `9bf6794`.
- **Alternative evaluation:** options were compared against measured costs and
  portability constraints before implementation choices.
- **Behavioral verification:** canonical GPU+mandatory-GAME RELEASE, direct
  narrow reruns, real Battlezone launches and performance witnesses.
- **Refinement:** independent review findings and failed acceptance attempts
  were repaired, re-tested and recorded before certification.

Machine-readable copy: `docs/ns25_quality_evidence.json`.
Committed raw narrow evidence: `docs/acceptance-evidence/ns25-quality/`.

## Root-cause research

| Defect | Mechanism found | Mechanism of fix | Witness |
|---|---|---|---|
| Weight/blend edits reported clean | `editor.gd` `has_unsaved_changes()` compared the 28-field mirror and omitted `terrain.weight_edits` | `DocumentCheckpoint` captures/compares persisted state including weight lanes; editor delegates | narrow pre-fix `FAIL: weight-only edit marks editor dirty`; fixed PASS |
| Shader Bake covered only preview region | `bake_to_native_ter()` baked the `eval_radius_m` preview (4096 samples on Brave) and muted the layer | `_prepare_full_map_bake_preview()` evaluates full terrain dimensions before `bake_preview`; Solo refused | pre-fix `4096/1048576` + far-corner FAIL; fixed `1048576/1048576` + far-corner PASS |
| WAT dropped valid mixed-height edits | `Water.encode()` looped `height_layers()` which skipped invalid keys | strict validation in `height_layers()` + `height_layers_error()`; invalid request returns empty | `app/tests/ns25_architecture.gd` section 5 |
| TRN rewrite disturbed unrelated bytes | rewrite normalized CRLF to LF and rebuilt all lines | `Snapshots._rewrite_trn_textures()` line-surgical patch preserving line endings/comments/unknown lines | `ns25_architecture.gd` section 6 |
| Export missed user assets | `export_native()` copied package only; no transitive dependency plan | `ExportAssets.plan()` user-only transitive closure + strict refusal + copy/hash/rollback verification | `ns25_export.gd` custom ODF closure, broken closure, relocation |
| Reopen retained stale state | `MapDocument.open()` did not clear shader layers/UIDs/undo/preview/mask/gesture | `_reset_session_state()` + explicit shader state reset | `ns25_architecture.gd` section 4 |
| Tool switch could leave active water gesture | `finish_stroke()` could clear `paint_view` before `leave_water_paint()` | call `finish_stroke()` only when water is inactive; leave water finalization to `leave_water_paint()` | `ns25_desktop_ux.gd` sections 4/4b |
| Floating dock focus/geometry lost | focus/screen helpers looked only at main window; rect changes not persisted | scan `dock_layout.floating_windows`; debounced auto-save + terminate save | `ns25_desktop_ux.gd` sections 1/6; real `t82_focus_desktop` PASS |
| PowerShell 7 DateTime lock liveness | `ConvertFrom-Json` returns `DateTime`; `[string]` lost UTC/RoundtripKind, misreading live lock age | handle `DateTime` directly, normalize with `.ToUniversalTime().ToString('o')` in `Acceptance-Lock.ps1` | full RELEASE with mandatory GAME nested profiles PASS |
| Tile witness failed before launch | `Add-Type -ReferencedAssemblies System.Drawing` lacked .NET threading/GDI+ private refs under PowerShell 7 | explicit `System.Threading.Thread`, `System.Drawing.Common/Primitives`, `System.Private.Windows.GdiPlus/Core` in `Test-TileTextureGame.ps1` | commit `9bf6794`; tile witness PASS 1.69% / 0.18% / 47.56% |

## Narrow reproduction (base vs fixed)

Script: `docs/acceptance-evidence/ns25-quality/narrow_repro.gd`
(SHA-256 `c8a1569cb18887ccf408f1c563de907d71d6bc06192b6a1a9a8bc2f1bb9d5b75`).

Command shape:

```text
Godot_v4.7.2-stable_win64.exe --headless --path <tree>/app \
  --log-file <log> --script res://tests/ns25_narrow_repro.gd -- \
  <brave.bzn> <scratch>
```

| Tree | Exit | Failures | Result | Log / SHA-256 |
|---|---:|---:|---|---|
| base `5e26a83f0c8fdbd6039a3bf4fb3f9460b3eb025e` | 1 | 3 | `FAIL: weight-only edit marks editor dirty`; `FAIL: bake edits every map sample (4096/1048576)`; `FAIL: far corner sample is included in full-map bake` | `narrow-prefix.log` / `b1ec1f81f3ee1d1a1f523426cded16a1b9f8eaa6fa88e78c294953498aa6c629` |
| fixed `9bf6794` app tree (docs HEAD `c55e616`) | 0 | 0 | same checks PASS; `bake edits every map sample (1048576/1048576)` | `narrow-fixed.log` / `2f1ab40ba22002fc5a8310c4baa4385afc23304cb7501e7f726b371dc570a8c6` |

Direct narrow reruns on the current tree (not just canonical run logs):

| Oracle | Mode | Result | Log SHA-256 | Equals canonical stage log? |
|---|---|---|---|---|
| `ns25_architecture.gd` | headless | `NS25_ARCHITECTURE: PASS; FAILURES: 0` | `1f243315c4d99ae64162a3c57f89488a4ae667c25e0a3c5b1c242714f7f50cf1` | yes |
| `ns25_export.gd` | headless | `NS25_EXPORT: PASS; FAILURES: 0` | `c24f8082e335c9f1df16fa753b683ab061e82539c7caae6f1de3614912b29b25` | yes |
| `ns25_desktop_ux.gd` | real 1280x720 window | `NS25_DESKTOP_UX: PASS; FAILURES: 0` | `2ce2fa9c620c1fec8967059088b627f35873e0efbb77817b843af3e38a84b15e` | yes |

## Alternative evaluation

| Decision | Options compared | Chosen | Evidence / trade-off |
|---|---|---|---|
| Shader bake scope | preview-region bake; full map every preview; region preview + explicit full-map Bake | region preview + explicit full-map Bake | Preview stays 4096 samples; Bake evaluates 1,048,576 samples in 6022.8 ms and passes far-corner assertion |
| Preview admission | clear+restore+reapply; native/Rust evaluator bridge; owned-preview validation/diff | owned-preview diff fast path | No new cross-runtime dependency; 512 m median total 2440.5→2183.0 ms and admission 1405.1→1191.4 ms (ratios 0.894 / 0.848; raw logs committed) |
| Async stale work | queue and discard after finish; parallel workers; one bounded worker + coalescing + cancel token | one bounded worker + coalescing + cancel token | 12-request bursts: Shader coalesced 11, cancelled 1, bounded 1; Node coalesced 11, cancelled_jobs 1, stale 0, bounded 1 |
| Dirty tracking | extend 28-field mirror; serialize/hash every check; explicit checkpoint | `DocumentCheckpoint` | Removes mirror drift (weight lanes + UID counters) with one capture/compare authority |
| History classification | more branches in `MapDocument`; silent unknown discard; classifier + refusal | `HistoryClassifier` table + `is_known` refusal | `materials` vs `material` drift fixed; unknown `{}` refused without revision bump |
| Portability/export | copy whole mods; absolute linked roots; relative paths + user-only closure | relative paths + transitive closure with strict refusal | Relocated `.bzmag` exports standalone; missing/corrupt/packed/colliding user deps refuse; offline path warns |
| Floating dock layout | save on close only; defaults; debounced save + terminate save | debounced save + terminate save | Real-window debounce and restart test passes; crash-safe |
| PowerShell lock times | change lock JSON format; boundary conversion | boundary conversion | Keeps format compatibility; nested game-slot delegation works under PowerShell 7 |

Detailed measurements: `docs/ns25_performance_comparison.json` and
`docs/PERFORMANCE_METRICS.md`.

## Behavioral verification

- **Canonical RELEASE:** `tools/Test-Acceptance.ps1 -Level RELEASE -WithGpu
  -IncludeGame -RequireGame -StageTimeoutMs 480000` on clean `9bf6794`:
  `VERDICT=READY_FOR_RELEASE PASS=51 FAIL=0 TIMEOUT=0 BLOCKED=0 SKIPPED=0`,
  run `bzmag-accept-ecd67ade94014f5c9fa8e7b04c7d90f0`, master `godot.log`
  SHA-256 `398F12904163FB47FFC0027B9AF028B25C682434F68C7A754C8B04A22C9F97D2`;
  artifact `9bf6794-a86032f8bf5c-clean-8b7f31920181`, `artifact.verified=true`,
  `nativeVerification.status=PASS`, `strictReleaseReady=true`.
- **Native Battlezone 2.0.185 runs** (same self-contained exported map with
  Node Graph v2 Bake and Shader Graph): Stock PASS
  (`0713c38684b607ddd03bfbe582e0d54387978c9b0adbc34433b1920bb27efa3a`), VRV PASS
  (`1a08e684089f9976655e6d9a1b5ce35b71a04b692f4444008ce5a8f7386f482d`), custom
  Workshop `ws-1603658658` PASS
  (`3b34a3e64f8b96ba1b3fca6ea6533f0c81299da937ced032c5fc7a078c25dce5`);
  all reached MISSION/RUN, normal shutdown, zero `SAVEGAME CORRUPT`. VSR
  honestly skipped: installed profile missing dependency `3627212766`.
- **Other native witnesses:** `game-playtest` PASS (color layer RGB `FF8080`
  at sample `102600`); `tile-texture-playtest` PASS (control 1.69%, painted
  0.18% within 3.00%, painted tile change 47.56% >= 6.00%).
- **Performance:** committed raw logs (`shader-eval-baseline.log`,
  `shader-eval-after.log`, `node-graph-v2-baseline.log`,
  `node-graph-v2-after.log`, `ns25-edit-cost.log`): Shader 512 m
  2440.5→2183.0 ms total (admission 1405.1→1191.4 ms; ratios 0.894/0.848);
  4096 m map open 3498.6 ms, 20 edits median 2.54 ms (p95 3.57, max 10.06);
  full-map bake 6022.8 ms; 100-cycle soak median 1.76 ms, static Δ −1.2 MiB,
  RSS Δ +4.4 MB.
- **Validators:** `node docs/verify_final_state.mjs` -> `FINAL_STATE_OK`;
  `Test-ReleaseIdentity.ps1` PASS 749 assertions (`CERTIFICATE_IDENTITY_VALID`,
  `IMPLEMENTATION_EQUIVALENT`, `NATIVE_VERIFIED`, `PUBLICATION_PENDING`);
  `Test-AcceptanceVerdict.ps1` PASS 157 assertions; `Test-RunHygiene.ps1` PASS
  17 handoff sidecars.

## Refinement

1. Pre-release independent review found critical PowerShell 7 DateTime UTC
   game-slot bug and major findings (water tool-switch lock, closure silently
   accepting missing mesh/parents, stale shader layers, offline export failure,
   Shader close cancellation, Node invalidate queue, classifier `materials`,
   checkpoint UID fields, profile spelling/separator normalization, Vrvsnd/Lua
   closure checks, command-palette Undo guard, recovery label truncation,
   blocked FAST row, witness quoting, relocation export dependencies). All were
   repaired with coverage before certification.
2. First full RELEASE failed `terrain-workflow` and `ns25-export` on
   path/profile handling; fixed and rerun. Second full RELEASE passed 50/51 but
   failed `tile-texture-playtest` before launch because PowerShell 7 `Add-Type`
   lacked threading/GDI+ private references; fixed in `9bf6794`, tile witness
   rerun PASS, artifact rebuilt and third full RELEASE passed 51/51.
3. `15c33b3`/`5792c31` made icon tooling select a working Python;
   `628b4f4` preserved exact legacy profile spelling and canonicalized
   relocation checks; `9bf6794` fixed tile witness references.
4. Independent final read-only audit at docs HEAD `8c1fde7` returned
   `INDEPENDENT_FINAL_ACCEPTANCE: PASS`; stale pre-release wording and
   performance JSON log references were corrected in the final docs record and
   revalidated.

## Residual boundaries

- VSR native launch unavailable until installed Workshop profile supplies
  dependency `3627212766`; not claimed.
- VRV updated Workshop DLLs (2026-12-17) do not match old maintained signatures
  or installed `vrv-build-manifest.json`; witness uses verified Stock
  `LuaMission.dll` explicit inheritance and makes no updated-binary claim.
- Physical OS DPI 125/150/200% unavailable on 96-DPI host; real 3x1920x1080
  multi-monitor and content-scale/font matrix exercised.
- Remote publication remains `PUBLICATION_PENDING` (no push/tag).
