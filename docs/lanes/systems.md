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
- **Slice 3, live worlds** (`lane/systems-03-effects`): `ucontrol`, `ulocate`, `radar`, `uradar`, `spawn`, `bullet`,
  `effect`, `explosion`, `spawnwave`, `setmarker`, `makemarker`, `weatherset`, and InputHandler's static methods on items,
  liquids and payloads, which `Call` runs. `logicworld.json` and `logicweather.json` have Java's answers: every unit,
  building, bullet, marker, variable and random number after each step. `tests/core/logic/LogicWorld.spec.luau` replays 57
  worlds.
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

1. `lane/systems-05-sounds`: `Sounds`, `Musics`, `mindustry/audio` whole, then the "sounds aren't ported" stand-ins
   across the port.
2. The dialogs of `ui/dialogs` that belong to logic and content (ContentInfoDialog, DatabaseDialog, EffectsDialog,
   CanvasEditDialog), once arc's Table lands. With them, the editor's popups that list sounds and marker types.
3. RouterBuild in LogicBuilds.spec, in place of the bare `Building` it links to.

## Needs

- `game`: Teams.updateTeamStats (`lane/game-03-universe`), `units` and `entities`: UnitType and the unit classes,
  `bullets`: BulletType.create, `defense`: ItemTurretBuild. Most worlds of LogicWorld.spec stop at one of the last three
  (its `WAITS`), and run to their end once they land.
- `mod`: MapLocales for `localeprint` and a mission text's `@`.
- `view`: the logic font's metrics for `draw print`; the client's camera and messages.

## Open problems

- Under Lune, each call of `require` reads the disk: 0.1 to 0.4 ms. An accessor such as `local function vars() return
  require("../Vars") end` pays that every time. Keeping Tile's and Pathfinder's modules after the first call halved the time
  of a spec that makes worlds. About 40 more accessors in `src/core` don't keep theirs.
- A processor's and a display's edit dialogs still have to open the editor. No view draws it yet.
