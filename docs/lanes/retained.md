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

## The plan

A thing's picture on one layer is one block: what is drawn on the same layer comes in the order of the things, so nothing of another thing is ever in between. That is
upstream's own order, not an approximation of it.

1. The draw list keeps the blocks of each thing, and takes the last ones again, at another place and turn, while nothing that they are made of changed. The thing isn't
   asked to draw.
2. A block has one level, one place in the sorting and, if Roblox is the faster for it, one part: with an ImageLabel for each sprite on one SurfaceGui.
3. Legs are blocks that are drawn less often than the rest.
