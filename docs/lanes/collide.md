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

   26 parts of the new code were broken one at a time (an order, an edge, a count, a rounding). 25 made a spec fail. The other one, `endX` in `pass`, guards against a
   rounding by one unit in the last place, which no test here comes upon.

## What was found out

- On a server nearly every team's tree of units is asked in each tick, 15.7 of 16 in `hex`, so filling them late, as a client does, would save nothing there.
- The size of the grid's squares makes no difference that can be told from 32 to 64.
- A client in a server's game does next to nothing of this (`untouched` in PhysicsProcess): its units are moved by the server.

## Next

1. **A bullet asks the trees of all other teams once anybody is near it.** In `hex` that is 3.2 ms of a tick, 300 bullets and 15 trees each.
2. `Teams.updateTeamStats` goes over 256 teams, and puts each unit into its team's tree one by one: 0.85 ms in `fight`, 1.5 in `hex`.
