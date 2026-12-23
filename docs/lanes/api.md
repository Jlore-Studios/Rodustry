# Lane: api

See [LANES.md](../LANES.md).

## For the other lanes

`parity/README.md` says how to write a scenario and what "pending" means. When your slice makes a pending scenario
agree with Java, run `lune run tools/parity settle` and commit what it changes.

CI splits the specs over four processes, and the split moves as specs are added, so a spec may run after any other.
- `tests/run.luau` fails a spec that leaves a field of `Vars` or `Core`, a listener of `Events`, the length of a frame
  (`Time.delta`, `Time.setDeltaProvider`) or the date (`Time.setMillis`) changed. It names the field, or the line that
  added the listener, and the test, and undoes the change for the specs after it.
- `tests/keep.luau` is the cure: `return keep({ Vars, Core }, { ... })` puts the modules' fields back after each test and
  drops its listeners. `keep({}, ...)` does the listeners and the frame alone, which is what a spec that calls `World.new()` needs.
- It also watches what is loaded into `Sounds`, `Musics`, `Fonts`, `Icon`, `Tex` and `Styles`, and the identity hashes:
  after `Obj.resetIdentities()` a map with objects for keys no longer finds them. `keep` puts all of that back.
- Before it runs anything, the runner looks for modules of `src` that require each other as they load, and names the
  cycle (`tests/requires.luau`). Lune hangs on one without a word.
- Entity ids only grow. A spec that tells entities apart by their ids starts them over:
  `EntityGroup.checkNextId(2147483647)`.
- What may stay (`tests/globals.luau`): the fields `Vars.init()` makes and the listeners it adds, and the listeners a
  module adds as it loads. So never call `Events.clear()` in a spec.
- A helper that keeps the content for several specs asks `tests/latest.luau` whether it is still the one in `Blocks`.
- The runner doesn't see other statics, so a spec that changes one puts it back itself. Ones that have bitten:
  `TechTree.all`, `PowerNode.maxRange`, `LogicDisplay.displays` (clear `Groups` first), an effect's `clip`.

## Done

1. `lane/api-01-parity-worlds`: the parity harness runs whole worlds.
   - Java (`tools/parity/ParityRun.java`): maps, blocks with configs and contents, units with orders, timed actions,
     digests of every building, unit, bullet, fire, puddle and weather, and probes of any field or method by reflection.
   - Java is deterministic there: Arc's Time gets a clock that counts frames (`RODUSTRY_OVERLAY` in
     `tools/upstream-test.sh`), upstream's threads run between frames, `Mathf.rand` is seeded, the pools start empty.
     The digests are the same in a second run and in reverse order.
   - The port (`tools/parity/lib.luau`, `digest.luau`): the same steps, by upstream's names. `src/api/Host.luau` is one
     frame of the dedicated server's loop, for the harness and for the API's worlds.
   - Pending scenarios, `settle`, and `run.sh <name>`. Ten scenarios, one passing (`wave-countdown`).
   - `Time.nanos()` and `millis()` count frames, so classes that read them port as they are.

2. `lane/api-02-scenarios`: scenarios for distribution, sandbox, storage, production, heat, liquids and power.
   - `lune run tools/parity coverage` lists the block classes and AI types without one. A block that never changes, or
     that no probe names, doesn't count.
   - `sh tools/parity/steady.sh` checks that Java's digests don't depend on the order of the run or on identity hashes.

3. `lane/api-03-scenarios-units`: scenarios for defense, turrets, payloads, units, campaign, logic and the AI types.
   - Every block class and AI type has one, and `tests/Parity.spec.luau` holds that. The exceptions, with reasons, are
     `coverage.EXEMPT`.
   - A run starts with `Lightning.lastSeed` at 0 and `GlobalVars.rand` seeded, on both sides. It leaves `Vars.world` as
     it found it.
   - A name Mindustry doesn't know (a command, a stance, an item) is an error in Java too, not a null.
   - `Host.frame` no longer runs the pathfinders: they make their pass inside the update (`PathClock`).

4. `lane/api-04-spec-isolation`: each spec puts back what it changes. All specs pass alone and in shuffled orders.
   What stays behind on purpose: the fields `Vars.init()` makes, which a spec that needs them makes again, and the
   clocks (`Time.time`, `Time.globalTime`, `PathClock.ticks`), which only grow.

5. `lane/api-05-spec-guard`: the runner holds every spec to that, by name.
   It watches `Vars`, `Core`, listeners, a frame's length, the entities in `Groups`, and the statics in `STATICS`
   (`tests/globals.luau`): when another module's static leaks from one spec into another, add it there.
   A spec that replaces a class (`BaseTurret.BaseTurretBuild`) must make the content first: a module that loads while
   it is replaced keeps the stand-in as its parent class.
   To look for what it can't see, run the specs in shuffled orders, each split over four processes. More than four at
   once run out of memory.
6. `lane/api-07-runner-memory`: `tests/run --jobs 4` splits the specs into 16 parts and runs four at a time. A process
   keeps the content its specs make until it ends, so four long ones reached 14.5 GB; these stay near 4 GB. Raise
   `PARTS_PER_JOB` in `tests/run.luau` when the suite outgrows that.
7. `lane/api-09-faster-ci`: the `test` and `content` jobs do the same checks in less time. On CI: `test` 153 s, from
   181 to 335 s, and `content` 150 s, from 193 to 278 s. In a container both take under half of what they did.
   - Tests: making the content went from 0.32 s to 0.13 s (the suite does it about 500 times), a content dump is parsed
     once per process, and the content check no longer writes out classes for messages nobody reads. The largest single
     cost was `require` on first use: 8.4 million calls, 30% of the suite's time. `ContentData.module` and some 35 more
     hot places now keep the module (CLAUDE.md, rule 3). The other 780 or so are left as they were: together they cost a few seconds a suite.
   - To find the next one, time it: a copy of the tree where every `require` inside a function is counted and timed by
     file and line showed this in one run, where reading the code pointed at the wrong lines twice.
   - Java: `tools/upstream-test.gradle` runs the vector classes in as many JVMs at once as there are cores, and the
     second run, for comparing, in the same build. `lib.decode` freezes what it returns, since specs share it.
   - A vector must not depend on how long a call takes, since the classes now share the machine (`net-admin.json` did), nor
     on identity hashes, which go by how many threads the JVM starts (`sounds.json` did). To check for the second, run
     `JAVA_TOOL_OPTIONS="-XX:+UnlockExperimentalVMOptions -XX:hashCode=0" sh tools/extract/run.sh`, then with 3:
     `git status data` must stay clean.
8. `lane/api-06-host`: the host is upstream's dedicated server, held to Java's order of calls.
   - `src/api/HeadlessApplication.luau` (Arc's, tested) and `ServerLauncher.luau` (partial) make `Core`'s application, its
     posted tasks and its listeners. `Host.launch()` starts one, and `host:frame()` runs a frame.
   - `host:leave()` steps out of `Core`, `Vars` and `Events` and `host:enter()` steps back in, so a host can live in a
     process that does other things. A VM still runs one game at a time.
   - The parity harness runs on it, and a run leaves nothing behind. 130 of 132 scenarios agree with Java. `ai-follow` and
     `turret-scathe` wait for a bullet that is a unit (the bullets lane's BulletType).
   - A few modules listen from the moment they load, for good. `Host` requires them first, and its spec fails when there
     is another.
   - `server/src` and Arc's headless backend are in the tracker's scope. `ServerControl`, the console, is skipped.
9. `lane/api-10-worlds`: `src/api/World.luau`, worlds from plain options (docs/API.md): create, step, status, events, the
   planets' content filter and a hash of the whole state.
   - `Host.reset(seed)` is the known state every game starts from: ids, pools, clocks, random state. The parity harness uses
     it too, so what makes a scenario repeatable makes a world repeatable.
   - The handle is frozen and empty. `games` in the module maps it to its game, so no table of the core gets out.
10. `lane/api-11-players` (#216, built on train 1130): players and intents.
   - The host is upstream's server with its `NetServer` now. `src/api/Connections.luau` is its `NetProvider`: a player's
     `NetConnection` drops what it is sent, but for a kick's reason. Snapshots will take it from there.
   - `src/api/Intents.luau` reads an intent as `TypeIO` would the packet, by `CallData`'s parameters, and runs it with
     `Remote.handleServer`. Where upstream's method returns without a word, no call of its own was sent: that is how a
     refusal is told (`otherwise`).
   - `Host.reset` makes a new `NetServer` and clears the settings, so no kick or player info goes from one world to the next.
   - Not intents: `adminRequest` and `setPlayerTeamEditor` (the host's to do). Not yet: `menuChoose`,
     `menuBuilderChoose` and `textInputResult` (`ui/Menus` isn't ported), `clientPlanSnapshot`.
11. `lane/api-12-one-process`: every spec passes in one process, in name order and shuffled.
   - The runner's guard watches what is loaded and the identity hashes, and the runner refuses a cycle of requires.
   - `Host.reset` moves the clock on a minute, not an hour. `Time.globalTime` is a float: past 2^23 ticks it loses parts
     of one, which some 40 worlds in one process reached.
12. `lane/api-13-snapshots`: what a player's client is sent, as bytes.
   - `src/net/PacketCodec.luau` has every packet of upstream's `Call`, by its id there, written and read as Java's generated
     classes do (`VectorsApiPackets.java`: each with a value of every type, and with nulls). `Net` calls a packet's
     `handled()` where Java's does, which reads its arguments then: one that waits for the client to load is read again after.
   - `world:join({ client = true })`, `world:packets(id)` and `Rodustry.readPacket(data)`. A spec gives a client in the same VM
     those buffers and nothing else, and holds its units, cores and waves to the server's.
   - I followed the coordinator's shape: a snapshot is what `NetServer.sync` sends that player. The way back stays the
     intents that `roblox/client/host/Outbox` makes, not packets: they are checked field by field before the game sees them.
   - New intents: `connectConfirm`, `requestBlockSnapshot`, `menuChoose`, `textInputResult`.
   - `Pathfinder.packTiles` packs a whole map at once, for `test` had come to its limit on CI: planetaryTerminal loads in 6.3 s
     where it took 8.3. The rest of a load is mostly `updateProximity` (1.7 s) and setting the blocks (0.8 s).
13. `lane/api-14-presets`: `mode = "hexPvp"` and `"towerDefense"`, whose rounds follow each other in one world.
   - `src/api/Rounds.luau` runs `core/modes/ModeServer` and turns its events into the API's: roundStart, hexCaptured,
     playerOut, hexRoundOver, coreReached, towerRoundOver, breakVote, breakVoteOver. `world:startRound()`, `world:hexes()`,
     `status().round`, and the intents `breakVote` and `castBreakVote`. The options are checked before a world is touched.
   - Content packs (`mod`) load again in each round, after the reset and before the mode's rules, whose config can name what is
     in them. A pack for other planets than the config's is left out.
   - The round's own state is in `world:hash()`: the same seed and intents give the same rounds.
   - In a preset the mode picks a player's team, so `join` refuses one, and `teamOut` and `roundOver` don't come.
   - A client goes with its world from round to round (`Clients.spec`). From the second round on, a player who is already
     there has a unit after a second, as upstream's respawn does (`Player.deathDelay`), not at once.
14. `lane/api-15-schematics`: `Rodustry.readSchematic(text)`, `writeSchematic(schematic)` and `world:schematicPlans(...)`, on the
   port's own `Schematics`, which is held to Java's.
   - `src/api/Plain.luau` has what `Intents` read plain data with, and now writes a config as plain data too. A target dummy's
     config, a list of whole numbers, is `{ ints }`.
   - A stranger's text is stopped at 4,000,000 bytes inflated (`Zlib.inflatePrefix`'s `most`): one of 6 kB can hold 5 MB.
   - `World.inGame` runs what needs content but no world, `World.readMap` too.
   - It has `production`'s files and saves merged in: `start` in `src/api/World.luau` goes to `startRounds` (a preset) or
     `startMap` (a map to make, or a file), and `serve` lets the players in after either, and after a save. A preset's team
     that builds its own bases needs the game's base parts, as a file's does. `Files.spec` takes turns between all three
     with one pack, and saves a preset's world.

15. `lane/api-16-deltas`: entity snapshots as what has changed, for a player who joins with `deltas = true`.
   - `src/net/EntityDeltas.luau`: each entity against the newest version of it that this client has confirmed, whole if there is
     none in the last 30 snapshots. Which bytes differ is two levels of bits. It is upstream's bytes again once read, so
     neither `NetServer` nor `NetClient` changed: `Connections.watch` notes where each entity begins as the server writes it.
   - Measured in the server lane's full place (`tests/roblox/crowd`, 30 players, compiled as `server`, a confirmation taking
     100 ms, nothing lost):

     | | KB a second to each | sync, ms a tick | confirmations, ms a tick |
     |---|---|---|---|
     | 20 units besides the players, whole | 31.7 | 0.25 | |
     | the same, deltas | 13.3 | 0.36 to 0.38 | 0.02 to 0.03 |
     | 150 units, whole | 38.4 | 0.30 | |
     | 150 units, deltas (before packets were shared) | 15.4 | 0.65 | 0.09 |

     The sync is every twelfth tick, so there it is some 1.5 ms more. A client reads for 1 ms a second. Most players have
     the same, so a packet is made once for them and only its number differs: that halved what the deltas cost.
     `--!native` made a client's reading take 1.0 ms instead of 1.7.
   - Proof: `tests/net/EntityDeltas.spec` (lost, late and doubled packets, wrong bytes, what both ends keep) and `Clients.spec`,
     where a client that loses a fifth of its snapshots has the server's game. The whole suite: 650 specs, 4,736 tests.
     17 faults put in by hand are caught, but for one that only leaves a loop later.
   - The first try named a version by its packet's number. By its snapshot's it is a byte, and packets can be shared.
   - I had written here that `server`'s place measures 40 KB a second. It measures 28 to 29, and 37.6 at most. 40 is the limit
     over which `roblox/server/Game` has the snapshots come less often.

16. `lane/api-17-appearance`: a skin id and a name-style id for each unit, building and player ("Appearance" in docs/API.md).
   - Server: `src/api/Appearances.luau` keeps them and tells clients, `src/net/Appearance.luau` is the text they go as. They go
     as upstream's `clientPacketReliable`, so no packet is new and `NetServer` and `NetClient` didn't change.
   - Client: `src/view/Appearances.luau` gives an entity that has a look `draw` functions of its own in front of its class's,
     which say in `DrawList.who` whose the drawing is. The ported drawing code knows nothing of it, and an entity without a
     look costs nothing. A building that is drawn once and kept is drawn anew when its look changes.
   - What waits to be drawn (`Draw.draw`) keeps the look it was asked for with, and a flush in the middle of an entity's
     drawing doesn't give the entity's look to what waited.
   - `PlayerComp.drawName` draws the name and then what the player said, with one font. Only its first text is the name's.
   - `SpriteFrame` takes `skinned` and `nameColor`, and passes them to the lists it keeps. `WorldView` makes both from
     `Assets`. The interface (`Screen`) shows no looks.
   - Proof: `api/Appearances`, `view/Appearances`, `api/Clients` (a client in its own game, and across a round), `DrawList`,
     `SpriteFrame` and `WorldView` specs. 26 faults put in by hand are all caught. The whole suite: 664 specs, 4,858 tests.
     The round's test found that an old round's tile keeps its building, so the world is asked, not the tile.
   - No sprite of a skin comes with the port, and nothing says how anyone gets one: that is a host's.

## For CI: changes to `.github` I'd make

`.github/` isn't this lane's to change, so these are for the coordinator. In a run, `test`, `content` and `parity` do the
work. The other five take 10 to 16 s each, of which 4 to 6 s is the checkout and most of the rest setup.

1. **One job for the five short ones** (format, lint, types, build, tracker), as steps that each run even if another
   failed (`if: success() || failure()`). A run then takes 4 runners instead of 8, so twice as many runs fit at once, and
   one checkout and setup replaces five (the five jobs add up to about 60 s; I expect one to take about half that). `main`'s branch protection names the jobs, so its list of
   required checks changes with it: a person has to do that.
2. **Don't run Java again on inputs it has already passed.** What `content` writes depends only on `tools/extract/**`,
   `tools/upstream*`, `data/upstream/sprites.json` and upstream's pin, and what it checks is `data/upstream/**`. Save an
   empty marker with `actions/cache/save` under a key that hashes all of those, only as the job's last step, after the
   comparison passed. At the start, `actions/cache/restore` with that exact key (no `restore-keys`): a hit proves this
   very combination passed before, so the Java steps can be skipped with `if: steps.passed.outputs.cache-hit != 'true'`.
   The job still runs and reports. Hash with `hashFiles`, and add the workflow file itself and the JDK's version to the
   key. A lane that changes only Luau would skip about 80 s or more. `parity` can do the same for its Java half
   (`tools/parity/ParityRun.java`, `tools/parity/run.sh`, `tools/upstream*`, `parity/**`), but must still run
   `lune run tools/parity check`. A branch sees the caches of its own ref and of main, so main's runs fill them for all.
3. **Gradle's cache lacked Mindustry compiled.** The `upstream-test:` lines that `content` and `parity` now log said so on
   #180: both compiled it, every run. A cache is saved once for its key and never again, and the saved one lacks it.
   `tools/upstream.env` is what the key hashes, so #183 raises a number in it: the first run on main after that saves a
   new cache. If the jobs still log `:core:compileJava` without `FROM-CACHE` after that, the cause is something else.

## Next

This lane's part of docs/API.md is done. What is left in its "To come", plans shown to a player's team
(`clientPlanSnapshot`) and menus built by a server (`menuBuilderChoose`), is the bullets lane's.

Other lanes have, by the coordinator's word: `bench/` and the Roblox server (`roblox/server`, `roblox/shared`), bullets;
saving and loading a world, and maps from Mindustry's files, in `src/api`, production. A map that brings files of its own
needs two more intents, `requestAssets` and `requestWorld`: `world:join` sends such a client the list of them first.

## Needs

- `ui`: `Outbox` passes on `connectConfirm`, and `requestBlockSnapshot` with its `pos` as `{ x, y }`. `HostNet.receive` is given
  `PacketCodec.read(data, true)`, and shows an error of `handleClientReceived` as `ArcNetProvider` does.
- `bullets`: `roblox/server` joins its players with `client = true` and sends `world:packets(id)` after each `step`.
- `server` and `ui`, together, for the deltas: `Game`'s `join` says `deltas = true`, `HostNet` reads with a
  `packetReader()` of its own for each session, and once for each batch it sends the `received()` intent, which `Link` lets
  through at about five a second. `crowd.luau` reads packets by their first byte and has to know 255.

## Open problems

- `EnemyCoreField` seeds a `Rand` with an identity hash when `randomWaveAI` is on and waves are off, so no scenario may
  combine the two.
