# Lane: game

See [LANES.md](../LANES.md).

## Done

- Slice 1 (`lane/game-01-rules`): Rules, Gamemode, Difficulty, CampaignRules, GameStats, CampaignStats,
  AttackIndicators, SpawnGroup, Waves and every EventType. GameState has `stats`, `envAttrs`, `boss()` and
  `hasSpawns()`. `tools/extract/VectorsGame.java` writes Java's values to `data/upstream/vectors/game-*.json`.
- Slice 2 (`lane/game-02-objectives`, on top of slice 1 and the mod lane's #51): Objectives, MapObjectives (every
  objective and marker) and MapMarkers; `Rules.objectives`, `GameState.markers` and their update in `Logic`; TechTree
  builds with the real Objectives; the bundle texts of Gamemode, Difficulty and Team.

How it works, where it isn't Java's shape:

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

A mutation script must count a timed-out run apart from a failed one, and check that the unchanged specs pass first.
This lane's first run of slice 2 did neither, and took timeouts for caught mutants.

## Next

1. Slice 3: Universe, the rest of SectorInfo, FogControl, the rest of Teams.
2. Slice 4: Logic and GameState: the update loop, `runWave`, `checkGameState`, win and loss, with parity scenarios.
3. Slice 5: Hex PvP and Tower Defense, with both presets (M13).

## Needs

- `saves`: JsonIO (`Rules.copy`, `TeamRules.write` and `read`, `MapMarkers.write` and `read`); `LegacyIO.unitMap`
  (`SpawnGroup.read`); Map (`GameState.map`).
- `entities` and `units`: `Groups.unit` (CampaignRules' reset of a live game's units); `UnitType.naval`, which
  `UnitType.init` sets from the unit's entity (`Waves.generate` errors until then); `UnitType.spawn` and Payloadc
  (`SpawnGroup.createUnit`).
- `mod`: MapLocales and DataManager (GameState). Until `state.mapLocales` is set, a text with an `@` key errors.
- `systems`: `LExecutor.runLogicScript` (an objective's completion code), and a logic display's or a canvas's texture.
- `view` and `ui`: WorldLabel (a marker's text), `Vars.renderer.lights` (its light), `UI.formatIcons`, and
  `UnlockableContent.fullIcon`.

## Open problems

- `Parity.spec` leaves `Vars.world` set, so `lune run tests/run Parity world/Edges` fails, though the whole suite passes
  (Build.spec clears it in between). It is the api lane's.
