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
- **While the camera moves** the light, the atmosphere, the lines near the pointer and the arcs' colors follow by a few a frame. All of it is
  exact once the map rests, which is some 20 frames after the last move.
- **The opening** reads and makes the meshes a part a frame: the lines and the sectors first, then the planets. What reads a planet's 43,740 corners
  was 90 ms in the first frame.
- **A map that was open once is there at once** for a minute (`scene.keeps`, set in `Screen`), and its meshes go with the world if that is left before
  (`scene:spare`). They are some 18 MB of the 80 that a client has.

## Numbers

`lune run tools/planet` and `lune run tools/planet opening`, 1140x520, against main at 2454491e6. What is told is a count, the
same on every machine and in each of three runs: properties set and methods called, a frame. The milliseconds are Lune's for the client's own script, the
middle of three runs (turned 42 to 43 before and 4.6 to 5.2 after).

| | told, before | told | objects, before | objects | script, before | script |
|---|---|---|---|---|---|---|
| Turned | 2,173 | 50 | 653 | 19 | 43 ms | 4.6 ms |
| Zoomed | 1,734 | 43 | 583 | 20 | 43 ms | 4.5 ms |
| Standing | 393 | 21 | 114 | 3 | 32 ms | 2.8 ms |

The opening: 12,695 told at most in one frame before, 5,663 now, and the slowest frame's script was 214 ms and is 25. The lines are there after 6
to 19 frames (in the first before), the planet after 49 (28 before, which were longer ones).

What still is told in a turned frame: the colors of the lines near the pointer and of the arcs, 16, the sectors' icons, some 14, the sky's 6 parts, the
atmosphere's image and where it is, 5, and the camera.

## How it looks

`lune run tools/sight/globe` compares the client's picture with upstream's shaders. Each moment is within what was known to differ, and most are nearer to
it than they were (`serpuloNear` 673 pixels to 377, `serpuloOwn` 225 to 74). One moment, `serpulo`, has 98 pixels where none are known on main as
well, at the edges of an icon. It has 48 now.

- What is clear hides nothing in a ViewportFrame, so a side that is seen through a sector's opening is cut where the opening ends.
- Clear parts are drawn from the farthest to the nearest by their middles, so each layer is nearer to the camera by 0.2% of the way.
- A line is a strip as wide as a pixel where it lies, and is widened anew once the map rests.

## Not done

- The icons are still sprites, each moved in a turn. There are few, and as parts they would lose their whole pixels.
- `PlanetGrid`'s lines are read in the first frame (4 to 10 ms in Lune).
