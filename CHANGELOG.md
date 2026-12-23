# Changelog

## 1.0.0

The first release. One exe, nothing to install: no Python, no scripts, no folder of helpers.

- **Nearly every map opens.** Until now it was about one in seven. Now also maps saved as text, the
  versions 1180 to 1203, old terrains and water, and maps whose land lies in another folder of their
  mod or in the game.
- **The world is the right way round.** Both views showed every map mirrored.
- **Playtest starts the game by itself.** It finds the game, the mod of the map and the folders of
  the Workshop, turns maps of newer versions into ones that 2.0.185 reads, and cleans up afterwards.
- **New Map works on every computer.** It has a blank map of its own, asks for a name and lists the
  mods that are installed.
- **Models are read directly** from the files of the game, without a helper program: also cliffs and
  tunnels that used to be missing.
- **Export never refuses because of gaps in a mod.** It copies your own files and names what is
  missing.
- A map can be dropped on the window or on the exe, and the whole land is in view after opening.

Everything before this is in the history of git, under the tag `before-1.0`.
