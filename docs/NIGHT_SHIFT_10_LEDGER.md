# Night Shift 10 execution ledger — T-101 / SRC-045

**Source receipt.** SRC-045 is the SAIPEN intake of the Night Shift 10 mission.
The intake stored only the one-line task projection (374 bytes); the complete
handoff is preserved verbatim as
`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-74.md` — 35,343 bytes, SHA-256
`bc13e6a7de4bf33f242472b995769d6e0a2d1235a0729eeae706356028797ebd`.
That file, not the short projection, is the obligation matrix below. The
recurrence of this intake truncation (SRC-044 was a 245-byte summary of an
863-line handoff) is routed to T-113 instead of being silently repeated.

The Night Shift 10 continuation handoff is preserved at
`docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-75.md` — 29,020 bytes, SHA-256
`39866c3970c3e85dbf23639031de931b10c7edf38b6638b563dd6d0d0bfd0713` — with a
`.sha256` sidecar and the same full-source intake contract. The live BOARD
contains the T-114/T-115/T-116/T-117 follow-ups created after the archived
snapshot; no identifier was fabricated or duplicated. New cache findings are
T-118 and T-119; remaining recovery convergence is T-120.

**Subject.** Clean `git HEAD c0363b1` (T-118/T-119 cache authority and trust
boundaries), synthetic-only verification. The certified artifact is
`c0363b1-a9d3bbed685d-clean-b769a90efc36` (sourceDigest
`a9d3bbed685d496f9b9068e4402385acd0831e42cbaec7da74e7b8ad8c35a5b5`,
artifactDigest `b769a90efc36693f1ba64e3a309c46f00b8a7e6de6cf5e4b045eadb9b3a89dca`,
PCK `ea1f95ef89618f2ae10edaa3b6e71462fdf9bbc7fae27dbca1f3186273e97b23`,
EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`,
helpers `609ed6609d8644a5779c75ee396dd60b086d393acdcd3fc2dcd535d8e7e4b50c`).
It is a new certificate; every earlier identifier is superseded.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **PARTIAL**, **DEFERRED (refused)**, **NOT RUN**, **OPEN** (moved to a
durable ticket).

## Wave A1 — field-level object transform merge (T-102)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1.1 | Position and orientation are independent merge units; a whole-object conflict must not discard the other field | VERIFIED | `semantic_merge.gd` merges `_merge_origin` and `_merge_basis` separately; `object_merge.gd` proves local position + external orientation and the mirrored direction. |
| A1.2 | Canonical conflict identities for independently supported fields | VERIFIED | `o<pid>:position` and `o<pid>:orientation` are canonical, validated, listed and decided independently; a same-object two-field conflict produces exactly two keys. |
| A1.3 | A position decision preserves independently merged orientation and vice versa | VERIFIED | Mixed decisions `{position: local, orientation: external}` and the single-field conflict cases prove the untouched field survives. |
| A1.4 | Preserve scale and native matrix constraints; never merge arbitrary basis components | VERIFIED | The basis is one opaque unit; nonuniform scale and a sheared basis merge as whole values, not rebuilt columns. |
| A1.5 | Native float32 quantization must not fabricate a conflict | VERIFIED | Comparison rounds both sides to native float32; a below-precision local delta counts as unchanged and the external value is adopted. |
| A1.6 | Undo/Redo, project save/reopen, native export/reimport | VERIFIED | Each field-level case and the mixed-decision case run undo/redo; the independent-field cases save/reopen and export/reimport with the combined transform. |
| A1.7 | Product dialog detail and decisions | VERIFIED | `merge_ui.gd` lists the position conflict, renders its detail and applies both decisions. |
| A1.8 | Rendered viewport witness | NOT RUN | Headless state only; no GPU frame capture. |
| A1.9 | Autosave/recovery of the adopted native table | NOT RUN | Project save/reopen is proven; Autosave and Recovery of a merged table remain open in T-110. |

## Wave A2 — object deletion and path correctness (T-103, T-104)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A3.1 | Deletion conflicts cover all local authoring state | VERIFIED | Local transform, label and ODF edits each turn an external deletion into `o<pid>:delete`; the transform-only check is gone. |
| A3.2 | Unsupported keep-local refuses without mutation | VERIFIED | Choosing local against an external deletion returns a named re-insertion refusal; the oracle proves the object, removal map and edits are unchanged. |
| A3.3 | Local insertion template dependency | VERIFIED | External deletion of a record used as a local insertion template refuses instead of rebinding the insertion. |
| A3.4 | Native reference dependency | VERIFIED | A second native `kind=8` record pointing at the deleted object refuses the merge; a fixture builds that reference in an unused pointer slot. |
| A3.5 | Local deletion versus external modification | VERIFIED | Remains a whole-object deletion conflict; the external decision keeps the external record, the local decision deletes. |
| A3.6 | Local team state / persistent selection | NOT APPLICABLE | The document model has no team field edit and selection is transient, not authoring state; no invented merge unit. |
| A5.1 | Path edits rebuild from immutable local state and stable ids | VERIFIED | `commit` constructs a fresh `path_edits` keyed by adopted external index after adoption; no baseline/adopted index is erased from the dictionary being written. |
| A5.2 | Swapped and cyclic path-table reorders | VERIFIED | Two-swap and three-cycle permutations keep every local edit with its own path id, including an external-only point change on a third path. |
| A5.3 | Undo/Redo and native export/reimport | VERIFIED | Undo restores baseline order and slots; redo re-expresses them; native export keeps the adopted order, ids, points and the local added path. |
| A5.4 | Local path addition | VERIFIED | A local added path survives an unrelated external object change and exports/reimports with its id and points. |
| A5.5 | External path membership change | DEFERRED (refused) | External insertion/removal of path ids refuses; no reference-identity evidence exists for it. |
| A6.1 | Whole-path semantic unit | VERIFIED | Points still have no per-point identity; a reordered path table is never merged by mutable index. |

## Wave A3 — complete BZN boundaries and transaction safety (T-105, T-106)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A7.1 | Protect non-authored placement-matrix words | VERIFIED | The record comparison masks only the 48 authored float32 bytes (three 12-byte basis rows + 12-byte origin), leaving the other 16 bytes compared; a change there refuses. |
| A7.2 | Protect bytes outside object records and the path table | VERIFIED | A remainder comparison masks only object spans, the path table and the supported object count word; a mission-section change, alone or together with a legal transform change, refuses. |
| A7.3 | Immutable baseline identity | VERIFIED | A captured baseline is checked against `files[bzn_name]`; the live fallback is accepted only when its digest is the parsed subject, otherwise the merge refuses instead of comparing the external file with itself. |
| A7.4 | External record parse identity | VERIFIED | The external member is re-hashed against the identity recorded when the package was opened; a change while previewing refuses. |
| A8.1 | Candidate codec before history/mutation | VERIFIED | The planned BZN is re-read with a fresh path codec and object reader and must match the planned path ids and object pointer ids before `push_history`; the validator itself mutates nothing. |
| A8.2 | Missing/duplicate/ambiguous identity | VERIFIED | A missing pointer id (zeroed record), a duplicated id and the existing reorder case are distinct witnesses; uniqueness is a real set check, not an array-size comparison. |
| A9.1 | External object insertion / external deletion versus local modification | DEFERRED (refused) | Insertion refuses because it changes native pointer identity; external deletion against a locally modified object is now an explicit deletion conflict where representable, and an unsupported keep-local refuses. |

## Wave A4 — cross-channel material dependency (T-111)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A10.1 | A texture change and a coverage change on the matching lane/block by different editors is a composed pair neither authored | VERIFIED | The preview refuses with a named `Cross-channel material dependency` error; both directions and the block mapping are witnessed. |
| A10.2 | Independent lanes/blocks, same-side edits and an agreed texture stay mergeable | VERIFIED | Four semantic-merge cases: local-texture/external-coverage refusal, the mirrored refusal, a different-lane safe merge and converged-texture agreement. |
| A10.3 | Non-destructive composed preview, one transaction, protected opaque words | VERIFIED | Safe cases use the existing preview/commit plan fields; point flags and the drawn-layer word remain under the existing refusal and byte-identical witnesses. |
| A10.4 | Explicit decision where judgment is required | DEFERRED (refused) | The dependency is not a single assignable unit; the merge refuses the block for manual resolution instead of inventing a two-field decision. |

## Wave B — measured performance and memory (T-107)

| Item | Before | After | Note |
|---|---|---|---|
| `semantic-merge` oracle | 188.1 s (first clean run this wave) | 110.9–133.0 s | The unchanged-lane coverage fast path removed the repeated full-lane expansion; the range is host variance across certified runs. |
| `merge-ui` oracle | 203.4 s (Night Shift 9) | 87.4–115.4 s | The dock-hosted surface adds 2 dock assertions; the range is host variance. |
| `object-merge` oracle | 55 assertions | 223 assertions, 49.8–68.5 s | New mandatory and review-fix witnesses included. |
| RELEASE wall time | — | 21 m 50 s (host-loaded run) | Summed stage time 1309.3 s; FAST 935.9 s, INTEGRATION 149.3 s, PERFORMANCE 47.3 s, GUI 176.8 s, GAME 0 s. The cache-authority suite adds component calls; calmer certified runs were 14–17 min. |

Real changes: unedited coverage lanes whose external storage is semantically
identical skip full per-sample expansion (`_layer_range_equal`), and the merge
harness no longer copies image/code companions that never participate in merge
semantics. No timeout was increased; the FAST caps remain 600/420/300 s.

Peak working set is now measured for `draft-safety` 115.7 MiB,
`semantic-merge` 136.7 MiB, `merge-ui` 130.4 MiB, `object-merge` 135.5 MiB,
`workspace-dock` 114.7 MiB and `playtest-assets` 75.0 MiB from the release
report. `merge_memory.gd` measures one isolated process per grid: 512²
183.1 MiB RSS / 109.9 MiB engine peak / 164 ms preview / 253 ms commit;
1024² 183.0 MiB / 109.9 MiB / 723 ms / 808 ms; 2048² 374.6 MiB / 291.4 MiB /
2927 ms / 3696 ms; undo/redo 16–262 ms. Blend/viewport GPU-upload timing and the
remaining fixture-copy work stay open as honest limits, not claimed objectives.

## Wave C — native authoring and workspace

| ID | Requirement | Status | Ticket |
|---|---|---|---|
| C1.1 | Additional evidence-backed native class beyond `mograss02` | OPEN (blocked on evidence) | T-109 SCOUT: Brave's only unregistered class is `ivscout_vsr`, a unit/Craft record, not a prop/building; Stock PLGR lacks a same-stem INF and the other inspected mission maps use different-stem members, so no same-stem unregistered prop reference package was found. A new class needs a real reference asset and differential bytes, not a name-only serializer. |
| C1.2 | Environment authoring (SKY/fog/lighting/weather/water) with native gates | VERIFIED (existing) | The 8-field `1YKS` SKY editor (fog/sun/ambient/visibility), water authoring and per-version gates are already implemented and runtime-verified from earlier waves; no additional established field was added this wave. |
| C1.3 | Integrated Merge Workspace inside Layers/Attributes/viewport | VERIFIED | T-108: the existing `merge` surface is a dock panel registered in `ZONE_RIGHT_BOTTOM`; the same model, decisions, regions, selection, heatmap and focus signals are reused; merge_ui 242 PASS and dock persistence/GPU workspace tests green. |
| C1.4 | Rendered-pixel/theme/DPI heatmap witnesses | PARTIAL | Workspace GPU screenshots and headless dialog/Top View state exist; a dedicated conflict-heatmap pixel capture, theme matrix and physical input remain unclaimed. |

The production merge surface is now dock-hosted instead of a separate window;
its model, decisions, regions, selection, heatmap channel and object/path focus
are reused, so no duplicate merge engine was introduced. The remaining C lane
is additional native authoring/environment work (T-109).

## Wave D — recovery, storage, validation

| ID | Requirement | Status | Ticket |
|---|---|---|---|
| D1.1 | Deterministic release/takeover interleaving and OS-backed release | VERIFIED | T-114: release is non-destructive (close handle only); the next acquisition reclaims the stale owner exactly once. The interleaving witness proves an old release cannot change the new owner record or directory. |
| D2.1 | Verify owner publication success before acquisition returns | VERIFIED | T-110: exact owner-record readback after flush; short/replaced/missing records fail closed; race 19 PASS and conflict-recovery 142 PASS. |
| D3.1 | Adversarial physical containment fixtures (8.3 alias, ancestor junction, substitution, foreign entries) | VERIFIED | T-97 covers ancestor junction, substitution, foreign entries and case aliases; T-114 adds a real 8.3 short-name alias that fails closed and cannot remove an outside tree. |
| D4.1 | Bounded content-addressed recovery storage, portable bundles, conservative GC | VERIFIED | T-115: byte-verified inventory and confirmed-only unreferenced-blob cleanup. T-117: portable bundle export with exact artifact/blob manifest and protected retention (`-Keep N`, `.retain`, newest per source, complete-only, manual preserved; dry-run default). |
| D4.2 | Object/path merge Autosave and independent Recovery | VERIFIED (merge slice) | T-120 `merge_recovery.gd` 18 PASS: merge + recovery publication, live sources removed, independent restore, effective local object, adopted external object, local path identity, native export/reimport. |
| D4.3 | Shared immutable baseline store, active-dependency GC, competing Graph Studio drafts | OPEN | T-120 remaining: a shared content-addressed baseline store with active-dependency-aware GC and explicit competing embedded/external draft resolution. Per-artifact stores, inventory, bundles and retention are already delivered. |
| D5.1 | Unified classifier/loader/writer/reload guard and independent Graph Studio recovery | VERIFIED | T-116: writer, classifier and loader agree on the artifact classification and fingerprint; an isolated artifact copy recovers the identical Graph Studio draft; a legacy artifact without a fingerprint never trusts its draft. |
| D6.1 | Coherent multi-member package observation | VERIFIED (justified contract) | T-116: each editable member is read once, parsed from that read and digest-recorded; a post-open change is refused by `check_sources`, project save and native export. Cross-member atomicity against an uncooperative writer is not promised. |
| E1.1 | Cross-channel texture/coverage dependency semantics and composed preview | VERIFIED | T-111: same-lane cross-editor pair refuses; independent lanes/blocks and agreed textures merge; 424 PASS. |
| F1.1 | Persistent validator cache adversarial integrity | VERIFIED (bounded workshop) | T-112: recursive dependency hashing for game/converter/asset trees, response-key+bytes digest, observed-file correspondence, overflow authority restriction; workshop stays on its item/INI identity (45 GB, ~100k files) and canonical uncached validation remains authoritative |

## Wave G — validator cache authority and trust boundaries (T-118, T-119)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| G1.1 | Completeness is established before any authoritative cache read or publication | VERIFIED | T-118: `Get-BzmagValidatorSubject` returns key/observed/completeness/eligibility/reason; no script-global restriction leaks. Restricted first, eligible, and restricted-after-eligible are witnessed through the real entrypoint. |
| G1.2 | Restricted subjects validate uncached, write nothing and report the reason | VERIFIED | 1-byte dependency budget, missing asset root and malformed profile all produce `cache-restricted`, no entry and a real status. |
| G2.1 | Workshop dependency incompleteness cannot silently acquire full authority | VERIFIED (bounded) | T-119: default restriction when a Workshop root exists; controlled-fixture opt-in is separately witnessed. Relevant-closure hashing remains the only way to lift the default. |
| G2.2 | A checksum alone is not independent validation | VERIFIED | T-119: HMAC-SHA256 with a per-user DPAPI-protected key outside the cache; a refusal rewritten to READY with a plain recomputed digest misses and revalidates. |
| G2.3 | Mandatory native membership is complete | VERIFIED | T-119: reported file set must equal the observed mission-folder set; missing TER plus an unexpected `ghost.bzn` force revalidation. |
| G2.4 | Enumeration/parsing failures fail closed | VERIFIED | Missing asset root and malformed profile restrict authority and publish no entry. |

## Wave E — full-source handoff intake (T-113)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| E1.1 | Preserve the complete handoff verbatim with exact identity | VERIFIED | `docs/handoffs/SAIHANDOFF-BZ_MAP_MAG-74.md`, 35,343 bytes, SHA-256 `bc13e6a7…`, plus a `.sha256` sidecar and README contract. |
| E1.2 | Future intake stores the whole source, not a summary | VERIFIED | The runtime's `start --file` already ingests the whole body; AGENTS.md now requires `saipen start '<title>' --file docs/handoffs/<name>.md --json`. |
| E1.3 | Drift or a missing identity fails a routine gate | VERIFIED | `Test-RunHygiene.ps1` re-hashes every `SAIHANDOFF-*.md`; positive exit 0, corrupted sidecar exit 1 with the drift message, restore exit 0. The tools change is outside the certified app source digest; a future release carries it in `run-hygiene`. |

These are not regression claims: the T-97 three-process lock witness, T-99
serializer and the existing recovery suites stay green in this release.

## Integrated verification

- **Independent adversarial review.** A fresh-context reviewer found four P2
  defects and one P3 gap, all fixed before the certifying run: the fallback
  baseline was not embedded in history; an externally added reference could
  survive a local removal; a local path removal previewed and then failed in
  commit; a template deleted by both sides failed only at the rebind. Final
  candidate reference validation now runs before mutation, and the tests cover
  the external-reference conflict with both decisions, the path-removal and
  both-deleted-template refusals, and the fallback baseline bytes.
- **Canonical synthetic RELEASE.** Final clean `c0363b1`,
  `-Level RELEASE -WithGpu -StageTimeoutMs 480000`:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=31 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2`; the only skips are the two reason-coded GAME stages;
  `strictReleaseReady=true`, `profileComplete=true`, zero structural defects;
  artifact `verified=true`. Wall 21 m 50 s, summed stage time 1309.3 s.
  Master log SHA-256
  `5C4835E2AF9D16F595EB601A863324B1F20AE1D618FF4233C916700662A43B0E`,
  run `V:/_TEMP_/bzmag-accept-ee749bcd5b5a42cc8e3e4dd88f863f1c`.
  `playtest-assets` ran 336.9 s with the cache-authority witnesses and
  `run-hygiene` executed the handoff-drift check over both preserved sources.
- **Host-contention and cache-scope attempts.** Earlier runs were `NOT_READY`:
  an unrelated session's recursive search saturated every core (three stage
  timeouts, one load-sensitive 150 ms frame assertion), and the first T-112
  build scanned a 45 GB workshop tree and timed `playtest-assets` out at
  480 s. No cap or assertion was weakened; the tree is size-checked first, the
  workshop keeps its bounded identity, and the suite was repeated.
- **Inventory reconciliation.** The current release inventory is 17 FAST +
  9 INTEGRATION + 1 PERFORMANCE + 4 GUI = 31 synthetic stages, plus 2 GAME
  opt-in stages. The handoff's "INTEGRATION 10 / GUI 3" is the non-GPU
  classification: `terrain-workflow` moves to GUI when GPU/RELEASE runs. The
  total 31 is unchanged, and no stage was added or removed this wave.
- **Focused oracles.** `object_merge.gd` **223 PASS / FAILURES: 0**, log
  SHA-256 `4879C47FED3708ABC30093B8D85BEA029FCB11B4F958FC3FA1B87F198994FAEC`;
  `semantic_merge.gd` **424 PASS / FAILURES: 0**, log SHA-256
  `7B9C1FB01C8E4AF47050C6D03F9671BA97902E776A939AC0EB4DD6A7077676AF`;
  `merge_ui.gd` **242 PASS / FAILURES: 0**, log SHA-256
  `ECA5408F1417BD63A788C56DEFE0DC8D21BEB2474906482A49E3056811AF8660`;
  `conflict_recovery.gd` **142 PASS**, log SHA-256
  `973747E124DEF615D1E7EA794FE00997B78E1A2DDBA59842C060D371616A3CFB`;
  `recovery_lock_race.gd` **30 PASS**, log SHA-256
  `3029A0BF467292CDCB2C2A986EDB3F7C9E4399487A4CA27A0402C70A6CEAB526`;
  `recovery_concurrency.gd` **18 PASS**, log SHA-256
  `043190398D85E22A1F547E4895193ED3203AC44D2E8808D9B69B78E63AE2F9A6`.
  `Test-PlaytestAssets.ps1` exit 0 with log SHA-256
  `99E982186A63F4E7D49DE3626373EFF01ADB31F386BCBD52B43EAC574FB4FAE1`.
- **Reconciled Night Shift 9 ledger.** Its early summary reports 16 FAST PASS
  on `31a83b5`; the later evidence and E-1539 report 17 PASS on `518d622`
  after the object-merge stage was registered. Both observations stand as
  history; the current release supersedes both with 31/31 synthetic PASS on
  `f301cc4`. The stale sentence is not deleted and is not treated as current.

## Honest limits

- No Battlezone Combat Commander process was launched. Real runtime
  appearance, gameplay and native playtest remain explicit operator opt-in;
  `nativeVerification` is `NOT_REQUESTED` and the two GAME stages are
  reason-coded skips.
- No rendered-pixel/GPU witness exists for the merge heatmap or selection
  outline; the evidence is production dialog and Top View state in the
  headless editor.
- Peak process memory was not measured. The memory objective is open.
- No genuine parallel engineering jobs ran; this wave was sequential. No
  parallel-execution evidence is claimed.
- External object insertion, external path insertion/removal, local whole-path
  removal and non-transform object fields remain explicit refusals. External
  deletion versus local modification is an explicit conflict when representable;
  keeping a locally modified object against an external deletion refuses because
  it would re-insert a native pointer identity, and removing an object that
  another native record references refuses at commit.
- A local path name/type edit is exported through the existing path writer but
  is not a separate merge unit; the whole point sequence remains the semantic
  unit.
- Automatic Autosave/Recovery of the newly adopted native object/path table is
  not separately witnessed beyond project save/reopen.
- The SRC-045 intake truncation is preserved as a finding, not repaired by
  rewriting history; T-113 owns the future intake fix.

## Ticket map

- T-102 — field-level object transform merge (closed this wave).
- T-103 — deletion-conflict semantics across local authoring state (closed).
- T-104 — immutable path re-expression and reorder safety (closed).
- T-105 — protected matrix/non-object bytes and baseline identity (closed).
- T-106 — pre-mutation candidate validation and identity assertions (closed).
- T-107 — measured performance and memory (closed; stage wall/CPU/peak-WS
  profile, isolated 512/1024/2048 merge peaks, real coverage fast path and
  fixture-copy reduction; GPU-upload timing remains an open honest limit).
- T-108 — Integrated Merge Workspace (closed; the existing merge surface is a
  right-bottom dock panel, 242-PASS dialog oracle, dock persistence and GPU
  workspace tests green). Dedicated heatmap pixel/theme/DPI witnesses remain an
  honest partial limit.
- T-109 — additional native authoring (open; blocked on evidence): the
  installed same-stem fixtures expose no unregistered practical prop/building
  class beyond the registered set, and Brave's only unregistered ODF is a
  unit/Craft record. Environment authoring is already native and verified. A
  new class needs a target reference asset with differential bytes; no
  name-only serializer is invented.
- T-110 — owner publication verification (closed; short/replaced/missing record
  read-back fails closed). T-115 carries bounded storage, unified validation,
  Graph Studio recovery and coherent observation.
- T-114 — release/takeover interleaving and 8.3 alias containment (closed;
  non-destructive release is reclaimed by the next acquisition, the
  interleaving witness leaves the new generation byte-identical, and a real
  8.3 alias of an outside tree fails closed).
- T-111 — cross-channel material dependency semantics (closed; cross-channel
  pairs refuse, independent lanes/blocks and agreed textures merge).
- T-112 — persistent validator cache adversarial integrity (closed; recursive
  dependency trees, response digest, observed-file correspondence, overflow
  authority restriction, bounded workshop limitation recorded).
- T-113 — intake must preserve the complete handoff source, not a summary
  (closed; verbatim source, sidecar, AGENTS.md rule and run-hygiene drift
  check).
- T-115 — recovery storage inventory and protected orphan cleanup (closed;
  byte-verified inventory, logical/unique/duplicate measurement, confirmed-only
  removal of unreferenced blobs in clean complete owner folders).
- T-116 — unified classifier/loader/writer/reload validation, independent Graph
  Studio recovery and coherent multi-member observation (closed; 22-PASS
  witness, isolated draft recovery, legacy authority and post-open change
  refusal).
- T-117 — portable recovery bundles and bounded artifact retention (closed;
  verified bundle manifest export and confirmed-only protected retention).
- T-118 — validator cache authority ordering (closed; per-subject completeness
  before read/publication, restricted uncached path, no global leakage).
- T-119 — validator cache trust boundaries (closed; bounded Workshop authority,
  keyed HMAC response digest, mandatory membership, fail-closed enumeration).
- T-120 — recovery storage and merge-recovery convergence (merge Autosave/
  Recovery delivered and verified, 18 PASS; blocked on operator authority for
  the remaining shared immutable baseline-store migration and active-dependency
  GC, which would move/delete existing recovery material. Competing embedded/
  external Graph Studio draft precedence remains a recorded non-destructive
  limitation: neither draft is deleted—the external file stays on disk and the
  embedded draft stays in the fingerprint-verified artifact—but only one is
  auto-offered).
