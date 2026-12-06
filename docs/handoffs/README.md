# Handoff sources — full-source intake contract

A handoff is the operator's contract for a work wave, not a headline. A one-line
ticket cannot carry its clauses, and replacing the source with a summary loses
the exact obligations the next session must dispose of. SAIPEN already has the
byte-carrying entry: `saipen start '<one-line title>' --file <handoff> --json`
reads the whole UTF-8 file as the request (`saipen.py::_start`). The defect this
directory addresses is procedural: the earlier Night Shift 9/10 intakes passed
a short task string, so SRC-044 held a 245-byte summary and SRC-045 a 374-byte
projection instead of the handoff.

## Rule

1. Copy the handoff verbatim into this directory before starting work. Never
   edit the copy; line-ending or whitespace changes invalidate the identity.
2. Record its SHA-256 in the `<file>.sha256` sidecar (`<hash>  <filename>`).
3. Start the Work with `saipen start '<one-line title>' --file docs/handoffs/<file>.md --json`.
   Do not retype the handoff, do not pass only a summary.
4. Map every actionable clause to a durable ticket (or record a terminal
   disposition) in a ledger under `docs/`. Unfinished obligations survive
   compaction as tickets; a generic VERIFIED status never replaces the
   full-source semantics.
5. `tools/Test-RunHygiene.ps1` re-hashes every `SAIHANDOFF-*.md` here against
   its sidecar; a drifted or unrecorded handoff fails the FAST `run-hygiene`
   stage.

## Preserved sources

| File | SHA-256 |
|---|---|
| `SAIHANDOFF-BZ_MAP_MAG-74.md` (Night Shift 10, 35,343 bytes) | `bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd` |
| `SAIHANDOFF-BZ_MAP_MAG-75.md` (Night Shift 10 continuation, 29,020 bytes) | `39866c3970c3e85dbf23639031de931b10c7edf38b6638b563dd6d0d0bfd0713` |

The Night Shift 10 obligation matrix is disposed in
`docs/NIGHT_SHIFT_10_LEDGER.md`; its open clauses are tickets T-107 through
T-113.
