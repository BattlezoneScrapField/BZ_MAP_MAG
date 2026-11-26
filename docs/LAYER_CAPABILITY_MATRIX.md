# Layer capability matrix (SAIHANDOFF-2 W5.3 / WP-042)

Status: first audited matrix, 2026-11-26. This is a written contract for what each
authoring domain can preview, compose, undo and export to the verified native formats.
It is grounded in `app/core/map_document.gd`, `app/formats/*`, `app/tools/*` and the
existing evidence in `docs/EVIDENCE.md`; it does not invent native chunks.

Vocabulary used below:

- **Preview**: an in-memory proposed change that `MapDocument` exposes through
  `preview_owner`/`preview_before`/`preview_after` and that any save/export guard
  (`has_active_edit_gesture()`, `has_preview()`) refuses to serialize silently.
- **Commit/bake**: `bake_preview()` or a document command that writes the composed
  result into the authoring state (`edits`, layer records) with one history entry.
- **Export**: `Snapshots.export_native()` writes a staged copy into the target folder;
  the source map is never edited in place.
- **Editor-only**: visible only in the Godot viewport; no native representation is
  claimed.

## Domain rows

| Domain | Native representation / verified write | Preview vs commit | Identity & ordering | Enable/Mute/Solo | Blend / combine math | Parent/group | Export outcome | Undo owner / byte preservation |
|---|---|---|---|---|---|---|---|---|
| Terrain height edits | TER v5 height lane, quantized to `package.granularity` (frequently 0.1 m) | Brush strokes and shape previews are previews; Apply/bake writes sparse `edits` | Sample index; commit order is chronological history, composition is base + edits | No separate layer toggle today (edits are always composed) | Additive override per sample: `base_heights[i]` replaced by `edits[i]` | None | Composed heights encoded into the staged TER; RGB/tiles and untouched lanes preserved | Global history `{before, after}` sparse maps; failed ops leave `edits`, UID counters and history untouched |
| Sculpt layers | No native layer chunks; values become TER heights when baked | Live `preview_owner="sculpt"`; `bake_preview()` commits one history entry | Stable per-document `uid` (`next_sculpt_uid`); array order is composition order | `enabled` and `opacity` affect composition; no Solo yet; Mute = `enabled=false` | Sparse per-sample delta × opacity × mask strength added to the committed height composition | None (planned W8 group UID) | Enable/opacity is baked into the staged TER heightfield; no custom chunks | Global history holds whole layer snapshots for add/remove/reorder/opacity; strokes are one transaction; undo restores exactly |
| Color layers (vertex RGB) | TER v5 RGB lane | Live 2D/3D composition; bake writes the RGB lane | Stable `uid`; array order is composition order | `enabled`, `opacity`; masks (include/exclude) | Per-sample RGB blended by opacity × mask over the committed color | None | Baked RGB encoded into the staged TER; unrelated bytes preserved | One history entry per stroke/edit; add/remove/duplicate restore UID counters |
| Procedural / height graph layers | No native graph; evaluated output is baked to height/RGB/tiles | Graph drafts and Preview are isolated; `bake_preview(staged layers)` commits | Stable `layer_uids`; array order is evaluation order; `MAX_LAYERS` baseline 8 | `enabled`, `opacity`; per-node parameters | Typed DAG per layer (height delta / color / tiles / mask), then layer composition per domain | None yet; subgraphs planned W9 | Baked channels only; graph text never serialized into native files | Bake pushes one history entry incl. layer stack and UID counters; stale async revisions are refused |
| Slope / Shape preview | No persistent native shape record; Apply writes height edits | Preview-only with `preview_owner="slope"`/`"shape"`; one-Undo Apply; Cancel restores | Preview owner token; no stable shape UID yet | `Live` toggle controls recomputation; a foreign preview cannot be cleared | Deterministic shape evaluation from the committed baseline (no cumulative drift) | None (non-destructive shape layer planned W8.3) | Composed heights baked exactly as a terrain edit | Apply = one history entry; Cancel restores `preview_before`; failed validation keeps the last valid preview |
| Objects | BZN 1192/1196 object records; capability tiers `VERIFIED_NEW_CLASS`, `TEMPLATE_CLONE_ONLY`, `PREVIEW_ONLY_UNSUPPORTED`, `MISSING_ASSET` | Placement ghost and move/rotate drags are previews; release commits | Base object index (removal is a set, so indices stay stable within the document) or addition `id`; `obj:base`/`add:` history keys | Editor-only visibility; no per-object opacity | Translation/rotation only; group translation is one atomic batch; group rotation around a centroid is one atomic batch | No native parent/group pointer; logical groups planned WP-043 | Supported writers emit only verified records; unsupported classes/teams refuse with a reason | Object and `object_batch` history entries; failed drags restore the captured transforms; native source bytes untouched until staged export |
| AI paths | BZN path tables (verified layouts only) | Path point drag/append/remove is a document edit, not a native file write | Native path id + point index; `native_path_ids` keeps identity across edits | None | Point coordinates only; no path-level blend | None | Only supported layouts are resizable; opaque records and object ids preserved | Path history entries per operation; delete/restore keeps ids |
| Water | WAT v5 occupancy mask + per-layer height slots; simulation bytes opaque | Coverage strokes and elevation edits are document state; the 3D surface is an editor preview | Layer index 0–7 (native) + block index | No per-layer enable toggle; layer existence is coverage | Occupancy is boolean per (layer, block); height is a single float per layer | None | Coverage/height encoded into the staged WAT; unknown simulation bytes preserved; no native water texture fields are claimed | Water stroke = one history entry; height change = one; undo recomposes coverage/height exactly |
| SKY / environment | Verified writable `1YKS` float slots on admitted layouts (`fogColor`, `fogStart`, `fogEnd`, `visibilityRange`, `sunPeriod`, `sunAngle`, `sunColor`, `ambientColor`) | 3D Fog & Lighting is an Approximate editor preview; authored values are committed to `environment_edits` | Layout id + field name; no per-field ordering | Preview checkbox; no Mute/Solo | Field replacement only; `fogStart < fogEnd` is mandatory for both preview and export; invalid pairs keep the last valid preview | None | Encodes validated floats into the exact admitted offsets of the staged `.SKY`; read-only layouts refuse | One history entry per Apply/Reset; source `.SKY` untouched outside admitted slots |
| Mission / profile metadata | BZN layout id, mod/mission profile selection, mission DLL override | Profile switches are document metadata, not terrain previews | Profile ids + override flags | None | None | None | Only verified profiles/routes; unverified layouts refuse Playtest/native conversion | Profile conversion snapshots object/label/odf/removal maps; Undo restores them |

## Cross-domain rules

1. **One authoritative document.** Every domain above lives in `MapDocument`; UI panels
   hold references, never copies of committed data. `document_id`/revision guards make
   stale async results refuse to publish.
2. **No generic blend enum.** Height uses additive overrides, color uses opacity × mask,
   water uses boolean occupancy, objects/paths/SKY have no blend. A universal
   "Blend Mode" applied across these domains would be false.
3. **Preview ownership.** Only one preview owner at a time; a foreign preview is never
   cleared by an unrelated tool. Slope/Shape/Gray/Node/Sculpt/Color previews carry
   owner + source revision.
4. **Undo.** The authoritative journal is chronological and global. Layer-local history
   filtering and dependency-safe local reversal are planned (W8.5) as a read-only
   filter first, then compensating transactions; no history surgery.
5. **Byte preservation.** Native export is staged and reimported; only admitted lanes
   (TER height/RGB/tiles, BZN verified records/paths, WAT coverage/height, 1YKS floats)
   are written. Opaque bytes are copied.
6. **Editor-only effects.** Procedural shading, water appearance, fog approximation and
   object grouping are labelled editor-only/approximate; they never claim BZCC parity.

## Not implemented yet (do not pretend otherwise)

- Solo preview on any domain; logical object/terrain groups; parent/child UID with
  cycle rejection; layer-local history filter or reversal; non-destructive Slope/Shape
  layers (W8.3); graph-as-layer integration (W9.5); localization-table name resolver.
  These are the next dependency-ready work packages (WP-043/044/046/047/048+).
