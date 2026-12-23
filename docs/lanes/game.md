# Lane: game

See [LANES.md](../LANES.md).

## Done

- Slice 1 (`lane/game-01-rules`): Rules, Gamemode, Difficulty, CampaignRules, GameStats, CampaignStats,
  AttackIndicators, SpawnGroup, Waves and every EventType. GameState has `stats`, `envAttrs`, `boss()` and
  `hasSpawns()`. `tools/extract/VectorsGame.java` writes Java's values to `data/upstream/vectors/game-*.json`.

How it works, where it isn't Java's shape:

- **`Rules.holders`:** a new Rules starts with `Items.copper` and `Planets.serpulo`, but Rules can't require content
  (Vars makes a Rules as it loads). `Items.load()` and `Planets.load()` put their tables in `Rules.holders`, and
  `Vars.init()` clears them, so a game's first rules hold no content, as in Java.
- **`isBanned(UnitType)`** is `Rules.isBannedUnitType`.
- **Events** are made by helpers in `EventType.luau`. An event Java reuses is `Event.new()` once, then `set(...)`.
- **Float text in JSON:** `json:writeValueNamed(name, value, "float")` writes a float as Java does (`4.0737114`).

**Mutation check (slice 1):** 769 mutants of the slice's files. What still survives changes nothing Java would show: a
capacity, an exact product's rounding, a value an earlier clamp or cap already bounds. Three roundings in
`Waves.generate` (`bossWave`, `bossSpacing`, `shift`) would only show where a product lands within half a unit of an
integer, and no vector does. They are translated as written.

## Next

1. Slice 2: MapObjectives, MapMarkers and Objectives, then `Rules.objectives`.
2. Slice 3: Universe, the rest of SectorInfo, FogControl, the rest of Teams.
3. Slice 4: Logic and GameState: the update loop, `runWave`, `checkGameState`, win and loss, with parity scenarios.
4. Slice 5: Hex PvP and Tower Defense, with both presets (M13).

## Needs

- `saves` or `arc`: Json's field reading and writing and JsonIO (`Rules.copy`, `TeamRules.write` and `read`);
  `LegacyIO.unitMap` (`SpawnGroup.read`); Map (`GameState.map`).
- `entities` and `units`: `Groups.unit` (CampaignRules' reset of a live game's units); `UnitType.naval`, which
  `UnitType.init` sets from the unit's entity (`Waves.generate` errors until then); `UnitType.spawn` and Payloadc
  (`SpawnGroup.createUnit`).
- `ui`, `arc` or `mod`: Core.bundle (Gamemode's and Difficulty's texts); MapLocales and DataManager (GameState).

## Open problems

- Java's `Json()` writes minimal JSON, while the port's `Json.new()` writes standard JSON unless it is told otherwise.
  Its own specs pin that, so slice 1 passes `OutputType.minimal` where the text must be Java's. `arc` should settle it.
