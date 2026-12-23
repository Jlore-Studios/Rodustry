# Lane: world

See [LANES.md](../LANES.md). The rules for a block's building class are in
[ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md).

## Done

- Slice 1 (`lane/world-01-building`): how a block's building class is defined and made (`buildClass`, `construct`,
  `Building.instanceOf`, `BuildClasses`), `timerField`, and calls that reach a subclass's override in the methods
  BuildingComp already had.

- Slice 2 (`lane/world-02-building-behavior`): Building's behavior, Tile's writes (`setBlock`, `setFloor`, `setOverlay`,
  `remove`, their events and the `@Remote` statics), World's map load, `Block.sumAttribute` and `percentSolid`, and the
  local `gen/Call`. `tests/worldreplay.luau` replays `VectorsWorld.java`'s 4,000 random operations, and the production
  lane's worlds run whole.

- Slice 3 (`lane/world-03-construct`): `ConstructBlock.ConstructBuild` and its world calls, so `Build.beginPlace` and
  `beginBreak` run whole. `world-construct.json` holds 4,000 of Java's operations on construction sites.

- Slice 4 (`lane/world-04-indexer`): `Vars.initWorld()`, and the indexer, the teams' registries, the plans of destroyed
  blocks and the placement limits in both world replays.
- Slice 5 (`lane/world-05-units`): what `Build` and dying buildings waited on the bullets lane for. A building explodes,
  splashes and leaks; units stop a solid block. `world-ruin.json` is the third replay.

- Slice 6 (`lane/world-06-root`): `Vars`' constants and directories, `checkLaunch` and `finishLaunch`; `ContentLoader`'s
  `ContentInitEvent`, `load`, and what a method raises; `World.filterContext`; a building's name and cursor; `Build`,
  which is complete. `VectorsWorldMaps.java` writes Java's constants, 36 maps loaded through every filter, and what 36
  buildings show.
- Slice 7 (`lane/world-07-colors`): `ContentLoader.loadColors`, and `Vars.loadSettings`, `loadLogger` and
  `loadFileLogger`, held to Java by `world-launch.json`. The world replays run on the real `Logic`.
- Slice 8 (`lane/world-08-displays`): `Block`'s bars, `BuildingComp`'s `display`, `displayConsumption` and `deselect`,
  and `Tile.display`, held to Java by `world-displays.json` (`VectorsWorldDisplays.java`). `Block`, `Tile`,
  `BuildingComp` and `ConstructBlock` are complete.

- Slice 9 (`lane/world-09-sectors`): `World.loadSector`, on four of the game's preset maps and five generated sectors, one
  with an enemy base, held to Java by `world-sectors.json`; and `Vars.locales`. `World` and `Vars` are complete.
  `lane/distribution-07-planets` is merged in for its `FileMapGenerator`, which loads the presets' maps.
- Slice 10 (`lane/world-10-sweep`): `MapObjectives` is complete, and what still ran only here or waited for a class that
  is ported now is wired. The wave spawner, landing pads, automatic doors, target dummies, cores, unit factories and
  assemblers, cargo loaders, fireballs and logic's world instructions go through `Call`, so a server's clients hear of
  them. `world-calls.json` (`VectorsWorldCalls.java`) holds each alone, as a server and as a client, with every packet.
  The specs lost their stand-ins and waits for classes that are here.
- Slice 11 (`lane/world-11-reading`): the second reading of `editor/` and `graphics/`, below.

## A second reading of editor/ and graphics/ (slice 11)

Read side by side with upstream's Java, both files whole, on 2026-12-23. **Nobody needs to read these again**: every
file of `core/src/mindustry/editor` with `data` (28) and of `graphics` with `g3d` (38; `IntelGpuCheck` and `NvGpuInfo` are
`skip`).

What it found in `graphics` is in `SecondReadingDrawf.spec` and `SecondReadingFloor.spec`, held to `world-reading.json`
(`VectorsWorldReading.java`, which looks for the cases where sums in doubles give another answer):

- `Drawf`'s dashed lines cast a length in doubles, so a line between two places off the grid could have a dash more or
  less than Java's; `limitLine` compared with a sum in doubles, so it could draw a line where Java draws none, or none
  where it draws one; and `spinSprite`'s second sprite could be a step of opacity off.
- `FloorRenderer`'s range of chunks on screen was cast from doubles: with the camera's edge on a chunk's, it had a chunk
  more than Java's.
- `FloorRenderer` and `MenuRenderer` log how long they took, at the level debug.
- `LoadRenderer.spec` failed when it ran alone: it needed the key bindings that another spec had loaded.
- Two specs failed by what ran before them in their process. `tests/globals.luau` now recycles the dead entities that wait
  for it before each spec (each asks for random numbers), and drops the stat categories a spec made.

What it found in `editor` is in `SecondReadingEditor.spec`, held to `world-reading-editor.json`
(`VectorsWorldReadingEditor.java`, which types and pastes what hardly anyone does into the dialogs):

- Pasting a marker's JSON into the objectives added it as an objective. Java adds nothing.
- Loading waves with a word for a number raised an error out of the click, with no message and the menu left open. Java
  says "@waves.invalid" and closes it. The other places that log what a `pcall` caught make a `Throwable` of it first.
- `WaveGraph` counts units in an int, which wraps, and picks its axis by a float: 100,000,001 units had an axis up to
  200,000,000.

Seen and left in `editor`: past 2,000,000,000 units, Java's `WaveGraph.nextStep` never ends, and the port's returns. Its
bars are in the order of the units, where Java's are in an identity hash's. `MapLocalesDialog`'s search for an icon
doesn't throw where Java's can. `MapImagesView` reads a zip's images one by one, not on threads.

Seen and left in `graphics`, since nothing shows it: `dashLineDst`'s 1.6 and the shadows' 0.4 are floats now, but two
million random cases found none that differs. A comparison with `1f/255f` or `0.0001f` gives the same answer in doubles for
every float. `MinimapRenderer.update` draws the whole pixmap once where Java goes pixel by pixel. `CubemapMesh.dispose` has
no map to dispose of.

## Playing on a phone (slice 12)

Played by touch in the play tool at 667 by 375 (an iPhone SE's), 851 by 392 with a notch, 874 by 402 and a tablet's
1180 by 820. What was wrong, and is now right:

- The window left out what is beside a phone's notch, and touches and the view disagreed there. It is the whole screen
  now, and what isn't free is the scene's margins (`HostGraphics.measure`).
- The interface was a third too large. Lane `ui` found it too, and its `HostGraphics.phoneScale` stays; it goes by the
  insets measured here, so a phone's bottom edge counts.
- A prompt's buttons lay under the phone's keyboard (`TextPrompt`).
- Dialogs taller than what Roblox's bar leaves ran over their title and buttons: the map editor and its menu, the
  campaign's choice, a map's page, the color picker. What doesn't fit scrolls now (`roblox/client/Fitting`).
- Nobody could control a turret, by mouse either: its unit is in no group, so the server refused its id. It is told by
  the block's place now (`Outbox`, `Intents`, docs/API.md), as `TypeIO.writeUnit` tells it.
- The effect of taking a turret over failed (`Fx.unitControl` called a field), and one draw that fails among sorted ones
  ended the client, since cleaning up failed too (`DrawList.abandon`).
- Roblox's own stick and jump button are off, and the notice about chat no longer names only a key.

Open: the logic editor (`LogicDialog`, `LCanvas`, `GlobalVarsDialog`) works out what it holds, but nothing draws it, so a
processor can't be edited on any screen. It is for the `ui` lane. As upstream's do, a block's configuration and a core's
items can go past the edge of the screen, and the view can be dragged with them open.

## Next

Every file in the row is `tested`. What the sweep left is under Needs, each with its lane. After that, the bugs that
others find here, or a new row.

## Decisions

- `Vars.initWorld()` makes the world, the wave spawner, the indexer and the pathfinder, which listen to `Events`. It is
  apart from `Vars.init()`, which specs call many times without a world. The next call of either drops the last one's
  listeners (`Events.collect`); one left over would index every building twice.
- `Vars.headless` is false by default, as Java's static is. A host or a spec without a renderer sets it, or a tile write
  errors "Vars.renderer isn't set". So does whatever asks for a part of the game its host hasn't made.
- Upstream collects a building's neighbors in an `ObjectSet` hashed by identity, whose order is arbitrary. The port keeps
  the order they were added in. `VectorsWorld.java` and the parity runner make Java do the same (`Tile.tileSet` too).
- What only tells `Vars.indexer` or `Vars.pathfinder` of a change is skipped while they are nil. `Vars.fogControl` errors
  when asked.
- A port of a method that upstream calls as `Call.x(...)` calls `Call.x(...)` too, never the method itself: only `Call`
  sends it to the clients.
- `ConstructBuild.construct(Unit, ...)` is `constructUnit`: a building class's `construct` is its constructor.
- `ConstructBlock.isVisibleTile` answers for `Vars.fogControl` while it is nil: without fog, everyone sees every tile.
- A server draws build sounds' pitches from `Mathf.rand`, as upstream's does, at most once every 32 ms of simulated time.
- An untagged array config value is an `int[]` or a `Point2[]` by its first element.
- A block's own `buildClass` field comes before its class's, for Java's anonymous subclasses.

- `Vars.emptyTile` is made by a listener of `ContentInitEvent` that Vars adds once, as it loads: upstream's `init()` runs
  once in a process, and here it can run many times. `Vars.init()` sets the field nil, since its blocks were the last
  content's.
- `Vars.init()` finds its directories in the settings' data directory. A host without settings, or without `Core.files`,
  has only the ones made anywhere (`maps/`, `previews/`, `saves/`, `assetCache`).
- `Vars.init()` reads `Vars.locales` where the host has the game's `locales` file, and leaves them nil without it: Java's
  init throws there, and few hosts here have the game's files.
- Loading a map makes a new `Vars.state` (`Logic.reset`). What goes on after a load reads `Vars.state` again.
- `Vars.loadLogger` prints with Luau's `print`, as `Log`'s own handler does.
- `Vars.player` is read as the entities lane's Player will be: `team` is its field.

## Needs

What the sweep left because another lane has the file:

- `arc`: `UI.init`'s nine absent dialogs (`lane/arc-16-save-dialogs` wires them), and `SchematicsDialog.SchematicImage`,
  which `game`'s `LaunchLoadoutDialog` waits for.
- `ai`: `SettingsMenuDialog`'s `control.setInput` and `JoinDialog`, and `InputHandler`'s message for a missing
  `Vars.netClient`.
- `ui`: `roblox/client/Launcher`'s warning that `MobileInput` isn't ported, which it is.
- `power`: `BurstDrill.applyCurve` for a curve that only the dump names.

A test that depends on its company: `core/logic/Logic`'s "weatherset ..." fails when `core/game/Saves` ran before it in the
same process, on `main` too (`lune run tests/run core/game/Saves core/logic/Logic`): one random number more is taken. CI
has the two in different parts. For `saves` or `systems`.

What stays an error by design: Java's library beyond what the game uses (`src/core/java`, `Streams` into a `ByteBuffer`,
`Json` of a type nobody knows, a shader for a `CacheBatch`), and a content pack's class that isn't there. `Net` has no
`handleException`: only Arc's own transport calls it.
