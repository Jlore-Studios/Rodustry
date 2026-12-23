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
  - Eight parity worlds, all pending: `conduit-kinds`, `liquid-routers`, `pump-floors`, `extractor-floors`,
    `liquid-reactions`, `liquid-mixing`, `conduit-leaks` and `liquid-bridges`. They check more than the api lane's
    `conduits`, `pumps`, `extractors`, `conduits-mix` and `bridge-conduits` do: every pump on every floor, starved
    extractors, dead ends and side entries. **None runs yet on `main`** (Needs).
  - All but `liquid-reactions` agreed with Java, `rand` included, in a local merge that was never pushed: the world lane's
    slice 2, `lane/distribution-03-storage`, `lane/bullets-02-damage`, the harness headless, `Logic` updating the
    entity groups (`Groups.updatePooling()` first, or only `rand` differs) and leaks calling `Puddles.deposit`.
    `liquid-reactions` also needs `onDestroyed`, `splashLiquid` and flying fireballs; `liquid-mixing` stops before that.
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

1. Slice 3: `LiquidBridgeBuild`, on the distribution lane's `ItemBridgeBuild` (`lane/distribution-03-storage`, complete
   but not on `main`). It is written: commit 2f5797e has it as `docs/lanes/liquids-bridge.patch`.
2. When the pieces under Needs land: run the parity worlds, fix what differs, and `lune run tools/parity settle`.
3. Drawing, on the view lane's `Draw` and `Drawf`.
4. The consumers' `build(Building, Table)`, on the ui lane's tables.
5. The liquid bars' contents, on `Core.bundle` and the ui lane's `Bar`.

## Needs

- **distribution**: `lane/distribution-03-storage` on `main`: `ItemBridgeBuild`, `Autotiler.buildBlending`, the liquid,
  item and power sources, and a `Building.recache` that does nothing headless. `ProductionBuildings.spec`'s "rotated
  output" runs whole with it; checked on a local merge.
- **game**: `Logic.updateEntities`. No world's buildings update without it.
- **api**: the parity harness headless, as `ParityRun` is.
- **entities, bullets**: `Puddles.deposit` for conduits that leak, and fires.
- **view**: `Effect.at`, `Draw` and `Drawf`.
- **ui**: tables and `Bar`.

## Open problems

None.
