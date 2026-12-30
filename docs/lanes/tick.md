# Lane: tick

See [LANES.md](../LANES.md). What a server's tick costs, everything interpreted, since Roblox runs none of it natively now. The aim is 8 ms.

## Where it stands

`lune run bench <name> --as none` in a container with 4 cores, two processes at once, one run each, on 2026-12-31 (9c1731ca). "Worst" is the longest of some hundred ticks, "opening" that of the first second.

| | mean, ms | 95 in 100 within | worst | opening |
|---|---|---|---|---|
| `serpulo` | 25.7 | 31.0 | 72.5 | 113 |
| `hex` | 18.2 | 35.9 | 58.6 | 87 |
| `logic` | 18.1 | 20.8 | 28.6 | 30 |
| `fight` | 10.2 | 13.3 | 15.5 | 54 |
| `works` | 9.8 | 12.7 | 17.5 | 66 |
| `hex15` | 8.9 | 11.9 | 22.5 | 103 |
| `show` | 7.8 | 11.5 | 17.2 | 26 |
| `hex30` | 7.6 | 11.3 | 20.1 | 91 |
| `tower40` | 5.4 | 7.1 | 12.3 | 13 |
| `tower60` | 5.3 | 7.3 | 13.5 | 17 |
| `ducts` | 4.9 | 5.5 | 7.2 | 10 |
| `factory` | 4.5 | 6.5 | 11.1 | 30 |
| `tower` | 3.0 | 4.4 | 9.2 | 18 |

Where a tick goes: in 100 of it, the five largest parts, by the sampler (`sh bench/native-falls.sh <name> 40 spent`, 60 ticks of `serpulo`).

| | |
|---|---|
| `serpulo` | units 40, buildings 40, the teams' statistics 6, power 5, who pushes whom 4 |
| `hex` | units 42, buildings 27, bullets 12, who pushes whom 5, statistics 4 |
| `logic` | buildings 67 (41 the processors), units 19, statistics 5, who pushes whom 2, bullets 3 |
| `fight` | units 54, bullets 16, who pushes whom 8, buildings 7, statistics 7 |
| `works` | buildings 87 (belts 38), power 7, statistics 3 |
| `hex15` | buildings 42, units 34, statistics 5, clients 4, who pushes whom 4 |
| `tower40` | units 31, buildings 24, who pushes whom 11, statistics 10, bullets 8 |
| `tower60` | buildings 30, units 22, bullets 14, who pushes whom 8, statistics 8 |
| `ducts` | buildings 91, statistics 4 |
| `factory` | buildings 86, statistics 5, power 4 |

The longest ticks of `hex` (`lune run bench/longest hex`): every 20th, in which all turrets look for a target at once, since the bench places them in one tick; ticks in which many lancers' lasers begin; and the first.

## Done

### Only the battles of the show that somebody looks at go on (`lane/fast-tick-01-show`)

- `Show.look` takes the units, bullets, fires and puddles of the other battles out of their groups as they are (`rest`), and their buildings stand still as those do that a client doesn't see
  (`Idle.limit`). Their power graphs have no update either. All of it comes back as it was. A battle rests only after its first 20 seconds (`ShowConfig.ready`), so there is something to see, and
  one at a time comes that far.
- A world that is only watched has updates of two ticks (`Game.WATCHED_TICKS`).
- Both are the program's own: a show of which nobody says who looks has the same hash as before, and so have all other worlds.

A second of the show, counted, 20 seconds in. The counts are the same on every run. Milliseconds are by the tick, interpreted, two runs where there are two numbers:

| | updates | of units | buildings gone over | ms a tick | longest update, ms |
|---|---|---|---|---|---|
| before | 60 | 2,878 | 50,509 | 8.8, 11.2 | 20, 32 |
| somebody at all four | 30 | 1,404 | 25,241 | 6.1, 9.8 | 27, 54 |
| at `campaign` alone | 30 | 207 | 6,228 | 0.8, 1.1 | 4, 7 |
| at `survival` | 30 | 333 | 6,087 | 2.8 | 16 |
| at `hex` | 30 | 552 | 6,335 | 1.9 | 8 |
| at `towers` | 30 | 347 | 6,635 | 2.8 | 12 |

With all four watched the longest update is longer, since it has two ticks to do.

A battle is seen from within 4 tiles of its open ground (`seenFrom`). A client that looks at the rock in the middle, `128,92,8,4`, sees none: an update takes
0.24 ms (the middle of 200) where it took 10.2, with 0 units for 57 and 0 buildings gone over for 841. Once the server has been told of anybody's look, those
who have none count for no battle: with only them there, all rest.

What it costs in looks: a screen that is much higher than it is wide sees some of the neighbor's ground, where all may stand still.

## A save beside the game (`lane/fast-tick-02-save`)

A server saves its campaign every two minutes. Making the save small already went on beside the game, but the world was written in one tick, and in a base of
15,000 buildings (sector 27 of `tools/bases` after a minute) everyone saw that.

Now most of it is written ahead, for some ms after each tick (`src/core/io/SaveAhead.luau`), and the rest in one go. Measured here, interpreted, five saves
of each, the middle one and the range:

| | before | after |
|:--|--:|--:|
| Ticks that it takes part in | 1 | 76 (67 to 113) |
| Its longest piece, ms | 274 (260 to 292) | 17.5 (17.5 to 25) |
| Buildings written in the longest piece | 14,833 | 539 |

- What plain buildings hold is a second or so older than the rest. What the rest of a save speaks of, too, is written in the end, or a crash and a load could
  double it: cores, storages, pads, whatever makes or holds units and buildings, and a map's own processors.
- Also written again are those that were placed, configured, turned, turned off, linked or taken meanwhile. `Idle.changed` hears of them.
- `saveCampaign()`, `captureCampaign()` without `true` and a server's last save are written in one go, as they were.
- What was looked for afterwards, by a server, its store and the next server (`roblox/ServerCampaignSafe`, `Closed`, `Cut`): what v0.1.8 kept, whatever the game
  does meanwhile, a close, a crash, an owner who leaves, a launch, a lost or captured sector, two saves at once and an error. It found three things, now fixed. What a
  unit took out of a crafter or brought to a turret meanwhile was saved twice or not at all (`Idle.handed`). A server so slow that the next save was due before one was
  through never finished any: now they come one after the other, and the campaign is held meanwhile. And after an error the next save waits as briefly as the failed one did, and is written in one go.
- How much older what belts hold is, in sector 27 with its 14,833 buildings: 25 to 36 ticks where a server has time left in each, and 103 to 107 where it has none
  (three saves of each, interpreted). An unloader moves 11 items a second, so 20 of them that begin just then have put 130 on belts that the save doesn't know, or 390.
  Once the belts give away as much as they get, it is next to nothing.
- Found on the way: a processor's program was deflated for each save and each player who joins, 1.3 ms each. It is kept until it changes. `writeUTF` writes
  a text of plain ASCII in one step, which is every name in a save's or a world's head.

What is left in the longest piece: 6 ms for the head (the sector's info, the tech tree), 8 for the map, of which most is copying 2.5 MB.

## Next

- Saving a large world while it runs, in slices.
- The first tick of a world with many belts.
- What a large base's loop over its buildings costs for those that rest.

## Seen on the way

- `tests/roblox/Host.spec` fails its test of the gamepad if `roblox/Backdrop` runs before it in the same process (`lune run tests/run roblox/Backdrop roblox/Host`). So it does on `main` without any of this.
  Alone it passes.
