# Lane: sectors

See [LANES.md](../LANES.md). An audit of the campaign as a player goes through it: alone, or as an owner with guests on a
server. It looks for what is wrong, makes it happen, and fixes it with a test. Where the port does what Java does, it is right.

## Found and fixed

| Slice | What a player saw | What it was |
|---|---|---|
| 1 | Capturing a large sector stopped the server, for good on Roblox: 20 s for one tick on sector 242 of Serpulo | `Tile.setTeams` and `PowerGraph.remove` never rested, and each building that is lost has its whole power network walked again |
| 1 | The owner of a campaign on a server never got a hint | Hints wait until a save was played for eight seconds, and a client has no save |

## Looked at and found right

Each of these was run, not read, unless it says so.

- **Every preset, all 95, against real Mindustry** (v160.8, by `tools/parity/ParityRun.java`): landing, a wave at tick 200, a save and
  load at 400, a wave at 500, until 800, compared every 50 ticks: wave, units, buildings, bullets, rules, objectives, cores, enemy
  bases, weather, and the state of `Mathf.rand`. All agree.
- **Every tech node and every sector that the trees have, on both planets**, with only what can be got by then: a new campaign on a
  server that researches with what the sectors have and what is researched can make, captures, launches on, and goes on until nothing is left. Serpulo: 29
  sectors and 223 nodes; Erekir: 16 of 17 sectors and 152 nodes. The state that it saves has all of it. The last, `origin`, needs 6,000 graphite for the launch
  that its map says, so it takes a larger core than a bastion first, as upstream's "missing resources" says.
- **The wave sectors that end by waves** are captured after the last one, once: groundZero, frozenForest, crateredBattleground,
  biomassFacility, ruinousShores, facility32m, stainedMountains, tarFields, impact0078, desolateRift, taintedWoods, windsweptIslands, nuclearComplex,
  testingGrounds, coastline, weatheredChannels, sunkenPier, fallenVessel, 202, crevice, ravine and karst.
- **Attack sectors** are captured once their last core falls (57 of them). `intersect` turns into one after its waves. Sector 263 begins with
  attack mode off, and has it on after its first save and load. Java has both.
- **`HintsFragment`** line by line, with `Universe`, `SectorInfo`, `Control`'s ways to a sector, `Saves`, and what `Logic` does in a campaign (read, not run).

**Strange, but Java's:**

- The enemy's `buildSpeedMultiplier` on onset is 0.4, and 0.16 after a save and load.
- A campaign's server has no units to command, so an objective "command units" is met at once there (`CommandModeObjective`, headless).
- A building that a capture is to destroy later, and that was destroyed before, is destroyed once more, with whatever stands there by then.

## How to measure

- One tick of a capture: a world of `tests/hostcampaign.luau` with `tools/bases/landing.luau`'s `open`, `core:kill()` for each core of the wave team, and a clock around
  `world:step(1)`. `Threads.setRest` with a clock of its own says how long it goes on without a rest.
- Against Java: a scenario with `"sector": { "preset": name }`, in a folder of its own, by `RODUSTRY_SCENARIOS` and `RODUSTRY_OUT` of `tools/parity/run.sh`.

## Decisions

- **An owner's hints begin eight seconds after they come to a sector**, by `state.tick`. Upstream's host has the time that the save was played, and a guest gets none.
- **A capture isn't spread over ticks.** All of it happens in the tick that Java has it in, or the worlds would differ. The server rests within the tick instead: the players wait.

## Next

Weather, events and enemy bases of generated sectors; a sector that is lost and landed on again; attacks while away; imports, exports and the pads; the numbers of
the planet's map; objectives one by one, with their markers; world processors over a longer time; a player alone, whose campaign is on their own machine.

## Needs

- **costs**: a building that is lost has its whole power network walked again, as in Java. That is 20 ms for a network of 4,000, and an enemy base that falls apart
  loses some 20 of them in a tick, for six seconds. The order of a network decides how its floats add up, so the walk can't be left out.
