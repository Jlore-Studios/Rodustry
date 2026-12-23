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

`lane/distribution-04-drawing` (it contains the slice above and `lane/view-04-drawers`):

- Every `draw*`, `load` and `icons` of the three folders' blocks but a core's launch and landing, `Autotiler`'s
  slices, and `Block.findPlan`.
- The harness's `View` draws the buildings of every world after each step, with the game's sprite sizes, and what
  placing a bridge or a mass driver shows. `tests/distributiondraws.luau` draws the same on the port's buildings. To keep
  the logs small, `View` leaves out a building that draws the same sprites as an earlier one of its block and rotation.
  The world "plans" draws random plans, which tile and link with those around them.
- `BlockRegions.spec` (view's) holds the icons and the plans on the real atlas.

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
- A sound isn't played, but its random pitch is still drawn, so the random numbers stay Java's.

## Next

1. The parity scenarios. With `updateEntities` wired into `Logic.update` by hand, and the harness headless, all of
   `conveyor-*` (but `conveyor`), `duct*`, `bridge-conveyor`, `bridge-phase`, `routers`, `sorters`, `overflow-gates`,
   `unloaders`, `core`, `sandbox-items` and `sandbox-power` agree with Java. Once the two items under Needs land, run
   `lune run tools/parity settle`.
2. Placement: `handlePlacementLine` and `changePlacementPath`, on the ui lane's `lane/ui-02-placement`.
3. The mass driver's shot, once `BulletType.create` is in: `BridgesReplay.spec` fails then, to say so.

## Needs

- `game`: `Logic.updateEntities`, and `Logic.play` giving each core its loadout. Every scenario with a building waits
  for the first, in every lane.
- `api`: `Vars.headless = true` in `tools/parity/lib.luau`'s launch, as `ParityRun.java` has it. Without it the first
  block with `drawCached` stops at the renderer.
- `bullets`: `BulletType.create` (the mass driver), `Damage.dynamicExplosion` (a captured core), `Effect.shockwaveDust`.
- `units`: `UnitType.spawn` and players (a core's spawn), `Units.getCap` (`sense(maxUnits)`), BlockUnitUnit (a router's
  `unit()`).
- `ui`: Placement (`handlePlacementLine`, `changePlacementPath`), ItemSelection, and fonts for the reason a core can't be
  placed.
- `world`: `BuildingComp`'s `draw`, `drawCached`, `drawTeamTop`, `drawSelect`, `drawItemSelection` and `drawCracks`.
  `STANDINS` in `tests/distributiondraws.luau` takes their place, each only while `BuildingComp.clientOnly` names it.
- `view`: the Renderer's landing time and display scale, for a core's `drawLaunch`, `drawLanding`, `zoomLaunch` and
  `updateLaunch`. `BasicBulletType.load`, for a mass driver's bolt.
- `liquids`: `LiquidBridge`, the only bridge that uses `ItemBridgeBuild.acceptLiquid`.

## Open problems

- A mass driver's shot isn't proven: one world stops at `BulletType.create`. What a shot does as it lands is.
- Unproven for the same kind of reason: `onDestroyed` of a core under `coreCapture`, a core's spawning, units riding
  conveyors, and a sector's core leaving its spawn is only a spec, not Java's.

**Mutation check:** a random sample of 373 of the 1,494 one-token mutants, over every file but the drawing. What it found
missing has a world now. By reading them, the survivors that are left change nothing a server shows (a client's
branches, effects, roundings of exact values, sentinels) or wait for units or bullets. The other mutants weren't run.
