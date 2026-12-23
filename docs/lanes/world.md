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

- Slice 3 (`lane/world-03-construct`): `ConstructBlock.ConstructBuild` and its world calls, so `Build.beginPlace` and
  `beginBreak` run whole. `world-construct.json` holds 4,000 of Java's operations on construction sites.

- Slice 4 (`lane/world-04-indexer`): `Vars.initWorld()`, and the indexer, the teams' registries, the plans of destroyed
  blocks and the placement limits in both world replays.
- Slice 5 (`lane/world-05-units`): what `Build` and dying buildings waited on the bullets lane for. A building explodes,
  splashes and leaks; units stop a solid block. `world-ruin.json` is the third replay.

## Next

1. `BuildingTetherComp`, once the entities lane has a unit to despawn and the units lane `Call.unitDespawn`.
2. World's sectors and maps; the rest of the `world/blocks` root files, Block, ContentLoader and Vars.

## Decisions

- `Vars.initWorld()` makes the world, the wave spawner, the indexer and the pathfinder, which listen to `Events`. It is
  apart from `Vars.init()`, which specs call many times without a world. The next call of either drops the last one's
  listeners (`Events.collect`); one left over would index every building twice.
- `Vars.headless` is false by default, as Java's static is. A host or a spec without a renderer sets it, or a tile write
  errors "not yet ported (renderer)".
- Upstream collects a building's neighbors in an `ObjectSet` hashed by identity, whose order is arbitrary. The port keeps
  the order they were added in. `VectorsWorld.java` and the parity runner make Java do the same (`Tile.tileSet` too).
- What only tells `Vars.indexer` or `Vars.pathfinder` of a change is skipped while they are nil. `Vars.fogControl` errors
  when asked.
- `src/core/gen/Call.luau` runs a remote call's method here and sends nothing. `tileConfig` holds InputHandler's logic
  until InputHandler is ported.
- `ConstructBuild.construct(Unit, ...)` is `constructUnit`: a building class's `construct` is its constructor.
- `ConstructBlock.isVisibleTile` answers for `Vars.fogControl` while it is nil: without fog, everyone sees every tile.
- A server draws build sounds' pitches from `Mathf.rand`, as upstream's does, at most once every 32 ms of simulated time.
- An untagged array config value is an `int[]` or a `Point2[]` by its first element.
- A block's own `buildClass` field comes before its class's, for Java's anonymous subclasses.

## Needs

- `bullets`: Lightning and bullets that fly. Until then, what a charged or burning building's explosion set to run errors
  when it is due (`Damage`, `Bullets`), so `world-ruin.json` compares only when each is due.
- `game`: FogControl, and `Logic`'s constructor listeners. Until then a destroyed block leaves no plan in a real game;
  `tests/worldreplay.luau` stands in for two of them (`listenAsLogic`), which should go once `Logic` has them.
