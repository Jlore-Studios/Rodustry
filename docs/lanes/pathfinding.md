# Lane: pathfinding

See [LANES.md](../LANES.md). The lane's Java vectors come from `tools/extract/VectorsPathfinding.java`.

## Done

- Slice 1 (`lane/pathfinding-01-flowfield`): `PathfindQueue`, `Astar` and `Pathfinder` (flow fields), each held to
  Java's output on three small worlds, as loaded and after edits.

## Next

1. `BlockIndexer` and `WaveSpawner`.
2. `ControlPathfinder` (its four cost functions' vectors are already in `pathcosts.json`, under `control`) and
   `UnitGroup`.
3. `BaseRegistry`, `BaseBuilderAI`, the rest of `ItemUnitStance`, and a parity scenario with a wave walking to a core.
4. `Vars.init` making `spawner`, `indexer`, `pathfinder` and `controlPath`, in upstream's order. A second `Vars.init`
   in one process must not leave the first one's listeners behind.

## Decisions

- **Threads.** Upstream's two pathfinding threads are a pass of their loop at the end of each game update. A pass takes
  at most `PathClock.maxSteps` tiles off a field's frontier, in place of upstream's time limit, so the same game always
  gives the same fields. Change it there if a big map's updates get too long. A whole field of a 500x500 map takes
  about 0.14 s under Lune.
- **The clock.** `PathClock.ticks` counts the game's ticks (`Time.delta` each update). Upstream's milliseconds are read
  as 60 ticks a second.
- **An upstream race left out.** Upstream's pass can hit its time limit just as a frontier empties, and then never copies
  the finished weights. Whether it does depends on the clock. Here a pass only checks the limit while work is left.
- **Upstream's `nearSolid` never clears.** The listener that should clear it on the neighbors of a removed wall counts
  the wall itself, which is still there before the change. The port keeps that, and the vectors show it.

## Needs

- `world`: `Tile.nearby`, `setBlock`, `getLinkedTiles` and `solid` with buildings, the tile events, `World.beginMapLoad`
  and `endMapLoad`, `Building.status`, `checkSolid`, `hitSize`, `damaged`, `within` and `dst`. Until then the specs run on
  `tests/pathworlds.luau`, a stand-in to replace with the real calls.
- `entities`: `AvoidanceProcess.getAvoidance()` must return a buffer of i32 (4 bytes a tile, from tile 0), or nil.
- `game`: `SpawnGroup`, for `WaveSpawner`.
- `saves`: `Schematics`, for `BaseRegistry` and `BaseBuilderAI`.

## Open problems

None.
