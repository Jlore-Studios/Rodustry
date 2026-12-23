# Lane: bench

See [LANES.md](../LANES.md). M17: how long a tick takes, and making it shorter. `bench/README.md` says how to run it.

## How far from the target

A Roblox server has 16.7 ms for a tick, and other things to do in it. Measured as a Roblox server compiles (native code only
where a file says `--!native`), on a cloud container's 2.3 GHz Xeon, the middle of three runs, in ms:

| Scenario | mean | p95 | worst | opening | against 16.7 ms |
|---|---|---|---|---|---|
| `serpulo`: 6,600 buildings, 280 units | 113.1 | 143.8 | 3,282 | 13,911 | 7 times too slow |
| `hex`: 16 players with a base and 14 units each | 88.4 | 144.9 | 481 | 1,395 | 5 times too slow |
| `tower`: wave 40, 44 enemies, 360 buildings | 11.0 | 16.9 | 30 | 27 | holds, with little room |

So today a server could hold a full tower defense wave, but neither a full hex round nor a large late map: those would run at
about 11 and 9 ticks a second. `serpulo` would also stand still for 13 s as it starts, and for 3 s in the middle.

These are not Roblox's own numbers: nobody has run the port on a Roblox server yet. Its processors and its native code
differ, so take them as a guide to size, not as a promise.

## Done

1. `lane/bench-01-runner`: `lune run bench`, the three scenarios, the baseline and the profiler.
   - **Lune flatters the port.** `lune run` compiles every module to native code, whether or not it says `--!native`, and
     Roblox doesn't. So the bench has its own loader, which compiles modules as Roblox does. The directive also raises a
     module to optimization level 2 in Lune; the loader does that for all, as Roblox's live servers do.
   - Worlds come from a seed and are held to a hash. Runs in processes of their own end in the same one.
   - Belts start with items on them. Otherwise the conveyors fall asleep, as upstream's do, and the bench measures nothing.
   - The tower scenario moved `Lightning.lastSeed`, which no spec's end put back, so `UnitGaps` failed after it. The runner
     watches it now (`tests/globals.luau`), and `tests/keep.luau` restores it.
   - A mode has no place in the API yet, so `hex` and `tower` make a world and start the mode on its `Host`. Use
     `ModeServer` (`lane/game-08-players`) once it is in `main`.

2. `lane/bench-04-native`: 93 more modules say `--!native`, and `lune run bench compare <folder>` judges a change.
   - By `compare`: `serpulo` takes 0.69 of the time, `hex` 0.59, `tower` 0.64. Openings take 0.43 to 0.61. Same worlds.
   - Everything native would give a few percent more, for 69 MB of code instead of 9. `bench/README.md` says how a module
     joins the list, and `sh bench/native-size.sh` what it costs. No function is over a limit of the compiler's.
   - Roblox doesn't publish its limit on the memory of native code. On the first live server, look at
     `debug.dumpcodesize()`.
   - The directive is one line in files of `pathfinding` and `maps` as well. The coordinator gave this lane that part.

## Who makes what faster

The coordinator split the work by area, so that no two lanes change the same files:

- `pathfinding`: `src/core/ai` and the path threads.
- `maps`: `src/core/entities` (units, bullets, collisions, quadtrees, groups, abilities, weapons), and Arc's structs and math.
- `bench`: `src/core/world`, logic, `core/World`, and what crosses all of them, such as which modules say `--!native`.
  Also `entities/comp/BuildingComp.luau`, since buildings are this lane's.

## The hottest functions

From `lune run bench profile <name>`, ticks 61 to 300 (to 480 for `tower`), before any of the work above. Milliseconds a tick
in the function itself, then with all it calls, then calls a tick. The profiler's own clock is in them, so a function called
10,000 times looks slower than it is: read them as an order, not as times.

`serpulo`:

| Lane | own | total | calls | Function |
|---|---|---|---|---|
| bench | 7.5 | 22.8 | 4,454 | `BuildingComp.updateConsumption` |
| bench | 6.0 | 13.6 | 2,230 | `ConveyorBuild.updateTile` |
| bench | 4.1 | 88.8 | 4,454 | `BuildingComp.update` |
| bench | 3.6 | 22.2 | 512 | `TurretBuild.updateTile` |
| bench | 3.5 | 10.3 | 2,425 | `UnloaderBuild.isPossibleItem` |
| bench | 2.7 | 5.3 | 10,751 | `World.tile` (`Tiles.get` is 2.5 of it) |
| bench | 2.6 | 4.2 | 587 | `ConsumeLiquidFilter.getConsumed` |
| bench | 2.5 | 4.0 | 5,459 | `ItemModule.has` |
| bench | 2.1 | 6.8 | 768 | `DrillBuild.updateTile` |
| bench | 1.7 | 2.0 | 3,942 | `BuildingComp.updateEfficiencyMultiplier` |
| bench | 1.2 | 9.2 | 1 | `Teams.updateTeamStats` |
| pathfinding | 6.3 | 19.1 | 0.1 | `ControlPathfinder.clusterAstar`: also 220 ms for each of the opening's 68 |
| pathfinding | 4.9 | 5.6 | 1 | `Pathfinder.run` |
| pathfinding | 3.4 | 5.5 | 67 | `ControlPathfinder.getPathPosition` |
| maps | 5.0 | 6.4 | 11,421 | `Rect.setCentered` |
| maps | 4.3 | 13.1 | 2,397 | `QuadTree.intersect` (and `Rect.overlaps`, 3.6) |
| maps | 3.6 | 3.6 | 12,344 | `ObjectSet.fibonacci` |
| maps | 3.0 | 6.9 | 8,558 | `IntFloatMap.get` |
| maps | 2.9 | 9.6 | 467 | `Weapon.update` |
| maps | 2.9 | 12.1 | 10,176 | `QuadTree.hitbox` |
| maps | 2.7 | 36.7 | 288 | `UnitComp.update` |
| maps | 2.6 | 2.6 | 16,466 | `Mathf.clamp` |
| maps | 2.4 | 3.6 | 7,829 | `Mathf.approach` |
| maps | 2.1 | 5.0 | 3,869 | `EntityCollisions.solid` |
| maps | 1.9 | 2.8 | 2,428 | `Fires.get` |

`hex`:

| Lane | own | total | calls | Function |
|---|---|---|---|---|
| maps | 25.6 | 64.6 | 28,204 | `QuadTree.intersect`: more than half of the tick |
| maps | 18.5 | 18.5 | 65,994 | `Rect.overlaps` |
| maps | 10.8 | 13.7 | 23,868 | `Rect.setCentered` |
| maps | 6.5 | 26.7 | 21,879 | `QuadTree.hitbox` |
| maps | 3.7 | 10.4 | 11,552 | `HitboxComp.hitbox` |
| maps | 2.9 | 33.1 | 378 | `BulletComp.getCollisions` |
| maps | 2.7 | 10.8 | 672 | `QuadTree.fill` |
| maps | 2.1 | 6.9 | 324 | `Weapon.update` |
| pathfinding | 3.8 | 5.1 | 38 | `ControlPathfinder.innerAstar` (17.2 a tick in the first 60) |
| bench | 3.6 | 8.7 | 9,047 | `BuildingComp.hitbox` |
| bench | 3.5 | 10.7 | 1,731 | `BuildingComp.updateConsumption` |
| bench | 3.2 | 29.5 | 320 | `TurretBuild.updateTile` |
| bench | 2.4 | 3.6 | 518 | `ConsumeLiquidFilter.getConsumed` |
| bench | 1.8 | 3.6 | 672 | `ConveyorBuild.updateTile` |
| bench | 1.5 | 27.1 | 954 | `BlockIndexer.findTile` (most of it in `QuadTree.intersect`) |
| bench | 1.3 | 3.5 | 753 | `UnloaderBuild.isPossibleItem` |
| bench | 1.1 | 6.0 | 1 | `Teams.updateTeamStats` |

`tower`:

| Lane | own | total | calls | Function |
|---|---|---|---|---|
| bench | 1.4 | 9.3 | 161 | `TurretBuild.updateTile` |
| bench | 1.2 | 4.2 | 362 | `BuildingComp.updateConsumption` |
| bench | 1.1 | 1.8 | 230 | `ConsumeLiquidFilter.getConsumed` |
| bench | 0.8 | 2.3 | 218 | `PowerGraph.update` |
| bench | 0.6 | 1.5 | 1 | `Teams.updateTeamStats` |
| bench | 0.5 | 0.8 | 1,780 | `World.tile` |
| maps | 1.0 | 1.3 | 2,112 | `Rect.setCentered` |
| maps | 1.0 | 3.1 | 621 | `QuadTree.intersect` (and `Rect.overlaps`, 0.8) |
| maps | 0.6 | 0.9 | 689 | `Fires.get` |
| maps | 0.5 | 2.1 | 1,712 | `QuadTree.hitbox` |

## Next

The bench rows above, a slice each, and which modules should say `--!native`.

## For the other lanes

- `pathfinding`: upstream searches for the units' paths on a thread, and the port does every request in the tick it is made.
  Making a search faster makes the stall shorter, but a big order will always be felt in one tick. Spreading the requests
  over ticks would change when units get their paths, so it isn't this lane's to do.
- `pathfinding`: **`lane/bench-02-paths` is yours to take, or to leave.** It has no pull request. It was written before the
  areas were split, and changes `ControlPathfinder.luau` and `PathfindQueue.luau`: `--!native`, plain tables for the costs and
  the way back in place of `IntFloatMap` and `IntIntMap`, and an entry of the queue is passed over when its cluster was already
  expanded at the same cost. `serpulo`'s opening went from 13,165 to 2,929 ms and its worst tick from 2,848 to 675 ms, with the
  same world hashes, and the three path specs pass. `tools/parity check` has not been run on it.
- `maps`, and whoever makes a hot module faster: **a tick calls `Num.f32` more than 300,000 times**, and a call into another
  module takes 14 ns where a local function, which the compiler puts in place of the call, takes 4. So in a hot module
  `local f32 = Num.f32` can be a local copy: `local scratch = buffer.create(4)`, and a `local function f32` with the two lines
  of `Num.f32`. The same bits, 3 ms a tick for all of them. By module, calls a tick in `serpulo` and `hex`: `Rect` 73,000 and
  146,000, `Mathf` 66,000 and 36,000 (with 18,000 and 8,000 each of `Num.min` and `Num.max`), `Vec2` 32,000 and 25,000,
  `QuadTree` 20,000 and 19,000, `UnitComp` 11,000 and 8,000, `Weapon` 9,000 and 7,000, `Angles` and `PhysicsProcess` 8,000 each.
  This lane does it in `BuildingComp`, `Conveyor` and the other blocks.
- `api`: `Status.buildings` leaves out what doesn't update (walls) and conveyors that sleep: `serpulo` has 6,592 buildings
  and it says about 4,600. docs/API.md could say so.

## For CI

`.github/` isn't this lane's to change. For the coordinator:

- A `bench` job: the toolchain's steps as in `build`, then `lune run bench`. It takes about 100 s, and fails on a world that ends
  another way or on twice the baseline's time.
- `bench` in the folders that `format` and `lint` check.
