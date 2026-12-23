# Lane: production

See [LANES.md](../LANES.md). It owns `world/blocks/production` but the pumps, `world/blocks/heat`,
`world/blocks/environment` and `world/blocks/legacy`.

## Done

`lane/production-01-buildings`:

- The building classes, each in its block's module: `GenericCrafterBuild`, `AttributeCrafterBuild`, `HeatCrafterBuild`,
  `DrillBuild`, `BurstDrillBuild`, `BeamDrillBuild`, `WallCrafterBuild`, `SeparatorBuild`, `IncineratorBuild`,
  `ItemIncineratorBuild`, `HeatConductorBuild`, `HeatProducerBuild`, `LegacyCommandBuild`, `LegacyMechPadBuild` and
  `LegacyUnitFactoryBuild`. `SingleBlockProducerBuild` is defined once `BlockProducer` has a `BlockProducerBuild`.
- `BeamDrill.canPlaceOn`, `WallCrafter.getEfficiency` and `canPlaceOn`, `GenericCrafter.rotatedOutput`, and the filters
  of the two drills' `drillables` stat.
- `tools/extract/VectorsProduction.java`: 18 scenarios in small headless worlds, into
  `data/upstream/vectors/productionworld.json`. `tests/productionreplay.luau` replays them.

**Proven against Java:** where the blocks may stand, a wall's yield, and each class's own save bytes at each revision.

**Not proven yet: the updates.** They are translated line by line and read against the Java twice, but nothing has run
them. The vectors for them are there. `ProductionBuildings.spec` asserts that every scenario still stops at `Tile`'s
"not yet ported (Vars.world)", so it fails as soon as the world lane's tile writes land. Then:

1. Remove the "waits for the world lane" tests and `WAITING`, and call `replay.run(scenario)` for each scenario.
2. Remove `placed`, `linkedTilesAs` and `STATIC` from the replay: they stand in for the tile writes.
3. Fix what differs in the port. The expected values are Java's.

## Conventions and decisions

- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).
- `HeatCrafterBuild` and `IncineratorBuild` keep a field `heat`, since they have no `heat()` method. The heat blocks'
  is `heatField`.
- `BeamDrillBuild.facing` and `lasers` are Luau arrays from 1, and `facing` has holes: walk it by the block's size.
- A content build's `speedCurve` is the dump's table, so `BurstDrill`'s `applyCurve` reads the `PowIn` it names.
- The replay updates the buildings by position, once a tick, with no power graph. It sorts each `proximity` first, since
  Java's order there follows identity hashes. The Java output is the same from run to run.
- A `HeatCrafter` with no heat requirement never runs: Java's efficiency is NaN (`test-coldheat`).

## Next

1. The updates, as above, once the world lane's slice 2 is pushed.
2. `blocks/environment`: what isn't drawing or UI. The configs and editor paths of `CharacterOverlay`, `RuneOverlay`,
   `ColoredFloor`, `ColoredWall`, `TiledFloor` and `TiledWall`, `SteamVent`'s placement and checks, `StaticWall`'s large
   check, `RemoveOre` and `RemoveWall`, and the `minimapColor`s.
3. `LegacyBlock.removeSelf` over real tiles.

## Needs

- **world** (its slice 2): `Building`'s update, consumption, `getProgressIncrease`, `dump`, `offload`, `dumpLiquid`,
  `calculateHeat`, proximity, `sense`, `status` and `relativeTo`; `Tile`'s `setBlock`, `setFloor`, `setOverlay`, `remove`
  and `getLinkedTilesAs`; `Block.sumAttribute`.
- **power**: `Attribute.env` and `GameState.envAttrs` (both on `lane/power-01-buildings`).
- **payloads**: `BlockProducer.BlockProducerBuild`.
- **liquids**: `Conduit.ConduitBuild`, for `GenericCrafter.rotatedOutput`.
- **entities** or **view**: `Effect.at` and `Effect.shake`. A running drill calls `updateEffect.at` whether or not anyone
  sees it, so on a server it errors until `at` is ported. Upstream's does nothing there when headless.
- **arc** and **ui**: `Core.bundle` and the bars, for the stats' booster lines and the blocks' bars.
- **view**: Draw.

## Open problems

None.
