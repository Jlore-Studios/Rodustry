# Lane: bench

See [LANES.md](../LANES.md). M17: how long a tick takes, and making it shorter. `bench/README.md` says how to run it.

## How far from the target

A Roblox server has 16.7 ms for a tick, and other things to do in it. Measured as a Roblox server compiles (native code only
where a file says `--!native`), on a cloud container's 2.3 GHz Xeon, the middle of three runs, in ms:

| Scenario | mean | p95 | worst | opening | against 16.7 ms |
|---|---|---|---|---|---|
| `serpulo`: 6,600 buildings, 280 units | 30.7 | 37.2 | 55 | 83 | 1.8 times too slow |
| `hex`: 16 players with a base and 14 units each | 28.8 | 44.0 | 84 | 61 | 1.7 times too slow |
| `tower`: wave 40, 44 enemies, 360 buildings | 3.6 | 4.7 | 8 | 13 | holds, with room |
| `logic`: 300 processors, 200 displays (of `systems`) | 14.2 | 16.6 | 21 | 20 | just holds, with nothing else in the world |

So today a server could hold a full tower defense wave, but neither a full hex round nor a large late map: those would run at
about 35 and 33 ticks a second. No tick stands still for long any more. The first baseline was 113, 88 and 11 ms. Clients cost
more on top: see "What clients cost".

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

4. `lane/bench-06-clients`: what clients cost, and a join in two thirds of the time.
   - `lune run bench clients`: four clients join late, and it prints how long the server stands still for each, what snapshots
     take, and what goes over the wire to one of them, by call. `lune run bench joins <name>` is a join's profile.
   - A join wrote the whole world while everybody waited. Its bytes are the same as before; the numbers are below.
     The streams and the save writer say `--!native`, `DeflaterOutputStream` writes a byte without a buffer for it,
     `SaveVersion.writeMap` reads the ids of its tiles without calls, and `Zlib` compares four bytes at a time.
   - Tried and left out, because `compare`'s way of measuring showed no gain: hash chains in buffers, chunks without closures,
     `moduleBitmask` without `Integer`.
   - The loader fails for a missing module in Lune's words. `java/Class` looks for modules by that message, so a client's join
     broke in the bench, and only there.

5. `lane/bench-07-buildings`: a building's table is smaller, and a tick takes about 0.95 of the time in `serpulo` and `hex`.
   - Fifteen fields that most buildings never change are on the class until one writes its own (`Building.luau` says which). A
     smelter, a mender, an unloader and a solar panel take 1 KB instead of 2, a `duo` 2 instead of 4. Luau's tables double, so what counts is
     to get under 32 or 64 fields. A drill has 34.
   - Five comparisons gave 0.92 to 0.97, two of them with the checkouts the other way round, and the same code against itself 1.00
     and 1.01. **One comparison can still be off by a tenth**: do that before believing a gain of a few percent.
   - Tried and left out: the same for units and bullets, with all their constant fields (1.00 and 1.05) and with those a server
     hardly touches (1.11 and 1.05). What is read each tick is slower to find on the class. And `updateConsumption` with fewer
     field reads and a local `min`: no gain. A pass over all buildings takes it 2 ms, most of it fetching memory.

6. `lane/bench-08-rules-json`: the rules are written as JSON in 3.7 ms instead of 9.3, so every join is 5 ms shorter.
   - `Json.writeFields` made the list of a class's fields again for each object, by hashing, and the rules have 256 teams' rules
     with 24 fields each. `Json` keeps the list now. The text is the same.
   - A `Seq` counts from 0 when it is iterated. Copy one with `table.insert`, not by its index.

7. `lane/bench-09-drills`: a drill's and a conduit's table is half as large, and `serpulo` takes about 0.98 of the time.
   - They had 34 fields and have 32. `dumpAccum` is on the class, and `noSleep` doesn't write a 0 over a 0, which gave every
     building that dumps a `sleepTime` of its own. **A 33rd field doubles such a table again**: think twice before adding one
     to `Building.construct`.

8. `lane/bench-10-steps`: `lune run bench steps`, and what it found (the next part). Nothing in the port changes.
   - Tried and left out: a conveyor of 1 KB. With nine more fields on the class it has 29 to 33 instead of 40, and `serpulo` took
     1.00, 1.03, and the other way round 1.03, 1.00 (a gain reads above 1): what memory saves, finding the fields on the class costs.

9. `lane/bench-11-late-steps`: a server that is late takes longer steps, 2 to 4 ticks at once, as upstream's does ("Longer steps").
   - `World.step(ticks, length)`, `Host.frame(ticks)`; `Runner` and `Game.tick(ticks)`; `step` in a parity scenario. With a length of 1, the
     default, every world, hash and expected file is what it was.
   - The API keeps no record of its own. A host that wants to play a game again writes down the arguments of each `step` among the
     intents: docs/API.md shows how, and `Steps.spec` does it.
   - A world starts with a delta of 1 (`Host.reset`), whatever the last step of the one before it was. Otherwise it would have another hash.

## Longer steps: how a slow server keeps up

Upstream's server has no fixed tick. A step is as long as the last one took, up to 4 ticks (`ServerControl`, `Vars.maxDeltaServer`),
and the rules scale by `Time.delta`. Slice 11 gives the port the same: `world:step(ticks, length)` (docs/API.md, "Steps"), and `Runner`
hands a late Heartbeat's ticks over as one step. Most of a step costs the same however long it is, so longer ones cost far less for each
second of the game. `lune run bench steps`, the middle of three runs (of five for `logic`), slice 11 with train 32:

| ms a step (and of the time it has) | 1 tick | 2 | 3 | 4 |
|---|---|---|---|---|
| `serpulo` | 38 (229%) | 54 (163%) | 55 (111%) | 64 (95%) |
| `hex` | 33 (201%) | 49 (146%) | 45 (90%) | 39 (59%) |
| `logic` | 24 (141%) | 33 (99%) | 25 (50%) | 33 (50%) |
| `tower` | 3 (20%) | 4 (11%) | 4 (8%) | 5 (7%) |

**Take these as rough**: the machine was slow that day and its moods show, as in `logic`'s row, which can't really cost less at 3 than at
2. The table of slice 10, an earlier day, had `serpulo` at 229, 138, 116 and 93%, `hex` at 173, 123, 78 and 60%, `logic` at 123, 66, 53
and 42%. Both say the same: `hex` keeps its speed at 3 ticks a step, `serpulo` just, at 4, with nothing to spare for its slower steps,
and `logic` at 2 or 3.

- **The port plays longer steps as Java does.** Nine parity scenarios, `step-2-*` to `step-4-*`, hold it to that in CI. By hand all 171 of the
  time agreed at each of 2, 3 and 4 ticks. As a check, the port with 1 against Java with 2 failed 167.
- **What counts updates and what counts ticks.** `state.updateId` counts updates, as upstream's. The API's `tick` counts ticks. The modes count
  `Time.delta`, and all of the simulation's clocks go by it, so neither needed a change: `tests/api/Steps.spec.luau` plays both at each length.
  A tower defense on its own maps has its waves at the same ticks at every length, and as many enemies through in 100 s (29 to 35).
- When a step is late: `Runner.LATE`, 1.25 ticks since the last Heartbeat. A Heartbeat is never quite a tick, so now and then none is due
  and then two. Those run one by one, or a server that keeps up would play another game than one a tick at a time.
- At 3 ticks a step the world moves 20 times a second, and clients have to smooth it.

## What clients cost

`lune run bench clients`, four clients who join late:

| Scenario | a join, before | now, with slice 8 (the best of 28 or more) | bytes of the world | `NetServer.sync` a tick | to each client |
|---|---|---|---|---|---|
| `serpulo` | 243 ms | 150 ms | 69 KB | 0.8 ms | 159 KB/s |
| `hex` | 176 ms | 107 ms | 54 KB | 0.5 ms | 105 KB/s |
| `tower` | 25 ms | 15 ms | 10 KB | 0.1 ms | 20 KB/s |

- **A join is still too long**: a server misses 6 ticks in `hex` and 9 in `serpulo` for each. What is left is mostly deflate (about 45 ms of
  300 KB) and the buildings. It could only go away by spreading it over ticks, and the world must not change meanwhile.
- **Snapshots are cheap to make and dear to send.** Roblox's documentation once gave 50 KB/s for each player as a limit and no
  longer gives any number. If that is still about right, `hex` sends two times and `serpulo` three times too much.
  Nine tenths of it is `entitySnapshot`.

## Who makes what faster

docs/LANES.md has the split, by files: `pathfinding` the path threads, `maps` the entities and Arc's structs and math,
`payloads` consumers, modules and most blocks, `distribution` conveyors, storage and power, `liquids` the client's frame.
This lane has `BuildingComp`, `core/World`, `Teams`, `BlockIndexer`, `src/core/logic`, and what crosses them all.

## The hottest functions

From `lune run bench profile <name>`, on `train/1223-1900` (79ab2184) with slice 6, before slice 7, ticks 61 to the end. A tick's milliseconds in the
function itself, then with all it calls, then its calls a tick. Since slice 5 the profiler takes its own cost off, so these are
close to what a tick really spends. Whose a function is follows from its folder (docs/LANES.md).

`serpulo`:

```
   own ms  total ms      calls
    2.940     6.576     4454.4  BuildingComp.updateConsumption
    1.506    43.671        7.0  EntityGroup.update
    1.487    21.069     4454.4  BuildingComp.update
    1.434     4.747      512.0  TurretBuild.updateTile
    1.256     2.753     2230.2  ConveyorBuild.updateTile
    1.141    12.188      288.0  UnitComp.update
    1.133     1.808       67.4  ControlPathfinder.getPathPosition
    0.902     1.841      467.2  Weapon.update
    0.854     1.904      240.5  AIController.updateWeapons
    0.817     1.162      418.8  QuadTree.intersect
    0.709     0.828     1457.2  QuadTree.clear
    0.640     0.980     7654.9  World.tile
    0.638     1.375      768.0  DrillBuild.updateTile
    0.562     1.415     3869.0  EntityCollisions.solid
    0.517     0.986      160.0  UnloaderBuild.updateTile
    0.515     0.515     4102.5  EntityProcess.is
    0.499     4.856      127.9  CommandAI.defaultBehavior
    0.447     0.784        1.0  Pathfinder.run
    0.399     1.428      592.5  QuadTree.fill
    0.398     0.398     3958.8  Tile.solid
    0.397     1.426        1.0  Teams.updateTeamStats
    0.393     0.482      586.8  ConsumeLiquidFilter.getConsumed
    0.384     0.414      768.0  DrillBuild.shouldConsume
    0.361     0.682     1547.5  TimerComp.timer
```

`hex`:

```
   own ms  total ms      calls
    3.503     4.725     7469.8  QuadTree.intersect
    1.718     3.791     1730.8  BuildingComp.updateConsumption
    1.439     8.176      320.0  TurretBuild.updateTile
    1.065     1.265    11551.7  HitboxComp.hitbox
    1.057    33.887        7.0  EntityGroup.update
    0.865     0.998     1667.0  QuadTree.clear
    0.811     2.320      671.9  QuadTree.fill
    0.794    15.198     1730.8  BuildingComp.update
    0.789     9.362      180.4  UnitComp.update
    0.776     3.076      378.3  BulletComp.getCollisions
    0.758     1.723      324.1  Weapon.update
    0.648     6.874      162.8  CommandAI.defaultBehavior
    0.626     3.356      162.8  AIController.updateWeapons
    0.577     2.311      389.4  BulletComp.update
    0.569     0.569     4653.6  EntityProcess.is
    0.561     2.218      953.8  BlockIndexer.findTile
    0.513     4.083        5.0  EntityGroup.each
    0.453     0.875      672.0  ConveyorBuild.updateTile
    0.409     1.408        1.0  Teams.updateTeamStats
    0.388     0.606     2473.6  World.tile
    0.360     0.478     1104.5  PosComp.within
    0.337     0.794       98.4  ControlPathfinder.getPathPosition
    0.331     0.466      228.1  Predict.intercept
    0.327     0.327     3971.9  Seq.clear
```

`tower`:

```
   own ms  total ms      calls
    0.509     2.155      161.0  TurretBuild.updateTile
    0.504     1.033      362.0  BuildingComp.updateConsumption
    0.349     0.831      218.0  PowerGraph.update
    0.266     6.637        7.0  EntityGroup.update
    0.194     3.633      362.0  BuildingComp.update
    0.176     0.308      125.3  QuadTree.intersect
    0.133     0.259        1.0  Teams.updateTeamStats
    0.124     0.253       52.4  Weapon.update
    0.122     0.527       26.2  UnitComp.update
    0.113     0.325       96.2  QuadTree.fill
    0.109     0.109     1008.4  EntityProcess.is
    0.107     0.237      187.0  MendProjectorBuild.updateTile
    0.103     0.448       86.5  BulletComp.update
    0.101     0.119      207.0  QuadTree.clear
    0.095     0.314      320.5  TurretBuild.validateTarget
    0.093     0.117     1389.3  HitboxComp.hitbox
    0.092     0.170      187.0  ConsumeItems.efficiency
    0.090     0.110      230.1  ConsumeLiquidFilter.getConsumed
    0.087     0.191      808.6  EntityCollisions.solid
    0.086     0.411        5.0  EntityGroup.each
    0.085     0.085      562.0  Team.rules
    0.084     0.100      422.2  PosComp.set
    0.081     0.166      560.0  TeamComp.cheating
    0.075     0.113     1098.0  World.tile
```

## Next

1. The rest of a join, by `lune run bench joins serpulo`: deflate's search is near what its algorithm allows, so what is left is
   the calls for each byte through `Writes` and `DataOutputStream`.
2. `BuildingComp` and `core/World`, as long as the lists above have them. What is left there is memory more than work: fewer
   fields for a conveyor (40, and it would have to be 32), half of a large map's buildings. `Conveyor` is `distribution`'s.

## For the other lanes

- `pathfinding`: your searches (slices 12 to 15) took `serpulo`'s opening from 6 s to less than 0.1. `lane/bench-02-paths` isn't needed any more.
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
- Whoever has `tests/`: `gen/Remote.luau` keeps the function that each remote call runs from its first use (`Remote.runs`). So a
  spec that puts its own in a module, as `DefenseVectors` does with `UnitCargoLoader.unitTetherBlockSpawned`, leaves it there for
  the specs after it in the process, or isn't heard if the call ran before. `ApplicationTests.allPayloadBlockTest` failed for it
  in part 2/8 of `train/1223-1900` at 06d57456. It passes at 79ab2184, where the parts have other specs in them, so it can come
  back. Clearing `Remote.runs` after each spec should do.
- `systems`: `Logic.spec`'s "weatherset starts, renews and cuts weather short" passes alone and fails beside other specs, with
  another wind at step 6: `lune run tests/run --part 6/8` at e83c3886, which has none of slices 7 to 9. I didn't find which spec
  before it does that.
- `api`: `Status.buildings` leaves out what doesn't update (walls) and conveyors that sleep: `serpulo` has 6,592 buildings
  and it says about 4,600. docs/API.md could say so.

## For CI

`.github/` isn't this lane's to change. For the coordinator:

- A `bench` job: the toolchain's steps as in `build`, then `lune run bench`. It takes about 100 s, and fails on a world that ends
  another way or on twice the baseline's time.
- `bench` in the folders that `format` and `lint` check.
