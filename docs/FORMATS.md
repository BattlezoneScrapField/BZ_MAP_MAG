# The files of a map

How the files of a Combat Commander map are built, as far as this program reads and writes them. What
is not understood is kept byte for byte. Numbers are little-endian. The world is left-handed: x east,
y up, z north.

| File | Holds | Code |
| --- | --- | --- |
| `.bzn` | objects, paths, mission | `bzn_layouts.gd`, `bzn_objects.gd`, `bzn_paths.gd`, `bzn_text.gd` |
| `.trn` | size, textures, sky and music, as text | `map_package.gd` |
| `.ter` | the land | `terrain_v5.gd`, `terrain_old.gd` |
| `.wat` | the water | `water_v5.gd` |
| `.sky` | sky, fog, sun | `sky_env.gd` |
| `.inf`, `.des` | name, rules, description, as text | `map_package.gd` |
| `.msh`, `.dds` | models and pictures | `msh_model.gd` |

A `.bzn` names its land in `g_TerrainName`. The `.trn`, `.ter`, `.wat` and `.sky` of that name may lie
beside it, in another folder of the same mod or in the game (`terrain_folders.gd`). About four in ten
published maps use that.

## BZN

Three lines of text (version, kind of save, binary or not), then the values.

- **Binary:** each value is a byte for its kind, 16 bits of length and the data. **Text:** the same
  values in the same order, with names.
- **Versions.** Combat Commander writes 1180 and higher. 2.0.185 reads up to 1192. From 1193 on some
  objects have more values, 1197 and later differ again; the
  [map converter](https://github.com/vacterro/bz-map-converter) turns them into 1192. Up to 1183 the
  value `independence`, up to 1186 `saveFlags` is one raw character. From 1198 on a truth value
  `turnOff` stands before the last two blocks.
- **An object** begins with its ODF, its number, its team, its label, a flag, an identifier and a
  matrix of 64 bytes: three rows of direction and the place. What follows depends on the class of the
  object. If bit `0x800000` of the number is set, the object has no label.
- After the last object come 640 bytes `groupTargets`, the name of the mission DLL, the areas `[AOI]`
  (identifier, team, two truth values, two numbers) and the paths.
- **A path:** the word `AiPath`, an identifier, a name, the points as pairs of x and z, a kind: 0 one
  way, 1 there and back, 2 round. The name may be missing.

## TER

`TERR`, 32 bits of version, then four signed 16-bit numbers: least x and z, greatest x and z, in points
2 m apart. The greatest ones do not belong to the map any more.

**Version 5**, the usual one: blocks of 16 × 16 points, x first. Each block begins with eight flags,
one for each layer: 0 is one value for the whole block, 1 is 256 values.

| Layer | For each point |
| --- | --- |
| 0 | height, 32-bit float |
| 1 | colour, 3 bytes |
| 2, 3, 4 | how strongly textures 1, 2 and 3 cover the ones below |
| 5 | flags of the point, meaning unknown |
| 6 | for the block: four textures, 4 bits each, the lowest is the base |
| 7 | for the block: which of the four are drawn, bits 0 to 3; the rest is unknown |

**Version 4** is the same without packing: 2820 bytes a block. **Version 3** has a record of 164 bytes
for 16 × 16 points with 4 × 4 heights of 16 bits, in units of `HeightGranularity`; its coordinates count
in fours. The game draws straight lines between them. Versions 1 and 2 belong to maps of version 1100 and
are not read.

## WAT

`WATR`, version and the same four coordinates. **Version 5:** 15 layers of 160 bytes, the height of the
layer first, then one byte for each block of 16 × 16 points: a bit for every layer that has water there.
**Version 2** has 92 bytes a layer and coordinates in fours.

## SKY

`_YKS`, then pieces: a name of four letters, a length, the data. The usual file has 7068 bytes and twelve
pieces. The program changes these places in the piece `1YKS` of such a file, and only reads all others:

| Place | Value |
| --- | --- |
| 0 | colour of the fog, 4 floats |
| 16, 20 | where the fog begins and ends |
| 24 | view distance |
| 28, 32 | length of a day in hours, hour of the sun |
| 44 | colour of the sun, 4 floats |
| 60 | light from everywhere, 4 floats |

## MSH

The models of the game. The parts hang together as a tree, each with its place, its points and its
materials. A part with the flag `0x400` is not drawn: these are shapes for hits (`0x500`) and helpers. The
names of the parts say nothing about that.
