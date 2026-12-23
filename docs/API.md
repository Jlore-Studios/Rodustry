# Rodustry's public API

`src/api` is the only module code outside this repository may require. Rodustry-Official, the private game, reaches
the port through it and nowhere else, and never writes to a table it returns (tables it hands out are frozen).

It is built in milestone M15 ([PLAN.md](PLAN.md)), slice by slice. Below is what it has today, then what is to come.

```lua
local Rodustry = require("path/to/src/api")

local world = Rodustry.createWorld({
	map = {
		width = 100, height = 100, floor = "stone",
		ground = { { x = 20, y = 20, x2 = 24, y2 = 24, overlay = "ore-copper" }, { x = 90, y = 90, overlay = "spawn" } },
		blocks = { { block = "core-shard", x = 10, y = 10 } },
	},
	mode = "survival",
	rules = { waveSpacing = 3600, loadout = { copper = 500 } },
	planets = { "serpulo" },
	seed = 42,
})
world:step(60) -- a second
for _, event in world:events() do print(event.type, event.tick) end
world:close()
```

## The module

| Field | What it is |
|---|---|
| `upstream` | The pinned upstream versions (`src/core/Upstream.luau`): `MINDUSTRY_TAG`, `MINDUSTRY_COMMIT`, `ARC_COMMIT` and their repos. |
| `createWorld(options)` | Makes a world and starts its game. An option that can't be is an error that says which and why, and leaves nothing behind. |

A Luau VM holds one world at a time, because the port keeps its game in statics, as upstream does. Close one before you
create the next. The first takes a second or two, for the content; the others only as long as their map (0.07 s for 100 by 100).

## Options

- `map`: positions are tiles, from 0, and names are upstream's (`"core-shard"`).
  - `width` and `height`: 1 to 800, the longest side upstream's editor makes.
  - `floor`: the floor everywhere (`"stone"`).
  - `ground`: a list of `{ x, y, x2?, y2?, floor?, overlay? }`, a tile or a rectangle each. An ore and the enemies' `"spawn"`
    are overlays.
  - `blocks`: a list of `{ block, x, y, rotation?, team? }`, put down in order. `rotation` is 0 to 3, from the right,
    counterclockwise. `team` is `"sharded"` unless said. A block that sticks out of the map is refused.
- `mode`: upstream's `Gamemode`, `"survival"` (the default), `"sandbox"`, `"attack"` or `"pvp"`.
- `rules`: fields of upstream's `Rules`, set after the mode's: numbers, booleans and strings, `defaultTeam` and `waveTeam` by
  name, and `loadout`, amounts by item. The waves are upstream's default ones.
- `planets`: the planets whose content the world allows. Blocks and units that none of them has are banned: nobody can build
  or make one. What the map itself puts down isn't checked. Every planet's content if nil.
- `seed`: a whole number, 0 to 4294967295 (1). The same seed, options and steps give the same game.

## A world

It is a frozen handle that holds nothing. What its methods return is frozen too, all the way down.

| Method | What it does |
|---|---|
| `step(ticks?)` | Runs that many updates (1). Sixty are a second. |
| `status()` | `tick`, `wave`, `waveCountdown` (ticks), `enemies`, `gameOver`, `units`, `buildings`, and `teams`, those with a core. |
| `events()` | What happened since the last call, in order. |
| `hash()` | A string that stands for the whole state. Worlds with the same one are the same game, and stay so if stepped alike. |
| `isClosed()`, `close()` | Ends the world. Every other method errors from then on. |

Events have a `type` and the `tick` they came in:

- `wave`: a wave came. `wave` is the number of the next one, as upstream counts.
- `teamOut`: `team` lost its last core.
- `roundOver`, once a world: the `winner`, the `wave`, and `placements`, a list of places from first to last, each a list of
  teams. After the winner come the teams that still have a core, then those that are out, the last to go first. Teams that
  went in the same tick share a place. The world can still be stepped.

## To come

- Loading and saving a world, and maps from Mindustry's files (the saves lanes' `SaveIO`).
- Players: joining and leaving, and their intents, validated or rejected with a reason.
- Snapshots: per player, as a buffer codec with deltas, respecting fog of war.
- Appearance: a skin id and a name-style id per unit, building and player, which the renderer reads.
- The Hex PvP and Tower Defense presets, and the hexes each team holds in a round's result.
- Schematics: encode and decode Mindustry schematic strings.
