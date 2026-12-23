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

`lane/distribution-07-planets` (on `train/1223-0600`, with `lane/maps-03-planets` and `lane/maps-04-g3d` merged in, and
then `train/1223-0730`): the maps lane's open work, which the coordinator asked this lane to take over.

- **The maps lane is awake again.** It pushed `80dec15f` to `lane/maps-04-g3d` at 05:51 UTC, which is merged here, and
  `lane/maps-05-planet-drawing` since, which is built on this branch's merge of both. It has `graphics/g3d` and what
  draws a planet. This lane has the planets' generators, g3d's math, `SectorDamage`, `FileMapGenerator` and
  `MapPreviewLoader`.
- The generators of Serpulo, Erekir and Tantros to their ends: the core, the waves and the enemy's base.
  `PlanetSectors.spec` makes 11 whole sectors, six of them with a base (up to 1,162 buildings), and holds each row, every
  building's bytes, the rules, the waves and the next random numbers to Java.
- `SectorDamage`: 20 bases, attacked over and over, in `data/upstream/vectors/sectordamage.json`.
- `FileMapGenerator`, on 16 maps that Java's `SaveIO` wrote; `LogicFilter.apply`; `MirrorFilter.draw`;
  `GenerateFilter.name`. `MapPreviewLoader`, whose guards of a server's rules run against Java's for 1,200 operations.
- The content's own planets and presets get their generators' classes (`ContentData`, `SectorPreset`).
- Vectors: `VectorsMaps.java` has the sectors, the bases, the file maps and the scripts. `VectorsDistribution.java` has
  the attacks, the mirror's guides and the preview's guards.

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
  Texture)`, upstream's names. No lane has them yet, so the replay stands in for them.
- A sound isn't played, but its random pitch is still drawn, so the random numbers stay Java's.

## Next

1. The mass driver's shot, once a bolt updates: `BridgesReplay.spec` fails then, to say so. `mass-driver`, the parity
   scenario, waits for the same. `conveyor` waits for `Logic.play`'s loadout, which `lane/game-04-logic` has. The
   lane's other scenarios agree with Java.
2. `playerSpawn` and `onControlSelect`, once `UnitType.create` (`lane/entities-04-unitcomp`) and `Player` land.
3. The blocks' item pickers, the stats' texts, the capacity bar and `beginLaunch`'s fade, once the scene's tables land
   (`lane/arc-08-layout` has `Table`).

4. `AsteroidGenerator` past its core: its background is a `PlanetParams` (`lane/maps-05-planet-drawing`). The rest of
   its `generate` is in its Java file's last ten lines.
5. `FileMapGenerator.load`, `named` and `new(preset)`: SaveIO, `Maps.loadInternalMap`, `Vars.emptyMap`, and
   `World.FilterContext` (`lane/world-06-root` has it). The spec's `load` stands in for them and says what each does.

## Needs

- `saves`: `SaveIO.load` and `MapIO.createMap`, for a preset's map.
- `ui`: `gen/Icon`, for `SectorPreset.loadIcon`, and the filters' option widgets (`FilterOption.build`).

- `game`: `Logic.play` giving each core its loadout.
- `bullets`: a mass driver's bolt updating.
- `units` and `entities`: `UnitType.create`, `Player` (a core's spawn), BlockUnitUnit (a router's `unit()`).
- `ui`: ItemSelection's table, and fonts for the reason a core can't be placed.
- `view`: the Renderer's landing time and display scale, `Core.assets`, and sounds (a core's game over).
- `liquids`: `LiquidBridge`, the only bridge that uses `ItemBridgeBuild.acceptLiquid`.

## Open problems

- A mass driver's shot isn't proven: one world stops where the bolt would fly. What a shot does as it lands is.
- Unproven for the same kind of reason: a core's spawning and units riding conveyors.

**Mutation check:** random samples: 373 of the 1,494 one-token mutants of slice 3, and 130 of the drawing's 772 for slice
4 (two earlier runs were stopped part way). What they found missing has a world now. By reading them, the survivors that are left change nothing a server or
the draw list shows (equal angles, factors of 1, alphas over 1, sentinels, effects), or wait for units or bullets. The
other mutants weren't run. Slice 5's 160 in CoreBlock all were: what survived is a threshold met exactly, a color set
again before it is used, and an alpha over 1.

**Memory:** the suite needs about 4 GB for each of `--jobs 4`'s parts, so a 16 GB machine can kill one. `--part k/12`,
three at a time, stays under 7 GB.
