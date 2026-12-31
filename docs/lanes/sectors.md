# Lane: sectors

See [LANES.md](../LANES.md). An audit of the campaign as a player goes through it: alone, or as an owner with guests on a
server. It looks for what is wrong, makes it happen, and fixes it with a test. Where the port does what Java does, it is right.

## Found and fixed

| Slice | What a player saw | What it was |
|---|---|---|
| 1 | Capturing a large sector stopped the server, for good on Roblox: 20 s for one tick on sector 242 of Serpulo | `Tile.setTeams` and `PowerGraph.remove` never rested, and each building that is lost has its whole power network walked again |
| 1 | The owner of a campaign on a server never got a hint | Hints wait until a save was played for eight seconds, and a client has no save |
| 4 | **A lone player's bases were gone on their next visit**, and playing one landed over it | The client reads its saves before the content's `init`, and a preset's sector was its planet's own only from then on. `ContentData.finish` does it now, when Java's constructors have |
| 2 | A lone player with some 30 bases was told that their newest saves aren't kept | Upstream keeps a copy of each save, and the copies took half of the room of a data store's key. They go before a save is refused |
| 2 | Enemies came to a base elsewhere, and its owner on a server never heard of it | Only the place was told (`sectorInvaded`). Now the owner's client shows upstream's warning |
| 2 | An owner's planet map said what the sector they play made as of its last save: nothing, for a new one | It is asked for as the map opens (`lookAtMap`) |
| 2 | "Abandon" was grey in an owner's paused menu | It asked `net.client()` |
| 2 | Landing on a lost sector with 6,000 buildings held the server for 1.4 s in Lune | `Control`'s `repopulate` never rested |
| 3 | An owner's planet map always opened on Ground Zero, not where they played last | `<planet>-last-sector` wasn't among the settings that their client is told (`CampaignContent.keys`) |
| 3 | An owner's planet map pointed out the same new sectors on every visit | Only their client noted that they had been shown. `lookAtMap` has the server note it |
| 5 | An owner on a server had no button to call the next wave, unless the place made them an admin | `HudFragment.canSkipWave` asked for the host or an admin. The owner has the intent `skipWave` now |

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
- **Lost sectors and generated ones against Java**: 78 presets with all of the player's base destroyed at tick 1300, and 18 generated sectors
  (12 of Serpulo, 6 of Erekir), with ticks of a length of 4, waves, a save and load, until 1500. 92 of them ran, and all agree. For Serpulo's 0, 47, 161 and 191 Java has
  no digest: the base falls before the scenario goes on, which `ParityRun.travel` can't.
- **Invasions against Java**: five sectors beside enemy bases, captured, then 400 turns with `sectorInvasion`, played or left for another; then back, 30 waves,
  and captured again. All ten agree in when the enemies come, the waves to win, and what each sector has.
- **Every objective of the 14 presets that have them**, one after the other, by doing what it asks for: all are met, none too soon, and none is lost if the campaign is
  saved, closed and opened again after each. Their world processors set each flag.
- **Landing again on a lost sector**: what stood is there as derelicts and as plans, with the same hash with and without rests.
- **What a player's own screens ask of `net.client()`**: all of upstream's places, for an owner on a server (read).
- **Trade between three sectors against Java**: five launch pads of the new kind or the old, four landing pads, turns, other destinations, ways back and forth, for
  18,000 ticks, and six more runs with 14 saves and loads each at any moment, pods in the air among them. All ten agree.
- **An owner's planet map against the server's**, all 364 sectors of both planets, after a capture, a launch, a generated sector, 12 turns, other rules, a sector given up, one
  lost, and Erekir: who has a base, threat, launcher, wave, production, exports, imports, items and rules are the same. The time played is a second behind.
- **Objectives and their markers on a client** beside the server's, each objective ended in turn: groundZero, frozenForest, onset, aegis, lake, intersect, basin, marsh, peaks,
  caldera-erekir, atlas, stronghold, siege, crossroads and origin, for an owner; onset for a guest too.
- **Waves to the end and beyond against Java**: 70 waves, each killed, with two saves and loads: groundZero, frozenForest, ruinousShores, windsweptIslands, overgrowth,
  nuclearComplex, desolateRift and intersect. Seven stop their waves; overgrowth, an attack map, goes on, as in Java.
- **An owner on a phone**: the round of `tests/roblox/OwnerButtons.spec.luau`. Two things differ, as in Java: the paused menu has no Abandon, and a new sector starts with no hint.
- **Every `net.client()` of Java's screens, `Control` and `Logic`**, read: what is the host's there is the owner's here, but for pausing (below).
- **World processors for 12,000 ticks against Java**, with five saves and loads each: 18 presets that have some (siege, crossroads and origin have too, and
  didn't run this long). All agree. groundZero, frozenForest and fungalPass ran without waves, for their bases fall before the first load.
- **Two visits of a lone player on the whole client**, from the choice of a planet on: capture, research, a launch with cargo, the menu and back, a lost sector and a new launch there. On Erekir: The Onset, a launch to Aegis, and back.
  Their own loadout and its items are there on the second visit too.
- **The interplanetary accelerator** from its screen to The Onset, for a lone player.
- **A campaign's server that closes or fails** has specs for each moment (`tests/roblox/ServerCampaign*.spec.luau`; read).
- **`HintsFragment`** line by line, with `Universe`, `SectorInfo`, `Control`'s ways to a sector, `Saves`, and what `Logic` does in a campaign (read, not run).

**Strange, but Java's:**

- No planet has `launchCandidates` in v160.8, so the accelerator's map offers no planet to launch to by itself.
- A sector that is attacked while nobody plays it is frozen: it makes nothing, and isn't lost either, however long it waits.
- The enemy's `buildSpeedMultiplier` on onset is 0.4, and 0.16 after a save and load.
- A campaign's server has no units to command, so an objective "command units" is met at once there (`CommandModeObjective`, headless).
- A building that a capture is to destroy later, and that was destroyed before, is destroyed once more, with whatever stands there by then.

## How to measure

- One tick of a capture: a world of `tests/hostcampaign.luau` with `tools/bases/landing.luau`'s `open`, `core:kill()` for each core of the wave team, and a clock around
  `world:step(1)`. `Threads.setRest` with a clock of its own says how long it goes on without a rest.
- Against Java: a scenario with `"sector": { "preset": name }`, in a folder of its own, by `RODUSTRY_SCENARIOS` and `RODUSTRY_OUT` of `tools/parity/run.sh`.
  With a `step` other than 1, set `Time.delta` to it before the map loads: Java's harness loads with the step, ours with 1, and a conveyor updates once as it is read.
  That alone made four sectors differ here, and nothing in the game does.

## Decisions

- **An owner's hints begin eight seconds after they come to a sector**, by `state.tick`. Upstream's host has the time that the save was played, and a guest gets none.
- **A capture is spread over ticks only where a host says so** (`Teams.FALLS`, off without it). All of it happens in the tick that Java has it in, or the worlds would differ, and
  the server can rest within it: the players wait. With `FALLS = 100`, as Roblox's server has it, 100 buildings turn derelict in a tick, those that shoot first and the power network
  last. One that is to explode does once it is derelict, and a save written meanwhile has all of them derelict (`Teams.asFallen`). Upstream cuts the power lines between each thousand; here it is each hundred.
- **What a fall tells each building is told once** (`BuildingComp.gather`): a belt worked out how it looks and leads on for each neighbor that changed, some three times. And whether a tile has
  a plan already is known (`Plans.has`), where upstream looks through all of them for each building that is destroyed. `lune run tools/captures` measures both.

## Next

Nothing that this lane knows of. One choice is open, and isn't a fault: upstream's host can pause the game with guests in it, and an owner on a server can't.

## Needs

- **costs**: a building that is lost has its whole power network walked again, as in Java. That is 20 ms for a network of 4,000, and an enemy base that falls apart
  loses some 20 of them in a tick, for six seconds. The order of a network decides how its floats add up, so the walk can't be left out.
