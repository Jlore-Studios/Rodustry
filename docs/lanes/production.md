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

`lane/production-04-drawing` (contains slice 3; `Draw`, `Core.atlas` and the sprite manifest came with `lane/view-03-sprites`):

- **What the lane's blocks draw is proven against Java**: every floor, overlay and wall (`drawBase`, `drawMain`,
  `drawOverlay`, `drawNonLayer`, the edges, autotiling and tiled squares, `load`, `icons`), the vents' `renderUpdate`,
  the drills', beam drills', wall crafters' and incinerators' `draw`, `drawPlace`, `drawPlanRegion` and
  `drawPlanConfig`, and `GenericCrafter.drawOverlay`. What a crafter's, separator's or heat block's drawer draws is the
  view lane's. `TileBitmask`'s loads came along, since floors and walls need them.
- `VectorsProduction.java`'s `Draws` writes `data/upstream/vectors/productiondraws.json` over upstream's own sprites (the
  view lane's `data/upstream/sprites.json`), and `tests/productiondraws.luau` replays it. `draws.of(name)` replays one
  block's tiles, for a spec about that block.
- `tools/extract/run.sh` replaces only `content` and `vectors` now. It used to delete the rest of `data/upstream`,
  `sprites.json` included.
- `Block.load`, `drawBase`, `drawPlace`, `drawPlaceText`, `drawPlan` and `drawPlanRegion`, `BuildingComp.draw` and
  `drawCracks`, and the `@Load` fields aren't ported. `STANDINS` in `tests/productiondraws.luau` takes their place in the
  tests. Take each off as its lane lands it.
- Mutating the drawing and loading: of 1,152 changes, about 1,050 are caught. The rest repeat a reset or a check, sit on
  an exact boundary, only matter to a client's redraws, or are `StaticWall.eq`'s and the scans', which
  `EnvironmentReplay.spec` holds to Java.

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

1. This lane's parity scenarios. In a trial merge of slice 3 with `lane/power-02-proofs`,
   `lane/distribution-03-storage` and `lane/liquids-02-buildings`, nine of the ten agreed with Java and the port needed no
   change: `drills`, `drills-beam`, `drills-burst`, `cliff-crushers`, `crafters-attribute`, `heat`, `heat-router`,
   `separators` and `incinerators`. Run `lune run tools/parity settle` on them once those three are in. `crafters` stops
   at `Puddles` (bullets).
2. "rotated output", once `ConduitBuild` is in: it passed whole in the same trial. Take it off `WAITING` in
   `ProductionBuildings.spec`. `lane/liquids-02-buildings` (pull request 75) edits that spec and `ProductionBlocks.spec`
   too, so whichever merges second does this.
3. `SingleBlockProducerBuild`, once `BlockProducerBuild` is in.
4. The bars, the booster stats' text, the editor's UI, `onPicked`, `createIcons` and what a client's `scan` redraws, as
   `ui`, `control` and `view` land what they need.

## Needs

- **distribution**: `ItemSourceBuild`, `ItemVoidBuild`, `LiquidSourceBuild`, `PowerSourceBuild` and `ConveyorBuild`, for the
  parity scenarios.
- **power**: `Logic.updateEntities` in the parity harness (`lane/power-02-proofs`).
- **bullets**: `Puddles`, for the `crafters` scenario.
- **payloads**: `BlockProducer.BlockProducerBuild`.
- **liquids**: `Conduit.ConduitBuild`, for `GenericCrafter.rotatedOutput`.
- **view** or **world**: `Block`'s and `BuildingComp`'s own drawing, `Block.load` with the fields upstream marks `@Load`
  (its generated `ContentRegions`), `MultiPacker`, and the floor renderer's batch, which must take `ColoredFloor`'s
  vertices of five numbers.
- **ui**: `Bar`, the editor's tables and `Vars.control`.

## Open problems

None.
