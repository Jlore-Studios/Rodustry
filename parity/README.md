# Parity

Rodustry's proof that the port plays like Mindustry (docs/PLAN.md, M2). Each scenario here runs twice: in real
Mindustry v160.8, headless (`tools/parity/ParityRun.java`), and in the Luau port (`tools/parity/lib.luau`). Each run
writes a digest, a few numbers sampled every so many ticks, and the two digests must agree.

```text
parity/
  scenarios/<name>.json   what to run
  expected/<name>.json    Java's digest of it (generated: never edit by hand)
  tolerances.json         how far each metric may drift
```

## Running

```sh
lune run tests/run Parity             # every scenario against the committed Java digests (CI: test)
lune run tools/parity check [name]    # the same, scenario by scenario, with each difference listed ("turret-*" works)
lune run tools/parity check awake [name]    # with no building at rest (docs/lanes/bases.md): it must agree as well
lune run tools/parity check seldom [name]   # held to one to three of Java's samples: to read a building disturbs the lists that some are in
lune run tools/parity check saves [name]    # where a scenario saves and loads its game, it loads what Java saved (RODUSTRY_SAVES=1 below)
lune run tools/parity settle          # check, and take "pending" off each scenario that agrees now
lune run tools/parity coverage        # the block classes and AI types with a scenario, and those without
lune run tools/parity luau <name>     # the port's digest of one scenario
sh tools/parity/run.sh [name ...]     # write expected/ in real Mindustry, for all or for some, then check (CI: parity)
RODUSTRY_SAVES=1 sh tools/parity/run.sh [name ...]   # the same, and keep the save of each "reload", for "check saves"
```

Another folder than `parity`, with its own `scenarios/` and `expected/`, goes in `RODUSTRY_PARITY`.

`run.sh` needs `upstream/` (`sh tools/fetch-upstream.sh`) and JDK 21. CI's `parity` job runs it whole and fails if
`expected/` changed, so a committed digest can't go stale. Never edit a digest, or a scenario to fit the port.

**When a scenario fails**, the first sample that differs says where to look. If only `rand` differs, the two sides drew
different random numbers: `RODUSTRY_TRACE=1 sh tools/parity/run.sh <name>` writes `build/parity/<name>.rand.txt`, every
number Java drew from `Mathf.rand`, tick by tick, with the code that drew it.

## Pending scenarios

A scenario whose part of the port isn't there yet has a line `"pending": "<what it waits for> (<lane>)"`. It must still
fail: one that agrees with Java is an error until the line is gone. So when your slice makes one pass, run
`lune run tools/parity settle` and commit what it changes. Taking the line off is how a lane shows its slice works.
Never add one to a scenario that passes on `main`.

## A scenario

```json
{
  "about": "What it shows, in a sentence or two.",
  "pending": "the world's tiles and buildings (world), then conveyors (distribution)",
  "map": {"width": 24, "height": 24, "floor": "stone"},
  "rules": {"waves": false, "canGameOver": false},
  "blocks": [
    {"block": "item-source", "x": 5, "y": 5, "config": {"item": "copper"}},
    {"block": "conveyor", "x": 6, "x2": 14, "y": 5, "rotation": 0}
  ],
  "ticks": 300,
  "sample": 60,
  "metrics": ["builds", "rand"],
  "probe": {"conveyor": ["ids", "ys", "len"]}
}
```

Positions are tiles, from 0. A team is `sharded` unless `team` names another.

- `map`: every tile gets the named `floor`. `tiles` changes some: `{"x", "y", "floor", "overlay", "block"}`, for ores, a
  spawn, walls, vents.
  Or one of Mindustry's own maps: `{"file": "default/fork", "mode": "survival"}`, by its place in `core/assets/maps`
  and in a `Gamemode`, as the server's `host` command loads it. The scenario's `rules` go over the map's, and it has no
  `blocks` or `sector`. The port reads it from `upstream/`, with the base parts that an enemy builds its bases from.
- `x2` and `y2`, on a tile, a block or a `place` action, fill the rectangle from `x`,`y`, a block's size apart.
- `rules`: fields of `Rules`. `teams` holds team rules by team, `spawns` a list of `SpawnGroup` fields with the unit's
  `type` (or `"default"`, upstream's own list, or `{"difficulty", "seed", "attack", "airOnly", "naval"}`, what
  `Waves.generate` makes), `weather` a list of `WeatherEntry` fields with the `weather`'s name, `loadout` items by name,
  `bannedBlocks` and `bannedUnits` lists of names, and `blockLimits` how many of each block a team may have.
- `sector` (optional): the game is a campaign's. `planet` and `id`, or `preset`, name the sector, `difficulty` is the planet's, `rules`
  are fields of its `CampaignRules` and `info` of the sector's `SectorInfo`. Every sector's info, the planet's stats, what is unlocked and
  the universe start afresh, and the planet sets its rules over the scenario's.
- A `sector` without a `map` is a campaign from the first landing, which goes from sector to sector: nothing is unlocked or
  saved, and the sector is landed on as `Control.playSector` does it, on its own map. A preset's needs `upstream/`.
- `blocks`: placed while the map loads. Then, once every one is there, each gets its `config`, `items`, `liquids`, `ammo`
  (items by name, handed over one by one, or a list of `[item, amount]` where the order matters), `power` (its status, 0 to 1), `health`, and `set`, fields of the building.
- `cores`: `{"team", "items"}`, what a team's core holds after `logic.play()`, in place of the loadout.
- `units`: `{"type", "x", "y", "rotation"}`, and what each is given or told: `items`, `health`, `shield`, `status` (an
  effect and its duration), `payload`, `plans` (build plans, with `"breaking": true` to take down), `mine`, `ai` (a class
  in `ai/types`), `command`, `stance`, `moveTo`, `attack`, `set`.
- `actions`: `{"tick", "do", ...}`, each before its tick's update. `place`, `remove`, `tile`
  (as in `tiles`), `config`, `build` (contents
  and fields, as in `blocks`), `damage`, `kill`, `rotate`, `spawn`, `unit` (orders, as in `units`), `damageUnit`,
  `killUnit`, `rules`, `runWave`, `bullet`, `areaDamage`, `lightning`, `explosion`, `fire`, `puddle`, `weather`, `reload` (saves the game and
  loads the save, as the server's commands do; the scenario's own units are out of reach of later actions). `unit` is
  the place in the scenario's own units, from 0. In a campaign that goes from sector to sector, also `unlock` (a list of
  `content`), `save`, `turn` (one of the universe's), `travel` to a sector, `launch` to one with
  `resources` from the core, and `destination`, the sector that the launch pads send to.
  An action on a building that is gone by then is an error, unless it says `"ifThere": true`.
  Also `killUnits` (every unit of a `team`), `wave` (the number that the next `runWave` is), `countdown` (the `ticks` until then),
  `sectorDamage` (what an attack on a sector left alone comes to, with `amount` from 0 to 1), `order` and `player`:
  - `order` is what a player tells `units` at once, by `InputHandler`'s remote methods: `command`, `stance` (a list, or
    with `"off": true` what to stop), `moveTo`, `attack` (a unit's place, or a `{"build"}`), `"queue": true` to do it
    after the rest. Upstream works out a formation on another thread. Here it is there at once, on both sides.
  - `player` is someone who joins `team`, without a connection, or, with `"player": 0`, the first who did. `unit` is the
    unit they take; without one they get their core's, as in the game. `plans` go to that unit, `boosting` is a key,
    `leave` ends it. Their unit goes back to where its client said last that it is: `"snap": true` in a `unit` action
    says that with the `x` and `y` that it sets. `hold` is what their game sends every fourth update from then on, by
    `NetServer.clientSnapshot`: `to`, where they steer, `aim`, where they point, `mine`, a tile, and what they hold down,
    `shoot`, `boost` and, unless false, `build`.
- What else someone who plays does: `tap` is a tap on the building at `x`,`y`, or, with `on`, one on that other building
  while this one is chosen, which links the two. `aim` says where the `player` (its place, from 0) points, `x` and `y`, and whether they
  `shoot`. `call` is what their game asks the server for: the `name` of a static method of `InputHandler` (or of
  `LExecutor`, as a world processor's `setMapArea`), and its `args`:
  `{"do": "call", "name": "rotateBlock", "args": [{"player": 0}, {"build": [5, 5]}, true]}`. One that throws in Java must
  throw here: the metric `refused` holds them to it.
- What a processor does, without one: `control` (`what`, one of `LAccess`' controls, and `p1` to `p4`) and `prop`
  (`setprop`: `what`, one of its settable properties, a content, and its `value`).
- A config or a field's value is a plain JSON one, or says what it is: `{"item": "copper"}`, and so `liquid`, `block`,
  `unit`, `command`, `status`, `team`, `planet`; `{"point": [2, 0]}`, `{"points": [[2, 0]]}`, `{"pos": [5, 5]}` (packed),
  `{"rates": {"copper": 12}}` (a float for each item: `importRateCache` of a sector's `info`, what comes in each second),
  `{"ints": [1]}`, `{"bytes": [-1]}`, `{"float": 1}`, `{"build": [5, 5]}`, and `{"code": "end"}`, a processor's code as its
  config takes it (link it with a `pos` for each block). For a `call` also `{"tile": [5, 5]}`, `{"vec": [5.5, 5]}`,
  `{"stance": "holdfire"}`, `{"positions": [[5, 5]]}` (packed), `{"player": 0}`, `{"playerUnit": 0}` (whom they control),
  `{"unitOf": [5, 5]}` (what they control of a turret), and by their place in `units`, `{"placed": 0}` and `{"ids": [0, 1]}`.
- A unit whose team has no core goes over its cap and dies on the first tick: give its team a core.
- `step` (optional, 1): how many ticks each update is, up to upstream's `maxDeltaServer`, 4: what its server does when it is late.
  A list is one for each update, over and over: `[1, 1, 3]`.
- `clock` (optional, 0): `Time.time` as the game starts, in ticks. It is a 32-bit float, which skips every other tick from
  16777216 on, 78 hours, and what waits for it gets coarser.
  `ticks`, `sample` and an action's `tick` still count updates.
- `ticks`: how many updates to run. `sample`: a digest every this many, and one at tick 0, after `logic.play()`.
- `metrics`: what each digest holds.
  - Numbers: `wave`, `wavetime`, `enemies`, `updateId`, `gameOver`, `time`, `units`, `buildings`, `bullets`.
  - `game`: how the game stands. `over` is each game over, the winner and the update it came in; then `tick`, the rules a
    win changes (`waves`, `attackMode`), `GameStats`' counts, and the cooldown of each of the rules' weather entries.
  - `campaign`: how the sector stands. Whether it is captured, the universe's seconds, the planet's `CampaignStats`, the
    rules the planet and its difficulty set, the enemy team's among them, and how many tiles have each floor.
  - `journey`: a campaign that goes from sector to sector. The sector's objectives and flags, one number for all its tiles,
    what is unlocked, and each of the planet's sectors with a save: its base, waves, items and what it makes.
  - `trade`: what each of those sectors launches and where to, and what comes in, each second.
  - `plans`: what each team has queued to be rebuilt, in order.
  - `rand`: the state of `Mathf.rand`. It agrees only when both sides drew the same numbers in the same order, so it
    finds a slip long before anything else shows it. Give it to every scenario.
  - `cores`: each team's core items.
  - `bases`: what each team has in all: how many buildings, their health, efficiency and power, and the items and liquids
    in them. For a map whose buildings are too many for `builds`.
  - `objectives`: whether each of the map's objectives is completed, and the flags that are set.
  - `builds`: every building, by position: team, rotation, health, efficiency, items, liquids, power status.
  - `unitList` and `bulletList`: each unit's and each bullet's place and state, in their group's order. A unit's `ai` is
    the class that drives it, and the one its command gave it: `CommandAI/MinerAI`. `statuses`, in the same order: each
    unit's effects and how long each lasts.
  - `lastId`: how many entities were ever made. One made that Java doesn't make, or the other way round, shows here at
    once, and later in whatever goes by an entity's id.
  - `refused`: the calls of players that threw.
  - `players`: each one's place, unit, turret and whether they shoot.
  - `fires`, `puddles`, `weather`, and `blocks` (every tile with a block but no building).
- `probe`: what the records add, by block name, unit type name, or `bullet`, `fire`, `puddle`. Each is a path of
  upstream's fields, private ones too, and of methods without parameters: `progress`, `warmup()`,
  `power.graph.getSatisfaction()`. `senses` is all that a processor's `sensor` can read of the building.
  `saved` is what a building or a unit writes to a save: its floats, and in hexadecimal the bytes between them.
- `seed` (optional, 1): `Mathf.rand`'s.
- `tolerances` (optional): overrides of `tolerances.json`.

## What a run holds still

Mindustry isn't deterministic as it stands. Both sides run a scenario this way, and so does the API's `World`
(`src/api/Host.luau`):

- Each frame is upstream's dedicated server's: posted tasks, `Time.updateGlobal()`, `asyncCore.begin()`,
  `logic.update()`, `asyncCore.end()`. The delta is 1 tick, or the scenario's `step`.
- The clock moves a sixtieth of a second a tick and stands still within one. The port's is `Time.millis()`.
- Upstream's threads run between frames, to completion: the pathfinder's loop once a frame, the control pathfinder's
  every second frame (each one, from 2 ticks a step on), the fog's when it has work. In the port they do this themselves at the end of the game's update
  (`PathClock`, `FogControl.run`).
- A scenario starts at game time 0, with `Mathf.rand` and `GlobalVars.rand` seeded, `Lightning.lastSeed` and entity ids
  from 0, and the entity pools empty.
- What upstream keeps from one game to the next in statics is empty: what regen projectors had yet to mend, by position,
  how far the furthest power node of any game reached, by which a new block looks for nodes to link to, and the size of the
  map that a blast goes through, which its order depends on.
- Units on exactly the same spot part in a random direction, from a `Rand` of each physics layer, which Java doesn't seed.
  Here its seed is the layer's number, as the port's is.
- `Building.updateProximity` and `Tile.changeBuild` collect the buildings around in a set that Java iterates by identity
  hash, so in upstream the order of a building's `proximity` is arbitrary, and with it who gets its items first. Here
  they are in the order they were added, that of `Edges.getEdges`. The port must do the same: an `OrderedSet` there.
- `ControlPathfinder` works ways out again, after the map changed, in the order of three sets and maps that go by identity hash. Here that is the
  order in which the ways were asked for, as the port has it, so what ran before in the same JVM makes no difference.
- What an assembler holds, a map that iterates by identity hash too, is saved by the contents' types and ids.

`sh tools/parity/steady.sh` runs the scenarios again in reverse order and with other identity hashes. The digests must not
change. Run it after adding scenarios.
`RODUSTRY_REVERSE=1 lune run tools/parity check` does the same with the port's order.

## Tolerances

A number passes when `|luau - java| <= abs + rel * |java|`. `tolerances.json` names metrics and paths under them:
`builds` covers every number in a building's record but `builds.items`, which has its own. One nothing names must match
exactly. Java's floats are 32-bit and Luau's numbers are doubles. The port rounds to 32 bits where upstream's float
arithmetic shows (`src/core/java/Num.luau`), and the tolerances absorb the rest.

## Made-up worlds

What nobody thought of, `tools/parity/fuzz.luau` finds: it makes scenarios up. Each packs blocks of one kind side by side,
next to what they need, half of it or none, turned and set at random. As they work, some are switched off, hit, burnt,
turned, set again, replaced, taken away or go over to another team, builders build among them, a player carries them off
and takes things from them, and the game may be saved and loaded in the middle, begin with a clock that has run for days, or have ticks of changing
length. The theme `each` leaves nothing to chance: it goes through every block by everything that can happen to it. It then compares every plain field of
every building, and what each building and each unit writes to a save. The same theme and seed always make the same world.

```sh
lune run tools/parity/fuzz all 1 2                                  # two worlds of each theme, into build/fuzz
RODUSTRY_PARITY=build/fuzz sh tools/parity/run.sh                   # what Java says, and the port held to it
RODUSTRY_PARITY=build/fuzz lune run tools/parity check awake        # the port again, with no building at rest
RODUSTRY_PARITY=build/fuzz lune run tools/parity check seldom       # and again, looked at one to three times
```

A world that differs shows where to look: its first sample that differs, and in it `rand` and `lastId`. To make it small,
take blocks and actions out for as long as it differs. What is left is the start of a spec, or of a scenario to keep. `parity/fields.json` lists the fields: `run.sh` writes it to the file
that `RODUSTRY_FIELDS` names, after a new version of upstream.

Some of them are kept as scenarios, `made-up-<theme>-<seed>.json`: between them they reach more of the blocks' code than any
others would. `lune run tools/parity/fuzz keep <theme> <seed>` writes one, with fewer samples and without the probes.

## Made-up fights

`lune run tools/parity/fights <theme|all> <first seed> <how many> [times as long]` writes worlds the same way, but of units: two to nine teams of
every kind of unit over deep water, cliffs, slag and narrow ways, ordered about one by one and in groups with stances and queues, in
fights with turrets that have every ammunition and coolant, under waves with bosses and shields, with processors that steer units and turrets, and with
rules that change on the way. The themes are `brawl`, `teams`, `crowd`, `ways`, `sieges`, `turrets`, `waves`, `helpers`, `logic`, `worlds`,
`changes` and `plays`. Everything else is as for the made-up worlds above. A scenario that throws in Java can spoil those that run after it in the same
JVM: take it out and ask Java again before you believe a difference in another.

## Made-up programs

`lune run tools/parity/programs <first seed> <how many>` makes up what processors run: every operation and condition on numbers, text, contents, buildings,
units and null, with jumps, memory, messages, sensors and, for world processors, rules. All that a processor saves is compared, its variables too.
A color is only unpacked where it was packed before, since the last bit of a sine or an arctangent may differ from Java's (`LogicOp.luau`).

## Upstream's maps, and the enemy's bases

`lune run tools/parity/maps waves` writes a game on each of upstream's 114 maps, with waves that come quickly, and `armies` one in which both sides raise
armies and rules change. `maps bases <first seed> <how many>` makes open ground with ores up, where one to three teams build bases by themselves for a
minute. The largest maps have 28,000 buildings: all 114 take a quarter of an hour, and longer with `awake`. A part of a map's path takes only those that have it.

`maps mirrored <first seed> <how many>` puts everything down four times, mirrored, for two teams or for five. What is made up at random is never as near as something
else, and what players build often is: there the order decides whom a turret shoots at.

## Adding one

1. Write `scenarios/<name>.json`. Name it for its family: `turret-duo`, `conveyor-junction`, `ai-miner`.
2. `sh tools/parity/run.sh <name>` writes `expected/<name>.json` from Java and checks the port against it. Read the
   digest: a scenario where nothing happens proves nothing. With `waves` off, no team is an AI team, so a unit gets
   `CommandAI` and stands still unless its `ai` says otherwise.
   Its `status` effects must be in upstream's order (`data/upstream/content/initialized/status.json`): the port gives
   them in that order, whatever the file's is.
3. `lune run tools/parity check awake <name>` runs it with no building at rest (`Idle.on = false`,
   [docs/lanes/bases.md](../docs/lanes/bases.md)). It must agree with Java that way too.
4. If the port can't run it yet, say what it waits for in `pending`.
