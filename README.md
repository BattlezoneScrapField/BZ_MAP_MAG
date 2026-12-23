<div align="center">

<img src="app/assets/icon.png" width="96" height="96" alt="">

# BZ Map Mag

**A map editor for Battlezone: Combat Commander. Shape the land, place things, press Playtest.**

[![Build](https://github.com/vacterro/BZ_MAP_MAG/actions/workflows/release.yml/badge.svg)](https://github.com/vacterro/BZ_MAP_MAG/actions/workflows/release.yml)

### [Download BZ_MAP_MAG.exe](https://github.com/vacterro/BZ_MAP_MAG/releases/latest/download/BZ_MAP_MAG.exe)

Windows 10 and 11, 64-bit. One file, nothing to install.

![The window: the land in 3D with its textures and objects, the same map from above, the brush on the right](docs/screenshots/main.png)

</div>

## A map in four clicks

1. Press **New Map**, type a name, choose the mod, the mission and the size, press **Create the map**.
   Or press **Open** and take the `.bzn` of any map, or drop it on the window.
2. Paint the land with the left mouse button, in 3D or from above. The brush is on the right:
   height, colour, texture.
3. Press **Place** and choose something from the list on the left, then click where it goes.
4. Press **Playtest** (F5). The game starts with your map as it is now.

**Export** writes the finished map into a folder of its own, ready for the game or the Workshop.

Windows may warn about an unknown publisher the first time, because the file has no paid
certificate: **More info → Run anyway**.

## What it can do

| | |
| --- | --- |
| **Land** | raise, lower, smooth, spray, exact slopes, terraces, mirrored halves, layers that can be switched off again |
| **Surface** | colour, the 16 textures of the map and how they blend |
| **Node graph** | noise, slopes and masks that make a landscape by rule |
| **Objects** | move, turn, copy, group, remove; new ones from the list of the game or of a mod |
| **Paths** | every path of the mission: points, name, kind |
| **Water, sky, fog, sun** | height and shape of the water, colours and distances of the sky |
| **Playtest** | starts the real game with the map, also with VSR, VRV and other mods of the Workshop |
| **Safety** | 64 steps of undo, a backup every three minutes, the opened map is never written over |

More about every page, and all the keys: **[Guide](docs/GUIDE.md)**.

## Which maps it opens

Maps of the versions 1180 to 1203 of the format, that is nearly everything there is for Combat
Commander and its mods, also old ones saved as text. Not the oldest ones of version 1100.

The game **2.0.185** itself reads maps up to version 1192. Playtest turns newer ones into what it
reads by itself, with the [map converter](https://github.com/vacterro/bz-map-converter) that is
inside the program.

## What it cannot do yet

- About twenty kinds of objects can be placed anew: spawn points, pools, scrap, rocks, trees and the
  usual buildings of the ISDF. Anything else can be copied once it stands on the map.
- A new map has no water. Maps that have it can be changed.
- The window speaks English only.

## Is it safe

The program never changes the files of the game or the map that you opened. It writes only where you
tell it to, and keeps its settings and backups in `%APPDATA%\Godot\app_userdata\BZ_MAP_MAG`.

## Building it

Needs [Godot 4.7.2](https://godotengine.org/download/archive/) with its export templates. Put
`godot.exe` on the `PATH` or set `GODOT` to its path.

```
run.cmd           starts it out of the sources
tools\test.cmd    runs the tests (needs PowerShell 7)
tools\build.cmd   makes build\BZ_MAP_MAG.exe
```

A push to `main` runs the tests on GitHub. With a new version in `app/project.godot` and a paragraph
about it in [CHANGELOG.md](CHANGELOG.md) it also makes the release.

How the files of a map are built: [docs/FORMATS.md](docs/FORMATS.md).

More tools for Battlezone: **[bz.shatai.ee](https://bz.shatai.ee)**
