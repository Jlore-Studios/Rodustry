# Lane: production

See [LANES.md](../LANES.md). It owns `world/blocks/production` but the pumps, `world/blocks/heat`,
`world/blocks/environment` and `world/blocks/legacy`.

## Done

`lane/production-01-buildings`:

- The building classes, each in its block's module: `GenericCrafterBuild`, `AttributeCrafterBuild`, `HeatCrafterBuild`,
  `DrillBuild`, `BurstDrillBuild`, `BeamDrillBuild`, `WallCrafterBuild`, `SeparatorBuild`, `IncineratorBuild`,
  `ItemIncineratorBuild`, `HeatConductorBuild`, `HeatProducerBuild`, `LegacyCommandBuild`, `LegacyMechPadBuild` and
  `LegacyUnitFactoryBuild`. `SingleBlockProducerBuild` is defined once `BlockProducer` has a `BlockProducerBuild`.
- `BeamDrill.canPlaceOn`, `WallCrafter.getEfficiency` and `canPlaceOn`, `GenericCrafter.rotatedOutput`, and the filters
  of the two drills' `drillables` stat.
- `tools/extract/VectorsProduction.java`: scenarios in small headless worlds, into
  `data/upstream/vectors/productionworld.json`. `tests/productionreplay.luau` replays them.

`lane/production-02-environment` (contains slice 1):

- `blocks/environment`: everything but the drawing, the editor's UI and `onPicked`. `SteamVent`'s checks, the placement
  rules, the configs, `minimapColor`s, autotiling and blending rules, `StaticWall.eq`, `ColoredFloor.sample`, and the
  squares `TiledFloor` and `TiledWall` scan, with their packed data.
- Proven by `EnvironmentReplay.spec` against `data/upstream/vectors/environment.json`, a map `VectorsProduction.java`
  makes.
- Fixed: `OreBlock.instanceOf` was `Floor`'s, so every floor counted as an ore.

`lane/production-03-updates` (contains the train `train/1223-0325`, pull request 80, for the world lane's slice 2):

- **The buildings' updates are proven against Java.** 20 of the 21 scenarios replay whole on the real `Building` and
  tiles: every sample's fields and save bytes, each effect and sound, and the random state. The port needed no change.
  "rotated output" waits for `ConduitBuild`, and `ProductionBuildings.spec` fails once it gets further.
- New scenarios: "full" (nowhere to put things, a beam's first and last tiles), "boosted", and "removals"
  (`LegacyBlock.removeSelf`, `RemoveWall.placeEnded`, `RemoveOre.placeEnded`). `LegacyBlock` and `LegacyUnitFactory` are
  `tested`.
- Mutating the building classes: of 415 changes to logic, about 375 are caught. The survivors are starting values
  that are overwritten before anything reads them, guards that another check repeats (a full building's efficiency is
  already 0), and exact boundaries no case lands on (`heat` at 0.5). Of 94 dropped roundings, 64 survive, most of them
  because the result is rounded again. They follow the Java's float steps.

`lane/production-04-drawing` (contains slice 3; `Draw`, `Core.atlas` and the sprite manifest came with `lane/view-03-sprites`):

- **What the lane's blocks draw is proven against Java**: every floor, overlay and wall (`drawBase`, `drawMain`,
  `drawOverlay`, `drawNonLayer`, the edges, autotiling and tiled squares, `load`, `icons`), the vents' `renderUpdate`,
  the drills', beam drills', wall crafters' and incinerators' `draw`, `drawPlace`, `drawPlanRegion` and
  `drawPlanConfig`, and `GenericCrafter.drawOverlay`. What a crafter's, separator's or heat block's drawer draws is the
  view lane's. `TileBitmask`'s loads came along, since floors and walls need them.
- `VectorsProduction.java`'s `Draws` writes `data/upstream/vectors/productiondraws.json` over upstream's own sprites (the
  view lane's `data/upstream/sprites.json`), and `tests/productiondraws.luau` replays it. `draws.of(name)` replays one
  block's tiles, for a spec about that block.
- `tools/extract/run.sh` replaces only `content` and `vectors` now. It used to delete the rest of `data/upstream`,
  `sprites.json` included.
- Mutating the drawing and loading: of 1,152 changes, about 1,050 are caught. The rest repeat a reset or a check, sit on
  an exact boundary, only matter to a client's redraws, or are `StaticWall.eq`'s and the scans', which
  `EnvironmentReplay.spec` holds to Java.

`lane/production-05-drawers` (contains `train/1223-0434`):

- **The tests draw with the real `Block`**: `load`, `@Load`, `icons`, `drawBase`, `drawPlace`, `drawPlan` and
  `drawPlanRegion`, and `BuildingComp`'s `draw`, matched Java with no change. `STANDINS` in
  `tests/productiondraws.luau` still holds `drawPlaceText` (fonts) and `drawPotentialLinks` (the power nodes' lasers).
  Take each off once it is in.
- **Every crafter, separator and heat block of the game is drawn whole by its drawer**, 36 blocks in four states each,
  as Java draws it, with its lights (`draws.crafters`).
- `SingleBlockProducerBuild` runs in a world of its own, "single producer", and matches Java. No content block uses it.
  It can't draw a recipe until `BlockProducerBuild.draw` (payloads) does: `Shaders.blockbuild` is ported now.
- `TiledFloor` and `TiledWall` tell a client's floor renderer which tiles to draw anew, through `Core.app.post`, and
  `RuneOverlay` and `CharacterOverlay` set the player's rotation when picked.
- A file whose class sets a `Sounds` field stays partial until `Sounds` is ported, even when that is all it lacks:
  `GenericCrafter`, `BurstDrill`, `Prop`, `WobbleProp`.

`lane/production-06-saves` and `lane/production-07-savegames`: the save format, and a client's saves ([saves.md](saves.md)).

`lane/production-08-worlds` (contains `lane/saves-07-worlds` and `train/1223-1330`): **M4's last check, end to end.** All 120
map files upstream has, its own and its tests':

- load, save, load again and play as Java's (`BundledMaps1` to `8`);
- are hosted as the server's host command does, a quarter in each mode; a player joins, and the world sent is Java's byte
  for byte, and loads on the client as Java's does (`PlayedMaps1` to `4`, against `save-played.json`, which
  `VectorsSavesMaps.java` writes). One map of the 120 has no core, which both refuse in the same words.

CI plays some of them each time. `RODUSTRY_MAPS=all lune run tests/run BundledMaps PlayedMaps` plays every one, 20 to 40
minutes in one process, so run the parts side by side. Every file passed on 2026-12-23. Run it so after a change to the
save format, the world's loading or `NetworkIO`.

`lane/production-09-ends` (contains slice 8 and `lane/ai-09-mobile`): the ends that were left. `Logic`, `Universe`,
`Schematics`, `ScreenUtils`, `ItemSeq`, `Control`, `Renderer` and `ServerLauncher` are `tested`.

- `Logic` and `SectorInfo.prepare` call a planet's generator always, as Java does, now that all four are ported.
- `Logic.gameOver(winner)` shows `Vars.ui.restart` after three seconds and quiets `Vars.netClient`.
- **A host reads pixels in `Core.graphics:readPixels(framebuffer, x, y, width, height)`** (`Graphics.luau` says how; a mock's
  are 0). `ScreenUtils` is over it, and `Schematics.savePreview` over that. The PNGs are Java's byte for byte
  (`liquids-previews.json`'s "saved" and "screens"). So does `Renderer.takeMapScreenshot` ("pictures").
- `Control.createPlayer` makes the ported `DesktopInput` or `MobileInput`. A host may still put its own class in
  `Control.DesktopInput` or `Control.MobileInput`; the Roblox client's plain `InputHandler` for fingers can go (`ui`).
- **`ServerLauncher` starts as Java's does**: the data directory (`config`), the settings, the colors' and icons' names, a
  mod's content and patches, and the parts of enemy bases. `Host` puts the names back as it leaves. The parts come from
  the host's files (`basepartnames`, `baseparts/`), which a Roblox server has by `Files.serve`. A host without them, as
  the specs and the parity harness are, has no parts, and then upstream makes no enemy base.
- **An array with nulls in it has its length as `n`**, content's too: `targetFlags` is `{ n = 1 }` for Java's `{null}`. Loop from
  1 to `array.n or #array`, never `for _, x in array`, which gives `n` too. The content check compares the lengths. A patch
  can put a null in an array or add one, and `FlyingAI` takes a null as "the closest target" in its place, where before
  it always came last.

`lane/production-10-api-worlds` (contains slice 9 and `train/1223-1900`): **a world's saves and Mindustry's map files on
`src/api`** (docs/API.md, "Maps and saves"). It was the first line of `api`'s list; the rest of that list is still theirs.

- `createWorld({ map = <buffer> })`, `loadWorld(data, { seed })`, `world:save()` and `readMap(data)`. The work is in
  `src/api/Files.luau`; `World.luau` calls it in `start`, `resume` and `save`. `make` is what `create` and `load` share, and
  `serve` opens the server for players.
- A file is untrusted. Its size is checked where the tiles are made (`Vars.world.resize`, for that one load), since its tags
  can say anything. Whatever is wrong is an error of the API's, with nothing left behind.
- The rule `teams` sets a team's own rules. A map whose team has `buildAi` is refused where the host has no base parts:
  Java's `BaseBuilderAI` throws in the middle of the game there. `Rodustry.useFiles(read)` gives a host the game's files.
  Glacier, Passage and Veins are among the maps that need them.
- **Packs join a map file's own content through `DataPatchLoadEvent`**, which upstream fires before any file's assets load,
  whatever its version. The file's come first. The game holds one set of assets, so loading the packs after the map would
  drop the map's and leave its tiles on content that is gone.
- `save` embeds its assets (`SaveOptions.embedAssets`), so a file needs nothing beside it.
- `Host.leave` unloads the data patches of the game it leaves, which would change the content for the next.
- `ServerLauncher` sets `Vars.logic`, which `SaveIO.load` resets. Upstream's does too.
- Parity has a map from a file (`"map": {"file", "mode"}`) and the action `reload`, both through `Files`: `map-file`,
  `map-file-attack` (an enemy base of 752 buildings, saved and loaded in the middle of an attack) and `save-reload` agree with
  Java, the random state included.
- A git worktree with `upstream` and `.tools` as symlinks needs both names in `.git/info/exclude`: `.gitignore` names
  folders only, and `git add -A` takes a link.
- `Call` keeps the function that a call runs from its first use on. A spec that puts its own in a module for a while leaves
  it there for the specs after it, so run the real one, or stand in on the object it is given.
- `status().buildings` can be higher after a load: a belt that stands still is out of `Groups.build` until then, in Java too.

## A second reading of logic and ctype (slice 11)

`lane/production-11-second-reading`, on `train/1223-1900`. Read whole next to their Java, so nobody has to again:

- `src/core/ctype`: `Content`, `ContentType`, `MappableContent`, `UnlockableContent`.
- `src/core/logic`: every module that has a Java file, `LogicIO` against the class upstream generates (every statement's
  fields, their order and types compared by a script). `EditorUi` and `DisplayCmd` have no Java
  file of their own and were only skimmed, and `LogicIds` is generated.

What differed, each fixed, with a test that failed before:

- `UnlockableContent` looked up whether it is unlocked by the name its constructor got. Java uses the full name, with the
  mod's before it, which is what `unlock` saves. A mod's content started locked again at every launch.
- `SetRateI` used `math.clamp`, which is an error when the upper bound is below the lower one: a map whose patch sets
  `instructionsPerTick` to 0 stopped the game at a `setrate`. Java's `Mathf.clamp` gives 1 (`Mathf.clampInt`). So did
  `LogicBlock`'s save and load of a world processor with `maxInstructionsPerTick` below 1.
- `SpawnUnitI`'s offset was the double 0.01, where Java's is the float. A unit spawned near 0, 0 was off by a float step.
- `LAssembler.unescape` refused the sign that `Integer.parseInt` takes, and its error named the whole string and no radix.
  Programs don't reach either, since `LParser` checks the digits first.
- `LogicDialog.show` dropped the error of a program that it can't read. Java logs it.

`tests/core/logic/SecondReading.spec.luau` holds them to `production-logic.json` (`tools/extract/VectorsProductionLogic.java`),
and `LogicEditor.spec` has the log's test.
Loop 2 on `train/1223-1900` at 79ab2184 with this slice: 4,727 tests, 168 parity scenarios and the content check, none failing.

Seen and left as it is:

- `LogicDialog` and `LCanvas` are view-models, so sounds, tooltips' touches, culling and the message for an empty list of sounds
  (which can't be empty) aren't there. `systems` decided that.
- A layout also runs when only the jumps' heights are to be done again. Java waits for the next change of the layout. The
  heights are the same.
- `parseColor` with letters outside ASCII gives Java's colors: it counts chars, not bytes. The vectors keep that.

## Playing Erekir (slice 12)

Played with `tools/play`, on a computer, each picture looked at and compared with what the Java draws and does: from the main
menu to The Onset, its landing, and its objectives up to "destroy the enemy's core" (mining by hand, condenser, beam nodes,
bores, ducts, the crusher and the furnace, the fabricator and its first Stell, commanding it, a Breach fed by ducts, walls,
the first attack). Then the block info of all 102 Erekir blocks, every category of the block menu, the whole tech tree, and
leaving the sector and coming back. On a phone: menu, planet, landing.

What was wrong, each fixed:

- Loading the map went on for 2.9 s without a break. The filters', the generator's, `World`'s, `BlockIndexer`'s and
  `BlockRenderer`'s loops over the tiles rest at each row now, and the longest stretch from Launch to the game is 0.21 s
  here: the first save. `SectorMaps.spec` and `Renderers.spec` count the rests. That save has none on purpose: it writes
  through buffers that every save shares, so another one that began in a break would spoil both.
- Erekir's drifting noise had hard edges, and each frame of it kept a sprite for ever: `SpriteFrame` cut a repeating
  texture at its picture's edge. The liquids lane fixed the same at the same time with images that repeat by themselves
  (`Repeats.spec`), and that way is the one that stayed. `SpriteFrame.spec` holds it to this slice's cases too.

Looks like a fault, and is Java's: a duct router takes items only from behind, and a new one has the last one's item; a
fabricator without its items stands at 0%; the info of a refabricator has no output while its units are locked; the drill's
info names only ores that the map has; what is ruined on the ground isn't saved.

Loop 2 on main at 495344a0 with this slice: 4,890 tests and the content check pass. Two of `Playlist.spec`'s failed when the
tests were split in eight: `roblox/Fitting.spec`, before it in part 4, left a client's file system in place, which says there
are no base parts. It puts that back now, and `tests/globals.luau` watches it, so the runner names a spec that doesn't.
`Logic.spec`'s weather test had such a fault, and starts with empty pools now.

## Conventions and decisions

- The building classes follow "A block's building class" in [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).
- `HeatCrafterBuild` and `IncineratorBuild` keep a field `heat`, since they have no `heat()` method. The heat blocks'
  is `heatField`.
- `BeamDrillBuild.facing` and `lasers` are Luau arrays from 1, and `facing` has holes: walk it by the block's size.
- A content build's `speedCurve` is the dump's table, so `BurstDrill`'s `applyCurve` reads the `PowIn` it names.
- The replay updates the buildings by position, once a tick, with no power graph. It sorts each `proximity` first, since
  Java's order there follows identity hashes. The Java output is the same from run to run.
- `CharOverlayData` and `TiledState`, which upstream's annotation processor generates, live in the module that declares
  their struct: `CharacterOverlay` and `TiledFloor`.
- `RuneOverlay.editorPicked` keeps a `Byte` in Java, which `placeEnded` then ignores, as it takes only an `Integer`. The
  port keeps it as `{ byte = n }`, so it is ignored too.
- A scenario starts with an infinite `Time.update()`, in Java and in the replay: that is what sets `Time`'s private clock
  back to 0. Without it the buildings' timers depended on which scenarios ran before.
- A `HeatCrafter` with no heat requirement never runs: Java's efficiency is NaN (`test-coldheat`).

## Next

Nothing is left in the lane's row. `lane/production-12-play-erekir` is the last slice, in review. Not played yet on Erekir:
the attack on the enemy's core, and the sectors after The Onset.

Every parity scenario of the lane agrees with Java, and nothing in its folders waits on another lane any more.
`tests/productiondraws.luau` still has stand-ins for `drawPlaceText`, whose texts it compares as they are asked for, and for
`drawPotentialLinks`.

## Open problems

- `tools/extract/run.sh` can fail with "two runs wrote different dumps" in `editor-screen.json` (`defense`):
  `MapGenerateDialog` makes its preview on `Vars.mainExecutor`, whose thread is done sooner or later.
  `VectorsEditorGenerate`'s `Direct` executor is what `VectorsEditorScreen` lacks.
