# Node Graph v2 schema and semantics (NS24 Wave D)

Status: implemented and verification-bound to `app/nodes/node_graph_v2.gd`,
`app/nodes/height_graph.gd`, `app/nodes/node_studio.gd`, and the mandatory
oracles `app/tests/ns24_node_graph_v2.gd` (stage `node-graph-v2`) and
`app/tests/ns24_shader_draft_safety.gd` (stage `shader-draft-safety`).
Historical v1 layers and their route stay operational; migration is explicit,
never automatic on project open.

## Layer record

A v2 layer is the normal `HeightGraph` layer record (enabled/opacity/legacy
parameters) carrying a `graph` field. `graph` presence is authoritative:

- no `graph` field or `graph: null` -> historical v1 layer, `links` route.
- any present non-null `graph` value -> v2-intent layer. Malformed or
  unsupported payloads never fall back to the v1 evaluator; their original
  bytes are preserved for diagnostics/recovery and validation/evaluation fails
  explicitly.

## Graph payload

```json
{
  "schema": "bzmag.node-graph/2",
  "version": 2,
  "name": "Input Height + Noise A + Noise B",
  "nextNodeId": 7,
  "nodes": [
    {"id": "n1", "type": "InputHeight", "label": "Input Height", "pos": [40.0, 80.0], "params": {}}
  ],
  "edges": [
    {"from": "n1", "from_port": 0, "to": "n4", "to_port": 0}
  ]
}
```

`SCHEMA_ID = "bzmag.node-graph/2"`, `SCHEMA_VERSION = 2`. Node identity is the
stable unique string `id`; identical node types may repeat with independent
parameters. Ports are typed (`HEIGHT`, `SCALAR`, `COLOR`, `TILE`, `SLOPE`,
`MASK`); numeric family compatibility (`HEIGHT`/`SCALAR`/`MASK`) is explicit;
other cross-type connections are rejected. Budgers: `MAX_NODES=64`,
`MAX_EDGES=192`, `MAX_OCTAVES=8`.

### Registered node types (17)

`InputHeight`, `Noise`, `Blend`, `Mask`, `Clamp`, `ExistingColor`,
`ExistingTile`, `Slope`, `ConstantMask`, `ColorBlend`, `ColorRamp`,
`HeightMask`, `SlopeMask`, `Threshold`, `TileSelect`, `OutputHeight`,
`OutputColor`, `OutputTile`.

### Canonical parameter schema (`PARAM_SCHEMA`)

`PARAM_SCHEMA` in `node_graph_v2.gd` is the single contract consumed by
normalization, validation, the Studio inspector bounds and migration fixtures.
Each parameter declares `type`, `min`, `max`, `step`, `default` (enums declare
`values`). Current ranges:

| Node | Parameters (type, range, default) |
|---|---|
| `Noise` | `seed` int 0..999999 (42); `scale` float 0.5..4096 (48); `amplitude` float 0..500 (12); `octaves` int 1..8 (1); `noise_type` enum simplex/value (simplex); `persistence` float 0.05..1 (0.5); `lacunarity` float 1..4 (2); `offset_x`/`offset_z` float -10000..10000 (0) |
| `Blend` | `mode` enum add/multiply/max/min/lerp (add); `weight_a`/`weight_b`/`weight_c` float 0..1 (1) |
| `Mask` | `low`/`high` float -10000..10000 (20/180, high >= low); `falloff` float 0..1000 (16); `strength` float 0..1 (1) |
| `Clamp` | `low`/`high` float -10000..10000 (-200/250, high >= low) |
| `ConstantMask` | `value` float 0..1 (1) |
| `ColorRamp` | `low`/`high` float -10000..10000 (-200/250, high >= low); `color_low`/`color_high` color int 0..0xffffff (0x665841/0xe2d4aa) |
| `HeightMask` | `low`/`high` float -10000..10000 (80/160, high >= low) |
| `SlopeMask` | `slope_low`/`slope_high` float 0..90 (5/30, high >= low) |
| `Threshold` | `tile_height` float -100000..100000 (100) |
| `TileSelect` | `tile_low`/`tile_high` int 0..15 (0/1); `tile_height` float -100000..100000 (100) |

Unknown keys, non-finite values, non-integral ints/colors, out-of-range values,
wrong enum strings and wrong types are rejected. `normalize_node` coerces
integral JSON floats and enum case to canonical types; malformed payloads keep
their raw bytes for diagnostics.

## Structural draft validity vs evaluation readiness

- `validate_graph_error(graph)` (structural draft validation) checks schema,
  version, arrays, node ids/types/params/positions, edge endpoints/ports/type
  compatibility, duplicate incoming edges, acyclic order and **output authority:
  at most one connected Output node per channel**. It intentionally accepts
  incomplete editable drafts (no Output node, disconnected Output, missing
  required inputs) so in-progress authored work remains a valid draft.
- `evaluation_ready_error(graph)` requires at least one connected Output and
  every required input present on every node in the active dependency closure
  rooted at the connected outputs.
- `compile_graph(graph)` normalizes and requires evaluation readiness; it
  compiles and evaluates only that active closure. Inactive/disconnected
  branches are never in the topological order, never allocate Noise kernels and
  never touch outputs.

### Required inputs and optional defaults

`REQUIRED_INPUTS`: `Blend` [a=HEIGHT, b=SCALAR] (c scalar optional, default 0
for add / neutral for multiply); `Mask` [height]; `Clamp` [height];
`ColorBlend` [base COLOR, paint COLOR] (mask optional, default 1);
`ColorRamp` [height]; `HeightMask` [height]; `SlopeMask` [slope];
`Threshold` [height]; `TileSelect` [height] (mask optional: falls back to
`height >= tile_height`); `OutputHeight`/`OutputColor`/`OutputTile` [channel
value].

### Output authority policy A

Exactly one connected Output node per channel (`OutputHeight`, `OutputColor`,
`OutputTile`). Two connected outputs of the same channel are rejected by
structural validation with the offending node ids; an Output node without a
connected input is inactive. Deleting the last connected Output leaves a valid
incomplete draft that is refused by preview/bake with an explicit reason.
Serialized node/edge array order never selects outputs; reordered arrays produce
identical outputs and quantized results.

## Numerical semantics and finite-value admission

- `Blend mode=add`: v1 parity `a + b + c` when all weights are 1 (c absent = 0),
  otherwise `a*wa + b*wb + c*wc`.
- `Blend mode=multiply` (F91-03): documented linear-weighted semantics
  `factor = lerp(1, b, wb) * (lerp(1, c, wc) if c connected else 1)`,
  `result = lerp(a, a * factor, wa)`. It never raises negative bases to
  fractional powers, stays finite and signed for negative noise/heights,
  fractional weights, zero bases and zero weights; exact v1 product at weight 1.
- `max`, `min`, `lerp` consume the same 0..1 weights with finite arithmetic.
- Every node result is admitted only if finite: non-finite numbers, non-finite
  Color components and tile indices outside 0..15 are rejected with the exact
  node id. Evaluation failure returns `ok=false` with empty channels, never
  partial heights/materials; committed documents stay unchanged; failed preview
  attempts keep the previous valid preview; failed bake keeps draft and preview;
  successful bake commits one atomic Undo step.

## Classification statuses (F91-01)

`classify_graph(raw)` returns one of:

- `v1` — null/absent graph field (historical route).
- `valid` — structurally valid and evaluation-ready.
- `incomplete_draft` — structurally valid incomplete draft (editable, not
  evaluable/bakeable yet).
- `unsupported_version` — schema id/version other than `bzmag.node-graph/2` / 2.
- `malformed` — wrong type, empty record, missing schema, corrupt nodes/edges,
  duplicate ids, unknown types, invalid params/positions, bad ports/edges,
  cycles, or ambiguous connected outputs.

Malformed/unsupported data is never replaced with an empty record and never
selects the v1 evaluator. A mutation witness that reintroduces the old
`is_v2_layer` fallback is killed by `node-graph-v2`
(`tools/Test-Ns24MutationWitness.ps1`).

## v1 -> v2 migration

`HeightGraph.migrate_layer_to_v2` / `NodeGraphV2.migrate_v1_layer` map each
v1 node type to one stable `v1_<name>` instance and preserve parameter/link
semantics. Unsupported v1 graphs (cycles, bad ports, no roots, invalid inputs)
return `{}` and remain on their working v1 representation; project open never
auto-migrates. Deterministic migration fixtures in `ns24_node_graph_v2.gd`
compare v1 and migrated v2 **final quantized** heights/materials for: default
height graph, custom Noise/Blend, Clamp boundaries, ColorRamp, ColorBlend,
ExistingColor, ExistingTile, Slope, HeightMask, TileSelect, multiple enabled
outputs, layer opacity, disabled layers, multi-layer composition, and shifted
map/region origins. Exact equality is required and asserted.

## Async evaluation identity (Wave E / F91-07)

Node Studio and Shader Graph evaluation run on one bounded worker with immutable
snapshots; identity includes document id/generation, edit/layer/draft revisions,
current v2 graph digests, color/tile identity, fill/gesture refusal, and preview
ownership. Latest requests coalesce; stale results are rejected without
replacing a newer preview/ownership; startup failure/close paths preserve the
previous valid preview. Shader Graph's synchronous `evaluate_and_preview()`
remains for deterministic one-shot callers; interactive UI uses
`evaluate_and_preview_async()`.
