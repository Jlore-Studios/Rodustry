# Lane: pathfinding

See [LANES.md](../LANES.md). The lane's Java vectors come from `tools/extract/VectorsPathfinding.java`.

## Done

- Slice 1 (`lane/pathfinding-01-flowfield`): `PathfindQueue`, `Astar` and `Pathfinder` (flow fields), each held to
  Java's output on three small worlds, as loaded and after edits.
- Slice 2 (`lane/pathfinding-02-indexer`, stacked on slice 1 and on `lane/game-01-rules`): `BlockIndexer` and
  `WaveSpawner`, held to everything Java's hold and answer over runs of operations on a world. The specs of slice 1 now
  run on them. `SteamVent`'s tests of which tile is a vent's center came along.

## Next

1. `ControlPathfinder` (its four cost functions' vectors are already in `pathcosts.json`, under `control`) and
   `UnitGroup`.
2. When the lanes below have landed: `BlockIndexer`'s `PrebuildAI.sortPlans`, `WaveSpawner`'s `Damage.damage`.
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

- **Wall ores stay indexed.** Upstream never drops a wall ore from `BlockIndexer` when its wall goes: `Tile.wallDrop`
  is null by then. `findClosestWallOre` skips such a tile, and looks no further in its quadrant. The port does the same.

## Needs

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
