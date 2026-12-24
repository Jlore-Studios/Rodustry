# Lane: spikes

See [LANES.md](../LANES.md). The longest frames of a client and the longest ticks of a server: a player feels one frame of 60 ms more than a mean
of 20.

## The tools

```sh
. tools/env.sh && sh tools/sprites/run.sh      # once
sh tools/frame/spikes.sh flight                # or fight, wave, build, screens (tools/frame/spikes/*.txt). 1 to 2 minutes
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
   what covers everything went up, and all on it. The world's levels are steady now (`Levels.new`'s third parameter): more room, down again only after ten seconds, and by
   what asks for them, so that one more cover doesn't shift the ones after it. And a sprite keeps the level it had in its place if that is at most 8 too high.
3. **A fluid's next image had parts of its own.** All tanks and conduits in view change theirs in one frame, 13 times a second: 60 parts were shown or made, and 60 hidden.
   This made more new parts than the camera did. Now the same parts show the next image (`SpriteFrame`'s follow, `Backend.setLook`).
4. 96 parts for images wait ready, made at most 8 a frame (`PartBackend.ready`).

NUMBERS

Tried, and left out:

- **A sprite finds the part that it had by its place**, where a pool's order shifts as a block leaves the view: some 50 parts of a full frame. By Studio's 2.3 µs for each that
  is 0.1 ms, and finding them isn't free.

Not a cause: 90 new parts of `block-select` in the first lap are the outline of the core that the pointer of the scene happens to be over.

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
