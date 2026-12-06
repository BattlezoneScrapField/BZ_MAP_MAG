# Night Shift 9 execution ledger — T-96 / SRC-044

**Source receipt.** SRC-044 is the SAIPEN intake of
`SAIHANDOFF-BZ_MAP_MAG-72.md` (Night Shift 9). This file is the project-local
clause matrix for the increment that was actually executed; a one-line ticket
cannot express the handoff. Historical Night Shift 6/7/8 ledgers remain
authoritative for their waves and their unresolved rows are carried forward by
reference, never re-verified by inheritance.

Status vocabulary: **VERIFIED** (implemented and demonstrated by the named
oracle), **IMPLEMENTED** (code exists and parses, witness incomplete),
**PARTIAL**, **DEFERRED**, **NOT RUN**. Historical PASS results are never
transferred to a changed working tree.

Initial subject: `git HEAD e5b5ece`, clean tree, matching the Night Shift 9
audit baseline. The previous certified artifact `6a499d8-…` is a prior subject,
not proof for this tree.

## Wave A1 — native material authoring and semantic merge

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A1.1 | Establish the native semantic units of tiles, weights, drawn metadata and point flags | VERIFIED | `docs/FORMAT_RESEARCH.md` "Native material units", grounded in VRV `TerrainFile.h`, `EditorBrushHost.cpp` and `EngineEditorBrush.h`: four independent tile nibbles (one per texture layer), three per-sample coverage lanes, a block-wide drawn word and a per-sample point-flag byte. |
| A1.2 | Author an additional native material channel with invalidation, refresh, Undo/Redo, persistence and export | VERIFIED | Brush `Blend` page (lanes 1–3, coverage 0–255) drives `MapDocument.dab_material()` on coverage layers 2–4. `app/formats/terrain_v5.gd` stores sparse `weight_edits`, uniform-compresses a block exactly like the native writer, composes the 3D weights image and Top View coverage preview; `materials_changed` names the lane. `semantic_merge.gd` case 33 proves stroke, one-Undo, redo and invalidation; case 32 proves uniform recompression; case 31 proves project save/reopen and native export/reimport; case 34 proves recovery without the source folder. |
| A1.3 | Exact original/local/external identity and stale-preview revalidation | VERIFIED | The plan carries `tileBaseline/tileLocal/tileExternal` words and three per-lane `weightBaseline/weightLocal/weightExternal` byte arrays; commit compares all of them before mutation, in addition to the existing height/colour arrays. Cases 29–31 and the existing cases 8/25/26. |
| A1.4 | Independent material changes merge; conflicts stay explicit | VERIFIED | Case 29: local lane 0 and external lane 1 of the same block merge. Case 14/15: coverage-only and mixed colour/coverage changes merge. Cases 30/31: same-unit conflicts require canonical `t<lane>:<block>` / `a<lane>:<sample>` decisions; undecided, foreign-unit and non-conflict decisions are refused. |
| A1.5 | Coupled native fields stay coherent; opaque channels stay protected | VERIFIED | Tile nibbles merge as whole authoring units, never through generic byte merging. Point flags (layer 5) and the drawn-layer word (layer 7) refuse any external change; case 12 covers both, case 29 proves the drawn word is byte-identical through merge, undo, redo and native reimport. |
| A1.6 | Merge dialog exposes the material category without discarding decisions | VERIFIED | `merge_ui.gd` 205 PASS: the "Material conflicts" category lists the exact coverage key, shows the coverage detail, requires a decision, applies it and keeps an independent external change. Stale-selection D1 rows below share the same run. |
| A1.7 | Material conflicts are spatially navigable, region-scoped and heat-mapped | VERIFIED | Tile and coverage conflicts are grouped into deterministic native-block regions (`tileRegions`/`coverageRegions`, ascending first-block order, canonical `t<lane>:<block>` / `a<lane>:<sample>` keys preserved). The production dialog navigates material regions, rectangle selection covers connected regions, native blocks and exact samples for category 3, and the Top View palette carries a separate material channel (material category, all-categories filter, block deltas). `semantic_merge.gd` case 35 proves deterministic region identity; `merge_ui.gd` 226 PASS proves region navigation, all three selection modes, the material heatmap channel and the decision block delta. |
| A1.8 | Runtime visual verification of authored coverage | NOT RUN | No Battlezone process was launched. All evidence is offline codec/state/export/reimport plus headless editor UI; runtime appearance remains operator opt-in. |
| A1.9 | Rendered-pixel witness for the material heatmap and selection outline | NOT RUN | The witness is the production dialog, the plan and the Top View cell state in the headless editor; no desktop screenshot or GPU pixel capture was made. |

## Wave A1b — native capability matrix

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A5.1 | Distinguish inspect/create/edit/delete/round-trip/merge and protected channels per native class | PARTIAL | `docs/COMPATIBILITY_MATRIX.md` TER row now separates authored RGB/tile/coverage, merged height/RGB/tile/coverage and protected point-flag/drawn channels. A single full per-class matrix covering every object/path class in one table is still outstanding; the existing matrix remains the authoritative inventory and is updated per verified feature. |

## Wave A2 — additional native serializer

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A2.1 | One additional evidence-backed native object serializer | VERIFIED | `mograss02` (I76Building prop) is registered as a 1196-only builder with the exact `Tree` unit name, mass `760052.0` and inertia `105467664.0` read from the native record. `compatibility_truth.gd` rebuilds every in-map occurrence byte-identically inside its 279-byte record boundary (pointer ids 18+), places a new instance from scratch, edits it, duplicates and deletes it, proves undo/redo, saves/reopens the project and exports natively with the class and edited position preserved. The `versions` gate refuses the class on the unverified 1192 layout and on a direct builder call. |
| A2.2 | Runtime load and appearance of the new class | NOT RUN | No Battlezone process was launched; `engineLoad` and `gameplayBehavior` stay `NOT_RUN` in the registry for this class. |

## Wave D1 — stale merge selection outline

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| D1.1 | Invalid, empty and off-map rectangles clear the published overlay selection | VERIFIED | `select_regions_in_rect()` routes every no-selection outcome through one publication path. `merge_ui.gd` (log SHA-256 `2DC625…`) proves a published rectangle becomes zero active keys and an empty Top View selection for an empty and a fully off-map rectangle, while an earlier conflict decision survives. |
| D1.2 | Rendered pixel evidence for the outline | NOT RUN | The witness is the production dialog plus Top View state publication in the headless editor, not a desktop screenshot. |

## Wave C2 — physical containment and positive lock ownership

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| C2.1 | Recursive recovery cleanup must stay inside the owning root | VERIFIED | `Snapshots.remove_tree(path, root)` checks canonical membership at every recursion, so a path outside the root is refused. `conflict_recovery.gd` (log SHA-256 `A706DF…`) proves an outside tree and its sentinel survive, and an owned tree plus its junction entry are removed. |
| C2.2 | Reparse points are never traversed or deleted through | VERIFIED | `Snapshots.is_link_path()` opens the parent handle and queries the entry, and `remove_tree` removes only the link entry itself. The fixture creates a real `mklink /J` junction: the target survives, and a substituted junction at the exact lock path refuses acquisition while its target is untouched. |
| C2.3 | Reserved Windows names, traversal, trailing spaces/dots refuse cleanup | PARTIAL | `_safe_tree_entry()` refuses CON/PRN/AUX/NUL/COM1-9/LPT1-9 (including extension forms), separators, `.`/`..`, trailing spaces and trailing dots; all are unit-witnessed. Creating a real trailing-dot entry through the normal filesystem was refused by the host, so that specific fixture is SKIPPED and no claim of a physical trailing-dot deletion test is made. Hardlinked and symlinked blob entries are now witnessed to remove only the entry while the original name and bytes survive. |
| C1.1 | Positive owner identity before acquisition success | VERIFIED | `_acquire_target_lock()` writes the owner record through a handle it keeps open for the whole ownership and publishes nothing without it; `_lock_owned()` re-reads the record before the artifact rename and fails closed. `conflict_recovery.gd` and `recovery_lock_race.gd` cover ordinary publication through the verified path. |
| C1.2 | Two concurrent stale-lock reclaimers must not delete a live replacement | VERIFIED | Liveness is the open owner handle, not the PID: Windows refuses to delete a file (and the directory holding it) while the owner process holds it open, so the reclaimer's delete probe is the serialization point. `recovery_lock_race.gd` starts three independent OS processes behind one barrier on the same stale lock: exactly **1 acquires / 2 refuse**, the winner holds the canonical path, release leaves no lock, and no artifact is published. |
| C1.3 | Release is bound to the exact ownership generation | VERIFIED | Each acquisition carries a fresh token in the owner record. `_release_target_lock()` closes the handle, re-reads the record and removes nothing when the token changed; `recovery_lock_race.gd` overwrites the record with a foreign generation while a lock is held and proves release leaves the directory and the foreign bytes intact. |
| C2.4 | Physical containment, not lexical membership, for uncertain identity | VERIFIED | `_entry_state()` is tri-state (plain / reparse point / unreadable parent). `_physical_entry_state()` walks every intermediate component through its parent directory and refuses junctions or unopenable parents; `remove_tree()` fails closed on `ENTRY_UNCERTAIN`, removes a final-entry link as the link entry, and re-validates before the final removal. `conflict_recovery.gd` (142 PASS) proves an intermediate ancestor junction, a parent that is a file, a directory substituted after validation, nested unexpected directories with a junction, hardlinked and symlinked blobs, and Windows case aliases. |

## Wave B3 — heatmap rendering cost

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| B3.1 | Derive heatmap block state once, not per draw/decision | VERIFIED | `TopView` caches the derived block colours and sorted membership per plan/category change; a decision delta updates only the named blocks. `merge_ui.gd` proves 10,000 individual decisions trigger zero palette rebuilds and exactly one cached block update each; a 64-block dense palette rebuild measures 290 µs. A rendered-pixel witness remains unclaimed. |

## Changed production files

- `app/formats/terrain_v5.gd` — coverage edits, uniform encode, material maps, tile/drawn accessors.
- `app/core/map_document.gd` — coverage dabs, persistence, merge-state restore, validation.
- `app/core/semantic_merge.gd` — tile-nibble and coverage three-way merge, decisions, revalidation, history, material conflict regions.
- `app/ui/merge_dialog.gd` — material category, material region navigation, all-category spatial selection, material heatmap deltas, one empty-selection publication path.
- `app/render/top_view.gd` — coverage preview layer, separate material heatmap channel, material region/block selection outlines.
- `app/render/terrain_view.gd` — incremental 3D weights refresh.
- `app/tools/brush_panel.gd` — Blend surface, lane/coverage sliders.
- `app/editor.gd` — Blend brush command.
- `app/formats/recovery_state.gd` — `weightEdits` in the canonical state record.
- `app/bridge/snapshots.gd` — generation-bound target locks with an open-handle liveness probe, tri-state entry identity, physical component containment, fail-closed tree removal.
- `app/formats/bzn_objects.gd` — `mograss02` 1196-only I76Building builder and per-class version gate.
- `app/tests/semantic_merge.gd`, `app/tests/merge_ui.gd`, `app/tests/terrain_workflow.gd`, `app/tests/conflict_recovery.gd`, `app/tests/compatibility_truth.gd` — witnesses.
- `app/tests/recovery_lock_race.gd`, `app/tests/recovery_lock_child.gd` — three-process takeover witness and contender.
- `app/tests/object_merge.gd` — native object/path merge oracle (55 PASS).

## Independent witnesses

- `res://tests/semantic_merge.gd`: **400 PASS / FAILURES: 0**, log SHA-256
  `2EBA233EE7139D50D7216A9FAE3690A838F269A1054FC896244FC9B7522E33D6`.
- `res://tests/merge_ui.gd`: **217 PASS / FAILURES: 0**, log SHA-256
  `2842DB2A2BFC0542858D4D608944BDC2FAFE618E692D003C49C34F6853B6DC5A`.
- `res://tests/conflict_recovery.gd`: **123 PASS / FAILURES: 0**, log SHA-256
  `A706DFB2F3541841AD7144585FDFD445F32CB14338D342641A4F54E9BA3074E9`.
- `tools/Test-Terrain.ps1`: exit 0, three chained `FAILURES: 0` verdicts;
  log SHA-256
  `AE28B3658B570FDA0FF1F671F13D736A03CAA2A85BF62A2E84880F72278529DE`.
- Canonical FAST on source revision `06676a5`: `VERDICT=PASS_PARTIAL EXIT=0
  PASS=16 FAIL=0 TIMEOUT=0 BLOCKED=0`, master log SHA-256
  `48ED26838E9D3F0219D2BD048472E73B55F1465F166B0E4DF8C8A92D38DD1AC3`.
- Canonical RELEASE on clean `ce9aafa` with GPU:
  `VERDICT=READY_FOR_RELEASE EXIT=0 PASS=30 FAIL=0 TIMEOUT=0 BLOCKED=0
  SKIPPED=2` (only the two reason-coded GAME skips), `strictReleaseReady=true`,
  artifact `verified=true`, master log SHA-256
  `7531DC10CB814D3B0335A8D37CE98D8F48D68F4087833B9A1ECFA358D79EE07A`.

## Certified artifact

`ce9aafa-cc8c0008ae5e-clean-be5e3c2921af` (sourceDigest
`cc8c0008ae5e474df70990956e93b8959e03748a9d39f534ce205a47845cb175`,
artifactDigest `be5e3c2921afa096cf9a4c9a65af4ef9ac10227d79ebc0f63a842832847e73df`,
PCK `f69d62b0e25c86e18652bd23553a3808b2fd7102cc551220583b734dc39e040f`,
EXE `ae29b51b12e607fe011f73db5e0a1e0912f4f022ee977c9baf9c769db57b549b`).
An earlier RELEASE attempt correctly failed `build-integrity` on the previous
T-95 root PCK; the clean rebuild resolved it.

## Open follow-ups for the next wave

- A3: native object/path three-way merge with stable native identity.
- Rendered-pixel witness for the conflict heatmap and selection outline.
- The semantic-merge FAST stage now needs 300 s: expanded material-region
  coverage measured 214 s on a fresh scratch tree against the former 180 s cap.
  That is a scope-justified cap, not a performance improvement; trimming the
  per-case fixture copies remains the optimization obligation.

## Honest limits

- Material merge requires an explicit decision per conflicting tile lane or
  coverage sample but has no region navigation or heatmap yet (A1.7 deferred).
- The drawn-layer word's exact bit meaning (including bit 8) remains
  unestablished; it is preserved and protected, never authored.
- Target-lock liveness rests on Windows delete-sharing semantics of an open
  `FileAccess` handle; no named mutex or byte-range lock is used. After the
  generation check, release's final unlink is still path-based, bounded by the
  empty-directory guard, and 8.3 short aliases are not canonicalized (only case
  and `.`/`..` aliases are).
- No real BZCC run: native runtime appearance and playtest validation of
  coverage edits remain operator opt-in.
- The historical T-94/T-90 operator blockers and the accepted-history semantics
  are unchanged.

## Wave A3/B/C — native object and path three-way merge (T-98)

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| A3.1 | Stable native object and path identity | VERIFIED | Object identity is the kind=8 pointer id plus the record span and matrix offset from `BznObjects.read`; path identity is the path-table id. Non-positive or duplicated ids refuse the merge with a named ambiguity error. Labels and array positions are never identity. |
| A3.2 | Narrow object transform merge | VERIFIED | Independent position/orientation changes merge; identical changes converge; same-field differences require a canonical `o<pid>` decision; local deletion versus external modification requires `o<pid>:delete`; a one-sided deletion is adopted or kept. Every external record is compared outside its 64-byte placement matrix, so class, label, team, pointer references and unknown tail bytes must be byte-identical or the merge refuses. |
| A3.3 | Native path merge | VERIFIED | A path is one semantic unit keyed by its path-table id because points carry no per-point identity. Independent sequence changes merge, both-sided differences require `p<id>:points`, and external name/type or path-table membership changes refuse instead of rebinding references. Points are normalized to `PackedVector2Array`. |
| A3.4 | Product integration | VERIFIED | The production Merge dialog exposes an "Object/path conflicts" category (5 categories total) with canonical keys, object/path detail, viewport focus through the existing focus path, Apply gated on every decision, and the spatial rectangle controls explicitly disabled for point identities instead of silently doing nothing. |
| A3.5 | Transaction verification | VERIFIED | The merge keeps the existing exact-document/generation gate, adds exact object/path plan equality, is a non-destructive preview, refuses undecided conflicts, and commits through one atomic `merge_state` history entry. The external BZN becomes the adopted baseline and local decisions are re-expressed as edits relative to it. Undo/redo restore both the tables and the overlays; project save/reopen, native export/reimport, an unaffected-record byte witness and the full authoring/decision slice pass. |
| A3.6 | External object insertion and external deletion versus local modification | DEFERRED (refused) | The external-insertion case, and the case where the external package deletes an object that the local side also modified, refuse with explicit errors because keeping or rebinding that object would change its native pointer identity. The local-deletion-versus-external-modification direction is decided explicitly. Widening the scope is future Work, not a claim. |
| A3.7 | Rendered viewport witness | NOT RUN | The witness is the production dialog and document state in the headless editor; no desktop or GPU pixel capture was made. |

## Wave 2 final report — T-96/T-97/T-98/T-99/T-100 delivered

### Actual editor-facing capabilities

- Material conflicts have connected native-block regions in the production merge
  dialog, spatial rectangle selection in all three modes (connected regions,
  native blocks, exact samples), a separate material heatmap channel with
  local/external block deltas, material selection outlines, and an
  all-categories filter that combines height, colour and material without
  conflating them.
- Recovery and project publication locks refuse to steal or release another
  live ownership generation; a dead owner is reclaimed exactly once.
- `mograss02` (I76Building prop) is creatable from scratch on 1196, editable,
  duplicable, deletable, undo/redo, save/reopen and native export/reimport with
  byte-identical 279-byte records and a per-class layout gate.
- Native object position/orientation and whole path point sequences merge by
  stable pointer/path identity with explicit canonical conflict decisions,
  undo/redo, save/reopen and native export/reimport.

### Ticket dispositions

- **T-96 DONE** — wave-1 certified increment (artifact `ce9aafa`).
- **T-97 DONE** — P1 lock serialization and fail-closed containment; 15-PASS
  three-process race, 142-PASS conflict-recovery, three chained green
  Test-Terrain stages.
- **T-99 DONE** — additional native serializer; compatibility truth and object
  authoring green; engine load and runtime `NOT_RUN`.
- **T-100 DONE** — material regions/selection/heatmap; semantic-merge 412 PASS,
  merge-ui 226 PASS, canonical FAST green.
- **T-98 DONE** — narrow native object/path three-way merge with stable
  pointer/path identity, explicit conflicts, undo/redo, save/reopen and native
  export/re-import.

### T-98 identity baseline as implemented

- Object identity is the native pointer id (`kind=8` tag) plus the record span
  from `BznObjects.read`; labels are not unique and array indices are not
  identity.
- Path identity is the path-table id; point arrays carry no per-point identity,
  so a whole path sequence is the semantic unit until evidence establishes
  otherwise.
- Duplicate or missing ids must refuse; unknown tail bytes, record boundaries
  and kind=8 reference counts must be preserved; unsupported classes refuse.
- The merge must integrate with the existing dialog/category/decision/commit
  machinery, not add a parallel stack.

### Native object/path merge scope

A narrow but complete slice ships: object transform and whole path point
sequence three-way merge with stable identity. External object insertion,
external deletion versus local modification and path membership changes are
explicit refusals because they would rebind native identity.

### Additional native serializer evidence

Ten `mograss02` records in Brave (279 bytes each) rebuild byte-for-byte; the
class is refused on 1192 by the version gate; the full place/edit/duplicate/
delete/undo/redo/save/reopen/export/reimport slice passes in
`compatibility_truth.gd`. No BZCC run, so engine load and gameplay behaviour
stay `NOT_RUN`.

### Material dependency semantics (handoff §9)

NOT INVESTIGATED this wave. The cross-channel texture-ID/coverage dependency
policy (E1-E3) is open: the independent-field merge is unchanged, and composed
preview plus dependency conflicts are not implemented.

### Material heatmap and spatial selection scope

Implemented as described above; the heatmap is editor-only, uses incremental
block deltas, and never touches native bytes. Rendered-pixel/theme/DPI
witnesses were not made; only headless cell-state assertions exist.

### Actual rendering witnesses

None. No GPU stage, desktop screenshot or Battlezone process was used.

### Recovery ownership guarantees

Live ownership is the open owner-file handle (Windows delete denial), so a
recycled PID with no handle is stale and a live owner cannot lose its lock
between the check and the reclamation. Release is generation-bound. Takeover is
serialized by the delete probe; three independent OS processes produced exactly
one acquire and two refusals. Limits: the guarantee rests on Windows
delete-sharing semantics; release's final unlink is path-based after the
generation check; 8.3 aliases are not canonicalized.

### Peak memory

Not measured this wave.

### Comparable performance

- `semantic-merge` FAST stage: 235.1 s on the clean final tree (214 s on a
  fresh scratch tree); its cap was widened 180 s -> 300 s for the expanded
  material coverage. This is a capacity adjustment, not an optimization.
- `merge-ui`: 203.4 s of its 240 s cap (15% headroom). Trimming per-case
  fixture copies remains an open optimization obligation.

### Exact verified current distribution

Head `31a83b5`, clean tree, canonical FAST `PASS_PARTIAL`: 16 PASS, 0 FAIL,
0 TIMEOUT, 0 BLOCKED, 16 level skips; master log SHA-256
`7F2A3BA47059A39DF8A210D513CCA5192966C302CF1767788F881303CC009188`.
No clean RELEASE or distribution was built this wave, so no new artifact
certificate exists; the last certified artifact remains
`ce9aafa-cc8c0008ae5e-clean-be5e3c2921af`.

### Synthetic release readiness

FAST is green on the clean head; a canonical synthetic RELEASE on a clean
build of this head has NOT been run. The `ce9aafa` certificate must not be
transferred to this tree.

### Separate native-runtime status

No Battlezone process was launched. All runtime and visual claims remain
operator opt-in.

### Honest remaining full-source obligations

- Object/path merge scope extensions: external object insertion, external
  deletion versus local modification, and path membership changes are explicit
  refusals today.
- Handoff §9 cross-channel material dependency policy (E1-E3).
- Rendered-pixel witnesses for heatmap and selection.
- Recovery: shared baseline dedup, bounded retention, ownership-aware orphan
  cleanup, portable bundles, unified classifier/loader/writer/reload guard,
  competing drafts.
- Validator cache completeness; integrated Merge Dock; remaining per-class
  matrix completion (A5.1 partial); memory measurement; merge-ui fixture trim;
  clean RELEASE.
