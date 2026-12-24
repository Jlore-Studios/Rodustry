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

What is left there: a plan's color pulses (`Block.drawPlan`'s mix color), so each is told to Roblox in every picture; a node's and a bridge's links look for their other end in every picture; a line that gets a tile longer is planned anew,
which is most of its long frames (`Placement.calculateBridges`).
