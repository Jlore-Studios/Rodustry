# Lane: systems

See [LANES.md](../LANES.md). This lane owns `logic/` and `world/blocks/logic`.

## Done

- **Slice 1, the logic package** (`lane/systems-01-logic`): the parser, the assembler, every statement's text, the
  global variables and logic ids, every LExecutor instruction up to where it needs a live unit, bullet, wave or marker,
  and `sense` for items, liquids, blocks and unit types. Upstream's LogicTests pass. `tools/extract/VectorsSystems.java`
  records Java's answers in `data/upstream/vectors/logic.json`, and `tests/core/logic/Logic.spec.luau` replays them.
- The tracker entries docs/PLAN.md (M2) lets be `skip` have their reasons.

Decisions, each also in its module's header:

- `Call.x` runs `x` locally, as Java's offline game does. `sync` only notes its time.
- An interface test in the executor (`LReadable`, `Ranged`, `Senseable`) asks for the interface's upstream method, so it
  holds for buildings, units and content alike. Building classes still set `XBuild[I] = true` (ENTITY_COMPONENTS.md).
- `LogicScript` stops after 100000 instructions, where upstream stops after 200 ms: the pure layers have no clock.
- `log`, `pow` and the trigonometry are held to 1 or 2 ulp, since HotSpot's intrinsics are not C's.
- `src/core/logic/LogicIds.luau` and `src/core/gen/Iconc.luau` are generated: `lune run tools/logic-data generate`.

## Next

- Slice 2: the buildings of `world/blocks/logic` (LogicBuild, MemoryBuild, MessageBuild, SwitchBuild,
  LogicDisplayBuild, CanvasBuild), with vectors of processors linked to them. This also proves `control`, `radar`,
  `getlink`, `drawflush` and `printflush`, which have no building to act on yet.
- Then the instructions under Needs, as their pieces land. `WAITS` in Logic.spec.luau lists the programs that stop at
  one: Java's answer is already recorded, and the spec fails once the piece lands, to say the entry can go.

## Needs

- `world`: Tile's setters (`setNet`, `setFloorNet`, `setOverlayNet`) for `setblock`.
- `game`: TeamData's unit tree for `query`, MapMarkers for `setmarker` and `makemarker`.
- `pathfinding`: WaveSpawner for `spawnwave`.
- `mod`: MapLocales for `localeprint`.
- `units`: `Units.nearby`, `UnitType.spawn` and a unit type's sample for `radar`, `spawn` and `payloadCapacity`.
- `ai`: `LogicAI` for `ucontrol`, `uradar` and `ulocate`.
- `bullets`: `Damage`, `BulletType.create` for `explosion` and `spawnbullet`.
- `view`: the logic font's metrics for `draw print`; effects, sounds and music on a client.

## Open problems

- Each `not yet ported` in LExecutor names its milestone. Mutation testing finds the building and unit paths unproven
  until slice 2 gives them real buildings.
