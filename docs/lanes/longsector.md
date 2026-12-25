# Lane: longsector

See [LANES.md](../LANES.md). Why a server's update in Serpulo 27 grows from some 32 ms to 60 or 80 in the first seven minutes. [update27.md](update27.md) is about what it costs from the start,
[bases.md](bases.md) about the buildings that rest.

**The result: no single thing grows, and nothing that was found takes 5 in 100 off the late update.** More of the base has work to do, and more units fight. Both are the game's own. The largest piece that could be
saved is 2 to 3 in 100, and it was left out ([below](#built-measured-and-left-out)). What the lane leaves are the tools that play such a game and go on from any of its minutes.

Everything here is **interpreted** unless it says otherwise, since Roblox runs no native code at the moment.

## How to measure

```sh
lune run tools/bases/long --length 3                                                    # seven minutes, by half minutes. 10 minutes; in the background
lune run tools/bases/long --length 3 --as native --minutes 5 --keep build/late.campaign # the same game in 4 minutes, and its fifth minute kept
lune run tools/bases/battle --from build/late.campaign --units 0 --length 3 --settle 90 --seconds 2 --by kind    # or function, stages, wakes, nothing
lune run tools/bases/pair build/before --from build/late.campaign --length 3 --settle 100 --pairs 100 [--swap 1] # a change, on the late game. 1 minute
```

- `long` prints a world's hash for each half minute. It is the same with `--as none` and `--as native`, so a slow question can be asked of a game that was played natively.
- A kept campaign goes on as another game than the one that was saved: a save holds neither who rests nor the random state. But it goes on the same way each time, and is as dear.
- **Compare pulses only where a pulse takes the same time.** This container goes back and forth between 2.4 and 3.6 ms a pulse, and the game doesn't slow down as much as the pulse does. `long` prints what a pulse took. Better is `pair`.
- `pair` twice, the second time with `--swap 1`: the side that lands second takes some 1 in 100 longer.

## The seven minutes

Main at 34332627, 3 ticks an update, one player who does nothing. The half minutes in which a pulse took 2.3 to 2.7 ms, so that they can be compared:

| up to minute | ms an update | the middle one | 95 in 100 within | the longest | awake | units | bullets |
|---|---|---|---|---|---|---|---|
| 0.5 (the landing) | 58.7 | 50.4 | 90.7 | 631.6 | 2,351 | 40 | 1 |
| 1.0 | 48.2 | 45.5 | 66.1 | 95.2 | 2,007 | 44 | 0 |
| 4.0 | 67.1 | 63.4 | 89.5 | 102.2 | 2,439 | 94 | 130 |
| 4.5 | 66.6 | 62.4 | 88.2 | 107.1 | 2,466 | 93 | 110 |
| 5.0 | 72.7 | 66.4 | 99.8 | 116.4 | 2,472 | 112 | 131 |
| 5.5 | 77.3 | 71.6 | 104.9 | 123.2 | 2,443 | 112 | 134 |
| 6.5 | 74.0 | 70.3 | 96.8 | 117.1 | 2,431 | 112 | 62 |
| 7.0 | 72.1 | 68.8 | 97.0 | 141.6 | 2,455 | 115 | 73 |

So it is half as much again, and from the fifth minute on it stays there. In Studio and on Roblox's server it was twice as much. There a longer update also has more ticks to make up for, up to 4, and
one of 4 ticks takes some 5 in 100 longer than one of 3 (28.6 to 29.2 pulses for 27.3 to 28.7).

Who is awake, on average in an update of the first minute's second half and of the seventh minute's: unloaders 286 and 358, mend projectors 84 and 162, bridge conduits 260 and 282, water extractors 170 and 203, bridge conveyors 113 and 131. The waves
bring the units: 36 octs are there from the start, and after 2.5 minutes spirocts, zeniths, horizons, atraxes and flares come, later antumbras, eclipses and toxopids.

**What the growth is made of.** Parts of the game were taken out in turn, one after another, in the first minute's game and in the fifth's, with the change to unloaders below in both. In pulses:

| | early | late | of the growth |
|---|---|---|---|
| all of it | 16.1 | 24.0 | 7.9 |
| units that fight, and their bullets | 1.1 | 2.9 | |
| octs | 0.9 | 0.7 | |
| so all units | 2.0 | 3.6 | 1.6 |
| factories for units | 0.3 | 0.6 | 0.3 |
| unloaders, and all that they cause | 1.2 | 3.5 | 2.3 |
| the rest, spread over all other kinds | 12.6 | 16.3 | 3.7 |

It is a rough table: another run of the same is half a pulse apart.

**Where a late update goes** (58 ms, 111 units): `Groups.build` 41.3, `Groups.unit` 6.4, the power graphs 3.3, `Pathfinder` 2.4, `updateTeamStats` 1.1, `Groups.bullet` 1.1. Within the buildings, by kind: unloaders 7 to 8, water extractors 2.6,
bridge conduits 2.4, overdrive domes 2.4, blast drills 1.8, impulse pumps 1.7, mend projectors 1.5, landing pads 1.5, all that builds units 2.3. No other is above 1.5.

**The units and what they cause**, by function (the profiler's clocks make an update 77 ms): `UnitComp.update` 5.7 for 113 units, of which their AI 3.4 (targets 1.1, weapons 1.0), `Pathfinder.run` 3.8 while a field is searched, `Flight` for the
bullets 1.6, the turrets that look for them 1.5, the snapshots 1.1, `updateTeamStats` 1.1. That is some 15 of 77 ms, as in Studio, and no piece of it is 5 in 100 but the search. By type, in another run: 36 octs 2.4 ms (66 us each), 14 spirocts 1.5
(107), 8 atraxes 0.8 (105), 16 flares 0.8 (49), 14 zeniths 0.7 (49), 8 horizons 0.7 (85), and all others 1.4. The octs are the largest, and if they cost nothing at all that would be 3 in 100.

**Garbage** is nothing to go after: 0.4 to 1.9 MB a second here, 30 to 50 MB in half a minute, and at some 1 ms a MB that is 0.15 in 100 of the time. Its most is what a unit, a bullet and a path leave.

## Why unloaders and mend projectors are awake

- **Unloaders pass things around, as upstream's do.** One between two mend projectors has the phase fabric go to whoever has less, for ever. In each late update 148 of 305 unloaders move something: phase fabric between mend projectors
  (33), thorium between RTG generators (17), titanium between cryofluid mixers (8), pyratite between generators (7), and the rest out of vaults to factories. An unloader next to a dome has its turn in each update of 3 ticks.
- **100 to 130 look and find nothing.** Half of those have just moved something, so that look has to be. The others were woken by a neighbor's items that changed.
- **Mend projectors** wake to heal (66 in an update: there are 2,535 of them, and each does it every 250 ticks, or sooner where a dome boosts it) and as phase fabric comes and goes. Early in the game most have none, and later the unloaders have spread it. 42 more hang on
  the small power graph, whose batteries are empty after three minutes. From then on its satisfaction is another in 39 of 60 updates, and all that it feeds with it. But that costs nothing that could be measured: 23.4 pulses with
  batteries that never run dry, 22.8 as it is.

## Built, measured and left out

By `pair` on the late game, with the same hashes on both sides each time. The bar was 5 in 100.

| what | the time that is left |
|---|---|
| **A mend projector rests right after its update**, not after two that agree, and until 0.05 ticks before it is charged, not 0.5. **An unloader too** | 1.002 |
| and an unloader **asks each neighbor once** for the item that it moves: what the search found out is kept for the move | 0.978; at 4 ticks 0.986, 0.964 |
| on top of that, an unloader that waits for room in a neighbor is woken **only when there is room again**, not by each item | 0.987, 0.967 |
| on top of the first two, **overdrive's boosts in one loop**: of 612 in an update only 176 can take the short way | 0.984 |

The first two are commit ab9a3e5f3 of `lane/longgame-01-measure`: `git show ab9a3e5f3 -- src`. The specs FastPaths, StorageReplay and StorageBlocks passed with it. Nothing else was run, and it has no spec of its own. The third woke only 6 fewer of 107.
Whoever works on unloaders for another reason can begin there.

## Weighed, and not built

Each is a bound or an estimate from the late game's profile, not a measurement of a change:

- **The questions whether one can rest** (`Idle.ask`, `Idle.more`): 1,268 in an update, 5.0 of 58.7 ms. The dearest are unloaders that do come to rest, 0.9 ms. The answers "no" are 0.6 ms together, so asking less often gains 1 in 100 at most.
- **The walk over all 14,833 places** in `EntityGroup.updateAwake`: 0.5 ms. A list of those awake would save less than 1 in 100.
- **Ways for units** (`Pathfinder`): 2.4 to 3.8 ms while a field is searched. Each search in the late game that was looked at came after a building was lost. A search whose field turns out as it was can't be left out either: units walk by
  it while it runs, and a tile's first weight is often not its last.
- **Unloaders beside gates** take 48 to 64 us a move in place of 21 to 26. There are 16 such moves in an update: 1 to 2 in 100.
- **Mend projectors that skip a charge** when nobody in reach is hurt: under 2 in 100.
- **Factories that wait for the unit cap** and don't rest: 3 to 4 in 100 is all that those kinds take.

- **`updateConsumption`** of all that are awake: 5.3 of 77 ms for 1,893 calls, 3 us each. It is the base's cost from the start, not the growth.

## What does help the late game

- The liquids that flow on ([update27.md](update27.md), #633) take 7 in 100 off the late update as well: main took 1.075, 1.062 and 1.091 of its time, by `pair` on the kept campaign.
- Beyond that, a late update is 2,400 buildings at some 15 us each that all do something. What is left to gain is what each of those costs, by whole families, as update27 does it.

- In Studio, turned on and off in one game 7 to 11 minutes in: 56.6 to 51.9 ms an update.

## In Studio

With one idle player and main without #633: 44 ms an update at 20 s, 58 at 1 minute, 72 at 2.5, 80 at 4 and 70 at 5.5, with 45, 69, 90, 108 and 114 units and 1,750, 2,070, 2,380, 2,400 and 2,430 buildings awake. So there, too, it
stops growing after four or five minutes, and as many are awake as here.

## Open

Nothing is in the works. An earlier look in Studio had 356 mend projectors awake late in the game, where there are 162 here. If that comes back: keep that campaign, and ask it with `battle --from`.
