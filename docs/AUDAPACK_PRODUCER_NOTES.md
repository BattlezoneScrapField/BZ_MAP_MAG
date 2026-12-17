# AUDAPACK producer field notes (NS24 Wave G / F90-04)

This note is project-side documentation only. The AUDAPACK packing engine is
not edited from BZ_MAP_MAG; producer-owned defects are transferred separately.

The compact archive producer reports both:

- `git_dirty=false` — the Git working-tree state at the captured checkout;
- `git.dirty=true` and `source_provenance=DIRTY` — the inventory classification
  over discovered files and packaging exclusions.

Those are separate facts and must not be conflated. In the handoff #90
comparison, Git reported 0 staged, 0 unstaged and 2 untracked paths, while the
inventory summary reported 494 tracked + 796 untracked discovered files because
the retired `.saipen/` tree is included in discovery accounting even though
compact packaging excludes it (`saipen_retired_legacy`). `git.dirty=true` in
that producer output therefore did not mean the checkout had uncommitted source
edits; it reflected the packaging inventory's classification (including excluded
historical files and untracked audit input).

For BZ_MAP_MAG's own audit contract, `git_dirty`/`source_provenance` must be
read with the Git status counts (`staged`, `unstaged`, `untracked` from Git
itself) and with exclusion reasons recorded by the producer. The producer
should expose those as distinct named facts instead of a single ambiguous
`dirty` flag; changing that belongs to AUDAPACK, not this repository.

BZ_MAP_MAG keeps its active contract on project-owned files
(`tools/Test-Acceptance.ps1`, `docs/acceptance-summary.json`, `docs/EVIDENCE.md`,
`docs/WORK_REGISTER.json`, `docs/WAVE_REGISTRY.json`, current ledger, current
release identity) and keeps the retired `.saipen/` tree as read-only local
history excluded from compact packaging.
