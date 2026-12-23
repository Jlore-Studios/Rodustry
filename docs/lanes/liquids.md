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
  - Six parity worlds, all pending: `conduits`, `liquid-routers`, `pumps`, `extractors`, `liquid-reactions` and
    `conduit-leaks`. **These haven't run in the port.** They wait for tiles and `Building`'s bodies.
  - Mutants that survive: `drawBool`'s argument (drawing), `+ 2` as `- 2` before a `% 4`, roundings of a constant no
    float falls between, `f32(size * 2)`, and a few single roundings that a later step rounds again.
- Slice 2 also seeds the rolls of `ConsumeItems.spec`'s `ConsumeItemExplode` case, which passed or failed by the order the
  specs ran in.

## Decisions

- `SolidPumpBuild` has two warmups, as in Java: its own `warmup` field hides `PumpBuild`'s. Here the first is
  `solidWarmup` and the second `warmupField`. `warmup()` and `totalProgress()` read `PumpBuild`'s, so they stay 0. A
  parity probe or the logic lane that asks for the field `warmup` of a solid pump wants `solidWarmup`.
- `SolidPumpBuild.onProximityUpdate` calls `onProximityAdded` of its parent, as upstream does.
- In a parity world, place a block that dumps before its neighbours, by actions in one tick. Each neighbour then joins
  its `proximity` in the order placed. A map load, or a block placed last, orders it by Java's identity hashes.

## Next

1. `LiquidBridgeBuild` and its parity world (`liquid-bridges`), once `lane/distribution-02-bridges` is green. It extends
   that lane's `ItemBridgeBuild`.
2. When the world lane's `Building` lands: run the parity worlds, fix what differs, `lune run tools/parity settle`, and
   take the stand-in `onProximityUpdate` out of `LiquidBuildings.spec` (it goes unused by itself).
3. Drawing, on the view lane's `Draw` and `Drawf`.
4. The consumers' `build(Building, Table)`, on the ui lane's tables.
5. The liquid bars' contents, on `Core.bundle` and the ui lane's `Bar`.

## Needs

- **world** (its slice 2): `Tile`'s writes, `Building`'s update, proximity, `dumpLiquid`, `moveLiquid`,
  `moveLiquidForward`, `relativeTo`, `nearby`, `front`, `back`, `timer`, `sleep` and `noSleep`.
- **distribution**: `ItemBridgeBuild` and `Autotiler.buildBlending`.
- **power**: `GameState.envAttrs`, which `Attribute.env()` reads, and the power graph for the powered pumps.
- **entities**: `Puddles.deposit`, for conduits that leak.
- **view**: `Effect.at`, `Draw` and `Drawf`.
- **ui**: tables and `Bar`.

## Open problems

None.
