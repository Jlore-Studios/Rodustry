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

**The updates match Java in a trial, but not yet on a branch.** On 2026-12-23, 17 of the 18 scenarios replayed whole, to
the bit, with no change to the port. The trial was a scratch merge of `lane/world-02-building-behavior` at 5b5cf47 (a WIP
commit), `lane/liquids-01-consumers`, and the power lane's fix to `Block.asConsumer`, with stand-ins for
`Block.sumAttribute` and `Effect.shake`. The 18th, "rotated output", needs `ConduitBuild`. On this lane's branches
`ProductionBuildings.spec` still asserts that every scenario stops at `Tile`'s "not yet ported (Vars.world)", so it fails
as soon as the world lane's tile writes land. Then:

1. Remove the "waits for the world lane" tests and `WAITING`, and call `replay.run(scenario)` for each scenario.
2. Remove `placed`, `linkedTilesAs` and `STATIC` from the replay: they stand in for the tile writes.
3. If a scenario differs, look at what it merged with first. Never change the expected values: they are Java's.

`lane/production-02-environment` (contains slice 1):

- `blocks/environment`: everything but the drawing, the editor's UI and `onPicked`. `SteamVent`'s checks, the placement
  rules, the configs, `minimapColor`s, autotiling and blending rules, `StaticWall.eq`, `ColoredFloor.sample`, and the
  squares `TiledFloor` and `TiledWall` scan, with their packed data.
- Proven by `EnvironmentReplay.spec` against `data/upstream/vectors/environment.json`, a map `VectorsProduction.java`
  makes. Its tiles have a stand-in for `Tile.nearby`. Remove it once the world lane's lands.
- Only `RemoveWall.placeEnded` and `RemoveOre.placeEnded` aren't proven. They write tiles.
- Fixed: `OreBlock.instanceOf` was `Floor`'s, so every floor counted as an ore.

## Conventions and decisions

- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).
- `HeatCrafterBuild` and `IncineratorBuild` keep a field `heat`, since they have no `heat()` method. The heat blocks'
  is `heatField`.
- `BeamDrillBuild.facing` and `lasers` are Luau arrays from 1, and `facing` has holes: walk it by the block's size.
- A content build's `speedCurve` is the dump's table, so `BurstDrill`'s `applyCurve` reads the `PowIn` it names.
- The replay updates the buildings by position, once a tick, with no power graph. It sorts each `proximity` first, since
  Java's order there follows identity hashes. The Java output is the same from run to run.
- `CharOverlayData` and `TiledState`, which upstream's annotation processor generates, live in the module that declares
  their struct: `CharacterOverlay` and `TiledFloor`.
- `RuneOverlay.editorPicked` keeps a `Byte` in Java, which `placeEnded` then ignores, as it takes only an `Integer`. The
  port keeps it as `{ byte = n }`, so it is ignored too.
- A scenario starts with an infinite `Time.update()`, in Java and in the replay: that is what sets `Time`'s private clock
  back to 0. Without it the buildings' timers depended on which scenarios ran before.
- A `HeatCrafter` with no heat requirement never runs: Java's efficiency is NaN (`test-coldheat`).

## Next

1. The updates, as above, once the world lane's slice 2 is pushed.
2. `RemoveWall.placeEnded` and `RemoveOre.placeEnded` against Java, once tiles can be written.
3. `LegacyBlock.removeSelf` over real tiles.

## Needs

- **world** (its slice 2): `Building`'s update, consumption, `getProgressIncrease`, `dump`, `offload`, `dumpLiquid`,
  `calculateHeat`, proximity, `sense`, `status` and `relativeTo`; `Tile`'s `setBlock`, `setFloor`, `setOverlay`, `remove`,
  `nearby` and `getLinkedTilesAs`; `Block.sumAttribute`.
- **power**: `Consume.one` and the hunk in `Block.asConsumer` that puts it back (on `lane/power-01-buildings`). Without it
  every consumer from the content dump keeps a `$lambda` marker as its `multiplier`, and errors when its block runs.
- **power** or **game**: `Attribute.env` and `GameState.envAttrs` (on `lane/power-01-buildings` and `lane/game-01-rules`,
  which `lane/world-02-building-behavior` contains).
- **payloads**: `BlockProducer.BlockProducerBuild`.
- **liquids**: `Conduit.ConduitBuild`, for `GenericCrafter.rotatedOutput`.
- **entities** or **view**: `Effect.at` and `Effect.shake`. A running drill calls `updateEffect.at` whether or not anyone
  sees it, so on a server it errors until `at` is ported. Upstream's does nothing there when headless.
- **arc** and **ui**: `Core.bundle` and the bars, for the stats' booster lines and the blocks' bars.
- **view**: Draw.

## Open problems

- For **liquids**, which owns `world/consumers`: `ConsumeItems.spec`'s `ConsumeItemExplode` case says the chance is
  "clamped to 1", but blast compound's 1.2 less the threshold of 0.5 makes it 0.7. The roll comes from the shared
  `Mathf.rand`, so the case passes or fails with the specs that ran before it. It passes in CI's order today. It fails
  the same way without this lane's slice 2.
