# Lane: fights

See [LANES.md](../LANES.md). A big fight: what units, bullets, turrets that shoot and effects cost, a server's tick and a client's frame. [speed.md](speed.md) is
how the client's frame was before, and how it differs from upstream's. [bases.md](bases.md) and [costs.md](costs.md) are about buildings.

## The target

16 ms for a server's tick and 8 ms for a client's frame, in Studio on the PC of docs/lanes/bases.md, where everything is interpreted.

**By pulses** (`bench/pulse`, a fixed work timed between ticks): 113 ms there were 120 of them, so a pulse is some 0.94 ms, the server's target 17 pulses and the
client's 8.5. A container's own ms differ from one hour to the next; pulses less so, but a pulse that is timed beside a large heap of other
things is slower itself, so compare two states of the code only with a `pair`.

| Interpreted, before this lane (main with #407) | pulses |
|---|---|
| a server's tick in `fight`: 133 units, 36 turrets, 80 to 170 bullets | 9 |
| a server's tick in `hex`: 180 units, 320 turrets, 390 bullets | 15.5 |
| a client's frame in `tools/play/fight.txt`, 20 frames a second: 121 units, 36 turrets | 10.5 of our script, by `tools/frame/pair.sh` |

In Studio the client's script took 27 ms a frame in that scene on 2026-12-23, so there the client is the one that is far from its target.

## Measuring

```sh
. tools/env.sh
sh tools/before.sh origin/main            # the code before a change, in build/before, with this checkout's bench and tools
lune run bench/pair build/before fight    # a server's ticks, now against before, in turn. 20 s. hex, tower and serpulo too
FPS=20 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt    # a client's frames. A minute
lune run bench profile fight --as none    # where a tick's time goes, by function
ROWS=130 BY=function FPS=20 FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt   # and a frame's
```

- `tools/frame/pair.sh` loads two whole clients at once, each in a process of its own and on a server of its own that plays the same. Their frames come in turn. The same code against
  itself gives 0.99, and "Roblox was told as much". Any other line there means that the picture may differ.
- For that the client's clock stands and the date is fixed (`DATE`): chance is seeded by the time, and how many frames a client takes to load went by how fast
  the machine was.
- The profiler had a clock around `HitboxComp.hitbox`, but not around the one that `QuadTree.sized` keeps to know it by. So a profile showed the long way, which the
  game doesn't take: 7.9 ms of `QuadTree.intersect` in `hex` where there are 3.7. `Profiler.start` puts that right.

## Slices

1. `lane/fights-01-measure`: `fight` in the bench, `tools/before.sh`, `tools/frame/pair.sh`, the profiler, this baseline. Nothing in the port changes.
2. `lane/fights-02-units`: a unit's update. `hex` takes 0.93 of the time, `fight` 0.95, a client's frame in `fight.txt` 0.97.
   - **The trees of all units and of all bullets are filled when they are asked** (`src/core/entities/LateTree.luau`), which is half of the gain. Java
     fills both in each update, but turrets, units and bullets look in their enemies' own trees (`TeamData`). It is the tree that Java would have,
     node by node: who was in the group, and where, is noted at `updatePhysics`. `tests/core/entities/EntityGroup.spec` holds it to one filled then.
   - `EntityCollisions.moveDelta` looks up the tiles that the unit's box can touch, one to four of nine.
   - A weapon at rest doesn't work out where it is mounted, nor eases what is 0.
   - A unit without a status, without items or without a shield's flash passes over what would do nothing. A client asks whether a unit stands in
     something solid only for one that would boost out of it.
   - `LegsComp` and `InverseKinematics` work on numbers, rounded where Java's vectors round. Java's vectors (`UnitBodies.spec`) hold them to the bit.
3. `lane/fights-03-drawing`: what a client shows. A frame in `fight.txt` takes 0.98 of the time.
   - A sprite with a mix color (a unit that was hit) goes the short way of `SpriteFrame.draw`, and `Whites.get` finds its white image by numbers, not by a text
     made of them. `SpriteFrame.spec` compares the short way with the long one.
   - A quad that isn't turned, as letters, icons and boxes are, is a rectangle without `Shapes.box`, and isn't asked whether it begins a ring.
4. `lane/fights-04-clusters`: the long ticks of a large battle, which are what a player feels. In `hex`, 99 ticks in 100 are within 60 ms where it was 80, and in its first
   second within 90 where it was 140. The mean is 0.95.
   - **`ControlPathfinder.innerCost` keeps what a search inside a cluster answered, by what the cluster's tiles cost.** 80 of 100 searches were one that had been
     done: teams see the same costs, and most of what is built or broken doesn't change any. The key is all of the costs, so nothing can go stale.
   - `BlockIndexer.findTile` asks how far a building is before it asks whether it may be targeted. Turrets that were placed together look in the same tick, every
     20 ticks. A turret that targets no building passes `UnitSorts.noBuilding`, and the indexer doesn't look.
   - `bench/pair` tells the long ticks, and `--opening 1` times the first ones too.
5. `lane/fights-05-ticks`: effects, which the longest frames of a client are full of (`Groups.draw` held 156 to 326 in `fight.txt`). Drawing them takes 0.80 of the time. In a whole
   frame, of which they are some 8 in 100 on average, that can't be told from chance.
   - `Angles.randLenVectors` keeps what it drew for a seed: an effect asks for the same directions in every frame. `Lines.poly` keeps a circle's directions by its sides.
   - `tools/frame/effects.luau` times that mix of effects, and `tools/play` decodes a page of sprites once, and not in a frame's time.

**Where it stands**, on 2026-12-24, by pulses: a client's frame 7.3 on average in `fight.txt` (target 8.5), a server's tick 8.4 in `fight` and 14.2 in `hex` (target 17).
What is still over the target are the long ones: 95 in 100 frames are within 10, and 95 in 100 ticks of `hex` within 24, 99 within 28. Nobody has measured in Studio since the
27 ms of 2026-12-23, and what Roblox itself does with the parts isn't in these numbers.

## What was found out

- **The profile is flat.** The largest function has 6% of a tick, and one that is made a third faster gives 1% or 2%. What pays is work that nobody uses.
- Optimization level 1, which Studio playtests compile with (a live place has level 2), makes no difference that can be told: 32 and 33 ms against 32 and 32.
- A tick of `fight` makes 28 KB of garbage, so the collector isn't where the time is.
- In `bench/pair` the side that is made first is faster by a percent or two: take the runs with and without `--swap 1`.
- **A client's frames come in two kinds**, by `tools/play/fight.txt` with 20 frames a second. One that draws the world takes 31 ms: 6.6 for the game, 10.5 to draw what
  moves, 9 to show some 1,560 commands. One that draws the interface takes 28: 14 for the game, since the units have their updates then, and 8.6 for the interface.
- Tried and left out: asking for a unit's tile once in `UnitComp.update` instead of three times. No difference that can be told, in `fight` or `hex`.
- **What would help a client most isn't a function.** Every one of them has under 8% of a frame. A frame that draws the world and one that draws the interface could
  be two of three instead of two of two, with the units' updates in the third. By the numbers above that is some 6 ms of 29, but legs, weapons and
  bars would then move 20 times a second where they have 30 now. That is a choice about how the game looks, so it isn't made here.
- `lune run bench profile` times few ticks. What comes in bursts, as the searches for ways, hides in a mean or fills it, by which ticks those are. Look at the long
  ticks of `bench/pair` too.
- Tried and left out: keeping that a turret found no building until one is built or broken. In `hex` that is a third of the looks, but the cheap ones: a tenth of their time.
- What the replays of Java's vectors record is part of the port: that a turret asks the indexer at all, and that a building's own `isDiscovered` is asked.
- `tools/frame/pair.sh` can't compare with code from before 2026-12-24: that client doesn't get into the game with today's tools, and the pair shows 3.9 ms a frame for it.
- **The long ticks of `hex` after its first second are turrets that look for a target together**: some 226 of 320 in one tick, since they were placed together. Of 24 ms more than
  a usual tick has, 15 are the look for buildings and some 7 the look for units, in the trees of 15 teams each. A cheaper walk through the trees was tried and
  left out: no difference that can be told. What helps is a turret that doesn't look, which is what the lane costs does (`lane/costs-07-search`).
- **The longest ticks of all are in the first second**, when ways are searched: of 101 ms, 46 are `innerAstar`. One search from a portal to all others can't take the
  place of one for each: many tiles of the goal's portal are as good, and which one is found first, and so the cost, is up to the heap's order.
- Tried and left out: `innerAstar` with its costs in a table, and rounding only above 2^24. 0.89 of its time, but `hex` as a whole takes as long, and its longest ticks 1 to 7 in 100
  less. With the heap in tables too it was 0.66, but the spec looks into its buffers, and native code gains nothing. Mind that **a cost can be a million** (an enemy's wall), so sums of
  17 tiles do round.
- `tests/run` takes a part of a spec's name without `.spec`: with it, nothing is found, and nothing says so when other names are.

## Next

Nothing that this lane has found is left to do before someone measures in Studio (the pull requests say how). After that, by what is seen there:

- If a client's script is still over 8 ms: updating and drawing in thirds instead of halves (above), which is a choice about looks.
- If `hex` still has long ticks once turrets rest: the first second's searches.
