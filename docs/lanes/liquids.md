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

## Decisions

- `SolidPumpBuild` has two warmups, as in Java: its own field hides `PumpBuild`'s. Its own is `warmupField`, as in every
  building, so a probe or a processor that reads the field finds it. `PumpBuild`'s is `pumpWarmup`, which `warmup()` reads:
  it stays 0, as Java's does, and so does `totalProgress()`.
- `SolidPumpBuild.onProximityUpdate` calls `onProximityAdded` of its parent, as upstream does.
- In a parity world, place a block that dumps before its neighbours, by actions in one tick. Each neighbour then joins
  its `proximity` in the order placed. A map load, or a block placed last, orders it by Java's identity hashes.

## Next

1. When `WallBuild` lands (defense): run `conduit-kinds` and `liquid-mixing`, then `lune run tools/parity settle`. Both agreed
   with a stand-in wall in a local merge.
2. `liquid-reactions`, once a building's end is ported (`onDestroyed`, `splashLiquid`: world) and fireballs fly (bullets).
3. Drawing, on the view lane's `Draw` and `Drawf`.
4. The consumers' `build(Building, Table)`, on the ui lane's tables.
5. The liquid bars' contents, on `Core.bundle` and the ui lane's `Bar`.

## Needs

- **defense**: `WallBuild`.
- **world**, **bullets**: `Building.onDestroyed`, `splashLiquid` and `onDeconstructed`'s spill, and `Bullets.fireball` in flight.
- **view**: `Effect.at`, `Draw` and `Drawf`.
- **ui**: tables and `Bar`.

## Open problems

None.
