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

## What a client's 400 units cost: one update for each picture

What came out of Studio on the way: over the crowd the game has 15 to 17 of its frames a second, and the world is drawn anew only 5 to 6 times a second (`Slow`). So **count new pictures of the world a second there, not only frames a second**. Of 20 ms of script `Logic` has 10.1
(`updateUnits` 6.7, `updateBuildings` 2.7), `Stage` 4.9, `Screen` 2.7, `Renderer` 2.0, the interface 0.5.

`FarUnits` let a unit in view wait only in a frame that draws the world, and never twice in a row. When `Slow` has every third frame draw, two of three updated all units in view, and one of the two was seen.

**What is built** (`lane/recipes-04-units`), all of it on a client in a server's game:

1. **A calm unit in view has its update once for each picture, in the last frame before it** (`FarUnits`, `Turns.rests`, `Turns.next`). Calm is one that does nothing but go (`UnitSteps.calm`, `stirred`). One that shoots, was hit, healed or shielded, has a status or a weapon that doesn't rest, or whose repair field is due and
   has somebody to mend, has it in the frames of before, with the `Time.delta` of before. So has one that the player points at or has selected, one with an insect's legs, and all that never waited. Where a unit is still comes from the server in every frame.
2. **All repair fields of a frame ask once who is hurt** (`UnitSteps.hurtNear`; the idea is `lane/thin-03-crowds`'). Each of 62 novas went through some hundred others for the same few. `RepairFieldAbility.nearby` is the hook, and nil but for this call: a server never has it.

**The switch**: `FarUnits.ONCE = false`, while the game runs, turns off both.

**What it gains.** By turns in one game, 8 rounds of both ways, the wave of 401 units with 218 in view, frames of 4 ticks, interpreted, on this container. Middle ratio of the rounds:

| a picture | the frame | `updateUnits` |
|---|---|---|
| in every third frame, as in Studio's crowd | 0.943, 0.940, 0.929 | 0.792, 0.777, 0.771 |
| in every fourth | 0.961 | 0.780 |
| in every other (only 2. works) | 0.951 | 0.835 |
| the usual fight with 116 units, every third | 0.980, 1.024 | 0.906, 0.967 |

A frame of 21.1 ms has 19.6. The usual fight gains nothing that can be told from chance. With novas left out there is less to gain, since 2. is a good part of it. Not measured here: Roblox itself, and new pictures a second, which `Slow` settles by what a frame costs.

An earlier state had 0.89 and 0.905 of the frame. It was wrong: fields that mend at most so many took others than before, and insects' legs went another way.

**What may differ, and only for a calm unit in view:**

- A status from the floor (water, tar) may begin up to 3 frames later or sooner, before the same picture. It ends when it did.
- A mech's stride is the same to within 1 world unit, its footfalls as many (505 and 506 in 360 frames of 24 kinds) and up to two frames later.
- Insects' legs would have been off by 1 to 7 world units on average, and by 72 for a collaris at worst, with a third fewer steps heard. So they are left as they were.

**What proves it:** `view/UnitSteps.spec` plays every kind of unit both ways and compares shots, shields, flashes, heals, statuses, health and weapons in every frame, also with the switch flipped every 7 frames. `view/FarUnits.spec`, `roblox/Turns.spec` and `roblox/WorldView.spec` hold the frames in which it happens. Each condition was taken out once, and a
spec failed each time.

**Tried and left out:** a repair field that mends while its unit waits, without the unit's update: 0.971 of the frame, no better than with it, and it mended otherwise. `thin-03-crowds` (d186de653), a unit in view updated once in 6 ticks: gains only with short frames, and with frames of 4 ticks takes 1.03 to 1.11.

**Turrets once for each picture: tried and left out.** In `Turns.updateBuildings` only turrets go by the rule that units had, two updates of three frames; every other building in view has one in each. With one update for each picture, on `ffb364a48` with `Turrets.seldom = true` as a late client has it, by turns as above:

| | the frame | `updateBuildings` | saved, by the means |
|---|---|---|---|
| the wave of 401, three runs | 0.977, 1.015, 0.984 | 0.910, 0.836, 0.847 | 0.19, 0.23, 0.24 ms of 18 to 23 |
| the usual fight | 0.952 | 0.798 | 0.15 ms of 8.8 |

That is 1 to 2 in 100 at most; the rest of the frame's ratio is chance. And three frames of 4 ticks come near the reload of 18 below which shots would be swallowed.

**Where the lane stands:** #652 and #673 are merged, #655 was measured in Studio and closed. #673 has not been measured in Studio. Nothing else that was looked at is worth 4 in 100.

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
