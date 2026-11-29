<!-- SAIPEN FUTURE GATE v1 -->
id: FG-0001
title: Operator Decision B carrier for E-134 accepted legacy debt
state: DEFERRED
priority: P2
basis: measured
estimate: 1
slice: operator carrier Source (SRC-###) holding the exact Decision B capsule for E-134
needs: none
evidence: docs/NIGHT_SHIFT_7_LEDGER.md (T-90 row); .saipen/BOARD.md T-90; README of the sanctioned preview below

# Operator Decision B carrier for E-134 accepted legacy debt



Deferred authority candidate. Not Work, not a rule source, not
implementation authority until `saipen future promote`.

## What is owed

The canonical validator fails on exactly one sealed historical event:

```
FAIL: mechanical provenance [saio] -- .saipen/logs/LOG-001.md:135 E-134
```

`E-134` is a hand-written structural `RUN: transition to SHIP` line inside the
append-only shard, written before mechanical provenance existed. It cannot be
repaired: the shard is sealed, and retroactively adding an `[op: ...]` marker
would forge provenance.

## The only sanctioned removal

`tools/accept_legacy_debt.py` (Decision B). Its preview for this project returns:

```
code:             PLAN
authority_status: UNKNOWN
capsule.events:   ["E-134"]
capsule.event_hashes.E-134:
  2b3c3329da82da2998127ef81c9b1fd0de845ccd719674aa5be73c5b9b2dd811
capsule.check_id: log_provenance_marker
capsule.check_version: 1
capsule.statement: ""      <- operator
capsule.expires_at: ""     <- operator
```

Registration additionally needs an original operator-carrier Source
(`SRC-###`). `saipen_engine/debt_authority.py` states it outright: "an event
or lineage is not an operator Source", and authentication stays with the
broker. No agent route exists.

## Why nothing else was done

- The canonical claim of T-90 is refused (`TICKET_NOT_WORKABLE`: "carries a
  blocker; explicit priority override does not override authorization").
- Minting a second ticket for the same finding is refused
  (`DUPLICATE_WORK_OWNED`, naming live T-90).
- `saipen recover` reports `CLEAN`, so there is no damaged state to repair.
- The blocker projection itself reports `external_input_required: true`, so
  escalating the scope would contradict the engine's own projection.

## Human action (one of two)

1. Supply an operator-carrier `SRC-###` whose body holds the capsule above with
   a non-empty `statement` and `expires_at`; then run
   `py -3.11 <saipen_home>/tools/accept_legacy_debt.py --project-root . --events E-134 --authority SRC-### --reason "<why>"`,
   which downgrades exactly this finding to a visible warning.
2. Decide explicitly to leave the sealed line as a permanent known deviation.
