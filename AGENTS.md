# For those who work on this program

- The program is a Godot 4.7.2 project in `app/`, written in GDScript.
  - `app/formats`: the files of a map (BZN, TER, TRN, WAT, SKY, MSH, DDS). See `docs/FORMATS.md`.
  - `app/core`: the opened map, undo, layers, mods, checks.
  - `app/bridge`: saving, exporting, starting the game.
  - `app/render`: the two views. `app/ui`, `app/tools`, `app/nodes`: the window.
- `run.cmd` starts it, `tools\test.cmd` tests it, `tools\build.cmd` builds it. The tests are listed in
  `tools/tests.txt`. A new test goes there, too. After a change in how the game is started or how a
  map is written run `tools\test.cmd -Groups any,game` on a computer with the game.
- Tests must not need files that are not in this repository, except those of the groups `game` and
  `maps`. The maps in `app/tests/maps` belong to the owner of this repository.
- Bytes that are not understood are kept as they are. A map that was opened and exported without a
  change is the same, byte for byte.
- The world of the game is left-handed: x east, z north. Do not mirror it.
- A gap in the files of a mod is a warning, never a reason to refuse.
- The map converter comes from its own repository. `tools/get-converter.ps1` holds its version and
  its checksum.
- A release: raise `config/version` in `app/project.godot`, write `## <version>` in `CHANGELOG.md`,
  push to `main`. GitHub does the rest. Push to GitLab, too.
- No paths, names or keys of anybody's computer in the repository. No files of the game or of other
  authors.
