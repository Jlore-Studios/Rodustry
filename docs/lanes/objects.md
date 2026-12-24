# Lane: objects

See [LANES.md](../LANES.md). What Roblox itself has to do for our picture: the parts, guis and images that stand in the world, and what a frame changes of them. [speed.md](speed.md) and
[fights.md](fights.md) are about our own script's time.

## The target

3 ms of Roblox's for the standing world and for what a frame changes, in the fight of `tools/play/fight.txt`. In Studio on 2026-12-24 the standing world took 5.1 ms (2,057 parts, 1,342 of them
near, 1,464 GuiObjects on SurfaceGuis), and what a frame changes some 4 more.

## The probes

No session here has Roblox Studio, so questions go to `tools/probe`, which somebody runs in an empty place:

```sh
. tools/env.sh && mkdir -p build && rojo build tools/probe/default.project.json -o build/Probe.rbxl
```

Open `build/Probe.rbxl`, set the viewport to 911 by 416, and press Play. All probes run by themselves, some 10 minutes, and print a table each, which also stays in an attribute of `ReplicatedStorage.Probe`, by the
probe's name. `Done` is set there at the end. For some of them only, set `workspace`'s attribute `Probes` before that, such as `Looks Standing`.

| Probe | What it asks | Takes |
|---|---|---|
| `Looks` | How each way to show a sprite looks. It stays for 20 seconds for a picture | 25 s |
| `Order` | Whether what lies a level higher is drawn over it, SurfaceGuis beside Decals. It stays for 20 seconds too | 25 s |
| `Standing` | 1,000 sprites that stand, each way, with 1 image and with 50 | 110 s |
| `Moving` | 1,000 sprites of which 100 or all move in each frame | 125 s |
| `Parked` | 1,000 sprites that nobody sees: far down, beside the view, off, clear, out of the world | 85 s |
| `Properties` | What Roblox does about each property we set, for 200 of 1,000 sprites in each frame | 130 s |
| `Flags` | Shadows, queries, materials, clear parts, and pictures that lie over each other | 65 s |
| `Counts` | 500 and 2,000 that stand | 85 s |
| `Replay` | What of a real fight costs: 40 frames of `fight.txt` as the client told them to Roblox, all of it and with some of it left out. It needs a recording, below | 140 s |

`more` is the answer: what a frame takes over an empty scene's, in ms. An empty loop of 18 ms stands for our script, and what a probe's own step takes counts toward it, so `more` is Roblox's. `step` is what our script would
pay for it. The modules are also written so that they can be pasted into any place as they are, in the folders they have here.

For `Replay`, record first (it needs `upstream/` and its packed sprites), and then build:

```sh
RECORD=build/replay FPS=30 FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt
```

`tools/frame/recorder.luau` writes down each object, property, move and destroyed object that the stand-ins hear of, and `tools/probe/Recording.luau` does it again. Checked in Lune: after the 40 frames there are as many objects of each class as the client had, and their places, sizes, turns, clearness, parts of images and
`ZIndex` have the same sums, and going back to the start gives the start's. Text boxes and buttons are left out, and the images are others of the same number. The recording begins soon after the menu, so 3,652 hidden GuiObjects are in it, most of them probably the menu's: a row is without them.

## What they said

In Studio on 2026-12-24, viewport 911 by 416. ms more a frame than an empty scene, whose frame took 26.9 to 27.8. **Noise is about 0.6 ms**, so what is within that of 0 can't be told from nothing, and nor can two such ways from
each other. The columns `cpu` and `gpu` were in seconds then (0.01 and 0.00), so they said nothing. They are in ms since.

| 1,000 sprites | stand, 1 image | calls | stand, 50 images | calls | 100 move | all move | step, all move |
|---|---|---|---|---|---|---|---|
| ImageLabel on a SurfaceGui each | 3.71 | 1,002 | 3.30 | 1,002 | 2.10 | 2.46 | 2.72 |
| Decal with `UVScale` | -0.24 | 7 | 0.78 | 840 | -0.59 | 0.07 | 2.39 |
| Texture with a large tile | -0.49 | 3 | 0.54 | 858 | -0.21 | -0.67 | 2.32 |
| MeshPart with texture | -0.53 | 796 | -0.38 | 971 | -0.54 | -0.07 | 2.27 |
| MeshPart with a Decal | 0.06 | | 1.20 | | -0.23 | 0.45 | |
| one mesh an image | -0.59 | 5 | failed | | 1.03 | 0.81 | 0.35 |
| labels of one SurfaceGui | 0.26 | 4 | 1.50 | 1,002 | 0.52 | 2.03 | 1.31 |
| labels of a ScreenGui | -0.19 | | -0.44 | | 0.18 | -0.04 | 0.62 |
| plain part | 0.51 | | | | 0.47 | 0.20 | 2.20 |
| plain part, half clear | 0.39 | | | | | | |
| cylinder | | | | | 0.80 | 0.80 | |

- One mesh for each of 50 images failed for the memory of what can be edited. The probe now makes them one after the other, and nobody has run that yet.
- **How they look** (`Looks`): a Decal with `UVScale` and `UVOffset` is as the SurfaceGui in all six, mirrored (a scale below 0), tinted and half clear too. A Texture is the same but isn't mirrored by `UVScale`. A MeshPart's
  texture can't be tinted, and at Transparency 0 its clear corners are black. A Decal on a MeshPart shows the whole page many times over. One mesh with colors at its corners is right in all six.
- So a sprite is a Decal wherever one can show it, and its SurfaceGui, some 3.5 ms for 1,000 standing ones, is what can go. Making the script's 2.4 ms for moving 1,000 parts less would take one mesh (0.35), which
  costs Roblox about 1 ms more than a Decal does.
- Fewer images mean fewer calls: 7 with one, 840 with fifty.

More or fewer of them, standing:

| | 500 | 1,000 | 2,000 |
|---|---|---|---|
| ImageLabel on a SurfaceGui each | 0.43 | 3.71 | 5.98 |
| Decal with `UVScale` | -0.92 | -0.24 | 1.23 |
| Texture | -1.76 | -0.49 | 1.52 |
| MeshPart | -0.48 | -0.53 | 1.02 |
| plain part | 0.87 | 0.51 | 0.53 |
| one mesh, not editable | -0.68 | -0.59 (editable) | -0.33 |
| labels of one SurfaceGui | -0.41 | 0.26 | 1.12 |

**Parked**, 1,000 that nobody sees:

- SurfaceGuis 10,000 studs down cost 3.52, with 1,004 draw calls: as much as those that are seen. Beside the view they cost 0.62 (3 calls), with `Enabled` false 0.55, out of the world -0.67. With clear labels in the view, 2.12.
- Decals 10,000 studs down cost 0.21 (3 calls), plain parts -0.95. Clear parts in the view 0.63.
- 100 of 1,000 that come and go in each frame: SurfaceGuis 2.82 by `BulkMoveTo` (step 0.44) and 2.63 by `Parent` (2.25). Decals 0.50 (0.45) and 0.78 (1.48). MeshParts -0.58 (0.40) and -0.40 (1.03). So moving away is right: `Parent` costs the script three times as
  much and saves Roblox nothing.

**Properties**, one of them set on 200 of 1,000 in each frame:

| | nothing | CFrame | Size | color | transparency | part of the image |
|---|---|---|---|---|---|---|
| SurfaceGui | 3.65 | 3.17 | 2.74 | 3.61 | 2.54 | 2.54 |
| Decal | -0.56 | 1.16 | frame 27.92 | frame 28.14 | frame 28.82 | not settled |
| MeshPart | | -2 to 0 | 0.26 | 0.50 | 3.09 | |
| plain part | | | 1.37 | 0.36 | 1.47 | |

The Decal's rows with a whole frame are beside an empty one of about 28, so within the noise of nothing. `UVOffset` had a frame of 38.71 (90 in 100 within 54), but the empty scene after it took 36.90: something else kept the computer busy, and it has to be run again. No property of a
SurfaceGui's costs more than the gui does by standing there.

**Flags**, 2,000 plain parts: as the game's -0.30, with `CastShadow` 0.57, with `CanQuery` and the like 0.28, Plastic -0.24, Neon 0.78, half clear 2.02, clear 0.94, `GlobalShadows` off 1.23, cylinders for discs 2.51. Decals as large as the view, one over the other: 4 of them 0.31, 16 of them 0.60.
So the flags are right as they are, a cylinder is no cheaper disc than a Decal, and filling the screen many times costs next to nothing.

**Order**: Decals keep to their heights at 0.03 studs a level, in all eight rows: one image or two, half clear, small on large, SurfaceGuis between them, twelve to a stack, and after `BulkMoveTo` from the wrong way around. SurfaceGuis don't: with them a picture was drawn over a plain part one level
above it (row 6). Characters still have one, so a character can show over a plain part that is one level higher.

`UVOffset` has to be run again.

**Replay**, on 2026-12-24 in Studio, viewport 911 by 416, two runs of 40 frames that were recorded with `train/1224-l`. ms a frame more than the empty scene, which took 26.2 at first, and drifted to 30 in the first run and 35 in the second as the computer had other work:

| | first run | second run |
|---|---|---|
| all of it | 4.55 | 5.06 |
| all of it, standing | 2.35 | 2.87 |
| the world | 3.24 | 2.93 |
| the world, standing | 2.13 | 1.59 |
| the interface | 0.62 | 0.94 |
| the interface, standing | -0.09 | -0.08 |
| the world: moves only | 1.82 | 2.35 |
| the world: all but moves | 3.21 | 2.96 |

These are the rows to trust. The later ones are good to 1 ms at best: no `Size` 4.00 and 4.06, no colors 2.28 and 4.09, no parts of images 4.05 and 3.77, nothing new or destroyed 3.19 and 3.66, none that wait far below 4.33 and 3.38, all on one page 3.75 and 3.98 with 10 draw calls and not 551. After those the drift is larger than
what was asked: the interface's rows went from -4.10 to 6.16, and all of it again gave 1.08 and 9.80. The world has 1,352 parts and 537 to 594 draw calls.

`Stats` in a real fight, beside this: `RenderCPUFrameTime` 12.9 ms with some 1,700 of 2,289 primitives moving, 8.3 with all of them standing, 7.2 with no sprites.

## The conclusion

The world costs Roblox some 3 ms a frame in the fight, which is this lane's target, and the interface less than 1 more. Of the world's 3, some 2 are there while it stands, and 1.1 to 1.3 are all changes together. So:

- **No kind of change is worth work.** Leaving out all of them would save little over 1 ms. Leaving out one of them showed nothing that can be told from noise.
- **Nor are fewer pages**: 10 draw calls cost as much as 551.
- **Fewer parts that move** is the one thing with something in it, and lane retained has it: a unit's body as one part (`lane/retained-02-units`, 633 parts moved a frame and not 900). The 4.6 ms between a moving and a standing world in `RenderCPUFrameTime` aren't in the frame's time, where the same is 1.1 to 1.3. They could be once
  our script is short enough that a frame waits for the drawing. To see it, record with that lane's code, and compare the column `cpu`.
- `lane/retained-02-units` puts a SurfaceGui on each of its parts, which cost 3.7 ms for a thousand here. It has far fewer than that, and switches off those that wait, as it should: 1,000 that only wait out of sight cost as much as seen ones.

Not explained: a fight in the game took 14.5 ms outside of our script, which is 6.5 over an empty Studio, and the replay of one takes 4.5 to 5. They ran at other times on a computer whose speed changed, so the difference may be nothing.

## What was done

- **A sprite is a Decal** (`lane/objects-02-decals`): `PartBackend` shows a page's cell, a part of an image and a mirrored one by `UVScale` and `UVOffset`. Only characters, icons among them and scenes have a SurfaceGui still. In the fight that is 1,087 SurfaceGuis and as many ImageLabels less of what is
  seen, and the parked ones are Decals too. The pictures of `tools/play/fight.txt` are the same to the byte. The script takes 0.982, 0.990 and 0.967 of the time in three runs of `tools/frame/pair.sh`, so it is no slower.
  Nothing leaned on the fault of row 6. `Levels` puts a sprite above all it touches that was drawn before it, so a plain part is only above a picture that it is to cover. In 21 pictures of `tools/play` (the fight, `units.txt`, and one with selections, plans, ranges and buildings pointed at) no picture shares its height with a
  plain part that it touches, and those one level under a plain part are under lines, beams and lights that upstream draws after them. A battery's light (`DrawPower`) and a mender's pulse (`MendProjector`) are among these: SurfaceGuis could hide them. No character was in the world in those pictures.
  **In Studio**, the fight with 121 units at zoom 3, viewport 911 by 416, 12 s each and in turns: 33.3 ms a frame with Decals (90 in 100 within 43.3, script 18.8), 40.3 without (52.3, 22.2), 34.1 with them again (44.5, 18.9). So 6 to 7 ms less, 3.5 of them outside of our script. 1,323 SurfaceGuis before and
  none now. The computer was slower than on the morning of the first numbers, so only the difference counts. At zoom 1.5, 3 and 6 it looked right.
  A page's size has to be known for it: 1024, or a pack's `pageWidth` and `pageHeight`.

## What the parts of the fight are

By `tools/play/fight.txt` on 2026-12-24, in a picture with 1,183 parts near the view:

- **1,087 are an ImageLabel on a SurfaceGui of its own**, since the sprites are uploaded on pages and a label shows a part of an image. 16 are Decals, 80 have one plain color.
- **148 of the 1,183 are still there, unchanged, in a picture some frames later.** The rest are units, which walk, and effects. So what a sprite is made of counts for most here, and baking what stands for little.
- 192 are `circle` (smoke, dust), 60 `particle`, 57 images made as the game runs (white shapes over what was hit). A weapon and its outline are two sprites at the same place: some 150 in all.
- 26 different images.

## Next

Nothing that is known to save a whole ms. If a fight in Studio takes more than some 3 ms of Roblox's for the world again, `Replay` says what of it does.

Not worth it, by the numbers: fewer pages, fewer kinds of changes, cylinders for discs, `Parent` in place of moving away, other flags or materials, baking against overdraw.
