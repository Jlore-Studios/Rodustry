# Lane: recipes

See [LANES.md](../LANES.md). What a client's script does to draw units, turrets and effects, and how to do it for many in one loop. It builds on `Pictures`, `Strides`, `Bodies` and `Bursts`
([retained.md](retained.md), [crowds.md](crowds.md), [sparks.md](sparks.md)).

## What there is to gain

On 2026-12-25, `main` at `ed497b3c`, interpreted, 911 by 416. One run each, in which a kind of thing isn't drawn at all, in turns of 22 frames: that is the most that a cheaper way to draw it can gain.

| not drawn | the fight, 46 units in view at first | the crowd (`tools/crowds/wave.txt`), 198 in view at first |
|---|---|---|
| nothing left out | 7.67 ms a frame, 3.21 of it the picture | 17.84 ms, 7.23 |
| units | 0.85 | 0.81 |
| effects | 0.97 | 0.96 |
| turrets | 1.00 | 1.06, so nothing |
| all of them | 0.79 | 0.75 |

So **units are what is worth it**, at 34 to 49 us for one in a picture, and turrets are not. A unit of a crowd is already two or three cells of sheets, but each cell goes through all that any sprite does: a record in a
buffer, a request, the sort, `SpriteFrame.run`, a place in the levels and a sprite.

In sector 27 (`tools/bases/fight.txt`, one run) leaving out the units was 1.00, the effects 0.89, the turrets 0.97 and all of them 0.68. Its units are flyers, novas and atraxes of several teams, few of each. By kind, what drawing one costs
in a picture (without showing it): a puddle 30 us and there are 54, a zenith 57 (12), a horizon 61 (10), a flare 70 (8), an atrax 87 (8), a nova 81 (6), a fuse's shrapnel 77 (5), a meltdown's laser 290 (1).

## A crowd in one loop

What a unit of a crowd looks like is known already: `Strides` has its legs and `Bodies` its body as cells of sheets, painted from what upstream's own methods draw. That is the recipe. New is how a picture is made of it:

- **Joining.** `Renderer.drawGroup` is `Pictures.group` on a client. It has `Pictures.join` look at each unit first. What is the same for all of a type and team is found once in a picture (`look`), and a unit that is like all others is only noted, or passed over if it
  is out of view. There is no box, no `DrawList.own`, no `draw`.
- **Drawing.** Before the draw list sorts, `Pictures.spread` draws each type and team in one flat loop (`drawCrowd`): the step, the sway, the recoil, how dark the cells are, and a hit's flash.
- **Files.** It writes into a `File` of the draw list: arrays of cells of one layer, without a record, a request or a place in the sort for each. The sort has one command for a file, and `SpriteFrame.showFile` shows it in one loop.
- **Whatever is odd is drawn as ever**: a unit that is dead, flies, drowns, has a shield, an item, a build plan, a payload, a mark of a status, or stands in what is liquid, the player's, and the one that is pointed at. So is a type that has a `draw` of its own.
- `Stage.FILES = false` turns all of it off.

`Bodies` and `Strides` now begin at 4 of a type and team in place of 8, and end below 3 in place of 5, since a crowd costs so much less.

**Nothing goes stale**, since nothing is kept: all that `look` finds is found again for each picture, and `spread` lets go of the units.

### What differs from before

In one layer, a crowd lies by its type's and its team's number, and in it as the group has them. Before, all units of a layer lay as the group has them. So where two units of different types overlap, the other one can be on top. It is the same from
picture to picture, and doesn't flicker.

### What proves it

`tests/view/Crowds.spec.luau` draws each type of unit in a crowd and alone, over random states, and compares the sprites; then types and teams mixed, the layers, the light, a scissor, what is out of view, and a group against `EntityGroup.draw`.

### What it gains

`tools/frame/pair.sh` against `main` at `ed497b3c`, 911 by 416 at 60 frames a second, all three runs. The second began with the new one.

| scene | the middle ratio | by the means | 95 in 100 frames within, ms |
|---|---|---|---|
| the fight | 0.94, 0.95, 0.91 | 0.93, 0.95, 0.91 | 17.6 to 16.2, 12.8 to 12.2, 17.3 to 16.1 |
| the crowd (`tools/crowds/wave.txt`) | 0.88, 0.91, 0.88 | 0.87, 0.91, 0.88 | 37.4 to 31.8, 33.6 to 30.8, 39.8 to 36.4 |

Sector 27 (`tools/bases/fight.txt` with 300 ticks more before the measure, 20 frames a second, against `main` at `6ed02568d`) is **as it was**: 1.03, 0.99 and 0.98 by the middle ratio, 1.02, 0.97 and 1.02 by the means. It has few units of a type that walk.

`lune run tools/frame/picture build/before` has the picture alone, some 162 units: 0.40 of the time, 27 to 30 us for a unit before and 12 now.

On the phone of [phones.md](phones.md), 800 by 360, `PACE=6 SETTLE=300`, three runs of each in turns: the middle one, and all three in brackets.

| scene, how slow | | frames a second | script of a frame, ms | 95 and 99 in 100 within, ms |
|---|---|---|---|---|
| the fight, 3 | before | 36.8 (35.0, 37.0, 36.8) | 11.6 (13.0, 11.6, 11.5) | 19.8, 23.9 |
| | now | 47.5 (44.7, 54.7, 47.5) | 8.3 (9.0, 6.9, 8.3) | 16.0, 19.6 |
| the fight, 6 | before | 21.0 (21.0, 19.7, 22.7) | 31.5 (31.5, 34.5, 28.0) | 64.3, 79.1 |
| | now | 26.0 (24.3, 26.0, 29.3) | 24.3 (26.2, 24.3, 19.9) | 51.5, 57.9 |
| the crowd, 3 | before | 20.3 (15.8, 22.7, 20.3) | 33.3 (45.8, 28.1, 33.3) | 60.8, 76.8 |
| | now | 21.0 (21.0, 23.2, 16.7) | 32.6 (32.6, 27.9, 44.1) | 71.4, 97.7 |
| the crowd, 6 | before | 8.0 (7.3, 8.0, 8.5) | 110.9 (120.0, 110.9, 102.7) | 196.6, 240.0 |
| | now | 8.5 (8.5, 9.3, 8.2) | 101.1 (101.1, 94.2, 105.5) | 185.6, 210.5 |

(95 and 99 are each the middle one of the three, by itself.) In the fight every run now is better than every run before. **In the crowd the three runs overlap**, so there this measure shows no gain for sure: a phone that slow simulates most of its frame, and
one run is only good to 15 in 100.

## Between two pictures, and showing one

`lane/recipes-03-glide`. In Studio's crowd, with a clock around each stage, `WorldView.glide` was 4.9 ms and `WorldView.show` 3.9 of a frame of 20.1. Of what glides in `tools/crowds/wave.txt`, 402 sprites of 635 are cells of files, and a new
picture moves nearly all of its 522 cells.

- **Sliding.** `showFile` keeps what it shows apart (`filedSprites`, `filedBy`), and `SpriteFrame.glide` has the backend slide those: `PartBackend.slide` adds the owner's step to the `CFrame` that the part had, in one loop, where `move` makes one of a turn, a level
  and a place. The slots hear of it once, before the next picture (`settle`). `SpriteFrame.SLIDES = false` turns it off.
- **Masks.** What darkens or flashes lies right on its unit's cell. It has sprites of its own now (`masksOf`), so a unit that is hurt doesn't have all those after it show another unit's cell, and it gets its level with the cell under it.
- **`UVScale`** is only set if it is another. All cells of a sheet have the same.

What is kept, and which spec fails if it is stale: the slots' places ("a backend that slides..." in `view/Crowds`, which was seen to fail without `settle`), `UVScale` ("a cell of a sheet shows its part of it..." in `roblox/PartBackend`).

**Here it gains next to nothing**: `pair.sh` against the crowds alone, three runs, the crowd 0.96, 1.00, 1.01 and the fight 0.99, 1.01, 1.00 by the middle ratio. The picture by itself (`tools/frame/picture`, where two in five are hurt or hit) is shown in 0.82 of the time,
with 276 properties set for 624. But what it saves are `CFrame`s and properties, which cost nothing much in Lune, so this doesn't say what it is worth in Roblox. Studio has to.

**Measured in Studio by the coordinator and closed (#655)**: the crowd of 401, by turns of 3 s with both switches, two runs.

| | on | off |
|---|---|---|
| frames a second | 32.0, 39.1 | 33.0, 37.1 |
| script, ms | 12.98, 9.84 | 12.41, 10.60 |
| `WorldView.glide`, ms | 2.72, 1.92 | 2.68, 2.19 |
| `WorldView.show`, ms | 12.37, 8.90 | 11.08, 9.26 |

Once better and once worse, so nothing that can be told from chance. None of it is in `main`: the code is in the history of `lane/recipes-03-glide`.

## What a client's 400 units cost (counted, nothing built)

What came out of Studio on the way: over the crowd the game has 15 to 17 of its frames a second, and the world is drawn anew only 5 to 6 times a second (`Slow`). So **count new pictures of the world a second there, not only frames a second**. Of 20 ms of script `Logic` has 10.1
(`updateUnits` 6.7, `updateBuildings` 2.7), `Stage` 4.9, `Screen` 2.7, `Renderer` 2.0, the interface 0.5.

`lane/thin-03-crowds` changes `FarUnits` and `UnitSteps` for the same end, so this lane changed neither. It measured on copies, with `tools/frame/units --count 400`, interpreted, three runs in turns:

1. **Units are updated twice for each picture there, and once is seen.** `FarUnits` lets a unit wait only in the frame that draws the world, and never twice in a row. That is every other frame as long as every other one draws. When `Slow` has every third one draw, two of
   three update all units in view. Updated only in the last frame before a picture, with frames of 4 ticks, `updateUnits` takes 0.64, 0.71 and 0.69 of the time. The same code against itself has 1.02, 0.93, 0.99. By Studio's 6.7 of 20 ms that would be some 2 ms of the script, which is reckoned and not measured.
   To settle first: a unit then has 12 ticks at once (16 with `Slow`'s second step), so legs, footfalls and a weapon's shots need a look, and all units fall into one frame unless they are spread over those between.
2. **`thin-03-crowds` (d186de653) gains only where frames are short.** It has a unit in view updated once in 6 ticks, whether or not that is less often than now:

   | a frame, in ticks | updates of a unit in 60 ticks, `main` | with it |
   |---|---|---|
   | 1 | 29.6 | 12.2 |
   | 2 | 14.7 | 10.3 |
   | 3 | 9.9 | 9.8 |
   | 4 | 7.4 | 9.5 |

   With frames of 2 ticks its `updateUnits` takes as long as `main`'s (0.94, 1.01). With 4 ticks, which the crowd has in Studio, it takes 1.09, 1.11 and 1.05 while every other frame draws, and 1.06, 1.09, 1.03 while every third does.

## Tried and left out

| What | What it gave |
|---|---|
| Files alone, with each unit still drawn by itself | 0.89 of the picture, 0.97 of the crowd's frame |
| Effects (`Bursts`) into files too | a picture with only effects took 0.94 to 0.98, but sector 27 as a whole 1.04 and 1.05 in two runs of `pair.sh`, and without it 0.98 to 1.03 in three. Its effects lie by turns on one another, so 244 cells were 229 runs, and a run costs more than a cell. They are drawn as before |
| `Bodies` from 3 of a type on, ending below 2 | about as 4 and 3 |
| Turrets | not begun: 1.00 and 0.97 without any of them |

## Puddles and flyers: not worth it

By what drawing one costs, the 54 puddles of sector 27 and its small flyers looked worth some 4 in 100 of a frame each. So each was left out altogether, which is the most that any cheaper way could gain (`pair.sh`, three runs each, 300 ticks before the measure). All drawn takes, of the time without them:

| not drawn | the middle ratio | by the means |
|---|---|---|
| puddles | 1.01, 0.99, 0.96 | 1.01, 0.96, 1.00 |
| all flying units | 1.02, 0.99, 1.00 | 0.98, 1.00, 0.99 |

That is nothing that can be measured, so neither was built. Turrets were 0.97 there and 1.00 in the fight, in one run each. Bullets weren't left out by themselves: [sparks.md](sparks.md) has 2 to 3 in 100 for lasers and shrapnel as one sprite each, which is under the bar too.
Effects were 0.89 in one run, and most kinds of those are one sprite already (`Bursts`).

`pair.sh` waits for good if `lune` isn't on the path (`. tools/env.sh`): its server's log says so, and it doesn't look for that.
