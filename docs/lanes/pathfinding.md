# Lane: pathfinding

See [LANES.md](../LANES.md). The lane's Java vectors come from `tools/extract/VectorsPathfinding.java`, and the
renderers' from `tools/extract/VectorsRenderers.java`.

## Done

- Slice 1 (`lane/pathfinding-01-flowfield`): `PathfindQueue`, `Astar` and `Pathfinder` (flow fields), each held to
  Java's output on three small worlds, as loaded and after edits.
- Slice 2 (`lane/pathfinding-02-indexer`, stacked on slice 1 and on `lane/game-01-rules`): `BlockIndexer` and
  `WaveSpawner`, held to everything Java's hold and answer over runs of operations on a world. The specs of slice 1 now
  run on them.
- Slice 3 (`lane/pathfinding-03-control`, stacked on slice 2): `ControlPathfinder`, held to Java's clusters, rays and
  every step of 33 units crossing four worlds that change as they go, and `UnitGroup`, held to Java's places to the
  bit. Slice 10 has the overlay `showDebug` draws.
- Slice 4 (`lane/pathfinding-04-world`, on slice 3, `lane/world-04-indexer`, `lane/ai-01-controllers` and merge train
  6): the specs run on the port's own `World`, `Tile` and `Building`, `WaveSpawner`'s shockwave does its damage,
  `BlockIndexer` sorts a prebuild AI's plans, and `Vars.initWorld()` makes `controlPath` too.
- Slice 5 (`lane/pathfinding-05-bases`, on slice 4 and merge train 1223-0420): `BaseRegistry`, held to how Java sorts all
  210 base parts, and `BaseBuilderAI`, held to Java's runs in six worlds, to thousands of tries at placing a part and to
  the units its cores make. Slice 7 finished both.
- Slice 6 (`lane/pathfinding-06-renderers`, on slice 5 and `lane/view-06-blocks`): the coordinator gave this lane the
  renderers, which draw as [view.md](view.md) says. `BlockRenderer`, `FloorRenderer` and `CacheLayer`'s shader layers,
  with Arc's `FrameBuffer` and `CacheBatch`, held to every step of Java's in 104 frames of five worlds that change, and
  to what is in each chunk. `Voronoi`, held to Java's to the bit.
- Slice 7 (`lane/pathfinding-07-schematics`, on slice 6 and merge train 1223-0535): `BaseRegistry` and `BaseBuilderAI`
  on the port's own `Schematics` and `UnitType.create`, with the game's own files of the base parts, each read as Java
  reads it. The rest of `ItemUnitStance`.
- Slice 8 (`lane/pathfinding-08-fog`, on slice 7): `FogRenderer`, `EnvRenderers`, `ParticleRenderer` and
  `OverlayRenderer`, each held to Java's step by step. `tests/frames.luau` is the comparison all the renderers' specs
  share.
- Slice 9 (`lane/pathfinding-09-menus`, on slice 8 and merge train 1223-0730): `MenuRenderer`, held to Java's tile by
  tile over ten seeds, with its lists and frames, and `DebugCollisionRenderer`.
- Slice 10 (`lane/pathfinding-10-minimap`, on slice 9, `lane/view-09-loading`, `lane/production-06-saves` and an earlier
  `lane/maps-05-planet-drawing`): `MinimapRenderer`, held to Java's by every pixel of its picture over three worlds as
  they change, and by all it draws in 42 frames. A sorter, a duct router and a light have it paint them anew.
  `ControlPathfinder`'s debug overlay, with which `ai/` has nothing left of this lane's.

- Slice 11 (`lane/pathfinding-11-walks`, on slice 10): five parity scenarios of units finding their way. Commanded ones
  on land, on legs and by sea (`path-commands`, `path-legs`, `path-naval`), and waves of ships and of what goes through
  walls or over them (`waves-naval`, `waves-walls`).
- Slice 12 (`lane/pathfinding-12-astar`, on slice 11, merge train 1223-1500 and `lane/bench-04-native`):
  `ControlPathfinder.clusterAstar` keeps what it knows of the nodes in buffers. The worst tick of the bench's `serpulo`
  as it opens is 1.0 s, from 4.9 s (both on native code, slice 4 of bench). The worlds end the same.
- Slice 13 (`lane/pathfinding-13-clusters`, on slice 12): `innerAstar`, which finds what joins a cluster's portals, reads
  what the cluster's tiles cost once and searches a grid. That tick is 0.73 s, and `hex`'s 0.16 s, from 0.41 s.
- Slice 14 (`lane/pathfinding-14-repeats`, on slice 13): `clusterAstar` follows edges compiled into a buffer for each
  cluster, doesn't follow a node's again at the same cost, and runs once for all the units a pass sends from one node to
  another. `serpulo`'s worst tick is 0.41 s, from 0.72 s.
- Slice 15 (`lane/pathfinding-15-budget`, on slice 14 and merge train 1223-1900): a pass of `ControlPathfinder` rests
  when its searches have looked at `PathClock.maxSearch` nodes in an update, and goes on in the next. `serpulo`'s worst
  tick is 60 ms, from 411, and none after the first is over 48 ms.
- Slice 16 (`lane/pathfinding-16-fields`): the flow fields and the rays. Both `updateFrontier` and `updateFields` work on
  the queue's own fields in place, and `raycast` and `raycastRect` ask a tile's cost only when it holds something else
  than the last. On `serpulo`: `Pathfinder.run` 1.6 to 0.7 ms a tick, `getPathPosition` 1.25 to 0.8, and the control
  fields of the first 120 ticks 146 to 53 ms.
- Slice 17 (`lane/pathfinding-17-mutants`): a mutation check of the lane's ten files of `ai/`, one token broken at a
  time, 4,435 breaks. It found no fault in the port, and tests for what no test noticed. "What the mutation check
  leaves" has the rest.

## Next

Nothing. The lane is closed; its files take fixes only. If someone goes on with mutation checks of `ai/`: `RtsAI`,
`UnitCommand`, `UnitStance`, `ItemUnitStance` and `ai/types` have had none, and `Astar` had its own before
merge train 32 gave it ranks and rests.

What is left of `getPathPosition` is about 5 µs a call for its own bookkeeping. Tried there without a gain, so left as
upstream has it: no hitbox before it is needed, and the target loop without looking a tile up twice.

## Decisions

- **How the renderers are held to Java.** Upstream's own run, headless: Arc's `Gl` calls go through an interface, and
  `VectorsRenderers.gl()` stands in for a driver, noting what is drawn into what. A chunk's contents are read back from
  its mesh. The next renderers can use the same.
- **Cached chunks.** A chunk's layer of the floor, or of cached blocks, is a draw list of its own, and the frame draws
  it with a step `{ name = "list", list, disposed }`. `FloorRenderer`'s header has what a host needs to know, and
  `FrameBuffer`'s the two steps that draw into a buffer.
- **The environment's page.** Upstream draws an error in place of a floor sprite that isn't on the atlas's page for the
  environment. `Texture.page` says which sprites are: `tools/sprites` marks them in `SpriteData` with an `@`.
- **A player's `team` and `unit` are fields**, as the entities lane's `Player` has them. `FogRenderer`, `BlockRenderer`
  and `OverlayRenderer` read them so. Much of the older code here still calls `player:team()`.
- **What `OverlayRenderer` asks for and doesn't have yet:** the input handler's and the HUD's methods it calls (ui),
  and until `lane/view-08-fonts` is in, `Block.drawPlaceText` and `drawDisabled`, which error "not yet ported".
- **`MenuRenderer.spec`'s player** has a `team` that is a field and can be called, from when `UnitType.draw` called it.
- **A menu belongs where no game runs.** `MenuRenderer.new()` puts its world in `Vars.world` and draws from
  `Mathf.rand`, as upstream's does. Once it is made, drawing it asks for no random number.
- **Particles are never culled.** `ParticleRenderer.add` means to leave out what is off the screen, but upstream centers
  the box it asks on the particle. The port keeps that.
- **The minimap's picture** goes to its texture once an update, not a pixel at a time: `Texture.draw` copies its image.
  What its mutation check leaves are guards against painting a tile that would come out the same.
- **`FrameBuffer`'s texture is linear**, as GLFrameBuffer makes it. It was nearest here until the minimap's spec, which
  asks how it leaves the fog's textures.
- **What the renderers' mutation check leaves.** Checks that save work and change nothing (clearing `dirtyChunks`, which
  a chunk's `dirty` guards too), or that a caller has made already; `updateRender` of an overlay, which no upstream
  overlay has; the least `brokenFade` that draws; and in `Voronoi`, ties that need two vertices at one height.
- **Threads.** Upstream's two pathfinding threads are a pass of their loop at the end of each game update. A pass takes
  at most `PathClock.maxSteps` tiles off a field's frontier, in place of upstream's time limit, so the same game always
  gives the same fields. Change it there if a big map's updates get too long. A whole field of a 500x500 map takes
  about 0.14 s under Lune.
- **The clock.** `PathClock.ticks` counts the game's ticks (`Time.delta` each update). Upstream's milliseconds are read
  as 60 ticks a second.
- **`vars()` keeps `Vars`.** A `require` on every call took most of the time: keeping the module made a path query 8
  times faster and cluster building 5 times. In slice 6 `Tile`, `World` and `Floor` keep theirs too: caching a chunk of
  the floor went from about 0.34 s to about 0.01 s. A `require` costs 18 us under Lune, and `PosComp`, `BuildingComp`,
  `TeamComp`, `VelComp`, `Block` and some thirty more modules still pay it on each call.
- **What a command costs.** On a 300x300 map under Lune: about 50 ms for the first path across it, 25 ms for the next to
  another place (most of it the flow field, which `PathClock.maxSteps` spreads over passes), 0.2 ms for a unit to ask
  where to go as it enters a tile.
- **The parity harness's clock for `ControlPathfinder`.** Upstream's thread looks for invalid paths once a second, and
  first after two. `ParityRun` started it a second early, and now and then a task on `Vars.mainExecutor` read the clock
  first and took the kept time meant for the loop, which then skipped a look. Only the loop's thread takes it now.
- **An upstream race left out.** Upstream's pass can hit its time limit just as a frontier empties, and then never copies
  the finished weights. Whether it does depends on the clock. Here a pass only checks the limit while work is left.
- **Upstream's `nearSolid` never clears.** The listener that should clear it on the neighbors of a removed wall counts
  the wall itself, which is still there before the change. The port keeps that, and the vectors show it.
- **Wall ores stay indexed.** Upstream never drops a wall ore from `BlockIndexer` when its wall goes: `Tile.wallDrop`
  is null by then. `findClosestWallOre` skips such a tile, and looks no further in its quadrant. The port does the same.
- **Which field a request falls back on.** When an invalid field goes, upstream gives it to every request for the same
  tile as the old field to follow, another team's and another cost's too, and the last one wins. The order is that of a
  set that hashes requests by identity, so Java's own differs. Here it is the order they were found invalid in.
- **What the mutation check leaves.** Two changes to `getPathPosition` that no test sees: skipping its case for a unit
  on its destination's tile (the walls that stop the direct ray stop the search's first step too), and calling a step
  of 3 in a field flat. In `BaseBuilderAI`: asking `validPlace` with another rotation, and flooring the rotated center
  in place of cutting it, which is a whole number anyway.
- **Payload blocks look at the wrong place.** Before placing a payload block, upstream looks for buildings about its
  position in the schematic, not in the world. The port keeps that, and the vectors show it.
- **The base parts' files.** `BaseRegistry.load` reads `basepartnames` and `baseparts/` (210 files, 101 KB) from
  `Core.files`, so a host has to have them among its assets (`FileSystem.resource`). The specs take them from
  `pathbases.json`, where Java put their bytes.
- **Loading the base parts twice** makes the ores count as floors, in upstream too.

- **The search over clusters.** `clusterAstar` numbers a node by its place, so its cost and where it came from are at
  an offset in a buffer, which is filled anew for each search. Its heap is
  `PathfindQueue`'s, written out, since the order in which ties leave it decides the way. The spec holds it to a copy of
  upstream's search on upstream's maps, node by node. Where the goal is, in tiles, and what is left from a node to it are
  kept until the search makes a cluster, which can move the portals it shares.
- **A big order over several updates.** Upstream's thread takes as long as it takes, and the game goes on meanwhile. So
  the passes run in a coroutine that stops for the update when its searches have used up `PathClock.maxSearch`, inside a
  search too, and goes on from there. Requests keep their order, and whatever comes behind them in the loop (changed
  clusters, fields) waits, as upstream's would. The limit is a count, never a time: 1 for a node, 200 for a cluster made,
  400 for a request. At 20000 the 68 units of `serpulo`'s order have their ways within 33 updates, 0.55 s.
- **Where there is no limit:** in parity, whose Java loop does a whole pass before the game goes on, so no digest
  changed; in `bench profile`, whose clock can't tell a rest from work; and in a pass a test runs with `run()`.
- **A pass's repeated searches.** `repeatedSearch` keeps what each search of a pass gave, by team, cost, start and goal,
  until a cluster is calculated or the pass ends. The way depends on nothing else, so upstream's would be the same.
- **What its mutation check leaves:** the guards for the map's edge (`cx ~= 0`, `cx >= cwidth`), where no portal is,
  and what only saves time (`nodeDone`, and leaving an edge before its cost is rounded).
- **`innerAstar` is a search for each pair of portals.** Its estimate, to the middle of the portal, is more than what
  is left to the portal's near end, so it doesn't always find the cheapest way there. `floodCost` ([paths.md](paths.md))
  has its answer from one flood over the cluster, and leaves it the pairs where ties decide. Its mutation check leaves
  the rounding of a cost before it is compared, which could only queue a tile twice.

- **What the mutation check leaves** (slice 17). The tests notice 3,933 of 4,435 breaks. Left, of each file's:
  `ControlPathfinder` 252 of 2,177, `Pathfinder` 112 of 898, `BlockIndexer` 40 of 428, `UnitGroup` 31 of 266,
  `PathfindQueue` 19 of 145, `Astar` 18 of 71, `BaseBuilderAI` 14 of 180, `WaveSpawner` 8 of 193, `BaseRegistry` 4 of
  65 and `PathClock` 4 of 12. By reading them, not by proof, they are:
  - starting values that are set again before they are read, room set aside in a buffer or a queue, a `break` that only
    saves time, a fifth round of a loop over four sides, and rounding of what is compared as equal either way;
  - what upstream can't reach either: `TilePreChangeEvent`'s clearing of near-solid tiles, since the wall it asks about
    still stands then, and `BlockIndexer`'s taking a mined wall ore off its counts, since air's `wallDrop` is nil;
  - guards for the map's edge where nothing ever asks, and one of two lines that do the same (`checkInvalid` queues a
    request itself and as one of those with its goal);
  - keys of memos (`packTiles`, `repeatedSearch`), where a break makes two keys meet only for a rare pair of tiles;
  - drawing no test looks at: `UnitGroup`'s debug lines and the effects `showDebug` makes along a path.

## Needs

- `units`: nothing from here is in the way of `UnitType.initPathType` now: both pathfinders and their cost functions are
  in. `pathCost` is a function of `ControlPathfinder.costTypes`, and `pathCostId` its index there.
- `view`: the host's part of the steps `list`, `bufferBegin` and `bufferEnd`.
- `production`: `TiledFloor` and `TiledWall` still error where they have the floor's renderer cache a tile anew.
  `Vars.renderer.blocks.floor:recacheTile(other)` is there now.
- `distribution` and `defense`: `CoreBuild`, `DoorBuild` and the turrets' buildings. Until a block names its own,
  `tests/pathworlds.luau` gives it a small stand-in, which goes away by itself.
- `entities`: `AvoidanceProcess.getAvoidance()` must return a buffer of i32 (4 bytes a tile, from tile 0), or nil.
- `game`: `Logic.update`'s part that makes and updates each team's `buildAi` (and `rtsAi`). Both classes are in.

## Open problems

- `tests/payloadreplay.luau` leaves `Vars.state.tick` where its last scenario ended. `tests/turretreplay.luau` starts
  from 0 now, since `BeamVectors.spec` failed after `AcceleratorLaunch.spec` in one process, in `main` too.
- Two specs of merge train 1223-1230 fail after another in one process, on the train itself too: `ContentParser.spec`
  after `EditorDialogs.spec`, which leaves the interface's icons loaded, and `Fragments.spec` after `PerfCounter.spec`,
  which leaves its times.
- `api/Players.spec` fails after `Bench.spec` and `Keep.spec` in one process, on bench's branch too.
- `NetClient.spec` fails after `Scene.spec` in one process, on merge train 1223-1330 too.
