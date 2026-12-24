# Lane: retained

**The lane has ended** (2026-12-24). Why, and what is left, is under "The end" at the bottom.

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

## What moves in a frame

The fight with its 121 units, by what each moved part shows, on `train/1224-m`, before what comes below. One run, drawn in every other frame, the mean of the last 90 or so of each kind of frame:

| | in a frame that draws | in one that glides |
|---|---|---|
| long legs, their feet and their joints | 118 | 109 |
| a mech's legs and base | 76 | 71 |
| the shade over a leg | 80 | 75 |
| bodies and the soft shadow under each, as pictures | 87 | 79 |
| the shadow on the ground of what is over it | 6 | 5 |
| effects | 177 | 4 |
| quads of other entities, bullets, turrets, the rest | 78 | 15 |
| all | 622 | 358 |

With `PACE=6 FPS=real`, 7 frames of 10 only glide, and each moves 398. Cells, weapons and outlines are in the bodies' pictures already, and the soft shadows are pictures of their own. The count names an image or a plain quad, and nothing in it was by its image a health bar or a status mark.

## Legs as one part: tried, and not worth it

**#550, closed. It isn't in the game.** In Studio (2026-12-24, by the coordinator), the fight with 125 units, ten pairs of turns of 5 seconds within one run:

| | without | with |
|---|---|---|
| moving parts | 1,140 | 790 |
| frames a second, first run | 30.8 | 31.4 |
| frames a second, second run | 29.9 | 30.3 |
| `WorldView.show` | 5.1 ms | 6.4 ms |
| `WorldView.glide` | 1.85 ms | 0.9 ms |
| draw calls | 560 to 590 | the same |

The picture was right. But 350 moving parts less gave nothing that can be told from chance, and what the glide saved the labels took. **So the number of moving parts is not what to go for.** What is left is how many draw calls there are and how large they are, and our own script.
What follows is how it was done, on `lane/retained-04-moving`.

What a unit draws anew under its body has a layer of its own, 0.002 under the body's, and there its sprites come right after each other. So nothing can lie between them, and they may be one group. `Pictures` says which layer that is
(`DrawList.limbs`), and `SpriteFrame`'s `gather` puts what comes there on one part with a label for each. In a frame that only glides, that part is all that moves. In one that draws, the labels that changed are told.

- **Each label keeps its image.** What the unit draws in turn has two labels each, one for the sprite and one for its shade, if it had one before. The shadow of a foot that is lifted comes and goes, and its label is clear meanwhile. Without that, one more sprite would give all after it another image.
- The part's box has room to grow, since every label is placed anew when it does. It turns with the first sprite, so a mech's base stays as it is in it.
- A unit that stands has its legs as a picture, as before. One that draws itself (a player's, one that is shielded) has each leg on a part of its own, as before.

| | before | now |
|---|---|---|
| moves in a frame that glides, paced | 398 | 151 |
| parts moved a frame, paced (one run) | 298 | 171 |
| parts moved a frame, drawn every other frame | 623 | 365 |
| times a label is placed, turned, sized or made more or less clear, a frame | 59 | 333 |
| script's time here, three runs in turns | 1 | 1.018, 1.011, 1.013 |

So here the script took 1 to 2% more, in Studio 0.35 ms: a label that changes costs our script more than a part that moves.

One and the same list drawn both ways in one client: 552 to 941 of 576,000 pixels differ, at most 35 of them by more than a shade.

## What `WorldView.show` is made of

Counted 2026-12-24 in the fight, by showing 40 lists of it again and again in one client, with the game's own `PartBackend` on stand-ins for Roblox's objects. One picture has some 1,100 commands and shows 867 sprites and 118 groups.

- **It is flat.** No kind of command has more than a fifth of it: units' sprites, effects' and buildings' take 3 to 4 us each, a quad 5, one that flashes 8, a body's picture 4.4.
- By what is done, before this slice: without a backend, 31 in 100 are `Levels` and 20 are the end of `show`, where a sprite is compared with what it was. The rest reads the commands. The backend adds 1 ms to 2.5.
- **What the backend is told is real.** Of 803 parts moved in a picture, 11 changed their height only and 22 by less than a tenth of a unit. Of 345 sizes, 306 differ by over 8 times what is sent at all. 144 are colored.
- Sprites of an image are handed out in turn, so when one goes, those after it take over each other's sizes and colors. That is some 60 sizes and 40 colors of a picture: too few to be worth a search for each its own (an estimate, not tried).
- **The long pictures** here (9 to 20 ms) are those in which `Whites` makes the image of a sprite that flashes for the first time. The stand-ins do that at once, inside of `show`. Roblox makes it later, and outside.

Tried, and left out:

| | the time of `show` |
|---|---|
| what only cut and repeated sprites need, behind one question | 0.994 |
| not asking a list for shaders and images that it has none of | 0.969, but 0.99 of the least |
| cells of 12 or 16 units in place of 8 | 0.97, 0.99 |
| no cells at all: each sprite above the one before | 0.83, but 82 parts more move, and the highest level is 1,109 and not 221 |

## `Levels` without its second table

- A frame's cells are an array over what it shows (`within`), and not a table by number. What reaches out of it counts to the cells at its edge, so it is still in order with all that it touches.
- Nothing is emptied from frame to frame. Levels are kept with `under` added, which only grows: what an earlier frame left is below the first level of this one.
- The highest level of small sprites in each block of cells is gone. Every small sprite kept it up to date, and only large ones asked. A large one now asks the cells that it covers.

`KeptFrames.spec` has one that goes on for 120 frames, with a view that moves and changes its size, beside a new one for each frame, and what reaches out of the view.

Before and after, in turns, on a computer without Studio:

| | time, the middle one of the ratios | 95 in 100 within, before and after |
|---|---|---|
| `show` alone, 40 lists again and again | 0.878 | |
| the whole script, the fight, six runs | 0.979, 0.950, 0.994, 0.997, 0.970, 0.973 | 29.7, 27.9, 26.6, 27.7, 27.1, 27.7 and 27.8, 25.9, 26.4, 27.6, 26.7, 27.3 ms |
| full conveyors, one run | 0.980 | 21.0 and 20.3 ms |
| a large base (serpulo-27), four runs | 1.121, 1.044, 0.965, 0.989 | 20.9, 20.2, 19.4, 20.8 and 20.0, 21.2, 20.1, 20.1 ms |

So some 2 to 3 in 100 of the script in the fight. In the base there is nothing to tell from chance: a picture of it has some 150 sprites, and 2 large ones.

Of 45,251 sprites in 40 lists of the fight, 45,220 have the same place and height as before, and 26 are higher, which reach over the edge of the view. 5 are up to 0.02 units off: `show` leaves out what is less than an eighth of a pixel until something else about the sprite changes, and here their heights did.

## A leg's shade

A mech's leg turns toward `mechLegColor` as it steps, and that took a second sprite: the leg's white image over it, tinted. 45 of 867 sprites in the fight, and 146 of some 3,150 with 400 units, on the dearest way through `run`. But a leg is drawn in two grays, and `mechLegColor` is the lighter one. The shade only makes the darker one lighter, by 24 of 255 at the most.

So `SpriteFrame` leaves out a second sprite when every pixel of the first is within 28 of 255 of the mix color (`NEAR`). `Whites` says between which colors a sprite is, as it makes its white image. It goes by the sprite's color and the mix color alone and not by how strong the mix is, or it would come and go with each step. In upstream's sprites this
holds for the legs of all mechs, and for the feet and joints of some units with long legs. A hit still flashes white, and in dark water a leg has its shade as before.

One list drawn both ways in one client: 868 to 1,295 of 379,000 pixels differ, 27 at most by more than 16 of 255. A few single pixels at sprites' edges differ by up to 54.

Both together against `main` (af532cde), in turns. The mean of the script's time, and in brackets the middle one of the ratios:

| | time | 95 in 100 within, before and after |
|---|---|---|
| `show` alone, the fight, 120 units | 0.761 (0.861 by the least) | |
| `show` alone, 400 units, no more than 12 lists | 0.814: 21.9 ms a picture and not 26.9 | |
| the whole script, the fight | 0.959, 0.968, 0.970 (0.983, 0.970, 0.962) | 26.4, 25.5, 25.5 and 24.4, 24.0, 24.6 ms |
| the whole script, 400 units | 0.946, 0.992, 0.980 (0.972, 0.983, 0.958) | 62.9, 59.5, 60.6 and 56.8, 58.9, 61.0 ms |

## Roblox's render thread

With 400 units on 2026-12-24 in Studio (911 by 416, all of the above in it) `WorldView.show` took 3.6 ms, `glide` 2.2, `Groups.draw` 4.5 and the script 16.6 in all. The render thread took 18 ms (`RenderCPUFrameTime`), against 12.8 with 121 units and 7.7 without a world.

The trial [#592](https://github.com/Jlore-Studios/Rodustry/pull/592) (branch `lane/retained-06-trials`, not to be merged) holds the picture, so that Roblox is told nothing while the game goes on, and takes away one kind of thing at a time. A second table lets the game run and leaves one kind of change untold. Render thread in ms, frames a second in brackets:

| what stands | | what is told | |
|---|---|---|---|
| held | 15.5 (25.4) | the game as it is | 19.2 (23.9) |
| held, no waiting parts | 15.9 (25.4) | held | 14.4 (26.5) |
| held, 3,000 more wait | 15.6 (25.9) | no moves | 14.7 (32.7) |
| held, no Decals or plain parts | 13.0 (27.5) | no sizes, no parts of images | 23.2 (21.3) |
| held, their parts without the Decals | 13.3 (27.7) | no colors | 17.9 (25.0) |
| held, no bodies | 13.7 (26.2) | nothing on bodies' labels | 16.0 (27.5) |
| held, no floor | 15.0 (25.9) | | |
| held, no world | 9.6 (32.3) | | |
| held, no interface | 14.8 (26.4) | | |
| held, no effect on the screen | 16.0 (25.2) | | |

- The same way took 15.5 and 14.4, so less than about 1 ms says nothing.
- **Parts that wait out of sight cost nothing while the picture stands.** That matters since they are most of them: of 4,231 parts 3,018 waited 10,000 studs down, nearly all in `SpriteFrame`'s pools, which keep a place for 600 pictures after a unit was first drawn in single parts. So the pools stay as they are.
- **All that stands is 6 ms**, 2.4 of them Decals and 1.8 bodies. The clear parts under the Decals cost nothing.
- **Telling is about 5 ms.** The row without sizes can't be used: wrong ones covered the screen (11.1 ms of the graphics card's). In the row without moves, sprites that are new never come into sight, so it is too good.

What a picture of that scene (`show`) and a frame between two (`glide`) tell, counted in `tools/crowds/wave.txt` without Studio, 212 units in view:

| | `show` | `glide` |
|---|---|---|
| parts that move | 938, 204 of them bodies | 730, 193 of them bodies |
| of these by less than a third of a pixel | about 100, most of them turned too | 25 |
| calls of `BulkMoveTo` | 6.8 | 1 |
| `Size` | 224: 104 of them atrax' legs, whose length changes, 63 cells of sheets, 44 circles | |
| `UVOffset` and `UVScale` | 222, all of them cells of sheets | |
| colors of Decals and parts | 45 | |
| bodies of which a label changes | 10 | |

- A body's labels are left alone while it turns: its part turns.
- What changes on labels is hits' flashes. A flash puts a white image **between** the labels, so all behind it take another image, place and size, and take them back as it ends. White images with labels of their own would spare that.
- `BulkMoveTo` is called once for what moves, and once for each pool that hides something.
- 85 sprites a picture get another owner. Places in a pool go by the order of drawing, so one effect that ends moves all behind it.

### What a change costs

The trial's third table (`run prices`) held the picture and changed a known number of things in each frame, too little to see. Render thread in ms:

| changes a frame | | more than held |
|---|---|---|
| none | 17.30 | |
| 50, 400 and all of 1,085 parts move | 17.32, 17.32, 17.61 | 0, 0, 0.3 |
| 400 move by 7 calls; without the waiting parts | 17.47, 17.37 | 0.2, 0.1 |
| 200 sizes | 18.00 | 0.7 |
| 200 parts of images (`UVOffset`) | 19.29 | 2.0 |
| 200 Decals' clearness | 19.39 | 2.1 |
| 10 bodies move, and all 209 | 18.03, 18.19 | 0.7, 0.9 |
| a label's clearness on 10 bodies, and on all | 17.98, 18.22 | 0.7, 0.9 |
| a label's part of an image on all bodies | 18.65 | 1.3 |

Differences below 1 ms say little. Moving a part that is in view costs the render thread nothing, and nor does one that waits. Writing what a Decal shows costs 1 ms for a hundred. **The table has no row for a part that comes into view from where parts wait, or goes there.** The next section is why that matters.

## A cell with parts of its own: tried, and no gain

**#600, closed. It isn't in the game** (branch `lane/retained-08-cells`).

A mech's step (`Strides`) and an effect (`Bursts`) are cells of a sheet, and nearly each such sprite is told another `UVOffset` and `UVScale` in each picture. By the prices, moves are free and those writes aren't. So each cell got parts of its own: at the next cell another part came, which showed that cell already, and the old one went to where parts wait.

In Studio (by the coordinator, 400 units, 911 by 416, with #599 and #602 in both), one after the other:

| | frames a second | render thread | primitives |
|---|---|---|---|
| without | 38.1 | 12.9 ms | 4,909 |
| with | 31.8 | 14.9 | 5,916 |
| without, once more | 32.3 | 14.1 | |

The laptop got warmer from the first row to the second, so the last two are the ones to compare: 0.5 frames fewer and 0.8 ms more. That is within what runs differ by, so it may cost nothing, but the 1.5 ms that the prices promised aren't there.

Counted without Studio on the same code, for each picture of the game, over ticks 120 to 240 of `tools/crowds/wave.txt`:

| | without | with |
|---|---|---|
| `UVOffset` and `UVScale` | 204 | 13 |
| `Size` | 135 | 92 |
| parts that come into view | 9 | 115 |
| parts that leave it | 10 | 116 |
| parts that move in view | 863 | 759 |

The writes did go. What came in their place is some 210 more parts that cross into view or out of it. The likely reason is that **a part that crosses costs about as much as the write that it saves**. This wasn't measured by itself. The trial's second table fits it: without moves the render thread took 4.5 ms less, though moves are free, and in that row nothing new came into sight. Who wants to know adds a row to #592's `run prices` in which 100 parts a frame come and 100 go.

So: **don't trade a write for a part that comes and one that goes.** What does pay is fewer sprites: #599 and #602 took the crowd from 22.1 to 33.5 frames a second, the script from 22.4 to 12.1 ms and the render thread from 21.0 to 16.5.

## The end

What is left in this lane's files, in the fight of 121 units (`tools/play/fight.txt`, 60 frames a second, with #599 and #602, without Studio):

- `SpriteFrame.show` is 1.55 of 11.6 ms of script a frame, 13 in 100. To save 3 in 100 of the fight, a quarter of it would have to go.
- Of its `draw`, 4.0 ms a picture there with a clock around each part, 3.0 are the commands themselves, 0.85 the moves (a `CFrame` for each part and the call), and 0.15 the walks through the pools and what is hidden.
- The commands had their turn in #576. What each still does is tell Roblox what really changed, 50 to 100 parts of images, 60 sizes and 15 to 40 colors a picture.

Nothing here is known to save 3 in 100, so the lane ends. What could make a picture cheaper is **fewer sprites, or fewer pictures**:

- **A step or an effect that goes to its next cell less often.** Each time is one write, at 1 ms for a hundred. `Strides` has 32 steps (lane crowds), `Bursts` its ages (lane sparks). In the fight that is at most 1 ms a picture, and half of it if every second is left out. Not tried, and it would show in slow steps.
- **How often the world is drawn** (lane pace).
- **Legs as one part**: tried in #550, and no use. **Buildings**: tried in #525, and saves little.
