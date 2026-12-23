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
- Slice 4 (`lane/game-04-logic`, on top of slice 3 and `train/1223-0515`): Logic whole but for what waits on UI, Saves
  and NetServer. It has every listener, `updateWeather`, `checkGameState`, the captures, wins and losses, and what the
  rules do for a team (`fillItems`, `buildAi`, `rtsAi`, `prebuildAi`). The parity harness plays on the real world,
  spawner and pathfinders, and has two new metrics, `game` and `plans`. The nine `game-*` scenarios are the slice's
  proof: a win by waves, a lost core, attack mode won and lost, PvP, ghost blocks, weather, team rules, fog.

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
- **`tests/core/game/TeamWorlds.spec.luau`** has real buildings and stand-in units. When units spawn (M9), give it real
  ones, and drop its empty `Building.onDestroyed` once that is ported.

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
limit before the last of FogControl's. What survives in Logic is its campaign side (nothing runs it yet: slice 5 below),
the parts of a client, and roundings that change no value the scenarios reach.

A mutation script must count a timed-out run apart from a failed one, and check that the unchanged specs pass first.
This lane's first run of slice 2 did neither, and took timeouts for caught mutants.

## Next

1. Slice 5: Logic's campaign side, which no scenario reaches: a Java vector (`game-logic.json`, from
   `VectorsGameWorld.java`) for the difficulty's wave time, `WorldLoadEvent`'s rules, `sectorCapture` with its floor
   replacements, `attackAfterWaves` and the campaign's stats. GameState's leftovers (`map`, `mapLocales`) with it. Then
   TeamWorlds on real units, with ghost blocks on.
2. Slice 6: Hex PvP and Tower Defense, with both presets (M13).

## Needs

- `saves`: JsonIO (`Rules.copy`, `TeamRules.write` and `read`, `MapMarkers.write` and `read`); `LegacyIO.unitMap`
  (`SpawnGroup.read`); Map (`GameState.map`); SaveVersion (FogControl's chunk of a save); Schematic and Schematics
  (Universe's loadouts).
- `maps`: `Sector.saveInfo` and `loadInfo`, which need JsonIO. `SectorInfo.prepare` and `Universe.runTurn` call them.
- `ui`: the game over screen (`Logic.gameOver`). `saves`: `Saves.saveSector` (`Logic.sectorCapture` on a client).
  `mod`: NetServer, for the administration `Logic.dispose` and `Logic.update` save.
- `entities` and `units`: `UnitType.naval`, which
  `UnitType.init` sets from the unit's entity (`Waves.generate` errors until then); `UnitType.spawn` and Payloadc
  (`SpawnGroup.createUnit`).
- `mod`: MapLocales and DataManager (GameState). Until `state.mapLocales` is set, a text with an `@` key errors.
- `systems`: `LExecutor.runLogicScript` (an objective's completion code), and a logic display's or a canvas's texture.
- `view` and `ui`: WorldLabel (a marker's text), `Vars.renderer.lights` (its light), `UI.formatIcons`, and
  `UnlockableContent.fullIcon`.

## Open problems

- A vector must not walk an `ObjectMap` or a set of content in its own order: blocks and items hash by identity, so CI's
  whole run (`sh tools/extract/run.sh`) and a class run alone can write different files. Sort by id first, and run the
  whole of it before a slice's last push.
- One of the four processes of `lune run tests/run --jobs 4` (part 2) grows to about 4 GB, on `main` too. Four at once
  can be killed for lack of memory in a cloud container. It is the api lane's; `lane/api-05-spec-guard` is about specs
  that share a process.
