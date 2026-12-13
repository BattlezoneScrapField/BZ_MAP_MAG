# NS16 environment (SKY) field round-trip inventory (T-236)

Surface: `app/formats/sky_env.gd` decode/validate/encode, witnessed in
`app/tests/env_and_mission.gd` (FAILURES: 0 headless, NS16 run).

## Writable 1YKS fields (surgical fixed-offset writes, known layout sky-v1-7068 only)

| Field | Slot (1YKS body +) | Round-trip witness |
|---|---|---|
| fogColor (RGBA) | 0 | NS16 T-236 decode-back |
| fogStart | 16 | pre-existing slot-only diff |
| fogEnd | 20 | NS16 T-236 slot-only + decode-back |
| visibilityRange | 24 | NS16 T-236 slot-only + decode-back |
| sunPeriod | 28 | NS16 T-236 slot-only + decode-back |
| sunAngle | 32 | NS16 T-236 slot-only + decode-back |
| sunColor (RGBA) | 44 | NS16 T-236 decode-back |
| ambientColor (RGBA) | 60 | NS16 T-236 decode-back |

No-op `encode_sky({})` is byte-identical to source. Writes refuse on any
layout other than the exact verified 7068-byte chunk profile
(`is_writable` gate + decode-back re-verification inside `encode_sky`).

## Decoded read-only fields (surfaced, never writable)

`sunDirectionRad` (+36), `skyHeight` (+80), `skyTexture` (+84 cstring),
`skyColorHex` (+116 u32), `sunTexture` (+124 cstring), `domeMesh`
(EMOD +16 cstring). `validate_edits` refuses these keys (witnessed for
`skyHeight` in NS16; same WRITABLE_KEYS gate covers all).

## Present but uninterpreted chunks (bytes preserved verbatim in known-layout writes)

EMOD payload beyond the dome-mesh cstring, NIAR (rain), TLPS (rain splat),
` GOF` (multi-layer fog), RRIM, RATS (stars), TRPS (sky sprites), RTAW
(water environment), TLOB (lightning), _VNE, CVNE. Weather/water editing
through these chunks is **not implemented** — no semantics invented. The
native water surface on the map is the separate WAT/terrain pipeline
(`world.water` command), not the SKY RTAW chunk.

## Gaps carried forward

No new gaps found this pass: every decoded writable field now has an
individual round-trip witness. Uninterpreted-chunk editing remains
future evidence work (needs genuine-record differential walks like
Wave D), not an oversight in the current writer.
