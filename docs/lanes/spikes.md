# Lane: spikes

See [LANES.md](../LANES.md). The longest frames of a client and the longest ticks of a server: a player feels one frame of 60 ms more than a mean
of 20.

## The tools

```sh
. tools/env.sh && sh tools/sprites/run.sh      # once
sh tools/frame/spikes.sh flight                # or fight, wave, build, screens, planets (tools/frame/spikes/*.txt). 1 to 2 minutes
sh tools/frame/spikes.sh wave function         # which functions took the time of the longest, and which ran for the first time
sh tools/before.sh && FOLDER=build/before/ SAVE=build/a.json sh tools/frame/spikes.sh flight      # another checkout's client
SAVE=build/b.json sh tools/frame/spikes.sh flight && lune run tools/frame/spikes/report build/a.json build/b.json
lune run bench/longest hex --ticks 120 --clients 4       # a server's longest ticks, and what they did that the others don't
```

- `spikes.luau` cuts each frame into **pieces**: what lies between two places where the game's frame can wait for Roblox's next one (`Breaks.slice`,
  `Breaks.rest`). With `Pace` one of Roblox's frames has its share of 6 ms and at most one piece more. So **the longest piece is what a player feels**, and
  the whole frame of the game is not.
- The tool runs whole frames and only notes where they could wait, so that a run doesn't go by the machine's speed.
- What Roblox does itself stands still in its clock (`tools/frame/clock.luau`): decoding a page of sprites, compiling, writing into an image. How often it is
  told so is printed.
- Three runs of each, in turns. A container's speed changes within minutes.
- One process of all of `tests/roblox` grows to 13 GB, and the kernel then ends something. `--jobs 1` doesn't split them. Use `--part 1/24` and so on, one after another.

## Slice 1: a piece is no longer than the next one (`lane/spikes-01-longest`)

What the longest pieces were, and what was done:

1. **A camera that crosses a tile asked 4,000 tiles where they are**, 5 to 13 ms in sector 27. What lies across a middle line of a quadtree stays in the node that is
   divided, so in a large map every query comes by all of those. `src/core/graphics/TileTree` keeps their edges until one comes or goes, and asks nothing of a node
   that lies within the query. It finds the same in the same order (`TileTree.spec`, against a `QuadTree`). Only `BlockRenderer`'s trees are such ones.
2. **All packets of a frame were one piece.** `TaskQueue.run` can now wait before each.
3. **All blocks in view were one piece.** `BlockRenderer.drawBlocks` can wait before each 16th block and each 16th light.
4. **Lights were worked out while the world was shown**, which can't wait. `WorldView.ready` does it before, with places to wait, and what is on the screen stays until
   then. So lights are where the game has a unit, and not where it glides (Pace): a glow can be a few pixels ahead of its unit, where it was as far behind.
5. **The white copies for flashes were made all at once** when a volley hit for the first time. Now it is one a frame. A stand-in for Roblox makes an image at once
   and Roblox itself takes its time, so the wave's gain is smaller there than here.

Three runs of each, in turns, against main at e0ca8c29. ms, the middle run:

| | longest piece of a frame, mean | 95 in 100 within | 99 within | the longest | a whole frame, mean |
|---|---|---|---|---|---|
| a flight over sector 27 | 4.93 to 2.98 | 11.5 to 6.0 | 13.7 to 7.7 | 16.4 to 9.6 | 15.1 to 13.2 |
| back over what was seen | 3.70 to 2.31 | 10.1 to 4.5 | 11.5 to 6.1 | 13.0 to 7.2 | 11.2 to 9.9 |
| three waves that begin | 1.28 to 1.03 | 3.1 to 2.1 | 6.2 to 3.0 | 12.8 to 3.8 | 5.9 to 5.6 |
| the fight | 1.91 to 1.63 | 3.6 to 2.7 | 4.0 to 3.1 | 4.1 to 3.2 | 8.2 to 8.1 |
| the fight at night | 2.07 to 1.41 | 4.1 to 2.2 | 4.9 to 2.5 | 5.3 to 2.6 | 7.5 to 7.4 |

6. **What a camera that comes elsewhere has to look for was one piece** with the small map before it (`Renderer`: on both sides of `processBlocks`).

With the last one, on a quiet machine: the flight 3.82 to 2.08, 99 within 10.55 to 6.72, longest 12.13 to 9.69. Back 2.77 to 1.64, 7.56 to 4.45, 8.12 to 4.77.

One run of the flight had a longest piece of 15.3, as the machine was busy with specs as well. A fight without light or new units gains little: its pieces were short.

In Studio (911x416, sector 27, 24 tiles a second round a square of 60 tiles, by the coordinator, 2026-12-24) the script's 95 and 99 in 100 went from 9.0 to 7.3 and
from 11.8 to 9.5 ms. **The frames didn't follow**: 56.5 and 56.7 a second, 95 in 100 within 24.0 both, 99 within 28.5 and 29.8.

## What isn't our script's (`lane/spikes-02-trial`, a trial that isn't merged)

So the slowest frames have 10 ms of script at most and take 29. `roblox/client/render/Trials` flies the camera by itself and takes one thing away in each lap. Studio's
answer (the same place, square and size, 2026-12-24, a wave of 43 to 107 units in it):

| | frames a second | 95 in 100 within | 99 within | the longest |
|---|---|---|---|---|
| the game doesn't run | 59.9 | 18.2 | 19.6 | 23.9 |
| the camera stands | 56.8 | 21.2 | 23.7 | 28.3 |
| it flies | 53.5 | 24.5 | 31.7 | 58.5 |
| the floor painted anew | 52.6 | 25.2 | 29.5 | 38.2 |
| no floor | 53.6 | 24.3 | 28.7 | 36.3 |
| no sprites | 58.5 | 21.0 | 23.8 | 27.6 |
| lights and shadows not written | 53.3 | 24.6 | 28.3 | 31.7 |
| no interface | 55.7 | 22.6 | 26.2 | 29.8 |

**It isn't the floor. It is what stands on it.** The 2 in 100 longest frames made 80 parts and moved 883, where the others made 6 and moved 119. The very longest made 351
and moved 2,296.

## Slice 2: fewer parts are made and moved in one frame (`lane/spikes-03-rows`)

`tools/frame/spikes.luau` counts them now, for each frame and by what of the picture, and `sh tools/frame/spikes.sh lap` flies the trial's square. What the fullest frames
were, and what was done:

1. **A chunk of 30x30 tiles was shown whole** as its corner came into view, some 420 parts, and hidden whole. Now its sprites stand in the world by themselves
   (`Standing`): what is in the picture is there at once, the rest comes 30 a frame, the nearest first, and stays as the camera leaves. A building that comes or goes moves
   nothing else of its chunk.
2. **All of the picture went up by some levels at once**, 10 to 20 times a lap, up to 560 parts: there was more on top of each other in one place than in the last, so
   what covers everything went up, and all on it. The world's levels are steady now (`Levels.new`'s third parameter): they stay up for two to four seconds, and are kept by
   what asks for them, so that one more cover doesn't shift the ones after it. And a sprite keeps the level it had in its place if that is at most 8 too high. How much
   room that takes is bounded, see "How high the picture is".
3. **A fluid's next image had parts of its own.** All tanks and conduits in view change theirs in one frame, 13 times a second: 60 parts were shown or made, and 60 hidden.
   This made more new parts than the camera did. Now the same parts show the next image (`SpriteFrame`'s follow, `Backend.setLook`).
4. 96 parts for images wait ready, made at most 20 a frame (`PartBackend.ready`). The first frame of a world makes all of its chunks at once: nobody plays yet.

**Studio** (sector 27, 911x416, some 100 enemies on the map, four laps each in turns in one run, with main at feb2164d in it, by the coordinator):

| | as main shows it | with this |
|---|---|---|
| frames a second | 55.2 | 57.1 |
| frames, half within | 17.3 ms | 17.0 |
| 95 in 100 within | 24.1 ms | 22.2 |
| 99 in 100 within | 30.5 ms | 25.8 |
| the longest | 53.8 ms | 35.4 |
| our script, 95 / 99 in 100 within, the longest | 7.4 / 12.9 / 27.5 ms | 7.1 / 9.9 / 18.1 |
| render cpu | 10.9 ms | 10.4 |
| the 2 in 100 longest frames | 33.0 ms: script 12.6, 104 new parts, 564 moved | 26.7 ms: script 9.3, 38 new, 430 moved |

Standing still has 59.7 frames a second there, and 99 in 100 within 21.6. The first version, in the trial before, had 54.5 for main's 54.3, and 26.5 for 29.1.

**Here**, three runs of each in turns, the middle one, against main at e5498ff. The parts are the same in every run:

| | new parts, 99 in 100 within | the most | parts moved, 99 in 100 within | the most |
|---|---|---|---|---|
| a lap over the base | 89 to 30 | 182 to 63 | 423 to 286 | 963 to 518 |
| another lap | 44 to 6 | 64 to 10 | 438 to 293 | 961 to 562 |
| the faster flight | 104 to 56 | 222 to 96 | 658 to 433 | 1144 to 619 |
| and back | 15 to 20 | 119 to 20 | 583 to 452 | 697 to 453 |
| the fight | 31 | 35 | 370 | 376 |

What bounding the levels cost: with the first version the first four rows had 305, 292, 432 and 377 for the parts moved, 99 in 100 within. So only the way back gains less than it did.

A frame's script, mean, in the same runs: the lap 10.1 to 10.9 ms, another 9.7 to 9.7, the flight 13.4 to 12.3, back 10.0 to 10.5, on a machine that was a quarter slower than the day's
best and changed within minutes. The rounds before, with the first version: 8.41 to 7.98, 7.78 to 7.04, 10.75 to 10.31 and 8.28 to 8.27. So the script's mean gains little here. The long frames gain, and most of that is Roblox's own work, which only Studio shows.

**The price**: I had called the fight's 0.3 ms noise, and it wasn't. Remembering each sprite's level took 0.1 ms a frame there and gained nothing. Now that is done only while the camera goes, and for 30 pictures after it. With the
camera at rest, giving the levels takes 0.30 to 0.39 ms a frame for main's 0.35 to 0.39, and showing the world 2.2 to 2.9 for 2.4 to 2.8 (three runs each, in turns). In a fight with a camera that goes, it is 0.1 ms.

### How high the picture is

The camera is a perspective one, 400 studs up, and a level is 0.03 studs: what lies higher is drawn further out from the middle, by half the view's width times the height over 400. Burn marks and wrecks, which pile up by the hundred where enemies die, had a level each: after some minutes of Tower Defense the walls were 189 levels over the floor, and at the edge of the screen half a tile of grass showed between a road and its wall (2026-12-29). The items on a long belt lie on each other in a row too, so all the turrets went from level 67 to 175 and back with each gap in the row, two or three times a second, which is five pixels at the edge of the screen. Images below the layer that `SpriteFrame`'s option `ground` names have a 32nd of a level each now (`Levels.FINE`), and a place shows only its newest marks (`Effect.decal`).
So room between levels isn't free. The first version gave each cover a quarter of all that was under it, room included, and kept it for ten seconds. Each added to the ones
before, and the fight stood at 301 levels where main has 123. The coordinator saw it by reading. **`tools/play`'s pictures can't show it: they are flat** (`picture.js` takes the camera's
height for the scale and no part's), so "the same to the pixel" says nothing about it. `tools/frame/spikes` prints the levels now ("the world's picture has ...").

The rules (`Levels.over`), found by writing down what each cover needed in each frame of four scenes, and trying some 300 rules on that, also with up to three times as much on each cover:

- A cover that must go up gets a quarter of what lies between it and the cover before it, at least 2, and no more than 24 with the room of all covers before it.
- One that is too high may stay while all room together is at most 64. Every 120 frames all of them come down to what they needed since the last time, if that is much lower.
- Up to level 160, about where main is in a flight, there may be more. A cover takes off what lay above it in the last frame, so that all of the picture is within that, not each cover.
- Sprites keep their old level only while the picture is within 160, and only while the camera goes (a tile or more) and for 30 pictures after it: asking costs 0.1 ms a frame in the fight.

| the highest level | main | the first version | now |
|---|---|---|---|
| the fight: all of it, in the middle one / at most | 123 / 140 | 301 / 318 | 98 / 115 |
| the fight at night | 141 / - | 341 / 341 | 127 / 127 |
| a lap over the base | 87 / 203 | 177 / 177 | 144 / 149 |
| another lap | 134 / 225 | 236 / 236 | 160 / 160 |
| the faster flight | 171 / 213 | 196 / 196 | 145 / 157 |
| and back | 110 / 244 | 196 / 261 | 157 / 204 |

**Still in a full frame**: a chunk is cached and drawn only once a tile of it is in view, two or three in one frame, and then what is seen takes all of the 30. Drawing
them before that gained nothing, see slice 3.

**An order in turns isn't neutral**: the run that comes second was mostly the slower one, by 0.6 ms in the fight. Alternate it, leave the machine alone, and time a part by itself where it matters.

Tried, and left out:

- **A sprite finds the part that it had by its place**, where a pool's order shifts as a block leaves the view: some 50 parts of a full frame. By Studio's 2.3 µs for each that
  is 0.1 ms, and finding them isn't free.

Not a cause: 90 new parts of `block-select` in the first lap are the outline of the core that the pointer of the scene happens to be over.

## Slice 3: where the camera jumps to, the floor is there at once (`lane/spikes-04-ahead`)

After a respawn, a tap on the small map or watching somebody, the floor was black for 0.3 to 2.2 s in Studio, and turrets had no bases. On the second visit all was there.

`sh tools/frame/spikes.sh jump` (`tools/frame/jump.luau`) has the time from the jump until each chunk in view has its image. Lune answers at once where Roblox takes frames, so
there `CreateEditableImageAsync` takes 100 ms and `CreateDataModelContentAsync` 50 (`READ`, `CONTENT`), in the time of the frames that go by. The 50 were seen in Studio, the 100
are assumed. It also counts the pages of sprites that Roblox is asked to show for the first time: how long it takes to load those only Studio knows.

What it was:

1. **The same pages were read again and again.** `Sources` keeps the last page only, and `FloorBaker` asked for one sprite after another. The first place read 16 pages, of which there
   are 4. Now the first sprite that isn't known has all of the chunk's read (`Sources.prepare`): each page once, up to 6 side by side.
2. **Nothing was read before the camera was there.** `Foresight` goes over the world's tiles once its first picture is whole, reads the sprites of all kinds of floors and walls that it
   has, a page after the other beside the game, and has Roblox load the pages of all its other blocks (`ContentProvider:PreloadAsync`): 17 in sector 27.
3. **One chunk a frame.** Where the chunk in the camera's middle isn't there, `FloorRenderer.cacheAhead` caches all that are seen in that frame (`jumps`), and `Floors.finish` begins
   to bake them all. In a flight the middle is always there, so it stays one a frame.
4. **Canvases.** With `WorldView.jumps` there are eight instead of six, 28 MB of the 80: four chunks take two each. A layer with nothing on it takes none and has no image (8 of 9 walls
   at 60, 60, zoomed out). A canvas stays 10 frames under what takes its place, or 1/6 s and at least 3 frames where frames are long: ten of 50 ms held it for half a second.

**Here**, ms until the floor is whole, 911x416, main at 6e9138fbe, one run each. Roblox's part is assumed: 100 ms to read a page, 50 to fix an image.

| | main | now | pages read |
|---|---|---|---|
| 275, 184 | 1744 | 84 | 16 to 1 |
| 365, 154 | 582 | 85 | 4 to 0 |
| 125, 484 | 1129 | 74 | 9 to 0 |
| 335, 274 | 351 | 102 | 1 to 0 |
| 335, 544 | 374 | 81 | 2 to 0 |
| 125, 184 | 185 | 110 | 0 to 0 |
| back at the core, whose images had gone | 100 | 57 | 0 to 0 |
| zoomed out (76 by 35 tiles), 365, 400 | 850 | 56 | 2 to 0 |
| 335, 544 | 228 | 233 | 0 to 0 |
| 125, 184 | 577 | 219 | 0 to 0 |
| 500, 300 | 677 | 188 | 3 to 1 |
| 200, 350 | 675 | 67 | 3 to 0 |

The first frame has 20 to 60 ms of script here, before and now, once 81. A respawn at a core whose images are kept is whole in its first frame, before and now. The tool plays whole
frames, and this was measured with `early` in it (below).

**Studio**, ms until the floor is whole, one run each, by the coordinator, on 07f96c387, which hadn't yet what 4 says of empty layers and long frames:

| | main | then |
|---|---|---|
| 275, 184 | 631 | 325 |
| 430, 90 | 392 | 346 |
| 335, 274 | 587 | 544 |
| 430, 50 | 185 | 163 |
| 125, 484 | 571 | 374 |
| zoomed out, 365, 400 | 1745 | 1198 |
| 335, 544 | 1697 | 1182 |
| 125, 184 | 1759 | 1058 |
| 500, 300 | 1687 | 1273 |
| 200, 350 | 1477 | 920 |

`tests/roblox/Beginning.spec` looked at one frame and expected a marker's text in it, but the world is drawn in every other frame there (`Stage`), and which those are depends on when the floor
was whole. It asks `Turns.draws` now which frame draws the world, and passes with main's client too. What it expects is what it was.

**The long frame of a jump, and how many new sprites a frame may have.** Zoomed out it was 118 to 250 ms in Studio, in each of the three ways below, with 6 to 10 of our script. Most likely it is the parts, which only Studio can show. Nearly
all that are made come in the first frame: at 365, 400 2,025 for what is drawn anew in each frame and 806 for what stands in chunks. `WorldView.comes`, 400 in the demo's client, nil unless a host sets it and read in
every frame, is how many sprites that aren't there yet come at most in a frame after a jump, the lowest first. The most new parts in one frame here, zoomed out, and after how many ms all stood:

| | nil | 800 | 400 |
|---|---|---|---|
| 365, 400 | 2871, 17 ms | 843, 140 ms | 443, 237 ms |
| 335, 544 | 1607, 55 ms | 704, 65 ms | 377, 113 ms |
| 500, 300 | 806, 37 ms | 604, 60 ms | 310, 116 ms |

The most parts moved in one frame: 3631, 4515 and 4577 to 1566, 3212 and 3122 at 400. A unit's kept picture comes as a whole, and a force field and whatever covers a 16th of the view never wait: as they
did, all was bright for three frames and then dark. In a flight and in the first frame of a world nothing waits.

By the coordinator in Studio, on main with 1803b9f0c: three plays of 18 places that were not seen before, each place once with each value, means of 18:

| | nil | 400 | 150 |
|---|---|---|---|
| all settled after, ms | 817 | 814 | 980 |
| the longest frame, ms | 121 | 102 | 102 |
| frames over 50 ms | 6.3 | 6.0 | 6.6 |
| frames over 100 ms | 1.7 | 0.7 | 0.6 |
| frames in the first 2.6 s | 104 | 107 | 104 |

So 400 costs no time and takes one of the frames over 100 ms away, and fewer only take longer. What is left of a jump's long frames is Roblox's.

What a player sees with 400 at 365, 400: small blocks and the lower parts of turrets first, holes where walls and large turrets are to be, a boss's lamp without the boss, for two of the world's frames; from
the third on it is the picture without it. With 800 that is one frame. A limit for what stands in chunks alone had been tried before: 2,771 parts for 2,872.

**Nothing of ours is over 33 ms any more** in a fight or a flight, at 569da8f4b, one run each with the tests beside it. What runs without a break took 7.1 ms at most in the flight over sector 27
and 3.7 in the fight, and a frame of the screen has its share (Pace) and one such piece at most. All that one frame of the game has to do, which is spread over several of the screen's, took 14.3 ms at
most in the fight and 35.7 in the flight, there once in 300, 99 in 100 within 29.8. So the lane ends here.

**Baking a chunk as soon as it is cached gained nothing, and is out** (`FloorRenderer.cached`, `Floors.early`, commit 8c00e4057 has them). By the coordinator in Studio, zoomed out, 18 places that
were not seen before, the three ways in turns within one run, means:

| | floor whole, ms | the longest frame, ms | our script in it, ms | frames over 50 ms |
|---|---|---|---|---|
| with `early` | 1040 | 189 | 59 | 8.8 |
| without it, as it is now | 910 | 147 | 8 | 7.3 |
| without `jumps` too, six canvases | 1057 | 127 | 8 | 6.8 |

Each bake that `cached` began ran up to its first pause inside `cacheAhead`, all chunks in one frame: 152 and 167 ms of script in two of its six places.

**Chunks of blocks drawn before they are in view gained nothing, and are out** (`BlockRenderer.ahead`, commit 2034b83bd has it): 12 tiles ahead, one list a frame. Three
rounds in turns on top of slice 2. A lap: new parts 99 in 100 within 30 to 28, the most 63 to **78**; moved 286 to 296, 518 to 518. Another lap, a flight and back: the same to a part or
two. The script's mean: 8.70 to 9.12, 7.63 to 7.33, 9.96 to 12.36, 8.13 to 10.33 ms. What is left in the fullest frames are lasers, arrows and fluids, which no chunk has.

**The interface in a flight was not taken on.** In Studio a flight without it has 59.0 frames a second for 57.1, and 99 in 100 within 22.3 ms for 25.8. But all that it tells Roblox here is
some 25 properties a frame (`TextSize` 7, positions 11, sizes 3), so the cost is Roblox drawing the screen anew for any of them, and that can't be seen here. The lane `hud` had the block
info at 15 times a second in Studio and gained nothing.

## Looked at, and left

- **Building 330 blocks**: the longest piece 2 to 3 ms. **Tearing them down**: one of 7.2, 233 new parts for the smoke of it, once.
- **Each screen opened for the first time**: 11.9 ms at most, a dialog of 562 labels.
- **The collector.** Lune's makes pieces of 9 to 15 ms in the flight, where the heap shrinks by 35 to 141 MB. They are gone when it rests. Roblox's isn't Lune's.
- What is left of the flight: `cacheAhead` asks `World.isAccessible` some 4,000 times, 2 to 4 ms, and the show of the world, 6 to 9.
- Work that runs beside the frame (`Breaks.beside`) is no piece: the tool ran all of it at once and called that 70 to 119 ms. It is off its clock now.

## A server's longest ticks

`bench/longest`, everything interpreted, 2026-12-24:

- `hex`: the first five ticks (97, 34, 43 and 38 ms, where the mean is 18), as all find their ways and all is sent for the first time. A round's start is the lanes `hexserver`'s and `paths`'.
- `tower`: the longest after the first is 11.6 ms, mean 2.6. Turrets that were built in the same tick look for a target in the same tick, every 20. That is upstream's
  `timer`, and shifting it would be another game. None is over 16.7.
