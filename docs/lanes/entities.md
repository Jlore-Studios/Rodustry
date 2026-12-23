# Lane: entities

See [LANES.md](../LANES.md) and [ENTITY_COMPONENTS.md](../ENTITY_COMPONENTS.md), which is the design this lane follows.

## Done

- **Slice 1, `lane/entities-01-base`:** the assembler (`EntityProcess`, `EntityIO`), `Groups`, `EntityGroup`,
  `EntityCollisions`, and the comps that don't need a unit type: Entity, Pos, Vel, Hitbox, Physics, Rot, Draw, Damage,
  Owner, Shielder, Child, Timed, TimedKill, Items, Sync, Health, Timer, EffectState. Classes: `EffectState`, `PosTeam`,
  `PowerGraphUpdater`.
  Java's side is `tools/extract/VectorsEntities.java`. `lune run tools/entity-comps check` says whether
  `data/entities/comps.json` is what upstream declares.
- **Slice 2, `lane/entities-02-async`:** `async/` whole. Processes run in `AsyncCore.begin()`, without threads.
  `getAvoidance()` is a buffer of i32. Physics' random directions are seeded by the layer's number.

- **Slices 3 and 4, `lane/entities-04-unitcomp`** (it holds the frozen `lane/entities-03-unitcomp`): every unit comp
  (Unit, Builder, Miner, Mech, Legs, Tank, Crawl, Segment, Payload, BlockUnit, TargetDummy, the movement and tether
  comps), `Leg`, all 25 unit classes and `EntityMapping`. `InputHandler` is the ai lane's
  (`lane/ai-04-input`, merged here).
  - The proof is `tests/unitruns.luau`, over Java's `units()` in `VectorsEntities.java`. Every type that can join a game
    is moved, hurt, healed, drowned, boosted, loaded and killed at random for 260 ticks, then every builder, miner and
    carrier works. Each tick's state is held to Java's bit for bit.
  - `waves()` there has what wave groups make, with effects, items, shields and payloads, under unit caps and in
    environments that kill (`Units.unitCapDeath`, `unitEnvDeath`): the application's posted work runs after each tick.
    `mapping()` has which class each id and name makes.
  - Each spec has its share of the maps (`UnitRuns`, `UnitRunsMore`, `UnitJobs`), so that `--jobs` runs them at
    once.

- **Slice 5, `lane/entities-05-io`:** `EntityIO`'s `read`, `write`, `readSync` and `writeSync`, over
  `src/core/gen/EntityRevisions.luau`, which `lune run tools/entity-io extract` writes from upstream's revision files.
  With it, `TypeIO`'s controllers, entity lookups and `readUnitContainer`, and `UnitPayload` out of a stream.
  - `unitruns.saves()` holds it to Java's `io()`: every unit type written, read back, synced and snapped; every form a
    controller was ever written in; three random saves of every revision of every entity.
  - A comp's `syncLocal`, `noSync` and `noSerialize` name the fields with those annotations. `EntityComps.spec` checks
    them.
  - `RODUSTRY_ONLY=io` makes `VectorsEntities.java` write only that run (or `units`, `moments`, ...).

- **Slice 6, `lane/entities-06-player`:** PlayerComp, DecalComp, LaunchCoreComp and WorldLabelComp and their classes, so
  every id and name in `EntityMapping` makes its class. With them, `CoreBlock.playerSpawn` and `onControlSelect`,
  `Effect.decal`'s Decal and a wreck's pieces.
  - `unitruns.players()` holds players to Java: four of them and their connections for 1,500 ticks, taking and leaving
    units, spawning at cores, sending snapshots, pinging, typing and showing plans. `draws()` and `marks()` hold decals and
    launching cores (`tests/core/entities/PlayerRuns.spec.luau`). `Administration.spec` runs on a real Player too.
  - `NetServer.spec` keeps `tests/players.luau`'s stand-in: a real Player is among the entities a server syncs, and that
    spec counts which it sends.

- **Slice 7, `lane/entities-07-gaps`:** `unitruns.gaps()`, over Java's `gaps()`: what faults put in the unit comps on
  purpose showed no run reached. With it, `BulletType.create`'s bullet that is a unit (the bullets lane's file; only units
  were missing), which the parity worlds `ai-follow` and `turret-scathe` needed, and `Units.notifyUnitSpawn` on a server.

- **Slice 8, `lane/entities-08-fights`:** what only a client sees. Steps, dust, treads, their sounds and shakes, legs that
  break (`LegsComp.destroy`), naval wakes, `BuilderComp.drawBuilding` and its plans, `PlayerComp.drawName`,
  `UnderwaterMoveComp.draw`, and `EntityGroup.draw` and `fixedUpdate`. Every entity comp but `BuildingComp` is whole.
  - `unitruns.looks()` holds it to Java's `looks()` (`UnitLooks.spec`). There the renderer, the sounds and the input are
    stand-ins that log what they are asked, and each effect made in a tick is logged and ended.
  - Faults put in it on purpose are all caught but one that Java can't show either: a leg's explosion has no
    explosiveness, so its `damage` flag does nothing.

- **Slice 9, `lane/entities-09-join`:** the network's dialogs (`JoinDialog` with `JoinDialog.Server`, `HostDialog`,
  `AdminsDialog`, `BansDialog`, `TraceDialog`), Arc's `Http`, `ServerGroup`, `Net.discoverServers` and `pingHost`, the
  server lists' fields in `Vars`, `LegacyIO.readServers`, and all of `ApplicationTests`.
  - The dialogs, `Http` and `LegacyIO` are held to Java's by `tools/extract/VectorsEntitiesDialogs.java`, whose header has
    the format, and `tests/netdialogs.luau`, which replays it. The net, the web and the interface are stand-ins there, and
    nothing answers until a step does.
  - The web is the host's: `Http.transport(request, respond, fail)` (its header says how) sends every request. Without
    one, requests fail as they do offline. Servers nearby and pings are the host's too, in the net's provider.
  - An upstream slip is kept: a prioritized community server that answers before the list was first drawn throws in
    `addCommunityHost`.
  - `ApplicationTests`' `conveyorBench` takes 45 s of the spec's 85: it is upstream's 300,000 updates of 129 blocks.
    `testSectorValidity` loads every sector's map, about eight minutes in all, so it is apart:
    `tests/sectorvalidity.luau`, which `SectorValidity1` to `8` run in parts.
  - `Tile.setBlock` returns early where a map being made sets a block without a building over itself. A map's filters do
    that to every tile, and this halves the time the largest sectors take to load. Only plain tiles do it: the editor's
    count what they are told.
- **Slice 10, `lane/entities-10-fights`:** twelve parity scenarios, `fight-*`, one for each family of units: with those
  that were there, every unit type of the base game that can join it now fights, mends or carries by its own AI and
  weapons as in Java, the missiles that are units too.
  - They found that `Weapon` called `setRotation` and `getRotation` on a bullet, where a bullet has `rotation(angle?)`:
    a continuous weapon that turns with its unit (a vela's, a navanax') threw.
  - Probe a unit's `isShooting`, `aimX` and `aimY`: a probe can't reach into a list like `mounts`.
  - A core unit of Erekir's shoots only at damaged blocks: give it `RepairAI`. No unit upstream has `UnitSpawnAbility`.
  - `SegmentComp`, `WaterCrawlComp` and `UnitTetherComp` belong to no unit upstream, so Java makes no class of them and
    there is no run to compare with. `SegmentComp.spec` and `UnusedUnitComps.spec` build such units and hold them to
    what the Java files say. A team without a core has a unit cap of 0: a spec that adds units sets `rules.unitCap`.
- **Slice 11, `lane/entities-11-maps`:** nine parity scenarios, `map-*`, play upstream's own maps as its server does: the
  tutorial through 14 of its 17 objectives, a base of 7,751 buildings under bombers, waves until the core falls.
  - They use the harness's `map` with a `file`, which the game lane made at the same time: its loader stayed. Two
    metrics are new: `bases` (each team's totals) and `objectives` (`parity/README.md`).
  - What an objective counts: `BuildCount` only what a unit builds (give a poly `plans`), `CoreItem` only what comes into
    the core (an item source beside it).
- **Slice 12, `lane/entities-12-builders`:** the three maps of upstream's whose enemy builds its own bases,
  `map-builds-*`. Both sides of the harness load the game's base parts as they start.
  - Core units build only in attack mode with `waves` off. With waves on, the wave team's go to fight
    (`BuilderAI.useFallback`), and with neither the enemy isn't an AI team (`Team.isAI`) and they wait for commands.
  - A core of such a team holds about 2^30 of each item, so two of them pass an `int`: the metric `bases` sums in `long`.
- **Slice 13, `lane/entities-13-looks`:** how units look and move in the demo place, played with `tools/play` and compared
  with upstream's code and shaders. It holds `lane/defense-17-play`, which found the shields' edge at the same time: its
  `Shields` stayed. Fixed, all in what Roblox shows (`roblox/client/render`) but the last:
  - A unit's own shield flash (`Fill.light`) is clear in the middle and strong at the rim: one image for each (`Discs`).
  - `Draw.mixcol` turns pixels toward a color, which a tint can't: units flash white when hit and green when healed, by a
    white copy of the sprite over it (`Whites`, 8 MB of them at most, beside the 20 MB of `Prints` and out of the same
    80 MB of a client). They stay images that can be edited. One kind takes 0.02 MB (dagger) to 0.75 (oct); ten kinds, five
    of them among the largest, take 2.7. `Sources.fresh` and `repaint` make them, and `tinted`'s copies.
  - A unit in a factory shows in the build shader's color, and a block that is built fades in inside its border
    (`SpriteFrame.shaded`).
  - `ConstructBlock`'s `draw` gave the shader its method `progress` where the field is `progressField`. `WorldDraws.spec` had the same
    slip and compared the method with itself; it reads Java's number now.
  - Played and as upstream's: every family of units near and in fights, over deep and shallow water, statuses, engines,
    shadows, cells of seven teams, wrecks and falls, payloads, mining, building and healing beams, energy fields, scathe's
    missile, mechs that boost, units out of a factory.
  - In a script, `look`, `hud` and `core` go with `photo`, and on the server `kept` lasts from one `/eval` to the next.

## Next

1. More maps, or longer games.
2. What only a real Roblox can tell: the white copies' memory, and how a big fight runs with them.

Things to know:

- **`player.unit` and `player.team` are fields**, with `player:setUnit(unit)` and `player:setTeam(team)`. There is no
  `player:unit()`: `EntityComps.spec` looks for one in `src` and `roblox`. Give a spec's stand-in player fields too.
- Upstream's `PhysicsProcess.reset()` keeps `pendingAdds`, so a unit that one Java run adds and never updates pushes the
  units of the next run. `seedPhysics` in `VectorsEntities.java` empties it. If a run differs alone and with the
  others, look for state like this.
- The generated update order for units is velocity first, then comps by name. `data/entities/classes.json` has it for
  every class.
- A class makes its fields in name order. This shows where two draw random numbers: a crawl unit draws `crawlTime`
  before `resupplyTime`. `EntityProcess` sorts them.
- A method that shares a field's name is renamed: `setController`, `setUnitType` (`set(UnitType, ...)`), `setTile`,
  `setTeam`, `isDead`. Overloads by type: `senseContent`, `setPropObject`, `setPropContent`. `EntityComps.spec`'s
  `RENAMED` and `OVERLOADS` list them.
- `controller` is a field of a unit, as it is upstream: `unit.controller`, never `unit:controller()`. Specs whose
  stand-in units had the method hid this in the ai lane's files.
- The whole suite takes about 3.5 GB for each quarter of it, so three quarters or more at once can run a container out of
  memory. Run two.
- A sound's random pitch is drawn as Java draws it, so that `Mathf.rand` stays in step. A scorch's and a rubble's look
  isn't: `Effect.luau` has a source of its own for those. A client's run turns off `createScorch` and `createRubble`.
- "Not yet ported" from `Units`, `UnitComp`, `TeamComp`, `BulletType` or `EmpBulletType` means a game without
  `Vars.initWorld()`: it has no indexer, fog, spawner or netClient. Nothing is missing from those files.
- `require` costs about 14 microseconds a call in Lune, however often a module was required. A module that can only be
  required on first use goes through `java/lazy.luau`, which keeps it. This took `Teams.updateTeamStats` from 4 ms to
  well under one. Other lanes' files still have `local function vars() return require(...) end`.
- In a run against Java, silence three things that Java doesn't repeat: `PhysicsWorld.rand` (unseeded there; the port
  seeds it by layer), `ConstructBlock.lastPlayed` (the real clock) and what `Tmp.v1` holds from the run before
  (`PayloadComp.canDropPayload` reads it).
- Upstream can't read back a unit whose plan is off the map: `TypeIO.readPlan` leaves the rest of the plan in the stream.
  The port does the same.
- A pooled puddle or fire takes its next ID as it is freed. A spec that compares IDs with Java's empties those pools
  first, or it depends on which specs ran before it. `savefiles.inGame` does. A `BlockIndexer` made by hand goes in
  `Events.collect`, and is dropped after: a second one counts every building twice.
- To find where a run parts from Java's, log every row (`new Log(1)`) and every unit in every tick on both sides.
- If Maven Central answers 404 for jars that exist, fetch them with curl into a local Maven repository, and name that in
  `~/.gradle/init.d`.

## Needs

- **whoever has `core/logic`:** `Logic.spec`'s `weatherset` test fails after some earlier specs (the wind of the second
  weather comes from a later random number), on `main` too: `lune run tests/run --part 2/4 Content Headers api/
  core/entities core/io core/logic`. In CI's sixteen parts it passes.
- **payloads (`src/core/world/modules/ItemModule.luau`):** Java's `total` is an `int` and wraps. The port's `totalField`
  doesn't. It shows in the core of a team with `buildAi`, which holds 1,073,741,823 of each of 22 items: Java's total is
  2,147,483,626 there, and negative with 22 more, so `any()` turns false in Java and stays true here. No scenario
  differs by it yet.

## Open problems

- Not shown, since Roblox has no shaders: the stripes that move over shields, build beams and units in factories; a
  block that is built coming in from its corners; additive blending; the armor plate's shine (`unitarmor`).
- The first hit on a kind of unit may show no flash: its white copy is made then. A game that shows nearly every kind of
  unit reaches the 8 MB, and the kinds after that have only the tint.
- `content` can be red on one machine and green on another when a vector depends on an order that Java leaves open. In
  `mod-defaults.json` it was `getDeclaredConstructors()` (fixed by the mod lane in `VectorsMod.maker`). To look for one,
  run its extractor with `JAVA_TOOL_OPTIONS="-XX:+UnlockExperimentalVMOptions -XX:hashCode=0"`, and with 3 and 5.
- For `liquids`: `ConsumeItems.spec`'s ConsumeItemExplode test fails after some other specs when only part of the suite
  runs (`main` does it too), because a spec before it leaves state behind. In CI's order it passes.
- `UnitComp.clipSize` counts a type without a region as 0 wide while it builds. Java's server throws there.
- `Vars.headless` is false, though the port's simulation is a server's. Whoever ports `Effect.create` and `at`
  decides it with `view`.
