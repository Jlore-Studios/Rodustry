# Lane: game

See [LANES.md](../LANES.md).

## Done

- Slice 1 (`lane/game-01-rules`): Rules, Gamemode, Difficulty, CampaignRules, GameStats, CampaignStats,
  AttackIndicators, SpawnGroup, Waves and every EventType. GameState has `stats`, `envAttrs`, `boss()` and
  `hasSpawns()`. `tools/extract/VectorsGame.java` writes Java's values to `data/upstream/vectors/game-*.json`.
- Slice 2 (`lane/game-02-objectives`, on top of slice 1 and the mod lane's #51): Objectives, MapObjectives (every
  objective and marker) and MapMarkers; `Rules.objectives`, `GameState.markers` and their update in `Logic`; TechTree
  builds with the real Objectives; the bundle texts of Gamemode, Difficulty and Team.
- Slice 3 (`lane/game-03-universe`, on top of slice 2): Universe, FogControl, the rest of SectorInfo, Teams and
  CampaignRules. `Vars.initWorld()` makes `fogControl`, and `universe` where the host has made `Core.settings`. A
  planet's campaign rules and difficulty are the real classes, and its angles follow the universe (`type/Planet`).
- Slice 4 (`lane/game-04-logic`, on top of slice 3 and `train/1223-0515`): Logic whole but for what waits on UI and
  Saves. It has every listener, `updateWeather`, `checkGameState`, the captures, wins and losses, and what the
  rules do for a team (`fillItems`, `buildAi`, `rtsAi`, `prebuildAi`). The parity harness plays on the real world,
  spawner and pathfinders, and has two new metrics, `game` and `plans`. The nine `game-*` scenarios are the slice's
  proof: a win by waves, a lost core, attack mode won and lost, PvP, ghost blocks, weather, team rules, fog.
- Slice 5 (`lane/game-05-campaign`, on top of slice 4): Logic's campaign side held to Java by five `campaign-*`
  scenarios (a scenario's `sector`, and the `campaign` metric): captured by waves, by an attack and by an attack after
  the waves, lost, and a sector without spawns. `Planet.applyRules`, the planets' rule setters and `CampaignStats` came
  with it, since no lane had them. Waves is whole on the real naval units, an objective's code runs, a marker's text has
  its icons, `GameState.mapLocales` is the real class, and TeamWorlds runs on real units and buildings.

- Slice 6 (`lane/game-06-presets`, on top of slice 5): Hex PvP, in `src/core/modes/`. These are original files, since
  upstream has no such mode.

- Slice 7 (`lane/game-07-tower-defense`, on top of slice 6): Tower Defense, beside Hex PvP and with its events. Both
  modes' rules start from `ModeRules`.

- Slice 8 (`lane/game-08-players`, on top of slice 7): both modes on upstream's server with real `Player`s, through
  `ModeServer`.

**On a server with `NetServer`**: `ModeServer.new(mode)` once, then its `start(which?)` for each round, and `stop()`. It joins
and leaves players, adds Tower Defense's guard to the admins, and reloads the world as upstream does (`WorldReloader`).
Don't call `mode:start` there: a new world drops every player from the game until their client confirms it, and in PvP
upstream would then give out teams by size, not the mode's (`teamOf`). What follows is for a host without `NetServer`.

**Hex PvP, for whoever hosts it** (`api`, and `ui` for the server): make one `HexPvp.new(logic, config?)`. Call
`start(seed?)` for each round, `join(player)` and `leave(player)` as players come and go, and `stop()` to take it off the
game. It follows the game's updates by itself. It fires `ModeEvents.RoundStartEvent`, `HexCaptureEvent`,
`PlayerEliminatedEvent` and `RoundEndEvent`, whose `placements` are frozen rows (`HexPvp.Placement`). It doesn't start the
next round: the host does. Every number is in `HexConfig`. `HexPvp`'s header has the choices docs/PLAN.md leaves open:

- A free hex has a core of a neutral team, which can be destroyed for the hex like any other.
- One builds only in one's own hexes. What the last owner built in a lost hex turns derelict.
- A hex goes to the last enemy that damaged its core. A player who left, or came too late, spectates until the next round.
- Each hex has the same patches of ore, sand, water and rock, turned by a multiple of 60 degrees.

**Tower Defense, for whoever hosts it**: make one `TowerDefense.new(logic, config?, maps?)`, with `start(mapIndex?)`,
`join`, `leave` and `stop` as above. `start()` takes the next map of `TowerMaps`. The numbers are in `TowerConfig`, the
waves among them. Two things are the host's to connect:

- **`mode.guard:allow(action)`** is an `Administration.ActionFilter`: add it with `admins:addActionFilter`. Without it anyone
  can take down anything, and nothing limits how fast. Whatever takes players' intents without `Administration` (M15's
  API) asks it itself.
- **Votes**: `mode.guard:callVote(uuid, x, y)` returns why a vote can't be had, or nil, and `castVote(uuid, yes)` votes.
  `BreakVoteStartEvent` and `BreakVoteEndEvent` say what to show.

`TowerDefense`'s and `BuildGuard`'s headers have the choices docs/PLAN.md leaves open:

- Enemies all walk. They neither target nor shoot, and their team deals no damage, so nor does one that blows up.
- One that arrives is gone, and the core loses 10 for each unit of its size. A wave is cleared once none of it is left,
  even if some got through.
- A block's builder is who began it. Replacing or lifting a block is taking it down. A drone's rebuild changes nothing.
- A vote needs more than half of who is here, has 30 seconds, and opens that one building to everyone.
- 60 placements and 20 deconstructions in any 10 seconds, for each player.
- The path's floor is closed by a tag of the rules (`Build.closedFloorTag`) that `Build.validPlaceIgnoreUnits` reads, so a
  client sees it too. That is the one place where a mode reaches into a translated file.

The waves' numbers are a first guess: nobody has played them. An undefended core falls in the ninth wave.

**Slice 9, the campaign's dialogs** (`lane/game-09-campaign-dialogs`): `LoadoutDialog`, `CampaignRulesDialog`,
`CampaignCompleteDialog`, `SectorSelectDialog` and `ResearchDialog` are whole. `LaunchLoadoutDialog` is whole but for
picking a schematic, which errors: its picture is `SchematicsDialog.SchematicImage`.

- `tools/extract/VectorsGameScreens.java` (`campaign-dialogs.json`) and `VectorsGameResearch.java`
  (`research-dialog.json`) play each dialog step by step on the ui and defense lanes' harness (`VectorsUiScreens`,
  `VectorsEditorDialogs`), and write the scene's whole tree after each step. `tests/core/ui/dialogs/CampaignDialogs.spec.luau`
  and `ResearchDialog.spec.luau` play the same steps. To record one again, run those two with `VectorsUiStyles.java` and
  the class, as its header says.
- A new dialog upstream shows with `show(arg)` is `showPlanet` or `showCoreBlock`: named for its first argument.
  `LoadoutDialog` is the arc lane's, whose `showStacks` is Java's `show(int, ...)`. Both lanes' specs hold it to Java.
- `ResearchDialog`'s nodes and its sectors' items are in sets, which Java iterates in no fixed order. The recorder gives it
  an ordered set of nodes, and takes items only where the order of the sectors can't show.
- Arc's pointer runs up from the bottom, so `Scene.touchDown` takes a `y` from the bottom too.

How it works, where it isn't Java's shape:

- **A new `Logic` takes the last one's listeners off** (Java makes one a process). A spec that makes one must take its
  own off again: `Events.collect(function() Logic.new() end)` returns what does. `tests/core/core/Logic.spec.luau`
  gives each test a Logic and a world of its own.
- **What Logic posts to `Core.app`** (a team or a core that dies under `cleanupDeadTeams` or `coreDestroyClear`) runs at
  the start of the next frame. The harness has a small application for it. `lane/api-06-host` brings the real one.

- **`tools/extract/VectorsGameWorld.java`** is the lane's second generator, for what needs a running game: `game-fog.json`,
  `game-universe.json` and `game-teams.json`. It runs with `VectorsPathfinding.java`, whose worlds it uses.
- **FogControl's threads** are `run()`, one turn of each, which comes at the end of every game update
  (`Trigger.afterGameUpdate`), as the pathfinders' passes do.
- **A planet's generator** is still the content dump's table, which only names its class, until the maps lane's generators
  are in. Logic's `tellGenerator` calls `onSectorCaptured` and `onSectorLost` where there is one. All any of them does
  there is redraw the planet, so a headless game misses nothing, and a client errors. When the generators land, call
  them straight and drop `tellGenerator`.
- **In a campaign a unit builds only what is unlocked** (`BuilderComp`), in Java too: a scenario's `plans` for anything
  else do nothing.

- **`Rules.holders`:** a new Rules starts with `Items.copper` and `Planets.serpulo`, but Rules can't require content
  (Vars makes a Rules as it loads). `Items.load()` and `Planets.load()` put their tables in `Rules.holders`, and
  `Vars.init()` clears them, so a game's first rules hold no content, as in Java.
- **`isBanned(UnitType)`** is `Rules.isBannedUnitType`.
- **Events** are made by helpers in `EventType.luau`. An event Java reuses is `Event.new()` once, then `set(...)`.
- **MapObjectives** has its nested classes as fields (`MapObjectives.TimerObjective`), and a method that shares its
  name with a field Json writes is `getText`, `getDetails`, `setDetails`, `setFlagsAdded`, `setFlagsRemoved`,
  `setMarkers`. `MapObjectives.classTags` holds the tags Java gives JsonIO as it loads: JsonIO adds them to its Json.
- **A marker's `control(type, ...)`** reads `type.name`, so it takes the logic lane's LMarkerControl as it is.
- **`tests/gameobjects.luau`** reads VectorsGame's objects back: `make` calls a constructor with Java's arguments, and
  `differences` holds a port object to Java's fields.
- **Float text in JSON:** `json:writeValueNamed(name, value, "float")` writes a float as Java does (`4.0737114`).

**Mutation check (slice 1):** 769 mutants of the slice's files. What still survives changes nothing Java would show: a
capacity, an exact product's rounding, a value an earlier clamp or cap already bounds. Three roundings in
`Waves.generate` (`bossWave`, `bossSpacing`, `shift`) would only show where a product lands within half a unit of an
integer, and no vector does. They are translated as written.

**Mutation check (slice 2):** every one-token mutant of MapObjectives, MapMarkers, Objectives, Difficulty and Gamemode.
What survives:

- It changes nothing: a list's capacity, `f32` around a product with `tilesize` (8), an arc from an angle to itself,
  where a search for a fixed text starts, a rounding a later one repeats.
- Roundings in `PointMarker.draw`, `LightMarker.drawLight` and a quad's `uvi`, smaller than the tolerance
  `tests/drawn.luau` and the vectors compare with. They are translated as written.
- **Not proved yet:** where a TextMarker's and a ShapeTextMarker's label goes and its size (the arguments of
  `drawLabel`), because `drawLabel` errors until WorldLabel is ported. Hold them to Java when it is.

**Mutation check (slice 3):** every one-token mutant of FogControl and Universe, and of the new lines of Teams and
SectorInfo (Planet's three angles and CampaignRules have specs only). What survives is a capacity, a rounding that
changes no value the vectors reach, a wider search whose results are filtered again, or a start that `load` replaces.

**Mutation check (slice 4):** one-token mutants of Logic, each against its spec and ten scenarios, stopped at the time
limit before the last of FogControl's. What survived in Logic was its campaign side (slice 5 below), the parts of a
client, and roundings that change no value the scenarios reach.

**Mutation check (slice 5):** 207 one-token mutants of Logic, against its spec and fourteen scenarios: 40 survived. Seven
tests and `campaign-no-spawns` were written for them, and 22 of the 40 still survive. Most are `f32` around a value the
tests reach without rounding, or the paths of a client. A few could be caught and aren't yet: a block that can't be
rebuilt under `ghostBlocks`, weather that is `always` on, and the updates an editor skips.

**Mutation check (slice 6):** 249 one-token mutants of HexPvp, HexGrid and HexGenerator: 21 survived. Two led to a fix and
a stronger test. The others change nothing a round shows, such as a core's rotation or `<` against `<=` on a noise value.

**Mutation check (slice 7):** 290 one-token mutants of the slice's modules but the configs and maps. What survives changes
nothing a round shows: where a clock starts, or `<` against `<=` on a distance.

**Slice 8** took each statement of `ModeServer` out in turn, and each condition of `teamOf`: a test fails for every one.

**Mutation check (slice 9):** 168 one-token mutants of the first five dialogs, then each statement of `ResearchDialog`,
`LoadoutDialog` and `LaunchLoadoutDialog` taken out in turn: 129 of 751 change nothing the specs see. Those were read
one by one: a start that `show` replaces, an alignment inside a cell that is filled, `Class.define`'s fields, a guard
whose case comes out the same without it, the sorting of the tree's lines, which the specs don't record, and the
schematic picker, which isn't ported. A straight line between two nodes is read against Java, not seen: no tree in the
specs has one. `ResearchDialog` had no one-token mutants.

**Slice 12, the schematics to launch with** (`lane/game-12-loadout`): `LaunchLoadoutDialog` is whole, with `arc`'s
`SchematicImage`. The `picks` case of `campaign-dialogs.json` has a saved schematic of each kind (one with a block of the
other planet, one with a block for space, one of a bigger core), picks them, and launches. A recorder there must give
the core's loadouts in an ordered map (blocks hash by identity), say that its pictures aren't disposed, and count a `text`
or `press` step over every dialog in the scene, the one underneath too. 139 deletions and 58 one-token mutants of the
file: what survives is the starts that `show` replaces, `Class.define`'s fields, the default loadout, which upstream's own
condition never reaches, a second `row()`, the guard for an item of no amount, which `ItemSeq` never yields, a column's
exact width, and the last counts of a row (`i`), whose sign doesn't matter to `%`.

A mutation script must count a timed-out run apart from a failed one, and check that the unchanged specs pass first.
This lane's first run of slice 2 did neither, and took timeouts for caught mutants.

**Slice 10, the planets' dialog** (`lane/game-10-planet-dialog`): `PlanetDialog` is whole.
`tools/extract/VectorsGamePlanets.java` (`planet-dialog.json`) plays it over a stand-in for the planets' renderer that
tells what it is asked to draw. What a recorder's dialog saves must go to a folder of its own (`OwnFiles`): the game's
local files are upstream's checkout.

**Slice 11, the campaign played** (`lane/game-11-played`):

- **Held to Java**: `parity/scenarios/campaign-played.json` and `campaign-erekir.json` start a campaign on a preset's own
  map and go from sector to sector (`travel`, `launch`, `save`, `unlock`, `turn`; the `journey` metric), as
  parity/README.md says. Upstream's server has no `Control`, so there both sides take `Control.playSector`'s steps.
- **With the real `Control`, saves and research**: `tests/api/Campaign.spec.luau`, over `Host`. It lands, researches, wins,
  launches on, loses a sector and wins it back, and goes on after a restart. Its `play()` shows what a game with one
  player needs from a client, and what may be a stand-in.
- What didn't hold, and does now: `Control` went on with the `GameState` from before the reset in `playMap` and
  `playSector` (Java's `Vars.state` is read anew each time: **never keep it in a local over a `logic:reset()` or a load**);
  the content's data said that nothing is unlocked, over what the settings say, so research was lost at a restart; and
  a host's settings never reach a file. `Host.launch(Settings.new())` gives it some that do. `Host.reset` clears them.
- A physics layer parts units on the same spot by a `Rand` that Java doesn't seed. `ParityRun` seeds it as the port does.

## Next

1. `LaunchLoadoutDialog`'s schematics, on `lane/arc-17-schematics`, which has `SchematicsDialog.SchematicImage`. Then give
   `VectorsGameResearch.java` a real planets' dialog: its own is a stand-in.
2. What Needs lists, as each lands. WorldLabel has: hold where a marker's label goes, and its size, to Java.

## Needs

- `saves`: Map (`GameState.map` and `playtestingMap`; `lane/production-06-saves` has it) and SaveVersion (FogControl's
  chunk of a save); `Saves.saveSector` (`Logic.sectorCapture` on a client).
- `maps`: the planets' generators (`tellGenerator`, above), and `Sector.saveInfo` and `loadInfo`, which
  `SectorInfo.prepare` and `Universe.runTurn` call.
- `ui`: the game over screen (`Logic.gameOver`).
- `view` and `ui`: `Vars.renderer.lights` (a marker's light). `systems`: a logic display's or a
  canvas's texture (a TextureMarker).

## Open problems

- On `train/1223-1900` (7c5e0bfd), without this lane's work, three tests fail, alone too: two of `core/entities/Damage`
  (fires are counted at `createNet`, and none come) and one of `core/type/WeaponVectors` (`Weapon.luau:502` calls a bullet's
  `rotation`, which is a number there).
- A vector must not walk an `ObjectMap` or a set of content in its own order: blocks and items hash by identity, so CI's
  whole run (`sh tools/extract/run.sh`) and a class run alone can write different files. Sort by id first, and run the
  whole of it before a slice's last push.
- `systems`: `sounds.json` can come out of the extract run with two looped sounds' channel ids swapped (135 and 136, after
  "frames 127" of the script with `beamHeal` and `loopDrill`), which fails CI's `content` check for no fault of the change
  it runs on. Its Java script probably walks a map in identity order.
