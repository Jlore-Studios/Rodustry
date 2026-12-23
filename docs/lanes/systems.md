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
- **Slice 4, the editor** (`lane/systems-04-editor`): every statement's UI, the canvas, LogicDialog and GlobalVarsDialog,
  as data for the Roblox layer to draw (`src/core/logic/EditorUi.luau`). Upstream's real editor runs headless in
  VectorsSystems.java, click by click, into `logiceditor.json`, and `tests/core/logic/LogicEditor.spec.luau` repeats it.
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
- The editor is a view-model. LCanvas's header says what a view does for it: heights, touches, hovering and scrolling.
- `src/core/logic/LogicIds.luau` and `src/core/gen/Iconc.luau` are generated: `lune run tools/logic-data generate`.

## Next

- `ucontrol`, `ulocate`, `uradar` and `spawnwave`: LogicAI and WaveSpawner are on main. Then, once a batch with Units,
  Damage and MapMarkers lands: `radar`, `spawn`, `explosion`, `setmarker` and `makemarker`.
- The edit dialogs of messages and canvases.
- `control` and `radar` on real buildings, now that `world` has landed theirs: vectors, in the next slice.
- The instructions under Needs, as their pieces land. `WAITS` in Logic.spec.luau lists the programs that stop at
  one: Java's answer is already recorded, and the spec fails once the piece lands, to say the entry can go.

## Needs

- `arc`: the asset manager, for the popup that lists the sounds. `game`: `MapObjectives.allMarkerTypeNames`, for the
  popup that lists the markers' types. Each errors "not yet ported".
- `distribution`: RouterBuild. LogicBuilds.spec links to routers, with a bare `Building` for each until it lands.
- `game`: TeamData's unit tree for `query`, MapMarkers for `setmarker` and `makemarker`.
- `mod`: MapLocales for `localeprint`.
- `units`: `Units.nearby`, `UnitType.spawn` and a unit type's sample for `radar`, `spawn` and `payloadCapacity`.
- `bullets`: `Damage`, `BulletType.create` for `explosion` and `spawnbullet`.
- `view`: the logic font's metrics for `draw print`; effects, sounds and music on a client.

## Open problems

- A processor's and a display's edit dialogs still have to open this editor. No view draws it yet.
- Each `not yet ported` in LExecutor names its milestone. The paths for live units (`ucontrol`, `radar`, `spawn` and the
  rest under Needs, and a processor keeping its `@unit` over a new program) are unproven until units land.
