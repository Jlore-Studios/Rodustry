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
