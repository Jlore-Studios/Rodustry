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
  with an enemy base, held to Java by `world-sectors.json`; `FileMapGenerator` loads its map's file; `Vars.locales`.
  `World` and `Vars` are complete.

## Next

The row is done but for what is under Needs. `ContentLoader` waits for `Mods.handleContentError`, which
`lane/mod-10-mods` has, with the call in place.

## Decisions

- `Vars.initWorld()` makes the world, the wave spawner, the indexer and the pathfinder, which listen to `Events`. It is
  apart from `Vars.init()`, which specs call many times without a world. The next call of either drops the last one's
  listeners (`Events.collect`); one left over would index every building twice.
- `Vars.headless` is false by default, as Java's static is. A host or a spec without a renderer sets it, or a tile write
  errors "not yet ported (renderer)".
- Upstream collects a building's neighbors in an `ObjectSet` hashed by identity, whose order is arbitrary. The port keeps
  the order they were added in. `VectorsWorld.java` and the parity runner make Java do the same (`Tile.tileSet` too).
- What only tells `Vars.indexer` or `Vars.pathfinder` of a change is skipped while they are nil. `Vars.fogControl` errors
  when asked.
- `src/core/gen/Call.luau` runs a remote call's method here and sends nothing. `tileConfig` holds InputHandler's logic
  until InputHandler is ported.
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
- A preset from the content dump has its map's name and tags but no file. `FileMapGenerator.generate` finds the file, so
  content can be made before there are files.
- Loading a map makes a new `Vars.state` (`Logic.reset`). What goes on after a load reads `Vars.state` again.
- `Vars.loadLogger` prints with Luau's `print`, as `Log`'s own handler does.
- `Vars.player` is read as the entities lane's Player will be: `team` is its field.

## Needs

- `mod`: `Mods.handleContentError` (`lane/mod-10-mods`), all `ContentLoader` lacks.
- `liquids`: the consumers' `build` (`lane/liquids-09-previews`), which `displayConsumption` calls and which errors until
  then.
- Any lane with a building whose `getCursor` errors (LaunchPad, LandingPad, Accelerator, Reconstructor, LogicBlock,
  MessageBlock): `Building.getCursor` works now, so theirs can call it.
