# Guide

## The window

- **Top left:** the menus, and below them the tools: Brush, Shape, Sel/Move, Place, Path, Water, Nodes.
- **Top middle:** Open, Save, Merge, Undo, Redo, Export, Playtest.
- **Left:** the map as a tree (Scene), its layers, the list of objects (Assets).
- **Middle:** the map in 3D and from above. The buttons above it change the page: both views, one of
  them, the node graph, a new map, the settings.
- **Right:** everything that belongs to the tool or the thing that you have chosen.
- **Bottom:** the map, the tool, the point under the mouse, the last message. **Log** shows them all.

**Find tool…** at the top right finds a command by its name. **View → Reset All Docks** puts every
part of the window back.

## Maps

- **Open** (Ctrl+O) takes a `.bzn` of the game or a `.bzmag` project. A file can also be dropped on
  the window or on the exe.
- **Save** (Ctrl+S) writes a project, `.bzmag`: your work with its layers. The map that you opened
  stays as it was, and the project needs it, so do not move it away.
- **Export** writes the finished map into a new folder, with your own files that belong to it, and
  reads it back to be sure.
- A backup is written every three minutes into a folder of the program. **File → Recover Autosave…**
  opens it.
- **Merge** takes over what somebody else has changed in the same map meanwhile.

## New map

Name, mod, mission, size, height of the land and folder. **Strategy** is the usual multiplayer map
with two bases, **Instant** is instant action against the computer. The map gets the paths that its
mission needs. Under **More** there are further mods and sizes.

## Looking around

| | |
| --- | --- |
| Turn | right mouse button |
| Shift the view | middle mouse button, or W A S D |
| Nearer, farther | wheel |
| Fly | **Fly** or F, then W A S D, Q down, E up |
| See the whole map from above | Insert |
| The view before | Alt+B |
| Only the view, nothing else | F11, back with Esc |

**Tex** shows the textures, **Obj** the models of the game, **Wat** the water, **Wire** the grid.

## Land

Choose **Brush** and paint with the left mouse button in either view. On the right you choose what
the brush does (Raise, Lower, Blend, Paint, Spray, Pick), its shape, its size and its pressure.
**Mirror X** and **Mirror Z** do the same on the other half of the map.

- **Color** paints a tint, **Tile** one of the 16 textures, **Blend** how strongly a texture covers
  the one below.
- **Shape** is for exact things: a ramp of a given angle, terraces, a flat plane, half of the map
  mirrored. Set it, look at the preview, press **Apply**.
- A shape or a sculpted change can also be kept as a layer: it can be switched off, faded and moved
  up and down later.
- **Nodes** makes land by rule out of noise, height, slope and masks. **Preview** shows it around the
  last point of the mouse, **Bake to Terrain** makes it real.

![The node graph: height and noise go through a blend and a clamp into the height of the land](screenshots/nodes.png)

## Objects

![A rock is chosen: its place and turn are on the right, the same spot is marked on the map from above](screenshots/objects.png)

- **Place** opens the list of all objects of the game and of the mod. Choose one, set its team and
  click where it goes. Objects marked `[VIEW]` can only be looked at, those marked `[CLONE]` are
  copied from one that is on the map already.
- **Sel/Move** chooses and drags. Shift keeps to the 2 m grid, Ctrl+click chooses several.
- The right side shows the place, the angle, the team and the label, and all of them can be typed.

## Paths

Choose a path in the tree or in the list **Path overlay**. **Path** lets you drag its points,
Shift+click adds one, Delete removes one. **Paths → New AI Path** begins a new one. Before a path is
removed the program looks whether the mission needs it.

## Water and sky

- **Water** works on maps that have water. Choose the layer, set its height, paint where it is,
  Shift takes it away.
- **Env** holds fog, view distance, sun and light. The preview in 3D is only roughly like the game.

## Playtest

**Playtest** (F5) starts the game with the map as it is now, saved or not. Steam must be running.

- The mod is the one of the map. **File → Target Profile & Mods** changes it and lists what is
  missing.
- The game gets a profile of its own for this, so your settings and saves are not touched. When you
  leave the game, the files of the test are removed.
- If the game is not found by itself, name its folder under **Settings**.

## Keys

| | |
| --- | --- |
| F1 | all keys |
| Ctrl+O, Ctrl+S, Ctrl+Z, Ctrl+Y, Ctrl+Q | open, save, undo, redo, leave |
| F5 | playtest |
| Alt+H | terrain brush |
| Shift+1 … Shift+6 | size of the brush |
| Shift+Q, W, E, R | square, circle, cone, bell |
| Shift+Z, X, C, V | pressure 10, 20, 50, 100 % |
| Shift+A, S, D, F, G | paint, spray, raise, blend, pick |
| `[` and `]` | turn the object by 15°, with Shift by 1° |
| Ctrl+drag on an object | turn it |
| Ctrl+D, Delete | copy, remove the object |
| Esc | stop what you are doing |

The middle mouse button held on a number gives a ladder of steps to pull it by.
