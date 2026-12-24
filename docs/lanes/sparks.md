# Lane: sparks

Effects, trails, shots, lightning and lasers on a client's screen: what draws and shows them, and how to need less for them. [fights.md](fights.md) and
[retained.md](retained.md) are about the rest of a fight's frame, [objects.md](objects.md) says what a part costs Roblox.

## What there was

Of the parts in a frame that draws the world, at 911 by 416 and 20 frames a second (train/1224-n, 2026-12-24):

| | effects in view | commands | parts | of them moved | all commands of the world |
|---|---|---|---|---|---|
| Tower Defense fight (`tools/play/fight.txt`) | 41 | 250 | 224 | 213 | 571 |
| sector 27 under attack (`tools/bases/fight.txt`) | 314 | 2,209 | 1,331 | 1,317 | 4,724 |

- In the fight: `unitLandSmall` (what legged units kick up) 122 parts, `hitBulletColor` 49, `shootSmallSmoke` 18, `flakExplosion` 15, `shootSmall` 10.
- In the sector: `hitBulletColor` 167, `blastExplosion` 122, `flakExplosion` 115, `hitLancer` 115, `hitLiquid` 104, `hitBulletSmall` 87, `shootBigSmoke` 66,
  `thoriumShoot` 60, `unitLandSmall` 52, `melting` 47, `absorb` 43, and 25 more kinds.
- By shape, a picture of the sector's: 566 discs, 504 lines, 45 triangles, and 24 rings of 297 sides, a part each.
- To draw one took our script 15 µs (`unitLandSmall`) to 60 µs (`hitBulletColor`), and to show it as much again.
- Under two pixels were 5 to 7 in 100 of the parts, under others 8: leaving those out wouldn't have been worth it.

## Slices 1 and 2: an effect is one sprite

What an effect of Fx looks like goes by its age, its id (the seed of its random numbers), its rotation and its color. `src/view/Bursts.luau` has upstream's own
renderer draw a kind once at each of its ages, three or four times with other ids, and paints that into a sheet. Then the draw list gets the sheet's cell for how old an
effect is, turned as it is and in its color, in place of 5 to 30 sprites. 88 kinds have a sheet, listed there with what their rotation does.

| | before | now |
|---|---|---|
| effects of the fight, alone: drawing and showing a picture (`tools/frame/effects`) | 1.7 to 2.0 ms | 0.5 ms |
| parts moved for them, a picture | 232 | 47 |
| effects of the sector | 14.6 to 15.8 ms | 4.3 to 4.8 ms |
| parts moved for them, a picture | 1,463 | 398 |

- **The host's part**: `roblox/client/render/Cells.luau` makes the image and has Roblox make content of it that can't be edited, as the floor does, since that doesn't count toward the 80 MB
  of images a client can edit. `SpriteFrame` has one pool for a sheet, whatever cell a sprite shows: `setPart` tells its Decal which (`UVOffset`, `UVScale`).
- **Making one** takes 15 to 40 ms of our script, 1 ms in each frame (`Threads.beside`), once a kind was drawn 60 times. Until then it draws itself.
- **Memory**: at most 0.4 to 0.5 million pixels a kind (2 MB), 32 MB for all, after which other kinds draw themselves. The fight's six have some 6 MB.
- **What a player could notice**: two bursts of a kind can be the same one, turned otherwise (12 looks, or 4 for one that has a direction). An effect of more than 24 ticks has
  24 pictures, so one of half a second is up to half a tick off. Edges are smooth, where parts have hard ones.
- **What still draws itself**: effects of one part (casings, `wet`, trails' puffs), whose picture needs their data (lightning), that draw a sprite, or that go by the time (`fire`, whose light flickers).
- **Going stale**: a sheet is of the effect's renderer, layer and lifetime. If a place gives the effect others, it has a new sheet.
- Lights are kept beside the cells and added as upstream adds them. Sector 27 has lighting: without that nothing would have been gained there.
- `tests/view/Bursts.spec.luau` holds each kind to what the list says of it (turned, in another color, at another time, with data that fails when it is read), and compares cells at four
  ages with an independent drawing of what upstream draws (`tests/view/rasters.luau`), and the lights.

### Whole frames

`tools/frame/pair.sh`, both states in turns, three runs of each, against train/1224-p, 911 by 416 at 20 frames a second, in this container. The sheets are made before the
measure begins (300 and 400 ticks of play):

| | Before, ms | Now, ms | 95 in 100 within, before | now | Takes of the time (middle ratio) |
|---|---|---|---|---|---|
| Tower Defense fight | 12.4, 10.8, 13.5 | 11.9, 10.4, 12.8 | 19.5, 16.3, 22.2 | 19.4, 15.9, 21.0 | 0.94, 0.95, 0.96 |
| sector 27 under attack | 82.6, 76.9, 75.0 | 67.0, 59.7, 60.8 | 116.5, 107.1, 89.9 | 91.3, 74.0, 85.5 | 0.82, 0.78, 0.79 |

| Told to Roblox, a frame | fight, before | now | sector, before | now |
|---|---|---|---|---|
| parts moved | 330 | 266 | 2,242 | 1,357 |
| `Part.Size` | 77 | 41 | 1,159 | 451 |

From the fight's first second, while its sheets are made: 0.93 by the middle ratio, 1.00 by the means, and 95 in 100 frames within 26.8 ms for 28.1. That was one run, with a slower way to make them than now.

## Measured and left out

What is left of the picture after that, and what each could still give. The bar is 3 in 100 of a scene's frame.

| What | What there is of it | Why not |
|---|---|---|
| Shrapnel and lasers as one sprite each (`ShrapnelBulletType`, `ContinuousLaserBulletType`, `LaserBulletType`) | sector: 6 bullets, 165 commands, 117 parts of a picture. Fight: none | some 100 parts fewer: 2 to 3 in 100 of the sector's frame, by what a part fewer gave above. Not built. It is the next best |
| Trails in fewer, longer pieces | sector: 32 of 39 pieces of bullets' trails lie on a straight line with the one before, within 0.35 of a unit. Fight: few trails | 32 commands of 1,300 |
| Puddles | sector: 34, 137 parts, 55 of them moved | 1 to 2 in 100, by the same measure |
| Effects of one part (`melting`, `wet`, trails' puffs, casings) | sector: some 200 parts | one part is the least there can be, and leaving some out can be seen |
| Parts under two pixels, or under others | 22 and 63 of 361 of effects | under two pixels is 6 in 100 of effects' parts, and what lies under others was not tried: many of those are half clear or show again a moment later |
| Rings (a part a side) | sector, before: 24, of 297 sides | they are in the sheets now |
| Lightning, `instHit` | 58 and 92 commands of a picture at most, less than one there at a time | too seldom |
| What points at enemies outside the view | fight: 90 parts, sector: 69, often one on top of the other | the overlays lane measured 0.98 without any |

## Measuring

```sh
. tools/env.sh
sh tools/before.sh origin/main
lune run tools/frame/effects build/before fight        # 6 s. base: 14 s. The effects alone, both checkouts in turns
SPARKS=1 FRAME=1 FPS=20 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt     # a census by kind
```

`tools/frame/pair.sh` measures the scenes from their first second, while the sheets are made. For what stays, have a copy of the script play 300 ticks before it measures.
