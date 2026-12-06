# SAIPEN memory recovery — exact unblock procedure

Status: **resolved 2026-12-01** through the runtime's supported history-loss
acceptance, bound to the operator handoff bytes (see "Resolution" below). The
sealed segments are still missing, and restoring them later remains valid; the
restore procedure is kept for that case. Everything below was established from
command output and the runtime's own journal, not from prose.

## Resolution (2026-12-01 15:52Z)

The installed runtime (8.1.4, home `1ff61facbfb1c814`) carries the supported
exit for exactly this damage: a ledger whose only defect is a missing parent
edge. `saipen recover accept-history-loss` refuses free prose and requires a
captured operator authority; the operator continuation handoff (which instructs
"do not repeat exhaustive disk searches", "do not stop the entire engineering
mission" and "use supported alternative lifecycle recovery") was supplied as
`--authority-file`, so the acceptance is bound to its exact SHA-256.

- Command: `saipen recover accept-history-loss --authority-file
  "V:/___VAC/_PIC/_Clipboard_stuff/SAIHANDOFF-BZ_MAP_MAG-59.md"`
- Result: `HISTORY_LOSS_ACCEPTED`, record
  `.saipen/recovery/history-retention/accept-584504204b82.json`
  (`record_sha256 7c2be76ce7436882…`, `authority_sha256 8a3ab53dd234961e…`),
  accepted edge `E-1358 -> E-1357`, `retired_before = 1358`,
  `history_status = PARTIAL_ACCEPTED`, `history_complete = false`.
- The surviving `.saipen/LOG.md` was not rewritten; no event was fabricated.
- `saipen validate --json` -> `VALID`, `CURRENT_PASS`, 2 warnings (the retired
  parent and the legacy sweep links whose cycles predate the boundary).
- `saipen recover --json` -> `RECOVERED
  checkpoint-c47ecc86141a43469989ee36579b1679` (all three targets had been
  applied; only the post-write verifier had refused).
- `saipen continue --json` -> `PHASE BUILD T-94`.

When the rescue archive is transferred, restoring `.saipen/logs/LOG-001.md` and
`LOG-002.md` verbatim is still correct: the acceptance record excuses a gap, it
does not forbid the bytes. Verify the whole-file hashes from the seal record
before and after the copy.

## Original diagnosis (2026-12-01, kept for audit)

## Symptom

- `saipen continue --json` -> `RECOVERY_CONFLICT`, op
  `checkpoint-c47ecc86141a43469989ee36579b1679`.
- `saipen status --json` -> `checkpoint-invalid`,
  `LOG: E-1358 parent E-1357 does not exist in the ledger`.
- `saipen validate --json` -> `CONFORMANCE_UNHEALTHY` with that finding plus five
  pre-existing improve-sweep link findings.
- Every mutation (checkpoint, transition, ticket done, `source disp`) applies its
  writes and is then rolled back by the `core_fast` verifier
  (`fast_check.validate_project`, `plan.py:204`) for the same dangling parent.

## Root cause

`.saipen/logs/LOG-001.md` and `.saipen/logs/LOG-002.md` are missing. The active
`.saipen/LOG.md` starts at E-1358, whose parent E-1357 lived in the sealed
segment. The seal is recorded in
`.saipen/recovery/settled/seal-log-b5371dd4ebc846598e14f4bf954f40c0/operation.json`:

| target | recorded SHA-256 prefix |
|---|---|
| `.saipen/logs/LOG-002.md` (E-479..E-1357, 271358 bytes) | `8a7b9138d30bc50b` |
| `.saipen/logs/LOG-001.md` (read precondition at seal) | `09b5a14630565d81` |

The files are not recoverable from this machine: a bounded search of the project,
the SAIPEN runtime home, `%APPDATA%/SAIPEN`, `%LOCALAPPDATA%/saipen` and the temp
root found no copy; the settled index stores manifests/hashes, not event text;
`saipen storage store list` is empty; the last GC run (28.11) reclaimed 11.5 KB,
not the segments.

## Recovery search already performed (2026-12-01)

Every plausible local source was checked and none holds the segments:

- `.saipen/logs` itself (absent), project `recovery/` and `settled/` trees
  (manifests and hashes only; the settled seal record keeps hashes, not bytes);
- `V:\$RECYCLE.BIN` (size-scan for 271358-byte candidates and a content scan for
  `E-1357`/`E-479`: nothing), `C:\$RECYCLE.BIN` listed;
- git: `.saipen/logs` and `.saipen/LOG.md` were never tracked; `refs/stash`,
  `refs/original/refs/heads/main` and all objects contain no such path;
- SAIPEN runtime homes under `C:\ProgramData\SAI` and `%APPDATA%/SAIPEN`
  (content scan for `E-1357`: nothing), `saipen storage store list` (empty);
- all mounted drives `G,K,M,N,P,R,S,U` at depth 4 for another `_BZ_MAP_MAG`
  checkout (none), `U:/___VAC` mirror (project absent), `V:/__SAVE_V` and
  `V:/__REC_V` (no `.saipen`, no 271358-byte file), `V:/_QUARANTINE_FFS`
  (empty), `V:/___VAC/__INCIDENTS` (empty scaffolding), `V:/___VAC/__K` depth 8
  for any other `LOG-002.md` (only `_BZ_REA`'s own log).

Conclusion: the segments exist only on a machine or backup not reachable from
this host. Restoring them is a human action; re-initializing the memory is the
fallback, and both require operator authority.

## Machine runtime state (2026-12-01 06:47 local)

The installed SAIPEN runtime was replaced while this block was open: generation
`e9adf97b0799616d` (8.1.2) is gone and generations `ec6fd462471efc2f` and
`46bedc3556435c72` (both 8.1.3) appeared at 04:35 and 06:47; the launcher now
runs `46bedc3556435c72`. The same `recover` refusal persists on 8.1.3, and
`saipen host doctor` reports the new home as an unproven source-checkout
("no installer provenance marker ... run the canonical injector once
(LEGACY_BOOTSTRAP_MIGRATION)"). The machine is therefore mid-reprovisioning, and
the project memory's missing `.saipen/logs` most plausibly disappeared during
that generation change. No runtime version can reconstruct the sealed bytes, so
the operator action below is unchanged; the missing logs should be taken from
the source checkout/machine that still has them rather than from this host.

## Restore route (if the segments reappear)

1. Restore both files into `.saipen/logs/` from a backup or another machine that
   still has this checkout. Verify the whole-file SHA-256 prefixes above before
   continuing (they come from the journal, so the restore is provable).
2. Run `saipen validate --json`; the retained parent edge resolves and the
   history-retention warning disappears. The retention record stays on disk as
   an accurate statement of the date the range was accepted as retired; it does
   not attack the restored bytes.
3. Run `saipen recover --json` only if a new pending operation appears; the
   2026-12-01 checkpoint is already settled.
4. Continue lifecycle work through the canonical commands. Coverage
   dispositions remain in `.saipen/intake/coverage/SRC-042.json`.

Alternative (only if the segments are lost for good): authorize re-initializing
the project memory. That discards the 103 SRC-042 dispositions recorded in
`.saipen/intake/coverage/SRC-042.json` unless that file is copied out first.

## Work committed after the block lifted

The tree that waited behind the block is committed on top of `ed1c139`:

- `fd7d84c` feat(recovery): embedded immutable baseline, honest classification
- `a982686` fix(watcher): complete unresolved set, freshest debounce bytes
- `7ecfac1` fix(acceptance): one outcome authority for runner/record/receipt
- `8e384c4` fix(playtest): explicit validator timeout bound
- `66f77ec` fix(hygiene): wait for the fixture command line
- `2edc724` chore(tools): build the reference TER decoder from source

Plain rescue bundles (no commit) were written under
`V:/_TEMP_/bzmag-uncommitted-<timestamp>/`: `tracked.patch` plus copies of the
new files and a `SHA256SUMS.txt` naming their hashes. Take the newest folder.

## Audit-archive check (2026-12-01, after the handoff)

The local audit archive
`V:\___VAC\__K\__CODE\_AI_STUFF_AGENTIC\__TO_AUDIT\_BZ_MAP_MAG_01.12.26-T07-57-04.zip`
was listed without extraction. It has no `.saipen/logs/` member at all, matching
the live loss. The handoff's named rescue source
`_BZ_MAP_MAG_30.11.26-T17-57-08.zip` is not present under `V:\___VAC`, the audit
folder, the other mounted drives, or the recycle bins; a search of C: and V: for
files of the exact historical sizes 271358 and 133427 bytes found no
BZ_MAP_MAG copy. The prepared rescue archive
`BZ_MAP_MAG_SAIPEN_original_logs.zip` was not found either.

No bytes were synthesized and no lifecycle write was attempted. The exact
missing inputs remain `.saipen/logs/LOG-001.md` (SHA-256 prefix
`09b5a14630565d81`, 133427 bytes) and `.saipen/logs/LOG-002.md` (`8a7b9138d30bc50b`,
271358 bytes). The operator action is unchanged: restore those exact files, then
run `saipen recover --json`.

## Full-source handoff intake (T-113, 2026-12-06)

The runtime already carries the whole request: `saipen start --file <path>`
reads the file as UTF-8 text (`saipen.py::_start`) and stores it as the source
body. The Night Shift 9/10 loss was procedural: the agent started with a short
task string, so SRC-044 held a 245-byte summary and SRC-045 a 374-byte
projection. The full Night Shift 10 source is now preserved verbatim as
`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-74.md` (35,343 bytes, SHA-256
`bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd`) with a
`.sha256` sidecar.

Future waves must copy the handoff verbatim, start with
`saipen start '<one-line title>' --file docs/handoffs/<name>.md --json`, and map
every clause to a ledger disposition or a durable ticket. `Test-RunHygiene.ps1`
re-hashes preserved handoffs in the FAST `run-hygiene` stage, so a truncated or
edited copy cannot pass as the operator source. The Night Shift 10 obligation
matrix is in `docs/NIGHT_SHIFT_10_LEDGER.md`; its open clauses are T-107 to
T-113.
