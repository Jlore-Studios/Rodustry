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

## Handover, 2026-12-23

Pushed for the session that takes this lane over. Nothing else is unpushed.

- **The worlds have run, but only in a local merge that was never pushed:** this branch, `lane/world-02-building-behavior`
  at 8618860, `lane/distribution-03-storage` and `lane/bullets-02-damage`, plus the patches below. There `conduits`,
  `liquid-routers`, `pumps`, `extractors`, `conduit-leaks`, `liquid-mixing` and `liquid-bridges` agreed with Java,
  `rand` included, with no change to this lane's code. Run them again on the real merge before `settle`.
- `liquid-reactions` doesn't pass: a conduit burns up, which needs `onDestroyed`, `splashLiquid` and flying fireballs.
  `liquid-mixing` is the same world stopped before that.
- `liquids-bridge.patch`, beside this file, is `LiquidBridgeBuild`, whole. Apply it with
  `git apply docs/lanes/liquids-bridge.patch` once `ItemBridge.ItemBridgeBuild` is in the tree, and delete it. Without
  that class the module can't load, so it isn't applied here.
- What the local merge patched, all outside this lane:
  - `BuildingComp.recache` errored when headless. Java's does nothing then, and `ConduitBuild.onProximityUpdate` calls
    it. The world lane hasn't been told: the message was never sent.
  - `tools/parity/lib.luau` didn't set `Vars.headless = true`, as `ParityRun` does.
  - `Logic.update` didn't call `Groups.updatePooling()` or update the groups. Without the pooling, only `rand` differs.
  - `moveLiquidForward`'s leak wasn't connected to `Puddles.deposit`, and `PowerSourceBuild` and `WallBuild` were missing.
- Asked by the coordinator on pull request 75, **not done**:
  - `conduits`, `extractors` and `pumps` clash with the api lane's on `main`: keep the api lane's, and rename this lane's
    where they check something more. `main` also has `conduits-mix`, `bridge-conduits` and `bridge-conduit-reinforced`,
    to compare with `liquid-mixing` and `liquid-bridges`.
  - Merge `train/1223-0325`, take its `ProductionBuildings.spec` with the `ConduitBuild` case working, run Loop 2, take
    `pending` off what passes, and push once without the skip tag.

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
