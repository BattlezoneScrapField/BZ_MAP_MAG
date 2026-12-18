# Handoff sources — full-source intake contract

A handoff is the operator's contract for a work wave, not a headline. A one-line
ticket cannot carry its clauses, and replacing the source with a summary loses
the exact obligations the next session must dispose of. Historically SAIPEN's
byte-carrying entry (`saipen start '<one-line title>' --file <handoff> --json`)
read the whole UTF-8 file as the request; that 8.x workflow is retired and is not
required. The current active workflow is direct development in the ZAICODE
session with the lightweight `docs/WORK_REGISTER.json` and the current wave
ledger. The defect this directory addresses is procedural: the earlier Night
Shift 9/10 intakes passed a short task string, so SRC-044 held a 245-byte
summary and SRC-045 a 374-byte projection instead of the handoff.

## Rule

1. Copy the handoff verbatim into this directory before starting work. Never
   edit the copy; line-ending or whitespace changes invalidate the identity.
2. Record its SHA-256 in the `<file>.sha256` sidecar (`<hash>  <filename>`).
3. Start the work directly in ZAICODE: read the full copied handoff, record the
   task/status/changes/verification/remaining/next action in
   `docs/WORK_REGISTER.json`, and keep the current ledger under `docs/`.
   Do not retype the handoff, do not pass only a summary, and do not call the
   retired 8.x `saipen start` command.
4. Map every actionable clause to a durable ticket (or record a terminal
   disposition) in a ledger under `docs/`. Unfinished obligations survive
   compaction as tickets; a generic VERIFIED status never replaces the
   full-source semantics. Preserve historical records unchanged.
5. `tools/Test-RunHygiene.ps1` re-hashes every `SAIHANDOFF-*.md` here against
   its sidecar; a drifted or unrecorded handoff fails the FAST `run-hygiene`
   stage.

## Preserved sources

| File | SHA-256 |
|---|---|
| `SAIHANDOFF-BZ_MAP_MAG-74.md` (Night Shift 10, 35,343 bytes) | `bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd` |
| `SAIHANDOFF-BZ_MAP_MAG-75.md` (Night Shift 10 continuation, 29,020 bytes) | `39866c3970c3e85dbf23639031de931b10c7edf38b6638b563dd6d0d0bfd0713` |
| `SAIHANDOFF-BZ_MAP_MAG-90.md` (NS24 resume, full source) | `6fa264e2cabe9d18bdb0009712ae702135cc5ce53a91fc37b60d19411d759489` |
| `SAIHANDOFF-BZ_MAP_MAG-92.md` (NS25 native compatibility, UX, performance & architecture, full source) | `0fcbe7f36d52d9307c0a139627df93936cb6b15c8451d453e4f1378a7eebe838` |

The Night Shift 10 obligation matrix is disposed in
`docs/NIGHT_SHIFT_10_LEDGER.md`; its open clauses are tickets T-107 through
T-113. NS24 clause dispositions are tracked in `docs/NIGHT_SHIFT_24_LEDGER.md`; NS25 dispositions in `docs/NIGHT_SHIFT_25_LEDGER.md`.
