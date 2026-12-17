# Active project evidence — independent of retired orchestration storage

The AUDAPACK project audit contract reads active acceptance evidence from
project-owned files, never from the retired `.saipen/` tree:

- `tools/Test-Acceptance.ps1` — canonical acceptance definition and stage runner.
- `docs/acceptance-summary.json` — current RELEASE certificate, subject revision,
  source/artifact digests, effective graphics mode, stage verdicts/durations and
  structured failure inventory.
- `docs/EVIDENCE.md` — chronological proof log for implemented changes.
- `docs/NODE_GRAPH_V2_SCHEMA.md` — Graph v2 schema, parameter contract, output authority, finite admission and migration boundaries.
- `docs/PERFORMANCE_METRICS.md` — measured shader, Node Graph v2 and interactive mission-path costs.
- `docs/WORK_REGISTER.json` — lightweight task/status/changes/verification/
  remaining/next-action register for the current wave.
- `docs/WAVE_REGISTRY.json` and the current ledger — wave authority and clause
  disposition map.
- `BZ_MAP_MAG.release.json` / `BZ_MAP_MAG.manifest.json` — current published
  artifact pointer and manifest.
- NS24 mandatory stages: `shader-draft-safety` (`ns24_shader_draft_safety.gd`, FAST)
  and `node-graph-v2` (`ns24_node_graph_v2.gd`, INTEGRATION), plus the extended
  mutation witness `tools/Test-Ns24MutationWitness.ps1` and the disabled-by-default
  benchmarks `shader_eval_cost.gd` / `node_graph_v2_cost.gd`.

Historical `.saipen/evidence/suite/` receipts (128 generated files plus the old
declaration) remain in the local checkout as read-only retired history. The
compact packager deliberately excludes the retired tree, so the active contract
does not require those paths. None of the historical receipts have been edited,
fabricated or reintroduced wholesale into the source archive. If an audit needs
one specific historical receipt, migrate that file byte-for-byte and record its
SHA-256 rather than restoring the retired storage tree.
