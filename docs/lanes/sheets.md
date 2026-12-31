# Lane: sheets

How many draw calls Roblox needs for our picture. The lane owns `roblox/client/render/` Sheets, Floors, Images, PartBackend, BoardParts, Whites,
Shapes and Letters, and `tools/draws`. [objects.md](objects.md) is about the parts themselves, [retained.md](retained.md) about what our script does for them.

In Studio on 2026-12-24 (911 by 416, interpreted) a frame of the Tower Defense fight took 22 ms: our script 8 to 9, Roblox's render thread 11 to 13, of
which 7.7 without any world. So the world has 4 to 6 ms there, for some 2,440 parts and 631 draw calls.

## What Roblox puts into one call

From Roblox's pages about performance and its staff's posts, and from our own probes (`tools/probe`):

- Solid parts of one material and mesh are one call, whatever their size, place and color.
- A Decal always counts as transparent, so Roblox draws Decals sorted by depth. **Neighbors in that order share a call if they show the same image.**
  Color, transparency, size and which part of the image shows (`UVOffset`, `UVScale`) don't matter.
- A half clear part is a call of its own.
- A SurfaceGui shares nothing with another one. Within one, labels that follow each other with the same image share a call.

Our camera looks straight down, and each step of the draw order is a height of its own (`Levels`, 0.03 studs apart). So the order is that of the
heights, and a call ends wherever the next height shows another image. That is an estimate, and it holds: for the fight it says 529 if parts at one height are drawn in the
order they were made, and 588 if by chance. Studio showed 560 to 590.

## Counting

```sh
. tools/env.sh
sh tools/draws/record.sh                         # 2 minutes, without Studio
lune run tools/draws build/draws/fight build/draws/crowded build/draws/crowdedfight
```

Any other recording (`RECORD=folder` with `tools/play/run.sh`, `tools/frame/recorder.luau`) can be counted too, and several folders stand side by side, such as before and after a change. A script has to
`measure` at least as many of the client's frames as `FRAMES` says, or nothing is written. At FPS=30, `measure(name, 60)` is 30 of them.

On 2026-12-24, the means of a recording's scenes:

| | Tower Defense fight | crowded place of sector 27, at rest | a fight there, 108 units |
|---|---|---|---|
| parts near the view, in it | 1,013, 994 | 840, 505 | 2,822, 2,390 |
| moved within 4 frames | 869 | 201 | 1,824 |
| of one solid color | 126 | 60 | 878 |
| with a Decal | 810 | 438 | 1,500 |
| SurfaceGuis, labels on them | 57, 358 | 0 | 0 |
| with nothing to show | 0 | 0 | 0 |
| times that Decals and guis cover the view | 6.4 | 8.2 | 12.2 |
| images | 23 | 17 | 44 |
| different sprites of uploaded images | 93 | 64 | 119 |
| pages of 1024 by 1024 that they'd fill | 0.3 | 0.3 | 0.5 |
| heights | 131 | 56 | 245 |
| **draw calls, about** (at least) | **530** (405) | **210** (136) | **599** (464) |
| of SurfaceGuis | 158 | 0 | 0 |
| **with all uploaded sprites on one page** | **207** | **18** | **153** |

ScreenGuis aren't counted: what Studio's 631 has over the estimate may be theirs.

What the table says:

- **The sprites are spread over too many pages.** `tools/upload` sorts them by height to pack them tightly, so a unit's body, its weapon and its cell lie on
  different pages, and neighbors in the draw order rarely share one. What one scene shows would fill half a page.
- There is nothing to take away: no part shows nothing.
- What covers the view 6 to 12 times over may cost the graphics card, which no count of calls shows.

## Ways to fewer calls

Computed from the recordings before Studio had answered. None is built, and none should be (below):

| Way | Decal calls of the fight | Against it |
|---|---|---|
| as it is | 370 to 430 | |
| each height holds one sheet only, `Levels` with 4 bands | 206 | The highest level rises from 172 to 422. It doesn't help SurfaceGuis. Sector 27 goes from 198 to 170 only |
| all the sprites that are in use on one page | 100 to 106 | see below |

One page would also take the SurfaceGuis from 158 calls to 70. Two ways to get there:

1. **A page made while the game runs**: one EditableImage of 1024 by 1024 (4 MB of the 80 that Roblox allows) into which a sprite is drawn when it is first shown.
   Nobody has to upload anything again. Open: whether sprites shimmer without mipmaps, and what writing to it costs while it is shown.
2. **Pages packed by use**, or up to 4096 wide. Everyone who runs a place would have to upload them again, and Roblox may load a large image in a lower quality.

## Studio's answer: calls cost next to nothing

The trial [#555](https://github.com/Jlore-Studios/Rodustry/pull/555) (branch `lane/sheets-02-trials`, closed, never merged) had switches for one running place, and went through them in turns. The Tower Defense fight, 121
units, 911 by 416, on a laptop, on 2026-12-24:

| What was shown | frames a second | render thread, CPU, ms | calls | second run, on a busy machine, frames a second |
|---|---|---|---|---|
| as it is | 40.9 (24.45 ms) | 12.0 | 595 | 18.4 |
| all Decals show one page | 42.0 | 11.4 | 95 | 15.7 |
| all parts small, so that none overlap | 41.9 | 11.3 | | 17.3 |
| every other part | 46.7 | 10.3 | 333 | 20.9 |
| no SurfaceGuis | 37.9 | 11.6 | | |
| one page and no SurfaceGuis | 38.3 | | 14 | |
| no world | 52.1 (19.2 ms) | 9.0 | | 25.5 |

- **500 calls fewer are worth 0.6 ms at most**, and the second run shows not even that. So the one page isn't built, nor are heights that hold one sheet each.
- **Overlap costs as little.** Layers needn't be saved for the graphics card's sake.
- **What costs is the number of sprites**: half of them 3 ms, all of them 5. That is their part of our script (`WorldView.show`) and of Roblox's work together.
- With nothing drawn at all a frame still takes 19 ms: that is our script and what Roblox needs without a world.

## Which sprites nobody can see

Asked of three pictures: the Tower Defense fight twice (`tools/play/fight.txt`), and the fight in sector 27 once (`tools/bases/fight.txt`), all 911 by 416. Each was drawn again pixel by pixel from what the client had in the world, without the
interface over it. A part counts as unseen if no pixel changes by more than 8 of 255 when it is taken away.

| | Tower Defense fight, two moments | the fight in sector 27 |
|---|---|---|
| parts in view | 822, 961 | 2,336 |
| unseen | 285, 308 | 646 |
| of them of effects | 148, 168 | 311 |
| of them dust under feet alone (`unitLandSmall`) | 142, 161 | 70 |
| thinner than half a pixel | 0 | 37 |
| so faint that nothing would show without anything over them | 56, 76 | 98 |
| units of which nothing shows | 3 of 56, 3 of 61 | 1 of 35 at most |

The Tower Defense pictures already leave out the double marks of the table below. With them the second one had 994 parts, 340 unseen.

So a quarter to a third is unseen, but **no way to leave it out gains 3 in 100 of a frame**. Times are of our script, `tools/frame/pair.sh`, in Lune. The same code against itself gave 0.98 to 1.04 in the Tower Defense fight.

| What | How many | What it gains |
|---|---|---|
| The dust under feet, and effects under effects | half of all that is unseen in both fights | Left to others: the lane sparks makes one sprite of each such effect (`Bursts`, on `lane/sparks-01-measure`, has `unitLandSmall`), and the lane crowds leaves some out from 250 effects on (`Throngs`) |
| Whole units under others | 1 to 3 in a picture | Nothing. In a pile there is nearly always a leg or a weapon that shows |
| Single sprites under units: legs, a mech's base, shadows | 77 and 85 by the pixel. Knowing only the opaque pixels of units' bodies, in cells of 4 pixels, finds 3 and 2 | Nothing: a test that is cheap enough finds only dust (40 and 32) |
| Puddles under buildings: not drawn where the 9 tiles around are all of blocks that fill their tile | 77 fewer parts moved a frame in sector 27, of 2,253 | Nothing: 1.002, 1.012 and 0.987 of the time |
| The marks around the player for enemies out of view (`OverlayRenderer`, `indicators`): one for each degree in place of one for each enemy | 71 marks became 38, nearly all on top of each other | 0.934, 0.947, 0.983, 0.984, 0.986 and 1.000 of the time, so some 2 in 100 of our script and less than that of a frame. It is six lines, if somebody works on that file anyway |
| What is thinner than half a pixel | 37 of 2,336, most of them the ends of laser bullets | Not tried: 2 in 100 of that scene's parts, and none in the other fight |
| What lies under the minimap | 65 to 80 in the Tower Defense fight, 2 in sector 27 | Not tried: the map is 5 in 100 of so small a window, and 1 in 100 of a large one |

The first count said 14 of 58 units were hidden. It had missed their bodies, which are kept pictures (`Groups`) and carry their owner elsewhere than single sprites do.

## Fixed images come two at a time

A sheet's image is made, then turned into content that can't be edited (`CreateDataModelContentAsync`), and that is work of Roblox's background threads. As a battle behind the menu came for the first time, 15 to 24 sheets began in one frame.
They took every thread for 130 to 340 ms, and the frame waited for them (`WaitOnRenderNodeQueryFence` 97 of 161 ms in Studio's MicroProfiler, `AsyncTask` in five threads at once). `Fixed` lets two be made at once, for sheets, floors and
prints together. Six floor chunks of 960 by 960 took 114 ms all at once, and take 226 now; each shows the image it was drawn into until then.

**The floor goes before the sheets.** A world's floor is drawn into 8 canvases, and the next chunk is black until one of them is given back, which waits for this queue. So floors, walls and plates go to its front (`Fixed.content(content, true)`), and
the next one goes on in the frame that one is over in. Frames until a world's first view of 12 chunks has its floor and its walls, with 20 sheets that began just before, at 3 frames for each image and as if Roblox took no longer for many at once
(`tests/roblox/Fixed.spec`):

| | the floor is whole | the sheets are there | a view of 6 chunks |
|---|---|---|---|
| all at once | 26 | 3 | 13 |
| two at a time, in their order | 65 | 30 | 46 |
| two at a time, the floor first | 40 | 66 | 19 |
| the same without a sheet | 35 | | |

**`Fixed.LOADING`** is how many at once while something loads, from a world's first packet until it has been shown for a second. It is 2, as `MOST`. By the same count 4 make the floor whole after 34 frames and the sheets after 27, and 6 after 32 and 15:
the canvases, not the queue, are what the floor waits for then. What longer frames that costs is for Studio to say.

## Next

Nothing that this lane has found is left to do. Fewer sprites come from the lanes that draw them: effects (sparks, crowds), legs and turrets (retained).
