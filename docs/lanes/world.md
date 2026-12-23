# Lane: world

See [LANES.md](../LANES.md). The rules for a block's building class are in
[ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).

## Done

- Slice 1 (`lane/world-01-building`): how a block's building class is defined and made (`buildClass`, `construct`,
  `Building.instanceOf`, `BuildClasses`), `timerField`, and calls that reach a subclass's override in the methods
  BuildingComp already had.

- Slice 2 (`lane/world-02-building-behavior`): Building's behavior, Tile's writes (`setBlock`, `setFloor`, `setOverlay`,
  `remove`, their events and the `@Remote` statics), World's map load, `Block.sumAttribute` and `percentSolid`, and the
  local `gen/Call`. `tests/worldreplay.luau` replays `VectorsWorld.java`'s 4,000 random operations, and the production
  lane's worlds run whole.

## Next

1. `ConstructBlock.ConstructBuild`, `constructFinish`, `deconstructFinish`, `constructed`. `Build.beginPlace` and
   `beginBreak` now stop at `ConstructBuild`.
2. World's sectors and maps; `BuildingTetherComp`; the rest of the `world/blocks` root files, Block, ContentLoader and
   Vars.

## Decisions

- `Vars.headless` is false by default, as Java's static is. A host or a spec without a renderer sets it, or a tile write
  errors "not yet ported (renderer)".
- Upstream collects a building's neighbors in an `ObjectSet` hashed by identity, whose order is arbitrary. The port keeps
  the order they were added in, as the parity harness makes Java do. Vectors without that harness sort `proximity` by
  position on both sides first.
- What only tells `Vars.indexer` or `Vars.pathfinder` of a change is skipped while they are nil. `Vars.fogControl` errors
  when asked.
- `src/core/gen/Call.luau` runs a remote call's method here and sends nothing. `tileConfig` holds InputHandler's logic
  until InputHandler is ported.
- An untagged array config value is an `int[]` or a `Point2[]` by its first element.
- A block's own `buildClass` field comes before its class's, for Java's anonymous subclasses.

## Needs

- `bullets`: `Damage.dynamicExplosion` (until then a dying building errors in `onDestroyed`), Puddles, Units.
- `power`: `PowerNode.getNodeLinks`, which `placed()` calls for a block with power.
- `pathfinding`: BlockIndexer. `game`: FogControl. `liquids`: Conduit's building.
