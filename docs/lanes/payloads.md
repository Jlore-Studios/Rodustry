# Lane: payloads

See [LANES.md](../LANES.md). A block's building class follows "A block's building class" in
[ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), which the world lane is writing.

## Done

- `tools/extract/VectorsPayloads.java`: runs the payload blocks in a small headless world and records every building's
  bytes and fields, tick by tick, in `data/upstream/vectors/payloadblocks.json`.

## Next

1. Slice 1, `lane/payloads-01-buildings` (work in progress): every building of `blocks/payloads` is written and waits
   for Building's behavior to run. Then `tests/worldreplay.luau` replays `payloadblocks.json` against them.
2. `blocks/units`: UnitFactory, Reconstructor, UnitAssembler and its module, RepairTower, RepairTurret, the cargo loader
   and unload point. 3. `blocks/campaign`: LaunchPad, LandingPad, Accelerator.

## Needs

- `world`: the building class convention, then BuildingComp whole (proximity, consumers, dump, payload methods), and
  `Tile.setBlock`. `entities`: `Groups`, `EntityMapping`, `EntityCollisions`. `bullets`: `Units` (UnitPayload.dump),
  `Puddles`. `saves`: `TypeIO` (PayloadSource's command position). `view`: `Effect.at`, `Effect.shake`, drawing.

## Open problems
