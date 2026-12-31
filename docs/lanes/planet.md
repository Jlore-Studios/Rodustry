# Lane: planet

The map of the planets (`PlanetDialog`): what a frame of it costs as it opens, stands, is turned and is zoomed.

## What it does

- **What lies on a planet comes by name.** `PlanetRenderer.marks` (a host's to set, off as upstream) has the filled sectors, the outlines, the sides,
  the arcs and the orbits come as one step (`PlanetMarks`), in place of the corners of thousands of triangles each frame. `PlanetMarks.meshes`
  gives those back, which is what is drawn where there is no memory for a mesh, and what the spec holds to upstream's own.
- **They are meshes in the ViewportFrame** (`roblox/client/render/Surface`): one for all that is dark, one for outlines and sides, one for the arcs, one
  for the grid's lines and one for each orbit. A turn moves the camera and the six sides of the sky. Each line was a frame of its own before, moved,
  sized and turned in each frame.
- **Nothing is told that is as it was.** The ViewportFrame goes with the planet that is looked at, so its way around the sun moves nothing.
- **While the camera moves no large mesh is told anything.** Roblox takes in all of a mesh again when one color of it is told, some 10 ms a frame in
  Studio before this. The planets' light, the arcs' colors, the lines near the pointer and all widths stand until the map rests. What must follow is a
  small mesh (the sector under the pointer, what pulses, a sector's sides), and what fades is a part's `Transparency`.
- **At rest one large mesh is told in a frame, with all there is for it** (`may` in `Scene`): in every second frame for what is late, and in one of 30
  for the light of planets that go on turning. A planet is in pieces of 3,000 triangles, so the largest is 4,778 vertices with what else is told.
  All is caught up some 40 frames after the last move.
- **An atmosphere's picture is shown once it is whole.** Until then the one before is stretched to where the planet is.
- **What the 270 sectors look like is looked at every 15 frames** (`PlanetDialog.stands`, a host's to set, 0 as upstream). What pulses, is chosen or is
  under the pointer is drawn in each frame.
- **The opening** reads and makes the meshes a part a frame: the lines and the sectors first, then the planets. What reads a planet's 43,740 corners
  was 90 ms in the first frame.
- **A map that was open once is there at once** for a minute (`scene.keeps`, set in `Screen`), and its meshes go with the world if that is left before
  (`scene:spare`). They are some 18 MB of the 80 that a client has.

## Numbers

`lune run tools/planet`, 1140x520, against main at 2454491e6. What is told is a count, the same on every machine and in each of three runs:
properties set and methods called, a frame. The milliseconds are Lune's for the client's own script, the middle of three runs.

| | told, before | told | objects, before | objects | script, before | script |
|---|---|---|---|---|---|---|
| Turned | 2,173 | 29 | 653 | 16 | 43 ms | 2.6 ms |
| Zoomed | 1,734 | 25 | 583 | 16 | 43 ms | 2.6 ms |
| Standing | 393 | 12 | 114 | 2 | 32 ms | 2.0 ms |

"Vertices" are those of the meshes that were told anything in a frame, which Roblox's own part goes by. Main has no such meshes. Before is this
lane's first version, which was tried in Studio.

| | vertices, first version | now | most in a frame | frames with more than 1,000 | with none |
|---|---|---|---|---|---|
| Turned | 8,848 | 31 | 347 | 97% to 0% | 80% |
| Zoomed | 6,930 | 2 | 54 | 88% to 0% | 97% |
| Standing | 2,459 | 218 | 4,511 | 42% to 3% | 63% |

A turned frame's script, in Lune: `PlanetRenderer.render` 0.7 ms, the atmosphere's pixels 0.6, the icons (`renderProjections`) 0.3, `SpriteFrame` 0.2,
`Scene` 0.2, `Surface` 0.2, the sectors 0.1 and what the dialog draws over them 0.1. It was 5.1 ms in the first version.

The opening (`lune run tools/planet opening`): 12,695 told at most in one frame on main, 5,670 now, and the slowest frame's script was 214 ms and is 13. The lines
are there after 6 to 19 frames (in the first on main), the planet after some 50 (28 on main, which were longer ones).

What still is told in a turned frame: the sectors' icons, some 14, the sky's 6 parts, the atmosphere's place, the camera, and what is under the pointer.

## Other screens, Erekir and many sectors

Counts of `lune run tools/planet`, vertices of what was told in a frame, the same in each run. `tests/roblox/PlanetSizes.spec.luau` holds them.

| | standing | turned | zoomed |
|---|---|---|---|
| Serpulo, 2560x1440 | | 5 | 2 |
| Serpulo, 812x375 | | 12 | 0 |
| Erekir, 1140x520 | 590 to 251 | 469 to 104 | 438 to 93 |
| Everything researched, its owner on a server | 2,790 to 1,699 | 1,925 to 635 | 1,932 to 152 |

- **What pulses is a mesh of its own** (`Surface.live`), of four outlines. Erekir's were in one with 16 that don't.
- **More than 40 outlines that pulse had a new large mesh made in each frame, for as long as the map was open.** They can't be in the large one, and so were
  always missing from it. An owner on a server with everything researched has 52, and a map that never came to rest. Now only what the large one could
  hold counts. More than four of them are told their colors in every third frame, and stand while the map moves, as the arcs do.
- **On a large screen the atmosphere's picture is finer once the camera stands**, 256 pixels a side in place of 128: a texel was more than six of the
  screen's pixels. It takes twice as many frames, and isn't made while the map moves.
- **A sector's sides may be off by a part of a pixel**, 0.025 at rest, however large the screen and however near the camera.

## A core that starts or lands

`lune run tools/states launch` has the loadout, a start and a landing. Nothing was changed for them: the loadout tells Roblox nothing once it stands (0.1
moved a frame), a start moves 148 sprites a frame and a landing 261, all of them upstream's lines and dust, where 100 units that fight move 690.
`tests/roblox/Launch.spec.luau` holds that.

## The map over the whole screen

The key M (`MinimapFragment`), in a world of 500x500 with 300 units. `lune run tools/states map`, 1366x768, a frame's, before and after:

| | calls | moved | resized | recolored |
|---|---|---|---|---|
| Map opens | 22,042 to 11,311 | 71 to 22 | 6 to 2 | 103 to 99 |
| Map stands | 23,523 to 13,647 | 207 to 25 | 55 to 2 | 128 to 56 |
| Map dragged | 33,654 to 20,470 | 313 to 48 | 50 to 1 | 117 to 49 |
| Map zoomed | 33,518 to 21,143 | 246 to 47 | 52 to 16 | 96 to 48 |
| Map with fog opens | 39,601 to 26,424 | 265 to 30 | 69 to 13 | 225 to 29 |
| Map with fog stands | 41,173 to 26,730 | 271 to 32 | 74 to 14 | 226 to 27 |
| Map with fog dragged | 42,900 to 31,689 | 340 to 97 | 65 to 23 | 187 to 50 |
| Map with fog zoomed | 45,431 to 32,594 | 262 to 62 | 90 to 49 | 182 to 39 |

- **The world isn't there behind it** (`Behind.hides`), as behind the planets' map: nothing of it is seen, so its parts are away, it isn't drawn, and it is
  back in the frame in which the map closes. Behind a dialog, which lets some of it through, it is still drawn twice a second.
- **Fog is drawn without the world** every 15 ticks then (`Behind.FOG`), since the map shows it. That draws upstream's circles on the CPU, and is what the
  longest of its frames are.
- **Its units are labels in one frame** (`Dots.whole`), as on the small map. A drag moves that frame, and of them only the units that walk.
- **It is drawn 15 times a second as it stands**, and in each frame while it is dragged or zoomed.
- Not done: what is left of its calls is the client's game, which goes on.

`tests/roblox/FullMap.spec.luau` holds these.

## Opening and closing the planets' map over a busy base

`sh tools/frame/spikes.sh planets` opens and closes it twice, and prints each long piece and what it told Roblox. `lune run tools/states opened` counts the same
over a base of 2,000 buildings. What the long frames were, and what was done:

- **A globe that was ready got the light of all its pieces and came onto the screen in one frame** (around the 50th): 7,292 colors, and all of its large meshes, which
  Roblox takes in whole when it shows them first. Each piece is now put there as soon as it is made, nearly clear (`Scene.COMES`), and gets its light in a
  frame of its own. A planet is there about ten frames later for it.
- **All 272 sectors were looked at in every 15th frame.** A part of them is now, in turns, and all only if one is found to be another way
  (`PlanetDialog.holds`).
- **The first frames make the marks' shapes.** A corner was worked out three times (`Planet.fill`), and the atmosphere's picture now waits for them.
- **As it closed, the world was drawn in every second frame while the dialog faded over it.** It is drawn in the first one, stands, and is drawn again when the
  dialog has gone (`Behind.leaves`). A press draws it at once, and so does a camera that sees something else.
- **All that lies behind the dialog acted and was drawn in that first frame.** It comes back three panes a frame, from the front (`Panes.BACK`). A press has all of
  it at once. These two hold for every dialog that covers what is behind it.
- **A sector's text was broken into lines anew for each box that came or went** (`src/view/Signs`), 3,500 calls each time: what the pointer passes over has one for two
  frames. Whether a frame saw it went by chance, and so did the longest frame of any dialog here. What was tried once is kept now (`broken`): a box only says which of
  those it is. "The pointer over chat" had 6,351 calls in its longest frame on main, 9,134 with the change above and has 6,351 now; "schematics closes" 10,608 and 6,947.
- Not done: the frame of the call that opens it, which builds the dialog.

## How it looks

`lune run tools/sight/globe` compares the client's picture with upstream's shaders. Each moment is within what was known to differ, and most are nearer to
it than they were (`serpuloNear` 673 pixels to 241, `serpuloOwn` 225 to 74). One moment, `serpulo`, has 98 pixels where none are known on main as
well, at the edges of an icon. It has 48 now.

- What is clear hides nothing in a ViewportFrame, so a side that is seen through a sector's opening is cut where the opening ends.
- Clear parts are drawn from the farthest to the nearest by their middles, so each layer is nearer to the camera by 0.2% of the way.
- A line is a strip as wide as a pixel where it lies, and is widened anew once the map rests.

## Not done

- A map that is turned without a stop for long keeps its light, and its atmosphere is up to a second late.
- The icons are still sprites, each moved in a turn. There are few, and as parts they would lose their whole pixels.
- `PlanetGrid`'s lines are read in the first frame (4 to 10 ms in Lune).
