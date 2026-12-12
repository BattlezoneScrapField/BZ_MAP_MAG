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
