# Lane: collide

See [LANES.md](../LANES.md). Units that push each other, units and tiles, bullets and units: `src/core/async/PhysicsProcess`, `BodyGrid`,
`src/core/entities/EntityCollisions`, and the quad trees that are made anew in each tick. [fights.md](fights.md) is what was done before.

## The target

As many bodies looked at as touch. On 2026-12-24, with `train/1224-n`, a tick on a server, by the bench's worlds:

| | `fight` | `tower` | `hex` | `serpulo` |
|---|---|---|---|---|
| bodies | 133 | 47 | 205 | 294 |
| bodies looked at, in the tree | 1,854 | 864 | 1,568 | 2,023 |
| boxes that overlap, each pair twice | 173 | 156 | 90 | 80 |
| **pairs that touch** | **70** | **64** | **28** | **26** |
| bodies that stood still | 4 | 3 | 100 | 24 |
| who touches somebody and has another one near, so that the order counts | 18 | 22 | 5 | 5 |
| real moves against tiles | 158 | 86 | | |

## Measuring

```sh
. tools/env.sh && sh tools/before.sh origin/main
lune run bench/pair build/before fight --ticks 80      # tower, hex and serpulo too; --swap 1 for every second run
lune run tests/run BodyGrid PhysicsProcess EntityCollisions
```

`fight` differs by 3 in 100 from run to run, so take three.

## Slices

1. `lane/collide-01-measure`: bodies are in a grid that is kept, and a free move goes at once.
   - **`BodyGrid`** takes the place of the tree that each layer made in each tick. A body changes its square when it leaves it. What a push does goes by the order
     of the pushes, so the grid names the same bodies as Java's tree in the same order. The file's header says how that is known without a tree: where a box is
     among the tree's nodes comes from a few bit operations, and how many are in each node is counted as bodies move. It is asked for only when two
     or more are near somebody who is touched. `BodyGrid.spec` asks a real tree the same questions, thousands of them.
   - It also has the tree's fault: a body that was pushed out of its node in the same step isn't always found. That is upstream's game.
   - **`EntityCollisions.move`** goes through a move in steps, each of which looks at the tiles around. 98 of 100 moves in `fight` meet nothing solid, 90 in `tower`.
     So it first looks at the one to six tiles on the whole way, and if they are free it goes there, rounding as the steps do.
   - Who wasn't pushed isn't moved by 0.
   - ms a tick, interpreted: `PhysicsProcess.begin` 1.63 to 0.92 in `fight` and 0.62 to 0.41 in `tower`, `EntityCollisions.move` 1.19 to 0.60 and 0.46 to 0.26.

   | `bench/pair`, by the middle ratio | |
   |---|---|
   | `fight`, three runs | 0.928, 0.941, 0.957 |
   | `tower`, three runs | 0.966, 0.913, 0.925 |
   | `serpulo`, two runs | 0.931, 0.960 |
   | `hex`, one run | 0.959 |

   In the lane crowds' fight (`bench/crowd.luau`), one run each: a tick with 300 units 35.0 to 32.2 ms, with 800 units **88.4 to 80.4**. `PhysicsProcess.begin` 9.57 to 4.46 there.

   27 parts of the new code were broken one at a time (an order, an edge, a count, a rounding). 26 made a spec fail. The other one, `endX` in `pass`, guards against a
   rounding by one unit in the last place, which no test here comes upon.

## What was found out

- The size of the grid's squares makes no difference that can be told from 32 to 64.
- A client in a server's game does next to nothing of this (`untouched` in PhysicsProcess): its units are moved by the server.
- **A probe can make up a gain.** `EntityCollisions` knows bullets by their very `getCollisions`, so a clock around that function has every bullet ask every team, and `hex` seemed to spend 3.9 ms there. It was
  1.2. Put the clock around the whole pass (`collideEntityGroup`).

## Tried and left out

- **A bullet asks only the trees of the teams beside it, `QuadTree.split` and `insert` in place, and a unit counted without calls** (`lane/collide-02-bullets`). `hex` took 0.951, 0.958 and 0.948 of the time by the middle ratio and 0.974
  by the means, `fight` 1.002 and 0.981, `tower` 1.029 and 0.945. The lane targets has done the same for bullets and turrets at once (`Squares`), and fills most trees not at all, so it was left to that. The branch's `split` and
  `insert` can be taken by themselves: putting the units of `hex` into their trees went from 0.92 to 0.38 ms a tick, when all of them were still filled.
- **What is left of `PhysicsProcess.begin`** at 800 units, 3.9 ms of 80: 1.3 for the questions, 0.3 to fill the grid, 0.5 to move the 200 that were pushed, 0.4 for the pushes, 1.4 to ask each unit whether it is there and in
  which layer. Half of the last could go, which is under 1 in 100.
- **Noting where all units and bullets are for a late tree** (`updatePhysics`, `LateTree`): 0.6 ms in `fight` and 1.2 in `hex` then. `lastX` and `lastY` have the same places, but not of what its pool made anew since. Looked at, not tried.
- **Avoidance**: 0.23 ms in `fight`, nothing in the others.
- **A client.** By function, in `tools/play/fight.txt` on 2026-12-24, 23.7 ms a frame: legs 0.55, trees of units filled when asked 0.32, mechs that walk 0.31, bullets that hit 0.24, pushing 0.16, noting places 0.14.
  That is 7 in 100 together, and no one thing in it can give 3.

## Next

Nothing that is known to be worth it. On `main` of 2026-12-25 `begin` is 6 in 100 of a tick in `fight`, 10 in `tower`, 4 in `hex` and 6 with 800 units, and what it does is mostly needed. A tank that rolls over blocks
(`TankComp`) and very many units on legs were not measured, as no scene has them.
