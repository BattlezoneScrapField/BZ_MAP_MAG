# Alternative evaluation — Night Hunt 7/10 (The stranger's eyes)

Concrete options were compared before implementation choices; rejected
alternatives and measured trade-offs follow.

## Font-24 1120x690 layout

| Option | Trade-off / reason rejected or chosen |
|---|---|
| Keep fixed HBox/disabled-scroll layout and raise window minimum | Rejected: root margin reached 1859x751 in narrow base and 1353x1049 in Object Browser; window would exceed 1120x690. |
| Shrink or hide controls at large fonts | Rejected: loses discoverability/features; Stage 7 requires keeping the product's own look. |
| Flow outer bars + auto-scroll panels/toolbars (chosen) | Chosen: preserves all controls; measured margin 1859x751 -> 1120x690 and NodeStudio min 558 -> 220. |

## Disabled tooltip storage

| Option | Trade-off / reason |
|---|---|
| Mutate `tooltip_text` in place (old) | Rejected: stale refusal text stayed after enabling. |
| Global theme/tooltip patch | Rejected: broad side effects and custom tooltips lost. |
| Per-control `base_tooltip` metadata restored by helper (chosen) | Chosen: preserves each action description; disabled scan Layers missing 14 -> 0 across 11 surfaces. |

## Layers dock width

| Option | Trade-off / reason |
|---|---|
| Widen default left dock to fit 346 px content | Rejected: consumes 3D viewport space and changes default workspace geometry. |
| Hide labels/controls | Rejected: loses clarity. |
| Shrink content via HFlow rows, shorter label and ellipsis headers (chosen) | Chosen: panel measured 148 px <= 160 px dock; interaction_audit overlap passes. |

## History classification of empty materials

| Option | Trade-off / reason |
|---|---|
| Strip empty `"materials": {}` from every `MapDocument` height payload | Rejected: touches every undo/history producer and serialization path. |
| Split classifier table into duplicate checks | Rejected: more duplicate state/drift. |
| Teach `HistoryClassifier.domain()` that an empty `materials` dictionary is not a material change (chosen) | Chosen: one authority; populated materials remain `terrain_material`, height transactions index under `terrain_height`. |

## Node Studio toolbar at large font

| Option | Trade-off / reason |
|---|---|
| Keep vertically wrapping HFlow action/v2 bars | Rejected: bars measured 151+179 px tall, studio min 558, root 962. |
| Remove toolbar controls | Rejected: removes features. |
| One-row horizontal scroll wrappers + compact hint with full tooltip (chosen) | Chosen: all buttons retained; studio min 558 -> 220, root min 692 -> 624 <= 682. |

## Canonical verification placement

| Option | Trade-off / reason |
|---|---|
| Fold all checks into existing `interaction_audit.gd` | Rejected: already 19 scenarios and GPU runs should not inherit a new windowed dependency/focus steal. |
| Dedicated `stranger-eyes` GUI stage run headless (chosen) | Chosen: 50 focused checks in canonical RELEASE without GPU focus; GUI inventory 8, required 49, known 52, verdict 157 assertions. |

Decision: choose the smallest mechanism that removes each root cause while
preserving controls, existing layouts and operator desktop focus; all choices
are backed by committed evidence logs under `docs/acceptance-evidence/nh7-quality/`.

## Stage 8 prosecution decisions

- **MoveObject null-safety gap:** considered removing the editor guard vs
  keeping defense in depth; kept both and added a direct method test so a
  future mutant cannot hide behind `_require_document()`.
- **Disabled-reason gap across un-scanned surfaces:** considered widening only
  the test scanner vs fixing each surface and scanning all three surface
  groups (boot, studios, extra panels); chose fixing all 14 runtime-observed
  missing tooltips and extending tests for Sound Editor, Merge dialog, Target
  Profile/Mods, Node Studio and Shader Studio.
- **Clipped header titles:** considered unclipping/expanding the dock vs a
  hover tooltip; chose tooltip because it preserves narrow default layout
  while keeping the full caption reachable.
- **Shader Graph font-24 toolbar:** considered shortening button labels vs a
  wrapping toolbar vs horizontal scroll; chose one-row horizontal scroll with
  HBox, retaining all actions and dropping Shader Studio min height into the
  1120x690 window.
- **Older claims:** tested Stage 6 lock-shape and Stage 5 idle predicate
  mutants before trusting the older green claims; both were killed.

## Stage 9 artifact-road decisions

- **Tracked UID sidecars vs build exclusion:** tracked the two generated
  `.gd.uid` sidecars rather than exempting them from `-RequireClean`, keeping
  clean-checkout reproducibility and the dirty-tree guard intact.
- **Startup settings fix:** made startup camera load explicitly read-only
  (`persist=false`) rather than comparing/diffing settings bytes; explicit
  camera changes remain persisted and the behavior is testable without
  filesystem timing.
- **Smoke isolation:** gave build and acceptance smoke starts their own
  temporary `APPDATA` instead of relying on test scripts; rejected touching
  the real user profile or deleting settings for cleanup. Added timeout and
  PID-scoped stop instead of unbounded `-Wait`.
- **Release store cleanup:** kept all evidence-cited release folders
  (`Clean-Releases -Keep 3` planned 0 deletions) and used content-addressed
  hardlink dedupe (`Optimize-ReleaseStore -Apply`, 534.41 MiB logical
  reclaimed) rather than deleting cited builds.
- **Lifecycle oracle:** tests the actual built artifact in a private folder
  with real seeded settings and older certified `9bf6794` bundle; it verifies
  semantics after old version normalization and byte/mtime immutability after
  the new version rather than assuming the old artifact is format-neutral.

## Stage 10 release-review decisions

- Kept the Stage 1 SliderField in-editor Copy/Paste buffer rather than
  restoring `DisplayServer.clipboard_get/set`: restoring OS clipboard calls
  reproduced Windows `OpenClipboard` engine errors during focus races and
  would make the terrain-workflow predicate red; documented the exact trade-off
  in ENGINE_LIMITATIONS for the operator instead of a new clipboard feature.
- Corrected the Stage 9 PS 5.1 build claim in docs rather than rebuilding a
  new artifact under PS 5.1: the PS 5.1 build at `e1d3beb` had the same app
  sourceDigest `660e36...` and the final `1a4006b` artifact is identity-verified
  under PS 7.7.1; rebuilding would churn artifact identity without adding
  evidence for any product change.
- Kept the full headless INTEGRATION run as the single final suite run
  (one run on unchanged product inputs) and left windowed GPU/PERFORMANCE/
  RELEASE/GAME unrun under the operator desktop-focus request; strictReleaseReady
  is explicitly false and the candidate remains uncertified rather than claiming
  a release certificate.
