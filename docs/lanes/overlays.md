# Lane: overlays

See [LANES.md](../LANES.md). What a client draws over and around the world, but for units, effects and the interface: build plans, power lasers, bars and block status, bridges, beams, ranges, selections, names, the
minimap, and what points at enemies.

## How to measure it

| Scene | How |
|---|---|
| Plans | `FRAME=1 FPS=30 WINDOW=911x416 sh tools/play/run.sh tools/play/plans.txt`: 188 plans, 128 of them in view, in the queue and in the hand, a hand that moves, and a line that is dragged |
| The large base | `FRAME=1 FPS=60 MENU=1 MODE=campaign SECTOR=serpulo-27 WINDOW=911x416`, with a script that looks at the core, and at tile 520, 54, its most crowded spot |
| The fight | `tools/play/fight.txt` |

`BY=function` says what took the time. `sh tools/before.sh <commit>` and then `sh tools/frame/pair.sh build/before <script>` measure two states in turns, frame by frame. A script that has one `measure` tells more than one that has five, since
it counts them all together.

## Build plans

Upstream asks in every frame, of each plan that it draws, whether it can be placed (30 µs in this container) and how its belt bends (70 µs), and puts all plans into a tree. `src/core/input/KeptPlans.luau` keeps the answers with
the plan. Its header says when it asks again. `InputHandler.drawPlan` and `drawBuildPlans`, both handlers' lines and `Autotiler.getTiling` go through it.

Only a client in a server's game keeps them. The specs that replay Java's drawings have no server, so they see upstream's ways.

A frame, in this container, before and after in turns, three runs of each:

| | Before, ms | After, ms | 95 in 100 within, before | after | Takes of the time |
|---|---|---|---|---|---|
| 188 plans in the queue | 14.1, 14.5, 13.2 | 7.9, 8.2, 7.8 | 23.8, 24.6, 23.0 | 12.4, 12.5, 12.3 | 0.56, 0.55, 0.58 |
| The same in the hand | 15.1, 16.0, 15.8 | 7.2, 7.1, 7.2 | 27.2, 28.8, 28.4 | 12.3, 11.7, 11.9 | 0.48, 0.44, 0.45 |
| The hand moves a tile in every sixth frame | 15.2, 14.7, 15.7 | 8.9, 8.4, 9.0 | 27.6, 28.2, 28.5 | 14.3, 13.5, 14.7 | 0.59, 0.57, 0.56 |
| A line that is dragged, one run | 6.1 | 5.6 | 13.8 | 14.6 | 0.87 |

That is a scene with little else in it. In Studio, in the fight of 121 units with 189 plans in the queue and 86 of them in view, the script takes 13.8 ms a frame for 15.3 (35.2 frames a second for 33.7). With the plans in the
hand no difference could be told from chance. So what this container says of a part of a frame says little of a player's gain: ask Studio before counting it.

What is left there: a plan's color pulses (`Block.drawPlan`'s mix color), so each is told to Roblox in every picture; a node's and a bridge's links look for their other end in every picture; a line that gets a tile longer is planned anew,
which is most of its long frames (`Placement.calculateBridges`).

## Power lasers

In sector 27 a client has over 100 lasers in view at the crowded spot, and leaving them all out took a fourth off its frame. Upstream works out each in every frame. `src/view/Lasers.luau` keeps a node's lasers as a picture (Pictures' way for
units), with its lights, and holds a *stamp* of numbers to what is there in each picture, so a link that comes or goes shows at once. What changed was their color, which pulses: each node looks at it in every other picture, and tells its sprites
once it is 6 of 255 off.

`Pictures.gather`, `loose` and the quads in `SpriteFrame`'s `toneShot` are from #525 (retained), whose `Stands` keeps nothing under light. Sector 27 has light.

A frame at the core and at the crowded spot, in this container, before and after in turns:

| Before, ms | After, ms | 95 in 100 within, before | after | Takes of the time |
|---|---|---|---|---|
| 12.3, 10.4, 9.8 | 10.6, 9.2, 8.6 | 27.7, 25.4, 21.2 | 24.4, 20.8, 18.9 | 0.86, 0.89, 0.88 |

`Decal.Color3` is told 16 to 18 times a frame instead of 37. The crowded spot alone takes 0.91 (one run). What is left of a laser is mostly its light (`LightRenderer.line`, `LightMap.line`), which is the light lane's.

**In Studio** (the coordinator's run, sector 27 at tile 520, 54, zoomed out, 911x416, 24 turns within one run): 42.9 frames a second with lasers kept and 35.8 with each drawn anew, 9.3 ms of script for 12.5, and 95 in 100 frames within 43 ms for 58.
The pictures look the same. Here Studio gained more than this container, and with the plans less.

## Measured and left out

Shares are of a profiled frame, so they are rough.

| What | What it takes | Where |
|---|---|---|
| What points at enemies off the screen, and lasers, in the fight | nothing that shows: a frame with them takes 0.98 of one without, one run | the fight |
| Item bridges (`ItemBridgeBuild.draw`) | 0.51 ms of 20.5, 2.5 in 100 | the crowded spot |
| `OverlayRenderer.drawTop`, all of it | 0.48 ms of 20.5; 0.50 of 22.8 | the crowded spot; the fight |
| Menders | 0.10 ms of 20.5 | the crowded spot |
| Tractor beams | 0.08 ms of 20.5 | the crowded spot |
| Drills | 0.03 ms of 20.5 | the crowded spot |
| The minimap's units | 0.19 ms of 22.8 | the fight |
| A turret in the hand (its two circles of dashes) | 0.58 and 0.70 ms of 26 and 29 | the fight |
| A turret under the mouse | no more than chance: 19.3 and 19.4 ms a frame, 20.5 and 21.3 without | the fight |

Names over units weren't measured with many players: these scenes have one.

`run.sh` with a picture's name plays the client compiled to native code and ignores `FRAME=1`. Leave the name out to measure.

## The minimap when a tile changes: left as it is

`MinimapRenderer.update` draws its whole picture into its texture when any tile has changed, at most every second tick. In sector 27 that is 600 by 600 pixels: about 2 ms of script and 1.4 MB of garbage in a frame that has a change, and then Roblox
gets all the pixels again (`Images.find`). A tile changed in every sixth frame, over 60 frames: 10.0 ms a frame for 9.0, one run. By function it is about 0.3 ms a frame.

**In Studio it doesn't stutter** (the coordinator's run): in the fight, the server placed and removed a wall eight times a second, 324 changes in turns of 3.5 seconds with rest.

| | Frames a second | 95 in 100 within, ms | 99 in 100 within | The longest |
|---|---|---|---|---|
| Building | 46.2 | 27.0 | 29.9 | 35.1 |
| At rest | 44.7 | 28.1 | 32.1 | 38.5 |

The fight's map is far smaller than sector 27's 600 by 600 tiles, which wasn't tried there. (In a container, interpreted, at 30 frames a second, with a tile changed six times a second in sector 27:
`MinimapRenderer.update` is 0.14 ms of a frame of 6.0. Copying three times a second would save less than 0.1.) If somebody reports a stutter as things are built on a large map, look here first: keep one image in the texture and write only the rows that changed, in
`Texture`, `MinimapRenderer` and `Images`.

## Sets that stay large once they were (2026-12-31)

Arc's `clear()` keeps a set's table, and to go through a set is to go through its table. So one large change is paid for in every frame after it, although the set is empty. It was found in Studio: 14 ms a
second in `IntSet.findNextIndex`, and 4,096 slots with nothing in them after fights over 1,469 buildings. The whole client, interpreted, on this PC:

| | Slots | A walk, ms | Now |
|---|---|---|---|
| `MinimapRenderer.updates`, after 3,000 conveyors came at once (every second frame) | 4,096 | 0.52 | 256 slots, no walk while it is empty |
| `BlockRenderer.darkEvents`, in the Tower Defense fight (every second frame there) | 1,024 | 0.14 | the same |

A world that is loaded fills neither: both have 64 slots in sector 27 right after a landing. All that a client's frame goes through was listed there, in the factory and in the fight (`IntSet`, `IntMap`,
`ObjectSet`, `ObjectMap` and their kin): no other set was larger than 64 slots and mostly empty. `tests/core/graphics/MinimapUpdates.spec` and `Spread.spec` count the walks, and hold the pictures to ones that are drawn anew.

## Where the lane stands

Done on 2026-12-24, with two pull requests of the three it could bring: #562 (plans) and #570 (lasers). Nothing else that was measured reaches 3 in 100 of its scene.
