# Lane: pathfinding

See [LANES.md](../LANES.md). The lane's Java vectors come from `tools/extract/VectorsPathfinding.java`.

## Done

- Slice 1 (`lane/pathfinding-01-flowfield`): `PathfindQueue`, `Astar` and `Pathfinder` (flow fields), each held to
  Java's output on three small worlds, as loaded and after edits.
- Slice 2 (`lane/pathfinding-02-indexer`, stacked on slice 1 and on `lane/game-01-rules`): `BlockIndexer` and
  `WaveSpawner`, held to everything Java's hold and answer over runs of operations on a world. The specs of slice 1 now
  run on them.
- Slice 3 (`lane/pathfinding-03-control`, stacked on slice 2): `ControlPathfinder`, held to Java's clusters, rays and
  every step of 33 units crossing four worlds that change as they go, and `UnitGroup`, held to Java's places to the
  bit. Left out: the overlay `showDebug` draws, which needs `Drawf.text`.

## Next

1. When the lanes below have landed: `BlockIndexer`'s `PrebuildAI.sortPlans`, `WaveSpawner`'s `Damage.damage`.
2. `BaseRegistry`, `BaseBuilderAI`, the rest of `ItemUnitStance`, and a parity scenario with a wave walking to a core.
3. `Vars.init` making `spawner`, `indexer`, `pathfinder` and `controlPath`, in upstream's order. A second `Vars.init`
   in one process must not leave the first one's listeners behind.

## Decisions

- **Threads.** Upstream's two pathfinding threads are a pass of their loop at the end of each game update. A pass takes
  at most `PathClock.maxSteps` tiles off a field's frontier, in place of upstream's time limit, so the same game always
  gives the same fields. Change it there if a big map's updates get too long. A whole field of a 500x500 map takes
  about 0.14 s under Lune.
- **The clock.** `PathClock.ticks` counts the game's ticks (`Time.delta` each update). Upstream's milliseconds are read
  as 60 ticks a second.
- **`vars()` keeps `Vars`.** A `require` on every call took most of the time: keeping the module made a path query 8
  times faster and cluster building 5 times. Any lane's hot path can gain the same way.
- **What a command costs.** On a 300x300 map under Lune: about 50 ms for the first path across it, 25 ms for the next to
  another place (most of it the flow field, which `PathClock.maxSteps` spreads over passes), 0.2 ms for a unit to ask
  where to go as it enters a tile.
- **An upstream race left out.** Upstream's pass can hit its time limit just as a frontier empties, and then never copies
  the finished weights. Whether it does depends on the clock. Here a pass only checks the limit while work is left.
- **Upstream's `nearSolid` never clears.** The listener that should clear it on the neighbors of a removed wall counts
  the wall itself, which is still there before the change. The port keeps that, and the vectors show it.
- **Wall ores stay indexed.** Upstream never drops a wall ore from `BlockIndexer` when its wall goes: `Tile.wallDrop`
  is null by then. `findClosestWallOre` skips such a tile, and looks no further in its quadrant. The port does the same.
- **Which field a request falls back on.** When an invalid field goes, upstream gives it to every request for the same
  tile as the old field to follow, another team's and another cost's too, and the last one wins. The order is that of a
  set that hashes requests by identity, so Java's own differs. Here it is the order they were found invalid in.
- **What the mutation check leaves.** Two changes to `getPathPosition` that no test sees: skipping its case for a unit
  on its destination's tile (the walls that stop the direct ray stop the search's first step too), and calling a step
  of 3 in a field flat.

## Needs

- `units`: nothing from here is in the way of `UnitType.initPathType` now: both pathfinders and their cost functions are
  in. `pathCost` is a function of `ControlPathfinder.costTypes`, and `pathCostId` its index there.
- `view`: `Drawf.text`, for `ControlPathfinder`'s debug overlay.
- `world`: `Tile.nearby`, `setBlock`, `getLinkedTiles` and `solid` with buildings, the tile events, `World.beginMapLoad`
  and `endMapLoad`, `Building.status`, `checkSolid`, `hitSize`, `damaged`, `within` and `dst`. Until then the specs run on
  `tests/pathworlds.luau`, a stand-in to replace with the real calls.
- `entities`: `AvoidanceProcess.getAvoidance()` must return a buffer of i32 (4 bytes a tile, from tile 0), or nil.
- `ai`: `PrebuildAI.sortPlans` (on `lane/ai-01-controllers`), for `BlockIndexer`.
- `bullets`: `Damage.damage(team, x, y, radius, damage, complete)`, for `WaveSpawner.doShockwave`. Until it lands,
  `spawnEnemies` errors on a map with ground spawns.
- `saves`: `Schematics`, for `BaseRegistry` and `BaseBuilderAI`.

## Open problems

None.
