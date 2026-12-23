# Lane: liquids

See [LANES.md](../LANES.md). It owns `world/blocks/liquid`, `Pump`, `SolidPump`, `Fracker` and `world/consumers`.

## Done

- Slice 1 (`lane/liquids-01-consumers`): every consumer's runtime side held to Java bit for bit.
  `tools/extract/VectorsLiquids.java` runs each upstream consumer on generated buildings (`efficiency`,
  `efficiencyMultiplier`, `update`, `trigger`, `requestedPower`, `apply`, `consumes`, `display`'s numbers, the order the
  multiplier is read in) and writes `liquids-consumers.json`; `ConsumerVectors.spec.luau` replays it. No difference
  turned up. The consumers with a `build(Building, Table)` stay partial for that method alone (Needs, `ui`).
  - Mutants that survive and are equivalent: dropping a rounding whose value the callee rounds again
    (`LiquidModule.remove`, the consumers' own `round`), a range that is a whole number (`ConsumeItemExplode`'s
    `size * 8 / 2`), and the double beside `0.00000001f`, which no float falls between.
  - Survivors that aren't equivalent, but that no case shows: some inner roundings of a product rounded again
    (`amount * edelta` before the multiplier in `update`, `1 - status` before the capacity) and those of
    `ConsumeItemExplode`'s chance. They follow the Java's float steps.
- Slice 2 (`lane/liquids-02-buildings`): `LiquidBuild`, `ConduitBuild`, `ArmoredConduitBuild`, `LiquidRouterBuild`,
  `LiquidJunctionBuild`, `PumpBuild`, `SolidPumpBuild` and `FrackerBuild`, whole but for drawing, and
  `Conduit.getReplacement`.
  - `LiquidBuildings.spec` holds each method to Java by float bits. What a method calls on `Building` is given and
    logged on both sides, so it needs nothing from the world lane.
  - Eight parity worlds: `conduit-kinds`, `liquid-routers`, `pump-floors`, `extractor-floors`, `liquid-reactions`,
    `liquid-mixing`, `conduit-leaks` and `liquid-bridges`. They check more than the api lane's `conduits`, `pumps`,
    `extractors`, `conduits-mix` and `bridge-conduits` do: every pump on every floor, starved extractors, dead ends and
    side entries.
  - Mutants that survive: `drawBool`'s argument (drawing), `+ 2` as `- 2` before a `% 4`, roundings of a constant no
    float falls between, `f32(size * 2)`, and a few single roundings that a later step rounds again.
- Slice 2 also seeds the rolls of `ConsumeItems.spec`'s `ConsumeItemExplode` case, which passed or failed by the order the
  specs ran in.

- Slice 3 (`lane/liquids-03-bridges`): `LiquidBridgeBuild`, held to Java by float bits, with no mutant left alive. The
  worlds ran for the first time, on the distribution lane's slice 3, the power lane's slice 2 (`Logic.updateEntities`)
  and the bullets lane's slice 2 (puddles). Every liquids world whose blocks are ported agrees with Java, `rand` included,
  the api lane's too. `moveLiquidForward` leaks into `Puddles`.
  One leak mutant survives: `deposit`'s `initial`, which only decides whether a ripple effect shows.

- Slice 4 (`lane/liquids-04-drawing`): what every liquid block, pump and extractor draws (`draw`, `drawCached`,
  `drawPlace`, `drawPlanRegion`, `load`, `icons`), and `Conduit.handlePlacementLine`.
  - `LiquidDraws.spec` replays `liquids-draws.json`: 610 buildings with the game's sprites, 160 plans, 80 searches of
    `QueryEachable`, 96 lines of conduits and 240 placed pumps. Each drawing ends with a sprite that shows the color,
    scale and layer it left.
  - Mutants that survive: roundings of a color that packs to 8 bits anyway or of text shown whole, a side of a loop or an
    offset that a `% 4` brings back, and `>` as `>=` or a double beside `0.001f`, which no amount falls between.
  - `tools/extract/VectorsLiquidsDraws.java` writes it, on `VectorsView`'s batch and renderer. It is a class of its own
    because Gradle gives each class a process, and the game `VectorsLiquids` starts goes on moving `Time.time` in its own.
  - It took what these blocks stop at elsewhere: `Autotiler`'s slices, `BuildingComp.drawCracks`, `Block.findPlan` with
    `InputHandler.QueryEachable`, and `Vars.iconSmall`.

- Slice 5 (`lane/liquids-04-techtree`): `SerpuloTechTree`, `ErekirTechTree`, `SectorPresets` and `SectorSubmissions`, which
  no lane had. The dump holds their 375 nodes and 95 presets, so each `load()` has `ContentData` build its own part.
  - `TechTrees.spec` builds both trees again with `TechTree`'s builders, given only what upstream's code gives them. That
    showed a cost multiplier that wasn't rounded as a float.
  - A node's objectives are `Objectives` now and its cost multipliers an `ObjectFloatMap`, shared by its tree. Both were
    plain tables that the content check couldn't tell apart. The check compares `shownPlanets` with the dump itself.
  - `TechNode` saves and reads what has been paid, and finds its name in the bundle. `getIcon` without an icon of its own
    waits for `TextureRegionDrawable` (`lane/arc-07-actions`).
- Slice 6 (`lane/liquids-05-schematics`): `Schematic`, `Schematics` and `Loadouts`, on `lane/saves-04-jsonio`'s `JsonIO`.
  - `Schematics.spec` replays `liquids-schematics.json`: 60 schematics written to Java's exact text and read back, 150
    turns, 90 lists of plans, 42 old or broken files, 30 worlds taken from, 60 placed in, and 62 steps of a folder's life.
    Mutants that survive are equivalent: buffer sizes, roundings of whole numbers, and `>= 0` of a direction of 1 or -1.
  - Two bugs outside the lane showed up. `BuildPlan.pointConfig` passed over an array of points that says its type, as
    one read from a save does, and a power node with no links had a config that couldn't be written.
  - A game's host sets `Vars.schematicDirectory`, `Vars.tmpDirectory` and `Vars.schematics`, then calls its `load()`.
  - The worlds hold no turret: one makes its `BlockUnit` as it is built, which waits for the units lane.
- Slice 7 (`lane/liquids-06-services`, on `train/1223-0535`): `mindustry/service` (`Achievement`, `GameService`, `SStat`),
  `FileTree`, `PerfCounter`, `Version`, and `Universe`'s loadouts, so `Schematics.placeLaunchLoadout` runs.
  - `Service.spec` replays 14 lives of a service from `liquids-services.json`: what it finds as it is made, then 130 things
    that happen in worlds, one after another, each with the calls it makes, the stats waiting and what has been built.
  - `Version.luau` and `Version.spec` are the mod lane's (`lane/mod-06-server`). `VersionVectors.spec` holds them to Java,
    which took one fix: `combined()` prints a build below -1 as the number it is.
  - `Sounds`, `SoundData` and `Musics` are copies of `lane/systems-05-sounds`' files.
  - `PerfCounter` measures with `Time.nanos()`, which stands still within a frame. A host with a real clock gives it to
    `setClock`.
  - `tools/extract/VectorsLiquidsServices.java` fires events at the service's listeners alone, by swapping `Events`' map.

## Decisions

- `SolidPumpBuild` has two warmups, as in Java: its own field hides `PumpBuild`'s. Its own is `warmupField`, as in every
  building, so a probe or a processor that reads the field finds it. `PumpBuild`'s is `pumpWarmup`, which `warmup()` reads:
  it stays 0, as Java's does, and so does `totalProgress()`.
- `SolidPumpBuild.onProximityUpdate` calls `onProximityAdded` of its parent, as upstream does.
- In a parity world, place a block that dumps before its neighbours, by actions in one tick. Each neighbour then joins
  its `proximity` in the order placed. A map load, or a block placed last, orders it by Java's identity hashes.

## Next

1. `core/Control` and what is left of `core/Renderer`'s plain logic, on `lane/liquids-07-control`.
2. `Schematics`' previews (`savePreview`, `getPreview`, `getBuffer`): `lane/pathfinding-07-schematics` has a `FrameBuffer`.
3. `SoundControl.findMusic` and `ContentParser` call `FileTree` once `lane/systems-05-sounds` is in `main`: both error for it.
4. `liquid-reactions`, the last liquids world pending: see its `pending`.
5. The consumers' `build(Building, Table)`, on the ui lane's tables.
6. The liquid bars' contents, on `Core.bundle` and the ui lane's `Bar`.

## Needs

- **bullets**: `Bullets.fireball` in flight, for `liquid-reactions`.
- **view**, **power**: fonts for `Block.drawPlaceText` and the nodes' lasers for `Block.drawPotentialLinks`. A pump's
  `drawPlace` reaches both, and they error until then. `BuildingComp.drawLight`, for a pump's own light.
- **ui**: tables and `Bar`.
- **world**: planet generators. `Universe.getLastLoadout` errors for a sector until its planet has a ported one.
- **entities**: a player's team is a field (`player.team`, docs/ENTITY_COMPONENTS.md), but about 20 places in other lanes'
  files still call `player:team()`: `Block`, `Teams`, `FogControl`, `Placement`, `UnitType` and some drawings.

## Open problems

None.
