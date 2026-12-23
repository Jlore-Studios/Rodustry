# Lane: distribution

See [LANES.md](../LANES.md). It owns `world/blocks/distribution`, `world/blocks/storage` and `world/blocks/sandbox`.

## Done

`lane/distribution-03-storage` (it contains `-01-items` and `-02-bridges`, so the three are one pull request):

- Every building class of the three folders, each in its block's module: conveyors, stack conveyors, ducts, junctions,
  routers, sorters, gates, bridges, mass drivers, unloaders, containers, cores and the sandbox sources and voids.
  `ChainedBuilding`, and `Autotiler`'s blending.
- `tools/extract/VectorsDistribution.java` runs 51 small headless worlds in Java (scripted ones and random ones) into
  `data/upstream/vectors/distribution{items,bridges,storage}.json`. `tests/distributionreplay.luau` replays them on the
  port's own Building, Tile and World, from `ItemsReplay`, `BridgesReplay` and `StorageReplay`. Every sample is held to
  the bit: each building's save bytes, the fields it doesn't save, the update order and the random numbers' state.
- What stays partial there: drawing, the UI, Placement's paths, and what Needs lists.

`lane/distribution-04-drawing` (on top of `train/1223-0434`):

- Every `draw*`, `load` and `icons` of the three folders' blocks but a core's launch and landing, `Autotiler`'s
  slices, and `Block.findPlan`.
- A dragged line of belts and a path of bridges, through the ui lane's `Placement` (`handlePlacementLine`,
  `changePlacementPath`). Java's answers are `Placement.spec`'s.
- The harness's `View` draws the buildings of every world after each step, with the game's sprite sizes, and what
  placing a bridge or a mass driver shows. `tests/distributiondraws.luau` draws the same on the port's buildings. To keep
  the logs small, `View` leaves out a building that draws the same sprites as an earlier one of its block and rotation.
- The world "plans" draws random plans, which tile and link with those around them. A world's `client()` lets stack
  conveyors look at their neighbors as a client's do, which a headless game skips.

`lane/distribution-05-core` (on top of slice 4):

- A core's launch and landing (`drawLaunch`, `drawLanding`, `zoomLaunch`, `updateLaunch`), its fall under `coreCapture`,
  its unit cap (`sense(maxUnits)`), and what it does as a server's, a client's or its player's own.
- Worlds "cores launching", "cores falling", "sector cores falling", "cores online" and "own cores hit". The harness's
  `seen(true)` runs a world's operations as a client's and logs every effect that comes to life and every building's
  destroy sound. `tests/distributionreplay.luau`'s `look` does the same. The full cores and the stack conveyors use it.

`lane/distribution-06-proofs` (on top of `train/1223-1130`):

- `MixedReplay.spec` replays 20 more worlds, `distributionmixed.json`. Thirteen are the lane's blocks thrown together at
  random (`jumble`), run while they are set, filled, boosted, switched off and torn down. A `plain` world logs no draws,
  only the random numbers' state after each step, so it stays small. The rest are units that ride belts, a router's own
  unit, what a plan becomes among others, the bridges' links and reaches, cores set down and upgraded, each older format
  a save may hold ("old saves"), and "what was left", a row for each gap the mutants showed.
- `Junction`, `Router`, `MassDriver`, `Sorter`, `DuctRouter`, `Unloader`, `DirectionalUnloader`, `ItemSource` and
  `LiquidSource` are whole. A driver makes its own bolt, as Java's field does: `ContentData` drops the one its
  constructor registers, since the dump has it as an entry. The junction's and the driver's stats have their texts.
- The six blocks with an item picker call `ItemSelection` with Java's arguments (`Pickers.spec`).
- What still says it isn't ported is `CoreBlock`'s, in Next.

`lane/distribution-07-planets` (on `train/1223-1230`, with `lane/maps-03-planets` and `lane/maps-04-g3d` merged in): the maps lane's open work, which the coordinator asked this lane to take over.

- **The maps lane is awake again.** It pushed `80dec15f` to `lane/maps-04-g3d` at 05:51 UTC, which is merged here, and
  `lane/maps-05-planet-drawing` since, which is built on this branch's merge of both. It has `graphics/g3d` and what
  draws a planet. This lane has the planets' generators, g3d's math, `SectorDamage`, `FileMapGenerator` and
  `MapPreviewLoader`.
- The generators of Serpulo, Erekir and Tantros to their ends: the core, the waves and the enemy's base.
  `PlanetSectors.spec` makes 13 whole sectors, six of them with a base (up to 1,162 buildings), and holds each row, every
  building's bytes, the rules, the waves and the next random numbers to Java. Two are asteroids, whose background is a
  `PlanetParams`. `PlanetGenerators.spec` has two flooded sectors (112 and 256), which few are.
- A headless Java has no map colors, which are the icons', so the globes' vectors give each block one of its own.
- `SectorDamage`: 20 bases, attacked over and over, in `data/upstream/vectors/sectordamage.json`.
- `FileMapGenerator`, whole: 16 small maps that each side writes, loads and lands on; the file that a name finds; and five
  presets' own maps from upstream's assets, with their filters. Loading a save makes a new `Vars.state`, so what follows
  a load must ask for it again. `LogicFilter.apply`; `MirrorFilter.draw`;
  `GenerateFilter.name`. `MapPreviewLoader`, whose guards of a server's rules run against Java's for 1,200 operations.
- The content's own planets and presets get their generators' classes (`ContentData`, `SectorPreset`). A dumped preset's
  map is a `Map` of the dump's size and tags, with the file `FileMapGenerator.find` finds, so that content loads without
  reading 60 files, as Java does. A host that sets `Vars.tree` does it before the content's `init`.
- Vectors: `VectorsMaps.java` has the sectors, the bases, the file maps and the scripts. `VectorsDistribution.java` has
  the attacks, the mirror's guides and the preview's guards.

`lane/distribution-08-core-ui` (on slice 7): what a client's player sees of the lane's blocks.

- `CoreBlock` is whole: the teams that it can be set to, the capacity bar, the unit's table in its stats, and the image
  that fades and the text that is told as it lands and launches.
- `CoreMenus.spec` holds these to Java, with the lane's six pickers and every bar of its blocks, in
  `distributionmenus.json`. `VectorsDistribution.java`'s `Menus` writes it by way of `VectorsPayloads.java`'s
  `MenuScenario`, so running it alone needs `VectorsPayloads.java`, `VectorsPower.java` and `VectorsView.java` with it.
- A sorter and a duct router tell the minimap when they are configured, which they hadn't.
- `MixedReplay.spec`'s "steered routers" are routers that a player steers.
- A world's entity ids count the worlds before it, so a new world in `VectorsDistribution.java` changes the `id`s in
  `sectordamage.json` too. Compare every file the harness writes, not only the one you meant to change.

## Conventions and decisions

- A building's field that hides one of Building's takes the `Field` suffix, and Building's keeps the name:
  MassDriverBuild's float `rotation` is `rotationField`.
- Java keeps `proximity`, the wake-up order and the `ContainerStat` pool in the order of identity hashes, so two runs of
  upstream can differ. The harness sorts them (`wake()`, `settle()`), and the replay does the same. To check that a log
  doesn't depend on hashes, run the harness with `JAVA_TOOL_OPTIONS="-XX:+UnlockExperimentalVMOptions -XX:hashCode=0"`:
  the files must come out the same.
- The harness steps a world as `Logic.updateEntities` does, but skips `updateTeamStats` (the port's isn't there yet).
  The logs are the same with it and without.
- No upstream block is a `DuctJunction`, so the harness and the replay each make one.
- `Block.findPlan` finds in a list whose `isQueryEachable` is true, which stands for `instanceof QueryEachable`. The ui
  lane's `InputHandler.QueryEachable` must set it.
- `src/core/core/Renderer.luau` has only the three opacities, which blocks read as statics. The rest is the view lane's.
- A server never learns which sprites aren't square, so the worlds "round neighbors" mark some (`square`).
- Nothing may die for good while a world is `seen`: upstream's scorch draws from the world's random numbers, and the
  port's `Effect` keeps a client's draws apart. A captured core leaves no scorch.
- The launch reads `renderer:getLandTimeIn()`, `getDisplayScale()` and `isLaunching()`, and `Core.assets:get(name,
  Texture)`. The Renderer has them now; the replay still gives its own, so that a world says how far a landing is.
- A sound isn't played, but its random pitch is still drawn, so the random numbers stay Java's.

## Next

Nothing in the lane's folders waits. The filters' option widgets are in the maps lane's #228.

## Needs

None.

## Open problems

None.

**Mutation check:** the samples were random: 373 of the 1,494 one-token mutants of slice 3, 130 of the drawing's 772 for
slice 4, and all 160 of slice 5's in CoreBlock. For slice 6 the 271 that had survived a wider run of the three folders ran
again, and what still survived was read one by one. Each real gap has a world now. The rest change nothing a server or the
draw list shows (angles a whole turn apart, factors of 1, alphas over 1, thresholds met exactly, guards against repeated
work), or are in what a player does to a router or a core, which slice 8 has worlds and menus for. 533 of that run's mutants haven't
been tried. For slice 7, 272 of the planets', the maps' and g3d's: each real gap has a case now. What still survives
changes no result: a capacity, a product with 0, a shortcut for equal objects, an index past a clamp, `insanity`, which
nothing sets, and an oil extractor in a base, which no base has.

**Memory:** the suite needs about 4 GB for each of `--jobs 4`'s parts, so a 16 GB machine can kill one. `--part k/12`,
three at a time, stays under 7 GB.
