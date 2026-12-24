# Lane: retained

See [LANES.md](../LANES.md). What a sprite costs our script that was there in the last frame, too: `src/view/DrawList`, `Board`, and
`roblox/client/render/SpriteFrame`, `Levels` and `WorldView`. [speed.md](speed.md) and [fights.md](fights.md) are what was done before,
[factories.md](factories.md) has the belts, which showed the way.

## The target

60 frames a second. In Studio on 2026-12-24, in `tools/play/fight.txt`'s scene, a frame that draws the world and the one after it had 36 ms of script,
of which this lane has `Renderer.update` 7, `WorldView.show` 10.2 and `WorldView.glide` 2.5. All of the script may take 12 for the two.

## Measuring

```sh
. tools/env.sh
CHANGES=1 FPS=60 FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt   # what a picture is made of
sh tools/before.sh origin/main && FPS=60 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt
```

- `CHANGES=1` (`tools/frame/changes.luau`) holds each command of the world's draw list to the one that the same thing drew in the last picture. Its second table says how
  much of what a thing drew on one layer moved and turned as one block.
- The same code against itself gives 0.995 in `pair.sh`.

## What a picture is made of

The fight, 60 frames a second, 64 pictures:

| Drawn by | commands | |
|---|---|---|
| units | 800 | in 200 blocks, one for each unit and layer. 120 of the blocks, with 383 commands, moved and turned as one. The rest are legs, for the most part |
| effects | 320 | each in another size or color than in the last picture |
| turrets | 200 | 160 the same as in the last picture, 30 turned |
| the rest | 80 | bullets, and steps such as buffers |

**What a unit's body does isn't what the unit does**: only 74 commands went exactly as far as their unit, and 415 went another way, since a mech sways as it walks and its
whole body with it. So a block needs a place and a turn of its own.

Without the units a frame of our script is 28% shorter, and without the effects 11% (`pair.sh`, a copy whose `Renderer.drawEntity` skips them): that is the most
that keeping them can save.

## What Studio said of one part for many images

In Studio on 2026-12-24 (an empty place, 911 by 416, ms a frame, of which our script's):

| Units of 8 images | 240 units | 720 units |
|---|---|---|
| a part and a SurfaceGui an image, still | 16.67 / 0 | 27.72 / 0 |
| all moved | 18.23 / 4.43 | 39.11 / 13.54 |
| a part and a Decal an image, still | 16.67 / 0 | 16.67 / 0 |
| all moved | 16.66 / 4.30 | 24.43 / 11.54 |
| **one part a unit with 8 labels, still** | 16.67 / 0 | 16.65 / 0 |
| **moved** | 16.67 / 0.69 | 16.67 / 1.90 |
| and 2 labels of each turned and placed | 16.67 / 1.73 | 28.56 / 5.31 |
| and all 8 colored | 16.77 / 2.66 | 21.62 / 7.01 |

So what moves and turns as one is one part with a label for each image, and what turns by itself (legs, a turret's weapon, an effect) is a sprite with a part of its own, which
lane `objects` makes a Decal. A label that changes costs Roblox as much as a part that moves.

## Pictures

`src/view/Pictures.luau`. What a unit drew on one layer is a *picture*: a small draw list that is kept, with the place and the turn that the unit had. As long as nothing that it is
made of changed, `DrawList.own` puts it in the list again, where the unit is now, as one command (`PICTURE`), and the unit isn't asked to draw. On one layer the draws come in the order of the
things, so nothing of another thing is ever in between: that is upstream's own order, not an approximation of it.

- The file's header says what a unit's sprites are made of, and what becomes of them when it changes. Two frames have to be alike before there is a picture, so what changes in every
  frame costs what it did.
- `SpriteFrame` shows a picture as a *shot*: it goes through the same code as any list (`run`), which notes what it would show in place of showing it (`self.into`). A shot is a
  group, if the backend has those, and otherwise sprites from the pools. It has one place in the levels.
- **What a group asks of a backend** (`Backend.luau`): `createGroup`, `sizeGroup`, `setInGroup`, `colorInGroup` and `dropGroup`. A group is a sprite like any other for `move`, `hide` and
  `destroy`. `Groups.luau` has `PartBackend`'s. A picture of a single sprite is no group, so a soft shadow is whatever `PartBackend` makes of a sprite.
- Not kept: a player's unit, one with a shield, items, a payload or a look of its own, one that builds or mines, trails, parts that move,
  what a type or a weapon draws by code of its own, and all under light.

`tests/view/Pictures.spec.luau` draws every unit of the content both ways, through random poses and changes, and holds what is seen against each other. Each thing that a picture is held
to (31 of them) was taken out once, and each time a test failed.

| The fight, 60 frames a second, `pair.sh` | |
|---|---|
| the time, three runs in turns | 0.932, 0.950, 0.944 |
| 95 in 100 frames within | 29.6, 37.7 and 39.1 ms, were 31.3, 39.7 and 41.4 |
| parts moved a frame | 633, was 900 |

A body is had again 98 times in 100 there. `pair.sh` doesn't see what a moved part costs in Roblox, where the most of it should be.

A picture of the scene drawn both ways differs in 114 of 378,976 pixels, all at edges.

**In Studio**, the fight, switched on and off within one run (2026-12-24, by the coordinator): 24.9 frames a second against 23.7 on a slow hour. The script takes 17.5 ms and not 19.6, `Renderer` 3.6 and not 4.8, `WorldView.show`
6.65 and not 7.07, the glide 1.0 and not 1.35. 1,543 parts and not 2,031. The order, mirrored weapons and flashes are right, and nothing stays behind.

## What is in `WorldView.show` now

A picture of the fight with pictures and groups, each command timed in this container (3.3 ms in all, where Studio has 6.65, so the shares count and not the times):

| | commands | ms | parts moved |
|---|---|---|---|
| units' sprites that aren't kept: legs, a mech's base, shadows | 132 | 0.74 | 102 |
| the same with a mix color: a leg is shaded as it walks, which takes a white copy over it | 28 | 0.41 | 45 |
| units' quads: long legs | 33 | 0.18 | 26 |
| effects | 112 | 0.52 | 97 |
| blocks | 98 | 0.37 | 18 |
| units' pictures | 58 | 0.24 | 50 |
| pictures shown for the first time, or changed | 3 | 0.23 | |
| `PartBackend.move` | | 0.28 | |
| quads of other entities, steps, the rest | | 0.35 | 31 |

So **what isn't kept of a unit is 40% of it, and 173 of the 370 parts that move**. The pictures themselves are 7%.

`tools/play` shows more than that: whenever a white copy (`Whites`) is made, its page is decoded inside of the frame, 80 ms each time. Roblox does that by itself (`CreateEditableImageAsync`). What is ours of it is
the repainting, 0.03 to 0.2 ms an image. The times of frames leave the decoding out, also in `pair.sh`, but those by stage and by function (`FRAME=1`) don't.

## Buildings: what a turret and a power node drew

`src/view/Stands.luau`, asked by `BlockRenderer.drawBlocks`. A building's *stamp*, in its field `pictured`, has the values that its drawing reads. While they are the same, its pictures are
put in the list again. A node's lasers get their color, which pulses, each time. `tests/view/Stands.spec.luau` draws every block of the content both ways, and each value of a stamp was taken out once to
see a test fail.

**It saves little.** Three runs in turns, against the units' slice: the fight 1.007, 0.985 and 0.995 of the time, which is what the same code gives against itself, and the factory 0.984, 0.961 and
0.987. In the fight 8 of 10 turrets are had again. The parts that Roblox moves are as many as before.

## What there is to save

`pair.sh`, a copy that doesn't draw the thing at all, after the units' slice, one run each:

| Not drawn | the time without this change is |
|---|---|
| a mech's legs | 1.09 |
| long legs (atrax) | 1.08 |
| turrets | 1.05 |
| bodies, from their pictures | 1.04 |
| a power node's lasers, in the factory | 1.05 |

- **Tried and dropped: legs in two of three pictures**, held under the body in the third. 1.002 and 1.030 of the time, and 720 parts moved a frame, not 633: a picture that is taken and dropped
  again costs more than legs that are drawn.
- `tools/bases/client.sh`: `Logic.update` is 41 of a frame's 57 ms, and the world's picture 7.
- `CHANGES=1` shows some 200 quads on layer 90 there that are the same in each picture. They are the lights' polygons, which `Lights` keeps.

## Next

1. **Legs**: a mech's are 3 sprites that change in every picture, and up to 5 parts, since the shade of a leg is a second one. An atrax has 22. By the table above they are most of what is left, and moving parts cost Roblox, too:
   1,700 of them 4.6 ms of its render time a frame. A shade that needs no part of its own would save some 20 of the 370 parts
   that move in a picture, and 0.2 of the 3.3 ms: a tint in its place looks a little different, so it is to be looked at.
2. **Long legs**: an atrax has 14 textured quads, which go the long way through `SpriteFrame.quad`. As sprites in the draw list they would be a little cheaper, but the fight has only 33
   of them a picture: less than 1% of a frame.
3. **Effects**: 320 commands a picture, each another than in the last one, 11% of a frame at most.
