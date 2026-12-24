# Lane: targets

See [LANES.md](../LANES.md). Looking for targets: `Units.closestTarget` and its kin, `Units.nearby`, the trees of units and of buildings, `BlockIndexer.findEnemyTile`, and
who asks them: turrets, units, homing bullets, menders. The same target in the same tick, always. [fights.md](fights.md) and [collide.md](collide.md) are what was done before.

## Measuring

```sh
. tools/env.sh && sh tools/before.sh origin/main
lune run tools/looks hex                          # who looks, how often, what each goes through, how many find nobody or the same again
lune run bench/pair build/before hex              # two versions, tick by tick. Then again with --swap 1
TEAMS=16 UNITS=600 WARM=40 lune run bench/pair build/before crowd --ticks 40
lune run tests/run Squares Units BlockIndexer Turret TeamsLate EntityCollisions
```

**Take both orders of `bench/pair`, and their middle.** The side that is made first is up to 4 in 100 faster or slower: one `tower` run said 1.03 and the other 0.94, with nothing between them.

## What a tick looks for

On 2026-12-24, `train/1224-n`, a server, interpreted, with the counting in it. `hex` is Hex PvP with 16 bases and 181 units, `fight` has 133 units, `tower` and `tower60` are Tower Defense
(`tower60` is the late round of `lane/tdserver-01-scene`).

| | `hex` | `fight` | `tower` | `tower60` |
|---|---|---|---|---|
| a tick, ms | 84.0 | 38.5 | 14.6 | 24.2 |
| **all looks, ms** | **10.9** | **4.2** | **1.2** | **2.2** |
| bullets that ask for units | 2.54 (1,320 trees asked) | 0.82 | 0.24 | 0.64 |
| turrets | 2.38 (16 looks) | 0.30 (2) | 0.32 (5) | 0.62 (7) |
| each weapon of a unit that comes down on somebody | 2.41 (39 looks) | 0.15 | | |
| a unit's own target | 0.91 (9 looks) | 0.63 (4) | | |
| bullets that home in | 0.46 | 0.49 | 0.05 | 0.07 |
| units that push each other (the lane collide) | 1.36 | 1.29 | 0.49 | 0.63 |
| menders, repair fields, point defense | 0.04 | 0.09 | 0.00 | 0.00 |

Of 100 looks for a target:

| | find nobody | nobody, as the last time | the same one as the last time |
|---|---|---|---|
| turrets in `hex` | 38 | 31 | 45 |
| turrets in `tower60` | 23 | 18 | 45 |
| units in `hex` | 66 | 51 | 11 |
| units' weapons in `hex` | 84 | | |
| units in `fight` | 3 | 1 | 23 |

- **With 16 teams a look asks 15 trees**, and most have nobody near. That is where the time went, not in what was found.
- **Turrets look in the same tick.** Each looks every 20 ticks, and those that came to the world together do so together ever after. That is upstream's timer. In `hex` one tick in twenty had
  300 looks more than the others.
- With two teams a turret, unit or homing bullet that looks for a target is 3 to 4 in 100 of a tick.

## Slices

1. `lane/targets-01-looks`: who is near is known before a tree is asked.
   - **`src/core/entities/Squares`** knows which teams have units or buildings in which part of the map, in squares of 64 and of 256. It may name a team that isn't there, and never leaves one out.
     Units are noted at the count of the teams with a margin of 16, and whatever moves a unit tells of it (`Squares.moved`): PosComp, VelComp, SyncComp, UnitComp. **Whoever writes a unit's `x`, `y` or
     `hitSize` anywhere else on a server has to call it too.**
   - **With five teams or more (`Teams.MANY`), trees of units are filled when somebody asks**, with every unit where it stood at the count. Java's tree goes by those places, and a node that splits
     looks again at those that it has. Up to 64 units of a team (`Teams.LISTED`) are gone through in their list instead (`TeamData.listed`). The list can't say who comes first, so two that are as
     good, or a bullet that meets two, go to the trees after all. So does whoever moved into the rectangle since the count, since Java's tree may miss them.
   - With fewer teams both trees are asked for anyway, and noting cost 2 in 100 more than it saved. There everything is as it was.
   - **What a turret found among the buildings is kept** (`BlockIndexer.kept`) until a change could alter it. The last 256 changes are held in numbers (`Squares.changed`, `holds`). An own building, one out of
     reach, one that is farther away or comes later in priority, and one that goes and wasn't the one found, alter nothing. Of two that are as near the tree's first is found, and any change may turn
     that around, so such an answer holds only until the next change. Not kept: with fog, with a limited map area, and for turrets with a `buildingFilter` of their own. A patch ends all (`forgetKept`).
   - `EntityCollisions` is the lanes collide's and bullets2's, so there is only one step in it (`listed`): whom a bullet meets comes from the lists if it is one at most. The branch
     `lane/bullets2-01-measure` merges with it, and with both `hex` takes 0.94 of the time that it takes with `bullets2` alone, with the same hash.
   - `closestEnemy` and `bestEnemy` ask how far a unit is first, and the rest only of one that would win.
   - `hex`, turrets' looks: 1.35 to 0.43 ms a tick, and the tick in which all look 28 to 9.6 ms.

   | `bench/pair`, by the means | first | `--swap 1` | the 99th tick of 100, ms |
   |---|---|---|---|
   | `hex` | 0.912 | 0.903 | 152 to 107, 156 to 107 |
   | `serpulo` | 0.998 | | |
   | `fight` | 1.003 | | |
   | `tower` | | 0.985 | |
   | `crowd`, 16 teams, 600 units, before the last change to `EntityCollisions` | 0.977 | 0.993 | |
   | `tower60`, likewise | 1.020, 1.015 | 1.002 | 43 to 40, 43 to 34, 44 to 39 |

   Before is `train/1224-p`. The machine's speed changed by two between runs, so a run's own two numbers are to be compared, and no others. By piece (three runs each, 62.5 against 63.2 ms) `tower60` is level.
   - **A client beside a large base** (`tools/bases/pair --client 1`, four runs): its game's update takes 0.80 to 0.88 of the time, some 1 ms less. Its turrets look for buildings too. A whole frame wasn't
     timed: `tools/frame/pair.sh` needs the sprites' images, and Maven had no `kotlin-gradle-plugin-idea-2.3.20.jar` for upstream's packer that day (404).

   - `Squares.spec` holds each look to a tree of its own that is filled as Java fills it, and a fight of 8 teams to the same one with every tree filled at once. 25 parts were broken one at a time (each
     `moved`, each tie, the edges, the log). 24 made it fail. The other one, the count that goes down when a building goes, only makes looks dearer.

## Found on the way

- Thrown away: noting units with two teams (`tower` 1.03 to 1.05), and a kept answer that ended with any building that came or went within 256 units. In a round of Hex PvP something always does.
- `tests/run core/core/NetClient Memory Teams`, in one process (or `Flight` of `lane/bullets2-01-measure` before `Teams`), fails three tests of `TeamsLate.spec` (`ItemModule:329`), and does so on `train/1224-p` too. Alone they pass.
- `Units.closestTarget` is called with no team (a bullet that heals homes in): a look for that has to name every team.

## Tried or weighed, and left out

- **Menders and point defense**: 0.04 ms of 84 in the worst scene. They look seldom.
- **Sharing a look among turrets side by side**: each has its own range and place, and what is left of turrets in `hex` is 1 in 100 of a tick.
- **`CommandAI`'s `nearbyCheck`** (0.27 ms in `hex`, 99 of 100 find nobody): it asks the tree of all units, which is filled for the pushing anyway.
- **A list of units in each square**, in place of the teams' lists: could make looks cheaper with two teams and hundreds of units. In `fight` all that it could touch is 1.3 ms of 38, and it would have to
  be noted in each tick.
- **Squares of units on a client**: in a server's game a client counts teams every ten ticks and fills few trees, and its units don't look.

## Next

Nothing in here is worth another pull request by the numbers above. What is left of looks in `hex` is the lane collide's and bullets2's, and units that choose among buildings (`AIController.target`, 0.6 ms
of 47). If a round with several hundred units in two teams becomes the scene that counts, the list of units in each square is the next thing to try.
