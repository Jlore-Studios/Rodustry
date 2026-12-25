# Lane: smallserver

See [LANES.md](../LANES.md). The sum of what the server's lanes left out for being too small: ideas of 1 to 2 in 100 each, measured again on today's `main` and put into at most three pull requests, one commit for
each change. The bar: a change gives 0.7 in 100 by itself, and a bundle 4 in 100 of its scene. The same game to the bit.

Everything is **interpreted**, since Roblox runs no native code at the moment.

## The scenes

| | |
|---|---|
| late | Sector 27 in its fifth minute, 3 ticks an update: `lune run tools/bases/long --length 3 --as native --minutes 5 --keep build/late.campaign` once, then `tools/bases/late` as a scene of the bench |
| crowd | `UNITS=401`, `bench/crowd` |
| hex | `hex15`, minute 15 of a played round of Hex PvP, and the bench's `hex`, which is the denser fight |

```sh
ROWS=160 sh bench/native-falls.sh tools/bases/late 60 spent       # where an update goes, by function, without a clock in it
lune run bench/pair build/before tools/bases/late --ticks 100     # a change, update by update
```

## What was left out for being too small

"Code" is where it still exists. "Still so" is what today's `main` says about it, by reading it.

| | the idea | its number then | code | touches | still so on today's `main`? |
|---|---|---|---|---|---|
| 1 | The walk over all places reads `draws` as a byte of a buffer, or one number for each place (`turns`) | late, 1 tick: 0.980, 0.987 | `lane/walk-01`, a0c0f6ec8 (`turns`) | `Idle`, `EntityGroup`, `BeltFlow` | yes |
| 2 | Menders rest though their light is on its way, up to the tick before a pulse; a dome boosts one that rests in one step | late 0.989, 1.009, 0.988 | `lane/works-03-projectors`, 44aa4964c | `Idle`, `MendProjector`, `OverdriveProjector` | yes |
| 3 | A cheaper `dumpLiquid`, and conduits that keep who is behind them | landing 0.974 to 0.984 | `lane/flows-03-liquids`, 7e5dc463 | `BuildingComp`, `Conduit` | less: `LiquidFlow` does most of it now |
| 4 | Unloaders ask each neighbor once, rest at once, are woken only when there is room | late 0.967 to 0.987 | ab9a3e5f3 of `lane/longgame-01-measure` | `Unloader` | no: `UnloadFlow` has it |
| 5 | Overdrive's boosts in one loop | 0.984 with 4 | none | `Idle`, `OverdriveProjector` | in part: 2 has the same |
| 6 | `Idle`'s 14 lists as one | 1, reckoned | none | `Idle` | yes, but every line of it |
| 7 | What `updateConsumption` found, kept and compared | 1.010 | none | `BuildingComp` | out: it costs what it saves |
| 8 | Efficiency and power needs that hold for ticks aren't asked again | 2 at most, with the bookkeeping for free | none | many | out |
| 9 | `distributePower` doesn't read a status that is what the graph set last | under 1 | none | `PowerGraph` | `loose` has it for those that rest |
| 10 | Force projectors with a bullet in their square and out of reach (33 a tick) | 1, of a fight | none | `ForceProjector`, `Zones` | yes |
| 11 | Bridges that move nothing and wait for their arrows | 2 at the very most | none | `BufferedItemBridge` | yes |
| 12 | Menders skip a charge when nobody in reach is hurt | under 2 | none | `MendProjector` | yes |
| 13 | Impact reactors and cultivators in `WorkFlow` | 0.3 each | none | `WorkFlow` | yes, too small |
| 14 | `build.flow` is false in the class, so that a search for it ends sooner | under 0.5 | none | `LiquidFlow` | to be looked at |
| 15 | Classes of controllers, streams, units and bullets settled as blocks' are | 0.7 at most; 0.99 with native code | none | `src/api` | yes |
| 16 | Roundings that can be proven to change nothing | crowd 0.996, 0.985, 0.984 | none | `Position`, `Units`, `PosComp`, `QuadTree`, `Predict` | in part: `Ranks` has gone past some |
| 17 | `UnitSquares.still`, every unit looked at again after a hit | crowd 1.4 | none | `UnitSquares`, whoever moves a unit | yes |
| 18 | `Seq.add` in place in `QuadTree`'s `settle` | crowd 1.0 | none | `QuadTree` | yes |
| 19 | More of a unit's AI in place | crowd 0.998, 0.985 | none | `AIController` | yes |
| 20 | One look at the enemies for all weapons of a unit | 2 at best | none | `AIController` | out: other answers now and then |
| 21 | `PhysicsProcess.begin` asks each unit less | under 1 | none | `PhysicsProcess` | #644 has a part |
| 22 | Where all units and bullets are for a late tree isn't noted | 0.6 of 38 ms in `fight`, 1.2 of 36 in `hex` | none | `LateTree`, `EntityGroup` | yes |
| 23 | Teams that never had anybody aren't gone over in the statistics | 1 to 2 of `hex`, or 13 us | none | `Teams` | yes, too small |
| 24 | `CommandAI`'s `nearbyCheck` | 0.27 of 47 ms in `hex` | none | `CommandAI` | yes |
| 25 | Units that choose among buildings (`AIController.target`) | 0.6 of 47 ms in `hex` | none | `BlockIndexer` | yes |
| 26 | `findClosestEdge` for commanded units | 0.9 of 18 ms, under the profiler | none | `BuildingComp`, `CommandAI` | yes |
| 27 | `Damage.tileDamage`, 0.13 ms a circle | 0.5 of `hex` | none | `Damage` | yes |
| 28 | The searches' heaps and costs in tables, not buffers: slower or the same as native code, faster interpreted | 0.66 of a search's time | none | `ControlPathfinder`, `PathfindQueue` | yes. It was judged by native code |
| 29 | A belt's step that passes an item on, the short way | `works` 0.98, native 1.01 | none | `BeltFlow` | yes. It was judged by native code |
| 30 | A list in place of a buffer elsewhere: `Pathfinder`'s fields | not measured | none | `Pathfinder` | to be looked at |

Out for good, since they change the game, show on the screen or were wrong: fewer steps of a way in a tick, AI in every second tick, a field that isn't worked out while nobody walks by it, 20 above, a dump's answer for a
building that takes a liquid each time ([dispatch.md](dispatch.md)), menders asked right after a pulse (1.00).

## What is in it

One commit each. "Alone" is against `main` with nothing else changed, the middle of the ratios in five runs in turns, on the scene named. "Count" is how many interpreted instructions an update of that scene
takes (`bench/instructions.sh`), which has no noise: a timing here is off by 1 or 2 in 100 from one run to the next.

| | what | scene | alone | count |
|---|---|---|---|---|
| 1 | **Ruins rest**: conveyors, drills, turrets and generators of nobody's team are turned off for good, and each had its update in every tick. A round of Hex PvP has some hundred of them | hex5 | see the bundle | 990,177 → 790,381 |
| | | hex15 | see the bundle | 1,037,806 → 766,702 |
| | | hex30 | see the bundle | 1,039,314 → 733,827 |
| 2 | `Building.findClosestEdge` measures in place | hex15 | 0.966, 0.953, 0.975, 0.958, 0.971 | |
| 3 | Belts and ducts round by a vector, as the rest of the game does | factory | 0.998, 0.974, 0.978, 0.980, 0.980 | |
| | | ducts | 0.995, 0.940, 0.937 | |
| 4 | `ControlPathfinder.getPathPosition` works out its ray only where it casts one | hex | 0.999, 0.976, 0.992, 0.987, 0.977 | |
| 5 | `ObjectMap.get` remembers where a key is | hex | 0.955, 0.974, 0.970, 0.990, 0.990 | |
| 6 | Units and rays find their tile in place | hex | 0.991, 0.986 | |
| | | crowd | 0.998, 0.974, 0.992 | |
| 7 | `TypeIO.writeController` asks for stances only where there are any | hex | in the noise | 1.6 in 100 fewer |
| 8 | What rests asks the random source in one step (`Idle.drawn`) | hex15 | in the noise | 0.9 in 100 fewer |
| 9 | `Pathfinder`'s fields are searched in a table (row 30 above) | late | 0.998, 0.962, 0.988, 0.970, 0.979 | 6.4 in 100 fewer |
| 10 | A boost's end, a timer and a warmup are worked out for all the passes that one rested, and not pass by pass (`Idle`'s `settle`, `timer`, `lerps`) | late | 0.994, 0.993, 0.976, 0.971, 1.007 | 3.3 in 100 fewer |

What is kept from one tick for the next, and the test that fails when it goes stale: that ruins are off (`IdleRuins.spec`), and the slot of a key (`ObjectMap.spec`, and `get` looks whether the key is still
there). All else keeps nothing.

### Tried or measured, and left out

| what | why |
|---|---|
| The walk over all places reads one list (row 1) | It passes over runs of 3 on average between two that are awake. By count it saves 0.5 in 100 of late, and a dozen places in `Idle` and `BeltFlow` would have to keep that list |
| Menders and domes rest while their light is on its way, and right after a pulse (the rest of row 2) | 70 fewer updates of menders in each update of late, and as many more questions, wakes and changes in their power graphs: 3,844,000 → 3,861,000 instructions. Only right after a pulse: 0.1 in 100 fewer |
| A dome's boost of one that rests as one step (half of row 2) | 0.6 in 100 fewer instructions of late, and no time: 0.979, 0.985, 1.005, 1.004, 1.011 |
| The trees of units take a box as two vectors and add in place (rows 16 and 18) | 1.4 in 100 fewer instructions in the crowd and 0.5 in late, and no time: 1.019, 0.994, 0.996, 0.975, 1.030 |
| Teams that never had anybody (row 23) | 0.05 ms of 7.7 in hex15 |
| `raycastRect` looks at all four neighbors at once | 0.5 in 100 of hex |
| `ConsumeLiquidFilter.getConsumed` kept | 0.7 at most, and nobody tells when it changes |
| `UnitSquares.still` (row 17) | 0.41 ms of 26 in the crowd, 20 looks a tick. What a hit runs writes positions in too many places to know that nobody moved |
| Repair fields that find nobody hurt look again in every tick (35 of late's units), as upstream's do | 0.7 of late. A list of who is hurt would have to be told of every write to a health |
| Force projectors go by the list of bullets, as a force field does | The tree is filled for point defenses all the same. 0.5 at most with both |
| A gate keeps whom it asks by side | 0.4 of late, reckoned |
| What is left of `UnloadFlow`, `LiquidFlow`, `updateConsumption`, `PowerGraph` | gone over line by line with the count: nothing of 0.7 |
| `Ranks`, `AIController`, `Predict` in the crowd | the same. The largest is `Ranks.update` with 2.3 of 26 ms, over some 60 lines |

## How to measure

```sh
sh bench/instructions.sh tools/bases/late 12              # by function and line, any scene by its path now
sh tools/before.sh origin/main build/before               # then ln -s the kept game into build/before/build, too
lune run bench/pair build/before hex15 --ticks 150 --swap 1    # in turns: --swap 0 and 1
```

`WARM=20` is too short for late: the menders only come to rest after some 40 updates.
