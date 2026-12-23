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
- `tools/extract/VectorsProduction.java`: scenarios in small headless worlds, into
  `data/upstream/vectors/productionworld.json`. `tests/productionreplay.luau` replays them.

`lane/production-02-environment` (contains slice 1):

- `blocks/environment`: everything but the drawing, the editor's UI and `onPicked`. `SteamVent`'s checks, the placement
  rules, the configs, `minimapColor`s, autotiling and blending rules, `StaticWall.eq`, `ColoredFloor.sample`, and the
  squares `TiledFloor` and `TiledWall` scan, with their packed data.
- Proven by `EnvironmentReplay.spec` against `data/upstream/vectors/environment.json`, a map `VectorsProduction.java`
  makes.
- Fixed: `OreBlock.instanceOf` was `Floor`'s, so every floor counted as an ore.

`lane/production-03-updates` (contains the train `train/1223-0325`, pull request 80, for the world lane's slice 2):

- **The buildings' updates are proven against Java.** 20 of the 21 scenarios replay whole on the real `Building` and
  tiles: every sample's fields and save bytes, each effect and sound, and the random state. The port needed no change.
  "rotated output" waits for `ConduitBuild`, and `ProductionBuildings.spec` fails once it gets further.
- New scenarios: "full" (nowhere to put things, a beam's first and last tiles), "boosted", and "removals"
  (`LegacyBlock.removeSelf`, `RemoveWall.placeEnded`, `RemoveOre.placeEnded`). `LegacyBlock` and `LegacyUnitFactory` are
  `tested`.
- Mutating the building classes: of 415 changes to logic, about 375 are caught. The survivors are starting values
  that are overwritten before anything reads them, guards that another check repeats (a full building's efficiency is
  already 0), and exact boundaries no case lands on (`heat` at 0.5). Of 94 dropped roundings, 64 survive, most of them
  because the result is rounded again. They follow the Java's float steps.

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

1. This lane's parity scenarios: `drills`, `drills-beam`, `drills-burst`, `cliff-crushers`, `crafters`,
   `crafters-attribute`, `heat`, `heat-router`, `separators` and `incinerators`. Each stops at a sandbox source, a
   conveyor or a conduit. Run `lune run tools/parity settle` on them once those are in.
2. "rotated output", once `ConduitBuild` is in: take it off `WAITING` in `ProductionBuildings.spec`.
3. `SingleBlockProducerBuild`, once `BlockProducerBuild` is in.
4. The drawing, the bars and the bundle text, as `view`, `ui` and `arc` land them.

## Needs

- **distribution**: `ItemSourceBuild`, `ItemVoidBuild`, `LiquidSourceBuild`, `PowerSourceBuild` and `ConveyorBuild`, for the
  parity scenarios.
- **payloads**: `BlockProducer.BlockProducerBuild`.
- **liquids**: `Conduit.ConduitBuild`, for `GenericCrafter.rotatedOutput`.
- **view**: `Effect.at` and `Effect.shake` where there is a renderer. Headless, they do nothing, as upstream's do.
- **arc** and **ui**: `Core.bundle` and the bars, for the stats' booster lines and the blocks' bars.
- **view**: Draw.

## Open problems

- For **liquids**, which owns `world/consumers`: `ConsumeItems.spec`'s `ConsumeItemExplode` case says the chance is
  "clamped to 1", but blast compound's 1.2 less the threshold of 0.5 makes it 0.7. The roll comes from the shared
  `Mathf.rand`, so the case passes or fails with the specs that ran before it. It passes in CI's order today. It fails
  the same way without this lane's slice 2.
