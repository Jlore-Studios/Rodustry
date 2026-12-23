# Lane: systems

See [LANES.md](../LANES.md). This lane owns `logic/` and `world/blocks/logic`.

## Done

- **Slice 1, the logic package** (`lane/systems-01-logic`): the parser, the assembler, every statement's text, the
  global variables and logic ids, every LExecutor instruction up to where it needs a live unit, bullet, wave or marker,
  and `sense` for items, liquids, blocks and unit types. Upstream's LogicTests pass. `tools/extract/VectorsSystems.java`
  records Java's answers in `data/upstream/vectors/logic.json`, and `tests/core/logic/Logic.spec.luau` replays them.
- **Slice 2, the logic buildings** (`lane/systems-02-buildings`): processors, memory, messages, switches, displays
  (tiled ones too) and canvases, all but their drawing and dialogs. `logicblocks.json` has Java's worlds of them, a step
  at a time, with the bytes they save, and `tests/core/world/blocks/logic/LogicBuilds.spec.luau` replays them.
- **Slice 3, what other lanes unblock** (`lane/systems-03-effects`, in progress): `weatherset`, held to
  `logicweather.json`.
- The tracker entries docs/PLAN.md (M2) lets be `skip` have their reasons.

Decisions, each also in its module's header:

- `Call.x` runs `x` locally, as Java's offline game does. `sync` only notes its time.
- An interface test in the executor (`LReadable`, `Ranged`, `Senseable`) asks for the interface's upstream method, so it
  holds for buildings, units and content alike. Building classes still set `XBuild[I] = true` (ENTITY_COMPONENTS.md).
- `LReadable.read`, `LWritable.write` and `LDrawable.draw(LongSeq)` are `readLVar`, `writeLVar` and `drawLongSeq`: a
  building also has `read(Reads)`, `write(Writes)` and `draw()`.
- Upstream picks the root of tiled displays that don't fill a rectangle by the order of a set of identity hashes, so it
  varies from run to run. The vectors leave it out there.
- `LogicScript` stops after 100000 instructions, where upstream stops after 200 ms: the pure layers have no clock.
- `log`, `pow` and the trigonometry are held to 1 or 2 ulp, since HotSpot's intrinsics are not C's.
- `src/core/logic/LogicIds.luau` and `src/core/gen/Iconc.luau` are generated: `lune run tools/logic-data generate`.

## Next

- The instructions under Needs, as their pieces land. `WAITS` in Logic.spec.luau lists the programs that stop at
  one: Java's answer is already recorded, and the spec fails once the piece lands, to say the entry can go.

- Slice 4, the logic editor's view-models, by the ui lane's convention (a dialog's own logic is a pure module at
  upstream's path, and `roblox/` shows it). `LCanvas`: the statements' order, insert and drag, jump targets as they move,
  the jump arrows' heights (`setJumpHeights`), save and load. `LogicDialog`: `typeName`, `typeColor`, a variable's text,
  the add dialog's filter and first match, and what closing it saves. `GlobalVarsDialog`: its entries. Statement names
  and the search over them need `Core.bundle` (the `arc` lane).

## Needs

- `world`: Tile's setters (`setNet`, `setFloorNet`, `setOverlayNet`) for `setblock`. Building's `within`, `sense`,
  `control`, `damage`, `configure`, `deselect` and proximity: the logic buildings call them, LogicBuilds.spec lends what
  is missing until they land, and `control` and `radar` wait for them.
- Pushed by their lanes, to take up as soon as their checks are green: `world` (PR 77), `pathfinding` (PR 72's
  WaveSpawner), `bullets` (Damage, `BulletType.create`), `game` (MapMarkers), `ai` (LogicAI). `view`'s effects (PR 69)
  are green but conflict with the merge train in `entities/Effect.luau`, which is that lane's to settle.
- `game`: TeamData's unit tree for `query`, MapMarkers for `setmarker` and `makemarker`.
- `pathfinding`: WaveSpawner for `spawnwave`.
- `mod`: MapLocales for `localeprint`.
- `units`: `Units.nearby`, `UnitType.spawn` and a unit type's sample for `radar`, `spawn` and `payloadCapacity`.
- `ai`: `LogicAI` for `ucontrol`, `uradar` and `ulocate`.
- `bullets`: `Damage`, `BulletType.create` for `explosion` and `spawnbullet`.
- `view`: the logic font's metrics for `draw print`; effects, sounds and music on a client.

## Open problems

- Each `not yet ported` in LExecutor names its milestone. The paths for live units (`ucontrol`, `radar`, `spawn` and the
  rest under Needs, and a processor keeping its `@unit` over a new program) are unproven until units land.
