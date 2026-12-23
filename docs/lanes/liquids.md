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

## Next

1. The buildings of `LiquidBlock`, `Conduit`, `ArmoredConduit`, `LiquidRouter`, `LiquidJunction`, `LiquidBridge`, `Pump`,
   `SolidPump` and `Fracker`, written to `docs/ENTITY_COMPONENTS.md`, "A block's building class".
2. Worlds of them ticked in Java and replayed here (`VectorsLiquids.java`), once `world`'s Building base is in.

## Needs

- `world` (its slice 2): Building's update, proximity, liquid and consumer methods, `Tile` in a loaded world.
- `distribution`: `ItemBridge.ItemBridgeBuild`, for `LiquidBridge`.
- `ui`: tables or view-models, for the consumers' `build(Building, Table)`.
- `defense`: the unit type `BuildTurret.init` makes (`turret-unit-build-tower`). The vectors leave it out.

## Open problems

None.
