# Reference inventory

All seven configured Windows reference roots were available on 2026-11-21.

| Root or input | Evidence used |
|---|---|
| `V:/__STORE_V/_SOFT/Steam/steamapps/common/BZ2R` | Public 2.0.185 executable and stock resources. Executable SHA-256 `2319fb1cbb3a1d35e8d3ffddb501f8b9518db1c9ebab893d34d7024d8535f426`. |
| `V:/___VAC/__K/__CODE/_MISC/_BZDECOMP/vrv` | Source at e4ed71d. `TerrainFile.h`, `TerrainShape.h`, `EditorTerrain.h`, `EditorBrush.h`, `EditorPath.h`, `EditorPathHost.cpp`, `EditorSaveHost.cpp`, `SoundPoints.h`, `MapCreator.h`, and `tools/bzn_compat.py`. |
| VRV `BATTLEZONE/DOCS` | Local `CMDLINE.md`, `ADVANCED_MAP_MAKING.md`. `/config`, standalone mission argument, `/startedit`, `/noscript`. |
| `V:/__STORE_V/_SOFT/Steam/steamapps/workshop/content/624970` | 97 item directories on this machine. Workshop BZTC Total Coop fixture inspected read-only for 4096 m benchmark. |
| `V:/___VAC/_BATTLEZONE` and `__ARCHIVE/BZFORUM_SITE_CLONE` | Available working archive and offline forum mirror. |
| Mirror's `BZ2_ENGINE_KNOWLEDGE` | Inventoried modules including BZMapTools, BZNTools, Lua API and stock AI plans. |
| `V:/___VAC/__K/__CODE/_TAMPERMONKEY/_WIN95THEME/Wintage` | `themes/goldendefault.json`, the shipped source of the 21 palette tokens. Local SAIPEN `UI.md` defines Verdana, non-AA and bevel rules. |
| Workspace `BZNTools/` | HEAD 7ee7de243a89115248294093931ac2b0186608d3, remote `https://github.com/vacterro/BZNTools`, MIT. Clean index and worktree here despite the archive observation. Checked-out files show LF in index and CRLF in working copy with `core.autocrlf=true`. Built a copy under ignored `build/`. |
| Workspace `map_references/` | Brave complete terrain fixture and blank missing-TER fixture. |
| Workspace `editor_orig/`, `Editor_vrv/`, `mapping1.txt`, `screenshots/` | Editor configuration, paths and visual parity inputs. The 26 supplied screenshots include the overhead relief, terrain tools and path guide. |
| Workspace `_TerrainEditor/`, `_TerrainEditor2/` | Compiled references kept as-is. No execution. |

The outer workspace currently has no Git metadata. The local graph CLI was discoverable, but its coordinated `list_projects` call refused the inherited Windows DACL on `C:/Users` and the stdio fallback did not initialize. Source files and executable/reference runs supplied evidence for the claims here.

[In-game editor discussion](https://steamcommunity.com/app/624970/discussions/0/1694914735997179510/) · [Battlezone Scrap Field research](https://github.com/BattlezoneScrapField) · [Modding guides](https://battlezone.fandom.com/wiki/ModdingGuides).

## NS14 C1 — unsupported practical native classes (2026-12-12, T-198)

Read-only census; **no serializer was written or authorized by this table**.
Acceptance for any future class remains the C2 checklist in
`docs/NIGHT_SHIFT_14_LEDGER.md` (genuine record → boundaries → pointer
semantics → version admission → reconstruction → lifecycle → byte integrity →
capability matrix). Classes without that evidence stay read-only (`[VIEW]`)
or clone-only (`[CLONE]`), exactly as the Object Browser reports today.

**Verified baseline.** `VERIFIED_NATIVE_CLASSES` (`app/formats/bzn_objects.gd`)
registers 14 ODFs under 9 engine labels: spawnpnt (pspwn_1), deposit
(uepool01), scrap (npscrx), I76Building (morock03, mograss02, morock01,
mopalm02, ibwseg, ibwstr), powerplant (ibpgen), i76sign (iblite), and
building_25 (ibsbay/supplydepot, ibtcen/techcenter, ibtrain/barracks) — each
with `BINARY_DIFF_VERIFIED` + engine-load evidence from genuine Stock/Brave
records.

**Engine-label census.** `ENGINE_NATIVE_CLASS_LABELS` (`app/core/asset_index.gd`,
derived from 3,600 loose ODFs / 412 classLabels / the 2.0.185 executable)
names 68 terminal C++ classes. 59 have **no** verified new-record builder.
A fresh read-only scan of the same 3,600 ODFs (Stock BZ2R + VRV checkout)
confirms every uncovered label has real ODF instances — the gap is record
semantics, not asset absence:

| Priority cluster | Labels (ODF count) | Posture |
|---|---|---|
| Static props / vegetation | plant (46: aeggrass01, aegpine1…), terrain (66), i76sign-family remainder | Read-only. `plant`/`terrain` are the largest practical pools; a genuine same-stem record with verified boundaries is the T-125/T-109 unblock condition. |
| Buildings | factory (12), armory (4), commbunker (4), commtower (6), extractor (9), recycler (4), teleportal (1), powerlung (1) | Read-only / clone-only per entry. `building_25` proves the 25-record tail shape for three siblings; each new building still needs its own differential proof — no extrapolation. |
| Defensive structures | turret (15), turrettank (7), shieldtower (2), jammer (2), powered (3) | Read-only. |
| Vehicles / craft | wingman (33), morphtank (5), assaulttank (7), apc (2), artillery (1), bomber (1), aircraft (1: ivscout_h_vsr — the exact class T-109 already inspected), constructionrig (5), sav (1), tug (3), fv_walker (3), iv_walker (2) | Unit/Craft records: inspected instances exist (T-109) but new-record authoring needs pointer/sequence proof per class. |
| Mission / gameplay objects | objectspawn (75), artifact (7), beacon (2), flag (2), kingofhill (1), camerapod (1), computer (2), person (5), animal (2), boid (1) | Read-only; mission-semantics risk highest — never synthesize from ODF name alone. |
| Pickups / mines / misc | ammopack (1), repairkit (1), moneybag (1), satchel (3), mine (1), minelayer (4), proximity (4), tripmine (5), weaponmine (6), spraybomb (14), spraymine (3), magnet (9), flare (13), torpedo (8), daywrecker (3), seeker (2), sensor (3), service (4), servicepod (2), scavenger (4), recyclervehicle (4), wpnpower (18) | Read-only. |

**PAK/DOCP note.** T-141’s DOCP v2 reader already opens packed entries
(read-only); packed-only classes therefore do not block *reading*, only
*authoring* — admission for a new class still requires a genuine loose
reference record with byte-level reconstruction proof. Counted above from
loose ODFs only.

**Unblock condition (unchanged, operator-owned).** T-125 (genuine
differing-stem/archived reference package) or a T-109 target-class decision
with a same-stem reference record. Until then every row above stays
`[VIEW]`/`[CLONE]` and T-198 closes as inventory-only.

## NS15 Wave C — candidate-class record probe (2026-12-12, T-213)

Read-only probe `app/tests/native_class_probe.gd` parses the genuine
fixtures with the production `BznObjects.read()` (exact record boundaries),
resolves ODF stem → `classLabel` through the production asset index (loose
`parse_odf_file` first, DOCP v2 packed entries after — 1,179 stems resolved),
and walks each candidate record's tail signature after the 64-byte matrix.
**No serializer was admitted by this probe**; admission still requires the
C2 checklist (genuine record → boundaries → pointer semantics → version
admission → byte-identical reconstruction → lifecycle → capability matrix).

| Candidate | Genuine fixture records | Boundary evidence | Admission verdict |
|---|---|---|---|
| plant | Brave 1196: 16 (mopalm02 ×6 @278 B, mograss02 ×10 @279 B); Stock 1192 plgr: 0 | One distinct tail signature across all 16; record bytes differ only by ODF-name length (278 vs 279). The tail is exactly the verified `i76building` GameObject tail — both ODFs are even labeled `plant` in their baked ODF headers (`mopalm02.odf`, `mograss02.odf` under `bz2r_res/baked/Worlds/Mire/Props/`), yet the binary layout is the already-verified I76Building shape, and both stems are already registered writers (`mograss02` 1196-only, `mopalm02` 1192+1196 BINARY_DIFF_VERIFIED). | **No new class.** `plant` is a counterexample to label-driven admission: the ODF `classLabel` does not select the binary builder. The two genuine plant ODFs in fixtures already author through the verified i76building builder; remaining plant ODFs (46 pool) stay `[VIEW]`/`[CLONE]` until each stem gets its own reconstruction proof. |
| factory | Stock 1192 plgr: 1 (`ibfact`, 304 B) | Single record; tail starts `(5,4)` + extra `(1,1),(4,4),(4,4)` prefix block before the mass/inertia float run — a factory-specific prefix the verified `building_25` tail does not have; tail is ~29 B longer than the building_25 shape at equal ODF-name length. | **Candidate, not admitted.** Genuine record + boundaries exist; needs differential reconstruction of the prefix block and suffix (pointer semantics, version admission 1192) before any writer. n=1 in fixtures — a second genuine factory record (different stem/map) is required to prove the shape is class-stable, not stem-specific. |
| turret | Stock 1192 plgr: 2 (`ibgtow` 313 B, `ibgtoww1` 315 B) | Two stems, one distinct tail signature; record bytes differ only by ODF-name length (313 vs 315). Full tail walk (NS15 cc-resolve): `(2,1)=0` building byte, `(4,4)=0`, three `(5,4)` floats (10000.0/10000.0/0.0 — health/energy pools in both records), `(2,1)=0`, then the shared GameObject mass/inertia/vector block, `Gun Tower` name string, flag byte `0x4c`, `0xffff` pair, powerFlags=1, trail `0xff`, post-trail pair `(4,4)=1,(2,1)=17`, zeros, pointer slot, ending `(1,1)=1,(2,1)=1`. Mass/inertia differ per stem (ibgtow 1774993.75/416851008.0; ibgtoww1 2563827.5/780746688.0) and are registered per-stem. | **ADMITTED (NS15 cc-resolve, T-213).** `turret` builder registered for `ibgtow` + `ibgtoww1`, 1192-only, `binaryMatch=BINARY_DIFF_VERIFIED` (both genuine records rebuild byte-identical in `compatibility_truth.gd`), `engineLoad=NOT_RUN`, `gameplayBehavior=NOT_RUN` — engine witness still needs explicit operator authorization. Object Browser/Attributes lifecycle proven (place/edit/duplicate/delete/undo/redo/save/reopen/export/reimport in the same oracle). Updated census at that time: 16 verified ODFs / 10 labels; 58 uncovered (superseded by T-248 below). |
| wingman | Stock 1192 plgr: 5 (`ivmbike`, `ivmisl`, `ivscout`, `ivtank`, `ivintc`) | Three tail signatures across five stems — differences are the unit-name string length only (signatures agree modulo the `(2,N)` name record). All five open with `(4,4)` + three floats before the zero-length length-prefixed pair the verified tail lacks; longer suffix (~33 B). | **Candidate, not admitted.** Unit records: sequence/pointer-identity semantics (the `(4,4)` head field) must be established before authoring; a wingman is a controllable vehicle, so a wrong tail is a runtime-behavior risk, not just a visual one. Needs reconstruction + engine-load witness (native runtime stays NOT_RUN without operator authorization). |
| terrain | 0 records in both fixtures (66 ODF pool) | No genuine record in authorized fixtures. | **Blocked on reference.** Unblock is the T-125/T-109 condition (genuine same-stem record with verified boundaries). Stays `[VIEW]`. |
| objectspawn | 0 records in both fixtures (74–75 ODF pool) | No genuine record in authorized fixtures; mission-semantics risk is the highest of the set. | **Blocked on reference.** Never synthesize from ODF name alone. Stays `[VIEW]`. |
| wpnpower | 0 records in both fixtures (18 ODF pool) | No genuine record in authorized fixtures. | **Blocked on reference.** Stays `[VIEW]`. |

**Next engineering step (no operator decision needed).** Extend the probe
into a reconstruction check for `turret` first (two-stem class-stable
shape), then `factory`/`wingman`, in the `compatibility_truth.gd` T-99
pattern: rebuild each genuine record from spec + transform and demand
0-byte-diff inside the record boundary, create/edit/delete/Undo/Redo and
save/reopen through the document, export/reimport byte-compare. Native
runtime testing remains NOT_RUN unless explicitly authorized; a class
that passes byte reconstruction but has no engine witness keeps its
`engineLoad: NOT_RUN` honesty (the `mograss02` precedent). Capability
matrices are unchanged by this probe — no class was admitted — and the
Object Browser keeps reporting every candidate above as
`[VIEW]`/`[CLONE]`/`[MISS]` exactly as before.

## NS17 Wave E — Factory + Drop Off differential walk (2026-12-13, T-244)

Re-walked with the production `BznPaths`/`BznObjects` readers (Godot
headless probe, `FAILURES: 0`, both tails fully consumed):

- **`ibfact` (factory), 304 B, start 1170, seq 8388619, team 0, flag8=4.**
  Tail: `(5,4)=0.0`, `(1,1)=0`, `(4,4)=0`, `(4,4)=0x0090000c`,
  `(2,1)=0`, then the shared GameObject float block
  (1.0, mass 11852039.0, 1/mass, 0, 1e30, inertia 10701527040.0,
  1/inertia), 3× zero `(9,12)` vectors, `(2,1)=7` + `(2,7)` "Factory",
  flag block 0x6c/0xffff/0xffff/powerFlags=3/trail 0xff, `(4,4)=0`,
  `(2,1)=0`, `(4,4)=0`, `(8,4)=0` (pointer slot), `(4,4)=0`, ending
  `(1,1)=1,(2,1)=1`. Fully walked: 202/202 tail bytes.
- **Pointer word decoded: `0x0090000c` = high16 0x0090 (144) << 16 |
  low16 12.** The NS16 reading holds exactly: low 16 bits are the
  companion drop-off *sequence*. Corroboration: `ibrecy` (312 B) shows
  the same host shape — two-float prologue `(5,4)=3.0,(5,4)=0.0`,
  `(1,1)=0`, `(4,4)=0`, `(4,4)=0x0070000a` (low16 10), mass block
  (mass 6246761.0), name "Recycler", powerFlags=3, same ending
  `(1,1)=1,(2,1)=1`. Two hosts, same word shape, different low words.
- **Companion `ipdrop` in plgr is the Armory's, not the Factory's:**
  339 B, seq 19, label "autonav", flag8=12, name "Armory Drop Off",
  prologue `(2,32)` fixed string + `(4,4)=0xffffffff`, no `(1,1)=1`
  ending (ends `(1,1)=0`). So the factory's low-word 12 does **not**
  resolve to the `ipdrop` record that follows the factory in the file
  (flag8=12 does, which is exactly how it could be mistaken for one);
  nor does it equal the factory's own sequence low bits (11). 12 is
  most plausibly a *team/slot index* into a drop-off table whose
  semantics one record cannot pin down. The NS16 companion hypothesis
  ("12 = the following ipdrop") is therefore **not** corroborated:
  the following ipdrop is the Armory's drop-off (name + label), and
  its sequence is 19.
- **Admission verdict: still NOT admitted.** Missing for a writer:
  (1) pointer-word semantics (144<<16 | 12: two unknown fields);
  (2) a second genuine factory record with a different pointer word
  to prove the shape is class-stable; (3) companion create/delete/
  remap lifecycle (does placing a factory allocate a drop-off?
  sequence allocation rule unknown). Internally the factory tail is
  already expressible from the verified building tail + prologue +
  ending byte, so the blocker is semantics, not bytes. Record stays
  read/clone-only; `ipdrop` likewise (its builder shape differs:
  `(2,32)` prologue string, no building byte, `(1,1)=0` ending).

## NS17 Wave E — Wingman / ObjectSpawn / WpnPower census refresh (T-244)

Probe rerun 2026-12-13 (production readers, asset-index labels):
plgr 1192 `wingman` = 5 genuine records (`ivmbike`, `ivmisl`,
`ivscout`, `ivtank`, `ivintc`; 314–322 B, tail signatures share the
`(4,4),(5,4)×3,(2,1),(2,6)` unit prologue). That is genuine-record
evidence the NS16 note lacked (it counted only conversion stems):
the five share one tail shape, so a *craft-family* builder is now
reconstruction-feasible in principle. Still **not admitted**: no
byte-identical from-scratch rebuild witness exists yet, owners/
sequence semantics unwalked, and a serializer from ODF class labels
alone remains forbidden. Next step is a turret-style differential
rebuild witness (`compatibility_truth.gd` pattern) — filed as the
Wingman follow-up, not done by inference.
`objectspawn` 0 and `wpnpower` 0 genuine records in both fixtures —
unchanged, nothing invented. Coverage stays 10/68 labels,
16 verified ODF stems; `engineLoad=NOT_RUN` for everything here.

## NS17 Wave E — SKY uninterpreted chunks (T-244, read-only inventory)

`plgr.SKY` (7068 B, layout `sky-v1-7068`) chunk census re-verified:
`_YKS` header, `1YKS` 212 (8 writable fields in force: fogColor,
fogStart, fogEnd, visibilityRange, sunPeriod, sunAngle, sunColor,
ambientColor), `EMOD` 1808 (dome), `NIAR` 116 (rain precipitation),
`TLPS` 360 (rain splat), ` GOF` 488 (multi-layer fog), `RRIM` 8
(reflection/mirror), `RATS` 64 (starfield), `TRPS` 3596 (sky
sprites), `RTAW` 36 (water environment), `TLOB` 224 (lightning
bolts), `_VNE` 32 + `CVNE` 16 (environment params/color). The eight
`1YKS` fields remain the only writable surface; weather (`NIAR`/
`TLPS`), layered fog (` GOF`), lightning (`TLOB`) and SKY water
environment (`RTAW` — distinct from terrain/WAT authoring) stay
structurally readable and byte-preserved. No genuine-record
differential exists between two SKY files differing in exactly one
of these chunks, so no field admission is possible this wave;
admission needs a before/after genuine pair per chunk.

## NS17 T-249 — SKY chunk-pair census over the full Stock corpus (2026-12-13)

Method: parsed all 68 `.SKY` files under the installed Stock tree
(`bz2r_res` + `maps`) into chunks; grouped by layout signature
(tag+size sequence); within each layout group, bucketed files by the
hash tuple of **all chunks except one target** and looked for buckets
with ≥2 members whose target-chunk bytes differ. Targets: `NIAR`
(weather/rain), `TLPS` (rain splat), ` GOF` (layered fog), `TLOB`
(lightning), `RTAW` (SKY water environment).

Result: **zero differing-only-here pairs for every target.** The
corpus has exactly two layout signatures (12-chunk ×61, 11-chunk ×7
without `CVNE`), and inside them the target chunks never vary in
isolation: whenever a target chunk differs between two files, at
least one other chunk differs too. The chunks do vary across the
corpus (distinct byte values: NIAR 15/116 B, TLPS 40/360 B,
 GOF 9/488 B, TLOB 4/224 B, RTAW 21/36 B; sizes constant per chunk),
and the datapak presets (`dawn/day/moon/night.sky`) differ in `1YKS`
as well — they are scene presets, not single-field differentials.

Verdict (honest no-pair-recorded gap): no genuine-record pair in the
authorized corpus isolates any of the five chunks, so **no new
writable field is admitted**; the eight verified `1YKS` fields
remain the only writable surface and the five chunks stay
byte-preserved read-only. Admission now has a precise precondition:
a genuine pair (e.g. a map and its variant, or a future Stock file)
differing in exactly one of these chunks, or an engine-side witness
that names the fields. SKY `RTAW` remains distinct from terrain/WAT
authoring. Terrain/WAT unchanged.

## NS17 T-248 — Wingman ADMITTED (2026-12-13)

Differential rebuild witness completed: all five genuine Stock plgr.bzn
1192 wingman records (`ivmbike` 321 B, `ivmisl` 322 B, `ivscout` 315 B,
`ivtank` 314 B, `ivintc` 320 B) rebuild **byte-identical** through the
production `wingman` builder in `app/formats/bzn_objects.gd`, witnessed
in `app/tests/compatibility_truth.gd` (T-248 block, `FAILURES: 0`
headless, incl. place/edit/duplicate/delete/undo/redo/save/reopen/
export/reimport lifecycle on the Stock document). Derived shape:
prologue `(4,4)=0` + three pool floats + `(2,1)=6` pilot-length byte +
`(2,6)` "ispilo", mass block with two inertia values, three non-zero
`(9,12)` vectors replayed byte-exact per stem (`vectorsHex`;
field semantics still open), shared 0x6c flag block powerFlags=3,
per-stem trail byte (4/5/9/255/255), ending `(1,1)=1,(2,1)=1`.
1192-only; 1196 refused. `engineLoad=NOT_RUN`,
`gameplayBehavior=NOT_RUN` — a wingman is a controllable vehicle, so
runtime behavior remains unwitnessed until an authorized BZCC run;
native authoring admission is about bytes + lifecycle, not gameplay.
Updated census: **21 verified ODFs / 11 labels**; 57 uncovered.
ObjectSpawn/WpnPower remain 0 genuine records; Factory remains
unadmitted (pointer-word semantics + second record needed).

## NS18 Wave I — Factory second-record search, corpus-wide (2026-12-14, T-258)

Wide census over every `.bzn` in the installed BZ2R tree, `map_references/`
and the VRV reference checkout (956 files total; 383 at version 1192, 59 at
1196, the rest pre-1192 / text / unparseable headers):

- `ibfact`/`ibrecy` byte occurrences at 1192/1196: exactly **3 files** —
  `maps/Missions/Instant/PLGR/plgr.bzn`, `plgr-stage/plgr.bzn` and
  `vrv-native-export/plgr.bzn` — all three **byte-identical**
  (SHA-256 `ce7cbd1b6145c456…`, 30,763 B). They are one genuine record
  stored three times, not three records.
- Every other `ibfact` occurrence sits in a pre-1192 layout (1183–1189) or
  the 1200 text layout, which the production readers refuse
  (`supports_object_table`/`supports_path_table` are 1192/1196-only);
  decoding those layouts to harvest records would require admitting an
  unverified layout admission the project has explicitly declined
  (1197 object tables stay out until verified; the same discipline
  applies a fortiori to 118x).
- **Verdict: no second genuine Factory record exists in the authorized
  corpus.** The single `ibfact` record (304 B, seq 8388619) plus its
  `ibrecy` corroboration remain the only host evidence; the pointer
  word `0x0090000c` semantics stay unresolved (144<<16 | 12, most
  plausibly a team/slot index — one record cannot pin it). **No Factory
  writer is admitted.** Admission precondition unchanged: a second
  genuine 1192/1196 factory record with a different pointer word, or an
  engine-side field witness. The corrected NS17 finding stands
  untouched: the plgr `ipdrop` is the Armory's (seq 19); the companion
  hypothesis stays disproved. ObjectSpawn/WpnPower likewise remain at
  zero genuine records. Coverage unchanged: 21 verified ODFs / 11 labels.
