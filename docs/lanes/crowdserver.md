# Lane: crowdserver

See [LANES.md](../LANES.md). Units on a server, with their weapons and bullets, when there are hundreds of them, **interpreted**: Roblox runs no native code at the
moment. A server with 401 units in a fight takes 29 to 30 ms an update there (2026-12-25 UTC). The game stays the same to the bit.

## Measuring

```sh
. tools/env.sh && sh tools/before.sh origin/main
UNITS=400 sh bench/native-falls.sh crowd 100 spent                                # where a tick goes, everything interpreted, and no clock in it. 10 s
UNITS=400 ROWS=140 sh bench/native-falls.sh crowd 150 spent 'EntityProcess.?'      # of it what the units' updates call
KINDS=oct UNITS=150 sh bench/native-falls.sh crowd 40 spent                        # one kind
UNITS=400 lune run bench/pair build/before crowd --ticks 100                      # against another checkout, then again with --swap 1
```

`spent` looks at Luau's stack of calls five times a millisecond, in a host of its own (`bench/native-falls.cpp`; the first time it builds Luau, some minutes).
The profile by clocks (`tools/crowds --by function`, `tools/unitcost`) makes the same tick 66 ms in place of 35, and small functions seem three times as dear as they are.

## What a unit costs

Of a tick of 35.5 ms with 400 units, on `main` at ed497b3cb: the units' updates 24.1, bullets that hit 1.9 and that fly 1.6, units that push each other 2.4, the teams' statistics 1.8,
buildings 1.5, the players' snapshots 0.8.

Microseconds for each unit and tick, 150 of a kind in the same fight, one run each:

| | its update | its AI | of that: intercept | the field's next tile | its weapons | moving | legs | abilities |
|---|---|---|---|---|---|---|---|---|
| dagger | 55 | 33 | 4.9 | 3.9 | 7.0 | 4.5 | 2.2 | |
| mace | 62 | 35 | 3.4 | 4.8 | 6.3 | 6.0 | 3.3 | |
| fortress | 70 | 42 | 7.0 | 5.7 | 6.5 | 6.9 | 2.9 | |
| nova | 74 | 44 | 6.4 | 5.6 | 8.2 | 5.1 | 2.5 | 2.1 |
| atrax | 65 | 30 | 5.1 | 3.0 | 6.8 | 5.0 | 12.4 | |
| spiroct | 97 | 43 | 4.3 | 4.0 | 18.6 | 6.7 | 18.4 | |
| crawler | 29 | 15 | 0.3 | 4.0 | 1.5 | 4.0 | 1.7 | |
| flare | 36 | 23 | 2.4 | | 4.1 | 1.4 | | |
| horizon | 39 | 29 | 2.8 | | 3.0 | 1.1 | | |
| zenith | 49 | 31 | 4.6 | | 8.8 | 1.3 | | |
| poly | 45 | 41 | 4.5 | | 6.1 | 1.2 | | 0.3 |
| mega | 49 | 28 | 4.9 | | 13.6 | 1.5 | | |
| oct | 52 | 15 | 0.3 | | 0.4 | 1.3 | | 24.6 |

Besides that each unit costs some 4 to 9 for pushing, 4 to 6 for the statistics, 2 to 8 for the bullets that may hit it and 2.5 for the snapshots.

So it was flat, but it asked the same things over and over: its tile and floor five times, whether it flies nine times, where to aim once for each of two mirrored weapons and again
to face the target, whether the target is in reach twice for each weapon, and the flow field's next tile in each tick though it stands on one tile for ten or more.

## 1. One loop for all units (`lane/crowdserver-02-ranks`)

**`src/core/entities/Ranks.luau`** is to units what `Flight` is to bullets: `Groups.unit.fly`, which `EntityGroup.update` calls in place of its own loop. In Java a unit's update is
that of some fifteen components one after another. Ranks goes through them in the same order in one function. It asks for the tile, the floor and whether it flies once, and passes over
components with nothing to do: a unit without plans doesn't build, one without a status has no statuses to go through, and a weapon with no target that has cooled down rests. What holds
for a type or a weapon is a plan, made anew in each pass, so a content patch is seen at once. Anything out of the ordinary has the whole update that Java has for it, or that component's:
players' units, the dying, those at the edge, landing or taking off, classes and types with a method of their own.

One thing isn't as Java leaves it: a mount that doesn't turn has a new `targetRotation` only when it shoots, which is when it is read. A snapshot doesn't have it.

**The AI**: `updateWeapons` judges a target once for all mounts and works out where to aim once for two mirrored ones. `Predict` remembers its last answer by the numbers it was asked with,
so turning to the target costs nothing more. `getTargetTile` keeps the next tile by tile, for each field (`nexts`), until its weights (`completed`) or any tile (`Pathfinder.changed`) change.
A commanded unit that sees a free way keeps that until it is on another tile or a tile changes (`ControlPathfinder.rays`).

Each of three runs, interpreted, in ms a tick, `bench/pair` with 100 ticks:

| | before | after | the middle ratio | 95 in 100 within |
|---|---|---|---|---|
| crowd, 400 units | 38.5, 35.8, 36.7 | 32.3, 29.7, 30.9 | 0.843, 0.823, 0.848 | 49.3 to 44.8, 47.4 to 38.7, 46.8 to 38.1 |
| fight | 12.6, 14.3, 13.3 | 11.1, 12.0, 11.7 | 0.873, 0.842, 0.879 | 16.6 to 14.6, 19.6 to 17.1, 17.1 to 15.3 |
| hex | 21.8, 23.9, 23.3 | 20.0, 21.8, 21.0 | 0.913, 0.910, 0.896 | 31.2 to 30.4, 37.2 to 36.0, 35.5 to 33.7 |
| tower | 4.5, 4.6, 4.6 | 4.0, 4.0, 4.2 | 0.895, 0.867, 0.903 | 6.1 to 5.5, 6.7 to 5.6, 6.3 to 5.6 |

Sector 27 with 100 units in it (`tools/bases/pair build/before --length 1 --settle 40 --pairs 60 --fight 100`, one run): 53.0 to 52.0 ms, 0.988. There turrets, bullets and the base cost most.
All with the same hashes.

**What holds it.** `tests/core/entities/Ranks.spec.luau` plays the same games with the loop and without it, and compares each field of each unit after each tick; it also holds the kept tiles and
ways to fresh ones while doors open and walls are built. Each count that lets something kept go was taken out once to see the spec fail. Java's own runs (`UnitRuns`, `UnitJobs`, `UnitGaps`)
update the group and so go through the loop: they found that a unit that drowns has to start to fall in the same tick, which my games had not.

In Studio, interpreted, the coordinator saw a crowd of 401 units take 16.5 and 17.3 ms an update for 21.0 on `main`, and in one game, by turns with `Groups.unit.fly` on
and off, 0.77 of the mean.

## 2. Trees, pushing and aiming (`lane/crowdserver-03-aim`)

What a unit costs besides its own update, and more of its AI. Every piece is small, and they are one pull request together:

- **A team's tree in one pass** (`QuadTree.sized.insertAll`, asked by `Teams.count` and `TeamData.tree`): `insert` goes down from the root for each unit, and a node with one too many
  hands its first five on. This parts the list at each node, in the order in which `insert` would bring them, so it is the same tree to the last place in a list. `QuadTree.fill` is
  not: its lists have another order, and whom a unit finds first goes by it.
- `PhysicsProcess.begin` moves each unit and copies its place in one loop. Only if someone is gone or changed layers does the second loop run, as Java has it.
- `AvoidanceProcess` keeps a list of the tiles around a unit by radius.
- **A free way is asked for first** (`ControlPathfinder.getPathPosition`): one that kept it (`rays`) needs no request, no cost and no box of itself.
- `Predict` solves in one function, and asks what has a hitbox in place. `faceTarget` and `updateWeapons` share one look at whether a target is in reach.
- A headless server's mechs don't work out the step that a client draws.
- `Teams.count` adds to its lists in place, and asks whether a unit is a boss only of one with a status.

Three runs each against section 1, interpreted, in ms a tick, `bench/pair build/ranks` with 100 ticks (this machine was slower by a fifth than for the table above):

| | before | after | the middle ratio | 95 in 100 within |
|---|---|---|---|---|
| crowd, 400 units | 37.4, 37.2, 36.9 | 35.1, 34.8, 35.5 | 0.938, 0.940, 0.969 | 49.6 to 48.5, 50.5 to 47.1, 49.1 to 47.5 |
| fight | 15.6, 13.5, 13.6 | 14.9, 12.7, 13.0 | 0.937, 0.937, 0.957 | 22.0 to 20.5, 18.1 to 17.8, 18.3 to 16.9 |
| hex | 24.6, 26.9, 24.7 | 23.8, 26.2, 23.9 | 0.969, 0.978, 0.969 | 39.8 to 39.2, 41.1 to 40.6, 39.7 to 39.2 |
| tower | 4.0, 4.5, 4.2 | 4.0, 4.4, 4.2 | 0.975, 0.959, 0.995 | 5.7 to 5.4, 7.1 to 6.3, 6.4 to 5.7 |

**What holds it.** `QuadTree.spec` holds `insertAll` to `insert` over 900 random lists, with lines that are rounded, units beyond the edges and boxes of their own. `Ranks.spec` holds a
kept way to one asked afresh, near the goal and after a request, which needs a cost that upstream doesn't have: all of its own make a tile beside a wall dear, so there a free
thin ray means a free wide one. Both conditions were taken out once to see it fail.

In Studio, interpreted, by turns, with `rounding`'s and `entry`'s changes of the same batch: the crowd of 401 units took 14.2 and 18.1 ms an update before and 13.6 and 13.6 after, the
units' part 9.3 and 12.0 before and 9.1 and 9.0 after. The two runs before are far apart, so it says that nothing became slower more than by how much it became faster. 400 of the 401
units moved within four seconds, all 350 mechs walked, and there were no errors.

## Tried and left out

- `Pathfinder:getTargetTile` straight from `AIController.pathfind`, and no `updateBoosting` for a unit that can't: `ControllerVectors` counts these calls, as Java makes them.
- Passing over the 250 teams that never had a unit in `Teams.count`: what has to be asked to know it is as much as what it saves.
- `UnitSquares.still`, which looks at every unit again after a hit (0.4 ms of a crowd's 33): a hit may run anything, and what moves a unit needn't tell `Squares`.
- **More of the AI in place**: a unit's speed with its floor, `moveAt` within `movePref`, whether a target is alive and may be shot at, a weapon's range, a mech's update without a
  single call, and the last points of a commanded way. All of it together, on top of section 2: 0.998 and 0.985 by the middle ratio, 0.996 and 0.997 by the means. Calls that
  are made once for a unit and tick no longer add up to anything.
- **One look at the enemies for all weapons of a unit** that seek a target in the same tick (not built). All looks for targets are 1.2 ms of 33.5. A tree gives whom it finds by the node he was
  put in, and he may have moved since, so a wider look finds others than two narrow ones, and the answers would differ now and then.
- **The octs' repair field** (not built): it is a third to a half of an oct's cost among units that are hurt, but the 36 octs of sector 27 are 3 in 100 of its update
  if they cost nothing at all ([longsector.md](longsector.md)).

## What is left

**The lane is done, and the crowd didn't become twice as fast.** By this container's ratios it takes 0.80 of what it did (0.84 with section 1, 0.95 of that with section 2), and somewhat less in Studio, which
saw 0.77 for section 1 alone. In sector 27 units are some 6 of 58 ms late in the game, so there it can't be seen much.

Where a crowd's tick goes with sections 1 and 2 and the lanes `rounding` (#638) and `entry` (#640) together, by the sampler, 400 units, interpreted, in a slow moment of this container
(39.3 ms a tick, so go by the shares):

| | ms | of the tick, in 100 |
|---|---|---|
| the units' updates, all | 23.4 | 59 |
| of that: AI, targets and aiming | some 14 | 36 |
| of that: `Ranks` itself | 3.6 | 9 |
| of that: weapons (`arms`) | 2.4 | 6 |
| units that push each other | 2.8 | 7 |
| bullets against units | 2.7 | 7 |
| bullets that fly | 2.5 | 6 |
| buildings | 2.1 | 5 |
| the teams' statistics and trees | 2.2 | 6 |
| the players' snapshots | 1.2 | 3 |

What is left that could be saved, none of it 3 in 100, by what it takes now, which is more than it would give:

- `UnitSquares.still`, every unit looked at again after a hit: 0.56 ms, 1.4 in 100. It needs a promise that whatever moves a unit says so.
- `Seq.add`, mostly for the nodes of the teams' trees: 0.40 ms, 1.0 in 100. It could be done in place in `QuadTree`'s `settle`.
- One look at the enemies for all weapons of a unit: all such looks are 1.3 ms, 3.3 in 100, and two of three would go at best. See above why the answers would differ.

Of the AI nearly all is what a unit has to work out anew in each tick because it, its target or both have moved: the angle, the lead, the way it turns.

What could still take a large part away changes the game, or where it runs, and so isn't this lane's: a server that asks some units' AI in every second tick only (another
game than Java's, to be decided by a person), or units on other processor cores (the lane `parallel`).
