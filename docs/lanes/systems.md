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
  building, bullet, marker, variable and random number after each step. `tests/core/logic/LogicWorld.spec.luau` replays 62
  worlds.
- **Slice 4, the editor** (`lane/systems-04-editor`): every statement's UI, the canvas, LogicDialog and GlobalVarsDialog,
  as data for the Roblox layer to draw (`src/core/logic/EditorUi.luau`). Upstream's real editor runs headless in
  VectorsSystems.java, click by click, into `logiceditor.json`, and `tests/core/logic/LogicEditor.spec.luau` repeats it.
- **Slice 5, sounds** (`lane/systems-05-sounds`): `Sounds` and `Musics` (names and ids, no files), `mindustry/audio`
  whole, and every place in the port that upstream plays a sound: blocks, units, bullets, abilities, weather, logic, packets
  and data packs. `tools/extract/VectorsAudio.java` runs upstream's SoundControl over an engine that only notes its calls,
  into `sounds.json`, and `tests/core/audio/Audio.spec.luau` replays its 1500 random steps. The content dump names every
  sound now, and the content check compares them.
- **Slice 6, the editor's last popups** (`lane/systems-06-views`): the list of sounds with its previews, and of marker
  types. `logiceditor.json` has them, and every sound that Java's list played or stopped. What the processors, switches and
  messages draw, and their cursors: `logicdraws.json` has 24 scenes that Java drew, and `LogicDraws.spec.luau` draws them.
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
- A sound is data that a view plays: arc's `Sound.at`, `play` and `loop` end in `Soloud`, which a host fills in. With no
  `Core.audio` nothing plays, but Java's random pitch is drawn all the same. With no `Vars.control` nothing loops.
- A spec that wants to know what was played uses `tests/sounds.luau`: `sounds.heard(run)` and `sounds.name(sound)`.
- `src/core/logic/LogicIds.luau`, `src/core/gen/Iconc.luau` and `src/core/gen/SoundData.luau` are generated: `lune run tools/logic-data generate`.
- **Slice 7, the displays and the client's instructions** (`lane/systems-07-displays`): what `LogicDisplay` and
  `TileableLogicDisplay` draw, by `FrameBuffer`: `logicdisplays.json` has 24 scenes from upstream's own batch and frame
  buffers. `localeprint`, a mission's `@` text, `fetch player`, `message`, `cutscene` and the `@client` variables:
  `logicclient.json`. A display's clear is the draw list's step `clear` (`src/view/DrawList`).
  - Java orders a building's neighbors by identity hash, and puts one in a tiled screen's layer. The recorder sorts the
    neighbors as the port does, and writes such a layer as -1.

## Next

1. The dialogs of `ui/dialogs` that belong to logic and content (ContentInfoDialog, DatabaseDialog, EffectsDialog,
   CanvasEditDialog), once arc's labels, fields and dialogs land (the ui lane's `lane/ui-09-text`).
2. Text: `draw print` and a display's characters (Fonts.logic), a processor's tag and icon, the links' names and a
   message (Fonts.outline), once `ui/Fonts` is ported.
3. The rest of what `lane/view-07-pixmaps` leaves of CanvasBlock: its edit dialog, with 1.
4. RouterBuild in LogicBuilds.spec, in place of the bare `Building` it links to.

## Needs

- `ui`: `Label`, `TextButton`, `TextField`, `Dialog` and `ui/{Styles,Fonts,Bar}`, `ui/dialogs/BaseDialog` for the dialogs above.
- Any lane whose building has a `getCursor` of its own: `Building.getCursor` works now, for `super.getCursor()`.
- `entities`: the client's steps and tread dust (`LegsComp`, `MechComp`, `TankComp`) still error as not yet ported; their
  sounds are inside them: `type.stepSound`, `floor.walkSound`, and `control.sound:loop(type.tankMoveSound, ...)`.
- `Vars.player`'s team is the field `team` (ENTITY_COMPONENTS.md), and about 25 places in the blocks, `UnitType` and
  `Placement` call `Vars.player:team()`, which a real Player won't have.
- `game`: Control.update calls `control.sound:update()`. `campaign`: Accelerator's charge, construct and launch sounds, and
  CoreBuild.beginLaunch's, wait for the paths they are in.
- `mod`: FileTree, for a mod's own sound and music files (`SoundControl.findMusic`, ContentParser).
- `ui`: `Fonts.logic`'s metrics for `draw print`. `UI.hasAnnouncement`, `announce`, `showInfoToast` and
  `HudFragment.hasToast`, `showToast`, which `message` calls on `Vars.ui`. Icon.info is passed as `"info"`.
- `ai`: `InputHandler.logicCutscene`, `logicHideHud`, `logicCamPan`, `logicCamSpeed` and `logicCutsceneZoom`, which
  `cutscene` sets on `Vars.control.input`.

## Open problems

- Under Lune, each call of `require` reads the disk: 0.1 to 0.4 ms. An accessor such as `local function vars() return
  require("../Vars") end` pays that every time. Keeping Tile's and Pathfinder's modules after the first call halved the time
  of a spec that makes worlds. About 40 more accessors in `src/core` don't keep theirs.
- A processor's and a display's edit dialogs still have to open the editor. No view draws it yet.
