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

Computed from the recordings, none built:

| Way | Decal calls of the fight | Against it |
|---|---|---|
| as it is | 370 to 430 | |
| each height holds one sheet only, `Levels` with 4 bands | 206 | The highest level rises from 172 to 422. It doesn't help SurfaceGuis. Sector 27 goes from 198 to 170 only |
| all the sprites that are in use on one page | 100 to 106 | see below |

One page would also take the SurfaceGuis from 158 calls to 70. Two ways to get there:

1. **A page made while the game runs**: one EditableImage of 1024 by 1024 (4 MB of the 80 that Roblox allows) into which a sprite is drawn when it is first shown.
   Nobody has to upload anything again. Open: whether sprites shimmer without mipmaps, and what writing to it costs while it is shown.
2. **Pages packed by use**, or up to 4096 wide. Everyone who runs a place would have to upload them again, and Roblox may load a large image in a lower quality.

## Whether that is worth it is open

Fewer calls are only worth something if calls are what the render thread's time goes to, and there is reason to doubt it:

- 30 in 100 fewer moving parts (1,140 to 790) gave no frames in Studio: 30.3 a second against 29.9, in turns. The calls had stayed at 560 to 590.
- In the probe `Replay`, 10 calls took as long as 551. But an empty loop of 18 ms stood for our script there, so the render thread may not have been what a frame waited for.

**[#555](https://github.com/Jlore-Studios/Rodustry/pull/555), branch `lane/sheets-02-trials`, a draft that isn't to be merged, asks Studio.** It has switches for one running place, the attribute `RodustryTrial` of `workspace`:
`page` (all Decals show one page, so a sixth of the calls, and as many parts), `small` (all parts small, so no overdraw, and as many calls), `half` (every other part), `guis` (no
SurfaceGuis) and `none` (no world). `run` goes through them in turns, in some 130 seconds, and prints the frames and Roblox's own times for each. How to read the answer:

- `page` gains at least 3 in 100: build the page made while the game runs, and try `page guis` for its second half.
- Only `small` gains: it is overdraw. Fewer layers are a question for the lanes that draw them, not for sheets.
- Only `half` gains: it is the number of parts, whether they move or not.
- None but `none` gains, or nothing: calls aren't worth any work, and this lane is done.

## Next

1. Read #555's table, and decide by the list above. At most three pull requests in all, each worth at least 3 in 100 of its scene.
2. Close #555 when it has answered.
