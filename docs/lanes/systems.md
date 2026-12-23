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

- **Slice 8, the dialogs of logic and content** (`lane/systems-08-dialogs`): ContentInfoDialog, DatabaseDialog,
  EffectsDialog and CanvasEditDialog. `tools/extract/VectorsSystemsDialogs.java` clicks, types and draws through upstream's
  own, into `logicdialogs.json`, and a spec for each in `tests/core/ui/dialogs/` replays it by `tests/logicdialogs.luau`,
  which is on `tests/dialogs.luau`. EffectsDialog's sizes of all of Fx's effects are Java's too. Decisions:
  - EffectsDialog's `show(Cons)` is `showCons`, and CanvasEditDialog's field `fill` is `fillField`.
  - An effect that throws while EffectsDialog measures it leaves the batch that measures as Core.batch, as in Java. One
    that isn't ported yet errors.
  - Java orders the database's tabs that have the same id by identity hash. Upstream has none, and neither has the case.
  - The recorder acts each tooltip by 0 as it writes the tree (VectorsUiScreens), so a case has to let a tooltip leave
    within a step ("acts"), not between two.

- **Slice 9, logic's texts and the dialogs in UI.init** (`lane/systems-09-logic-text`, on `train/1223-1500`): what
  `world/blocks/logic` does with fonts and the interface: a message's text and edit dialog, a world processor's tag and
  icon, the characters that `draw print` draws, a canvas's edit button, and what a screen of tiles that's too large says.
  Nothing in `logic/` or `world/blocks/logic` errors as not yet ported any more. `LogicTexts.spec` holds it to the "blocks"
  case of `VectorsSystemsDialogs.java`.
  - `UI.init` makes `effects`, `custom`, `database`, `maps`, `content`, `mods`, `join`, `host`, `bans`, `admins`, `traces`
    and `editor`, in place of their stand-ins. The coordinator gave this lane `UI.init` for the slice. `ModBrowserDialog`,
    `MapPlayDialog`, `CustomRulesDialog` and `LoadoutDialog` aren't fields of UI: ModsDialog and CustomGameDialog make them.
  - `VectorsUiInit.java` opens each of them but the editor from the interface that init made, on a computer and on a phone,
    and `UIInit.spec` compares its tree and what it draws. The editor needs a map and its renderer, so only its class is
    compared here (`VectorsEditorScreen.java` opens it). EffectsDialog leaves its own batch as Core.batch, as init's does,
    so both sides put it back.
  - For the coordinator and `saves`: `EditorRenderer.spec` on the train leaves out the transforms, since the vectors had
    none, and `lane/saves-08-frames` records them. Together they fail. This branch has the spec from before that filter
    (blob `09029055`), which compares them, with the new vectors.
  - `LogicBuilds.spec` links to a real router, now that RouterBuild is in.
  - A case that presses a button has to release the same one: a Scene's touch focus outlives its dialog, and a canvas
    then reads a pixmap that is gone.

## Next

1. The dialogs that `UI.init` still has a stand-in for, as their lanes bring them (docs/lanes/ui.md says how): `restart`,
   `discord`, `load`, `paused`, `planet`, `research`, `schematics`, `campaignComplete` and `campaignRules`. Each is a line
   in `UI.init`, one less in `ABSENT`, and a step in `VectorsUiInit.java` that opens it.

## Needs

- Nothing in this lane's own folders is blocked. The stand-ins above need their lanes' dialogs. No lane is named for
  `DiscordDialog`.

## Open problems

- Under Lune, each call of `require` reads the disk: 0.1 to 0.4 ms. An accessor such as `local function vars() return
  require("../Vars") end` pays that every time. Keeping Tile's and Pathfinder's modules after the first call halved the time
  of a spec that makes worlds. About 40 more accessors in `src/core` don't keep theirs.
- A processor's and a display's edit dialogs still have to open the editor. No view draws it yet.
