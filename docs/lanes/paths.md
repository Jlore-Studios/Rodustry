# Lane: paths

See [LANES.md](../LANES.md). What finding the way costs a server: the flow fields that waves walk by (`Pathfinder`), the ways of units under
orders (`ControlPathfinder`), and what both work out anew when a building is placed or falls. [pathfinding.md](pathfinding.md) has how they were
translated and why they are as they are.

## State

One pull request, `lane/paths-01-measure`: both pathfinders, their specs and `tools/paths`. Nothing else is planned: "Left out" says why.

The target was no tick with more than 2 ms of this work, with each unit on the same way in the same tick. On a live server, whose code is
native, sector 27 keeps it but for one or two ticks in a hundred, and the largest map in two of three. A big order does not, and can't be without another game: see "What sets the pace".

## Measuring

```sh
sh tools/before.sh origin/main                                        # the code before, in build/before
lune run tools/paths base --ticks 100 --as server --from build/before  # both in turn, a tick each, in one process
```

`--as none` interprets everything, as Studio does, and `--as server` compiles what a file asks for, as a live server does. The scenes: the
bench's (`hex` is 16 teams at the start of a round, whose units get their first orders, `serpulo` an order to 68 units across a map of 400 by 400),
`base` (sector 27, 100 units of both sides, a wall or a turret falls every 20 ticks), and any sector with its late waves (`planetaryTerminal`,
`geothermalStronghold`, `serpulo-54`). It ends with an error if the two worlds aren't the same.

Run it alone. The one that is asked for plays second, which costs it up to 2 in 100 of a whole tick (the same code on both sides: 1.002 and 0.981;
the old code played as the new one: 1.025 and 1.007). So a whole tick's figure is good to about 2 in 100, and that of finding ways to 1.

In Studio: `sh tools/before.sh origin/main && rojo build tools/paths/studio.project.json -o build/Paths.rbxl`, open that place, press Run, and the
output has both versions of `hex` and `serpulo`, in turns within one run. Not done yet: no one has run it there.

## Numbers

2026-12-24, three runs of each, before and now in turns, a container under Lune. Every world came out the same.

**On native code, as a live server has it** (ms a tick):

| scene | finding ways, mean | ticks with more than 2 ms of it | its longest tick | a whole tick |
|---|---|---|---|---|
| `base`, 100 ticks | 1.79 to 2.05, now 1.09 to 1.21 | 37, 22, 15, now 2, 1, 1 | 2.9 to 4.1, now 2.7 to 3.2 | no difference that shows |
| `planetaryTerminal`, 100 ticks | 2.02 to 2.28, now 1.34 to 1.51 | 67, 42, 41, now 32, 32, 37 | 5.0 to 6.6, now 3.6 to 4.7 | 0.99 to 1.00 |
| `hex`, 100 ticks | 1.87 to 1.97, now 1.25 to 1.35 | 11, 10, 10, now 6, 9, 6 | 32 to 35, now 25 to 27; the second 18 to 20, now 11 | 0.98 |
| `serpulo`, 45 ticks | 13.9 to 15.7, now 12.6 to 13.6 | 40, now 40 | 28 to 33, now 22 to 24 | 0.94 to 0.99 |

**Interpreted, as in Studio:**

| scene | finding ways, mean | its longest tick | a whole tick |
|---|---|---|---|
| `base`, 80 ticks | 6.4 to 9.4, now 4.2 to 5.9 | 10.8 to 13.0, now 6.9 to 7.4 | 0.97 to 0.99 |
| `planetaryTerminal`, 100 ticks | 8.4 to 10.0, now 5.5 to 6.7 | 18 to 28, now 11 to 18 | 0.96 |
| `hex`, 80 ticks | 5.9 to 9.2, now 3.0 to 4.4 | 84 to 138, now 41 to 71 | 0.92 to 0.96 |
| `serpulo`, 45 ticks | 55 to 76, now 44 to 55 | 102 to 177, now 100 to 110 | 0.85 to 0.89 |

**A full round of Hex PvP with 30 players** (`hex30`, native, one run of 80 ticks, on merge train 1224-q): its two longest ticks of finding ways are 17.8 and 14.9 ms, from
28.0 and 22.8, as it starts. After the first eight ticks none has 2 ms of it, before or now.

## What sets the pace

- **A flow field.** A pass takes up to `PathClock.maxSteps` = 5,000 tiles off each field's frontier, once a tick. In sector 27 the ground's field
  needs some 432,000 steps, 87 passes, and the legs' 1,667,000, 334 passes. What falls every 20 ticks starts them again, so both are
  always under way. Units walk by the field as it last was whole, so the count of steps decides in which tick they turn. It is part of the game.
- **An order.** An update takes `PathClock.maxSearch` = 20,000 steps: 1 for a node of the search, 200 for a cluster made, 400 for a request. That too decides
  in which tick a unit sets off. On native code the most it can do is about 100 clusters, 0.12 ms each, or 20,000 nodes, 0.75 µs each.
- Building something costs next to nothing at once. All of it is in the passes.

## What was done

- **`Pathfinder.updateFrontier`** looks at the four sides in turn, without a loop over them, and first asks whether a tile can be improved at all: none
  costs less than the least its kind of cost gives. `reached` is a tile's weight and the search that set it in one number, in place of two.
- **`ControlPathfinder.loadCluster`** knows a cluster by what its tiles hold, copied row by row, and by whether the team has anything there. The clusters
  of teams with nothing in one are all the same, which is most of them in Hex PvP.
- **What is known of clusters that are alike** (`Wiring`) is worked out once: what joins their portals, the edges for the search, and the node closest to a tile.
- **`floodCost`** finds the cheapest ways from a tile to all others of a cluster once, in place of a search to each portal. Upstream's search ends at the tile of the
  portal with the least cost and estimate together. The flood has the same tile's cost, unless two of these differ: then the search is asked (one in five in
  `hex`, nearly half in `serpulo`).
- **The two heaps** hold weight and place in one number. The order in which they give equal ones is `PathfindQueue`'s, as before.
- **`clusterChanged`** asks once for each destination, not for each unit, whether its field has the cluster.

## What holds it

What is kept is asked for by what it depends on, never dropped on an event, so it can't go stale without a wrong key. In `ControlPathfinder.spec`,
"what is kept of clusters that are alike is what upstream works out for each, for every team and cost" builds and breaks in three worlds and holds
portals, edges and the closest nodes to a plain copy of upstream's way. "a cluster that the edge of the world cuts off is not taken for a whole one" holds
one that ends sooner. Each of these breaks fails a test: a key without the portals, without the kind of cost or without the team, a flood of another cluster, a tie taken
for an answer, rows left of another cluster, edges of another place, and a request that stays marked as invalid.
`Pathfinder.spec` holds each step to upstream's, with tiles that change in the middle of a search.

## Left out

- **Fewer steps a tick, or spread over more.** Units would turn or set off in another tick, and every hash would change. It is what would bring a big order under
  2 ms, at the price of its units starting some eight times later.
- **Not working out a field nobody walks by.** Whether it is whole, and in which tick, depends on every step it took. One that is needed again would have to catch up
  on hundreds of passes in one tick.
- **Changing only the part of a field round a wall that fell.** The order of the frontier decides between ways of equal cost, so it would have to be kept for all tiles.
- **Doing clusters ahead, in quiet ticks.** It could take about 8 of the 12 ms off the first dozen ticks of the first big order of a game, for work that most games never
  need, and does nothing for the nodes, which are most of an order.
- **The heap in Lua tables** in place of buffers: a little faster interpreted, no faster native.
- **Parallel Luau.** It would need the tiles shared between actors and a fixed tick for each answer. Not tried.

## Next

Nothing. If the numbers of steps are ever chosen anew, for a game that needn't be the same as now, start at `PathClock`.
