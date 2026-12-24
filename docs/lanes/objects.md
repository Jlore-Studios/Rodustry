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

Open `build/Probe.rbxl`, set the viewport to 911 by 416, and press Play. All probes run by themselves, some 9 minutes, and print a table each, which also stays in an attribute of `ReplicatedStorage.Probe`, by the
probe's name. `Done` is set there at the end. For some of them only, set `workspace`'s attribute `Probes` before that, such as `Looks Standing`.

| Probe | What it asks | Takes |
|---|---|---|
| `Looks` | How each way to show a sprite looks. It stays for 20 seconds for a picture | 25 s |
| `Standing` | 1,000 sprites that stand, each way, with 1 image and with 50 | 110 s |
| `Moving` | 1,000 sprites of which 100 or all move in each frame | 110 s |
| `Parked` | 1,000 sprites that nobody sees: far down, beside the view, off, clear, out of the world | 85 s |
| `Properties` | What Roblox does about each property we set, for 200 of 1,000 sprites in each frame | 130 s |
| `Flags` | Shadows, queries, materials, clear parts, and pictures that lie over each other | 65 s |
| `Counts` | 500 and 2,000 that stand | 85 s |

`more` is the answer: what a frame takes over an empty scene's, in ms. An empty loop of 18 ms stands for our script, and what a probe's own step takes counts toward it, so `more` is Roblox's. `step` is what our script would
pay for it. The modules are also written so that they can be pasted into any place as they are, in the folders they have here.

## What the parts of the fight are

By `tools/play/fight.txt` on 2026-12-24, in a picture with 1,183 parts near the view:

- **1,087 are an ImageLabel on a SurfaceGui of its own**, since the sprites are uploaded on pages and a label shows a part of an image. 16 are Decals, 80 have one plain color.
- **148 of the 1,183 are still there, unchanged, in a picture some frames later.** The rest are units, which walk, and effects. So what a sprite is made of counts for most here, and baking what stands for little.
- 192 are `circle` (smoke, dust), 60 `particle`, 57 images made as the game runs (white shapes over what was hit). A weapon and its outline are two sprites at the same place: some 150 in all.
- 26 different images.

## Next

1. The answers of the probes, and then what they say.
