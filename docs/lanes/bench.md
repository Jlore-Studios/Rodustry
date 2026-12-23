# Lane: bench

See [LANES.md](../LANES.md). M17: how long a tick takes, and making it shorter. `bench/README.md` says how to run it.

## How far from the target

A Roblox server has 16.7 ms for a tick, and other things to do in it. Measured as a Roblox server compiles (native code only
where a file says `--!native`), on a cloud container's 2.3 GHz Xeon, the middle of three runs, in ms:

| Scenario | mean | p95 | worst | opening | against 16.7 ms |
|---|---|---|---|---|---|
| `serpulo`: 6,600 buildings, 280 units | 48.0 | 74.9 | 942 | 5,647 | 2.9 times too slow |
| `hex`: 16 players with a base and 14 units each | 45.5 | 85.1 | 188 | 475 | 2.7 times too slow |
| `tower`: wave 40, 44 enemies, 360 buildings | 4.6 | 6.5 | 10 | 17 | holds, with room |

So today a server could hold a full tower defense wave, but neither a full hex round nor a large late map: those would run at
about 22 and 21 ticks a second. `serpulo` would also stand still for 5 s as it starts, and for a second in the middle. The
first baseline was 113, 88 and 11 ms. `hex`'s runs met a slow machine: by its speed test they are a third quicker than that.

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

3. `lane/bench-05-buildings`: by `compare`, a tick takes 0.94 of the time in all three scenarios.
   - `settleClasses` in the API: a method that a class inherits is found by a slower path, once for each class on the way. A
     server calls it once and every class of a block, a building or a consumer has its own copy, as Java's classes do. The
     bench calls it. It isn't done on its own, because specs replace methods of `Building` and `Block`. Doing the same for
     units, bullets and the rest gave nothing that could be measured.
   - `BuildingComp.updateConsumption` takes methods from the class instead of the building, and skips a multiplication by 1.
   - The profiler finds out what it costs itself and takes that off. Before, that was twice the tick, and it hid what was slow.
   - `lune run bench allocations <name>`: `serpulo` makes about 100 KB of garbage a tick. Garbage isn't what is slow.

4. `lane/bench-06-clients`: what clients cost, and a join in about half the time.
   - `lune run bench clients`: four clients join late, and it prints how long the server stands still for each, what snapshots
     take, and what goes over the wire to one of them, by call. `lune run bench joins <name>` is a join's profile.
   - A join wrote the whole world while everybody waited. Its bytes are the same as before; the numbers are below.
     The streams and the save writer say `--!native`, `DeflaterOutputStream` writes a byte without a buffer for it,
     `SaveVersion.writeMap` reads the ids of its tiles without calls, and `Zlib` compares four bytes at a time.
   - Tried and left out, because `compare`'s way of measuring showed no gain: hash chains in buffers, chunks without closures,
     `moduleBitmask` without `Integer`.
   - The loader fails for a missing module in Lune's words. `java/Class` looks for modules by that message, so a client's join
     broke in the bench, and only there.

## What clients cost

`lune run bench clients`, four clients who join late:

| Scenario | a join, before | now | bytes of the world | `NetServer.sync` a tick | to each client |
|---|---|---|---|---|---|
| `serpulo` | @S0 ms | @S1 ms | 69 KB | 0.7 ms | 159 KB/s |
| `hex` | @H0 ms | @H1 ms | 54 KB | 0.5 ms | 105 KB/s |
| `tower` | | @T1 ms | 10 KB | 0.1 ms | 20 KB/s |

- **A join is still too long**: a server misses @HM ticks in `hex` for each. What is left is mostly deflate (about 45 ms of
  300 KB) and the buildings. It could only go away by spreading it over ticks, and the world must not change meanwhile.
- **Snapshots are cheap to make and dear to send.** Roblox's documentation once gave 50 KB/s for each player as a limit and no
  longer gives any number. If that is still about right, `hex` sends two times and `serpulo` three times too much.
  Nine tenths of it is `entitySnapshot`.

## Who makes what faster

docs/LANES.md has the split, by files: `pathfinding` the path threads, `maps` the entities and Arc's structs and math,
`payloads` consumers, modules and most blocks, `distribution` conveyors, storage and power, `liquids` the client's frame.
This lane has `BuildingComp`, `core/World`, `Teams`, `BlockIndexer`, `src/core/logic`, and what crosses them all.

## The hottest functions

From `lune run bench profile <name>`, on `train/1223-1700` with slice 5, ticks 61 to the end. A tick's milliseconds in the
function itself, then with all it calls, then its calls a tick. Since slice 5 the profiler takes its own cost off, so these are
close to what a tick really spends. Whose a function is follows from its folder (docs/LANES.md).

`serpulo`:

```
   own ms  total ms      calls
    6.013    14.914        0.1  ControlPathfinder.clusterAstar
    4.866    10.840     4454.4  BuildingComp.updateConsumption
    2.998     6.663     2230.2  ConveyorBuild.updateTile
    2.505    41.977     4454.4  BuildingComp.update
    2.374     3.114        1.0  Pathfinder.run
    2.325     8.266      512.0  TurretBuild.updateTile
    2.258    23.798      288.0  UnitComp.update
    2.114    84.409        7.0  EntityGroup.update
    2.075     4.968     2425.3  UnloaderBuild.isPossibleItem
    1.998     4.080     8557.6  IntFloatMap.get
    1.792     3.907      467.2  Weapon.update
    1.689     2.789      460.1  QuadTree.intersect
    1.674     2.970       67.4  ControlPathfinder.getPathPosition
    1.495     1.495    11572.1  ObjectSet.fibonacci
    1.492     1.492     4278.8  LongSeq.get
    1.449     2.103     8326.7  World.tile
    1.447     3.611      240.5  AIController.updateWeapons
    1.205     2.783      768.0  DrillBuild.updateTile
    1.161     2.682     3869.0  EntityCollisions.solid
    1.125     2.290     9490.7  IntFloatMap.place
    1.104     3.026      592.5  QuadTree.fill
    1.088     1.276     1457.2  QuadTree.clear
    1.011     4.057        1.0  Teams.updateTeamStats
    0.944     1.217     4962.8  ItemModule.has
```

`hex`:

```
   own ms  total ms      calls
    5.356     6.985     8344.5  QuadTree.intersect
    1.724     3.797     1730.8  BuildingComp.updateConsumption
    1.408     8.487      320.0  TurretBuild.updateTile
    1.094    36.809        7.0  EntityGroup.update
    1.003     1.159       38.1  ControlPathfinder.innerAstar
    0.864     0.972     9047.0  BuildingComp.hitbox
    0.824     0.958     1667.0  QuadTree.clear
    0.818    11.118      180.4  UnitComp.update
    0.805     0.951    11551.7  HitboxComp.hitbox
    0.741     1.541      324.1  Weapon.update
    0.730    16.322     1730.8  BuildingComp.update
    0.696     8.683      162.8  CommandAI.defaultBehavior
    0.649     5.028      162.8  AIController.updateWeapons
    0.578     1.094      672.0  ConveyorBuild.updateTile
    0.577     0.577     4653.6  EntityProcess.is
    0.576     1.839      671.9  QuadTree.fill
    0.562     2.475      389.4  BulletComp.update
    0.544     1.339        1.0  Teams.updateTeamStats
    0.496     4.441      953.8  BlockIndexer.findTile
    0.489     3.552        5.0  EntityGroup.each
    0.489     2.563      378.3  BulletComp.getCollisions
    0.418     0.906       98.4  ControlPathfinder.getPathPosition
    0.417     0.867      753.3  UnloaderBuild.isPossibleItem
    0.356     0.559     2658.9  World.tile
```

`tower`:

```
   own ms  total ms      calls
    0.807     3.302      161.0  TurretBuild.updateTile
    0.801     1.570      362.0  BuildingComp.updateConsumption
    0.510     1.248      218.0  PowerGraph.update
    0.366    10.123        7.0  EntityGroup.update
    0.309     0.629        1.0  Teams.updateTeamStats
    0.296     0.546      125.3  QuadTree.intersect
    0.279     5.520      362.0  BuildingComp.update
    0.199     0.400       52.4  Weapon.update
    0.191     0.868       26.2  UnitComp.update
    0.189     0.483       96.2  QuadTree.fill
    0.188     0.376      808.6  EntityCollisions.solid
    0.188     0.233     1389.3  HitboxComp.hitbox
    0.165     0.350      187.0  MendProjectorBuild.updateTile
    0.146     0.632       86.5  BulletComp.update
    0.145     0.244      187.0  ConsumeItems.efficiency
    0.143     0.461      320.5  TurretBuild.validateTarget
    0.142     0.142     1008.4  EntityProcess.is
    0.142     0.645        5.0  EntityGroup.each
    0.130     0.181     1098.0  World.tile
    0.126     0.148      422.2  PosComp.set
    0.125     0.566       87.4  EntityCollisions.moveDelta
    0.122     0.150      230.1  ConsumeLiquidFilter.getConsumed
    0.121     0.236      560.0  TeamComp.cheating
    0.119     0.191      218.0  PowerGraph.getPowerNeeded
```

## Next

1. A join's other half: `BuildingComp.writeBase`, `Writes` and `DataOutputStream`, by `lune run bench joins serpulo`.
2. `BuildingComp` and `core/World`, as long as the lists above have them.

## For the other lanes

- `pathfinding`: upstream searches for the units' paths on a thread, and the port does every request in the tick it is made.
  Making a search faster makes the stall shorter, but a big order will always be felt in one tick. Spreading the requests
  over ticks would change when units get their paths, so it isn't this lane's to do.
- `pathfinding`: `lane/bench-02-paths` is yours. It has no pull request. It was written before the
  areas were split, and changes `ControlPathfinder.luau` and `PathfindQueue.luau`: `--!native`, plain tables for the costs and
  the way back in place of `IntFloatMap` and `IntIntMap`, and an entry of the queue is passed over when its cluster was already
  expanded at the same cost. `serpulo`'s opening went from 13,165 to 2,929 ms and its worst tick from 2,848 to 675 ms, with the
  same world hashes, and the three path specs pass. `tools/parity check` has not been run on it.
- `bullets` (the server on Roblox): call `Rodustry.settleClasses()` once, after the first `createWorld`.
- A building's table is large and there are thousands, so most of what a building's update costs is fetching its fields and
  its `block`'s from memory: a second call right after the first takes half as long. Read a field once into a local, and look
  a method up on `getmetatable(entity)` in a loop over all buildings, not on the building.
- `maps`, and whoever makes a hot module faster: **a tick calls `Num.f32` more than 300,000 times**, and a call into another
  module takes 14 ns where a local function, which the compiler puts in place of the call, takes 4. So in a hot module
  `local f32 = Num.f32` can be a local copy: `local scratch = buffer.create(4)`, and a `local function f32` with the two lines
  of `Num.f32`. The same bits, 3 ms a tick for all of them. By module, calls a tick in `serpulo` and `hex`: `Rect` 73,000 and
  146,000, `Mathf` 66,000 and 36,000 (with 18,000 and 8,000 each of `Num.min` and `Num.max`), `Vec2` 32,000 and 25,000,
  `QuadTree` 20,000 and 19,000, `UnitComp` 11,000 and 8,000, `Weapon` 9,000 and 7,000, `Angles` and `PhysicsProcess` 8,000 each.
  This lane does it in `BuildingComp`, `Conveyor` and the other blocks.
- `api`, on deltas in snapshots: between two snapshots, 82% of a unit's bytes stay as they were (records of about 100 bytes; 83% in
  `hex`), and 75% of a player's. Sending only the bytes that changed, with a bit for each byte that says which, would take
  30% of the bytes. That is an estimate from comparing `writeSync`'s bytes with those of the snapshot before, 12 ticks apart. It
  takes no account of lost packets, which need a base that the client has confirmed.
- `server` and `bullets`: a join stops the game for everybody (the table above). When a round starts and many join at once, let
  them in one a tick, or before the round. Don't let 16 in within one tick.
- `api`: `Status.buildings` leaves out what doesn't update (walls) and conveyors that sleep: `serpulo` has 6,592 buildings
  and it says about 4,600. docs/API.md could say so.

## For CI

`.github/` isn't this lane's to change. For the coordinator:

- A `bench` job: the toolchain's steps as in `build`, then `lune run bench`. It takes about 100 s, and fails on a world that ends
  another way or on twice the baseline's time.
- `bench` in the folders that `format` and `lint` check.
