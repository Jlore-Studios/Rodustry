# Lane: hexserver

See [LANES.md](../LANES.md). A server with a full round of Hex PvP, 16 players: where a tick goes, and what belongs to the mode, to many teams and to many
players. The goal was 8 ms a tick at most, and 5 is wanted, where the bench's `hex` took 9.9. [speed.md](speed.md) and [fights.md](fights.md) are about the rest of a tick.

## Measuring

```sh
. tools/env.sh
lune run tools/hexserver full-15                 # a tick by part, KB/s for each client, the world's hash. 15 s
lune run tools/hexserver full-15 --among 4       # with 4 of the 16 players: the others leave, and their hexes are cleared
lune run tools/hexserver/moments full-5          # what stops the server for longer than a tick
lune run tools/hexserver/moments full-5 --from build/before    # the same of another checkout (it needs bench/round.luau)
lune run bench profile hex5                      # one of the scenes in the bench, by function. hex15 and hex30 too. They run only by name
lune run tools/hexserver/play build/hexserver full 1601        # plays a round and keeps it at minutes 5, 15 and 30. 20 min
```

- `bench/rounds/full-5`, `-15` and `-30` are saves of one round of `tools/rounds`' bots, seed 1601, all of whom build and fight, with who holds which hex. `bench/round.luau`
  puts 16 players with clients (with deltas, which say what came 100 ms later) into them, who fly, shoot, build and send their armies on.
- Of 16, 9 are still in at minute 15 and 8 at minute 30. The others watch, and are sent everything.
- The bots build less than people do: 3,500 buildings and 45 to 65 units. The bench's `hex` is the denser fight, with 170 to 220 units. Both are needed.
- Right after loading, ruins are in the group of what is updated for some 50 ticks, as in the game. The warm-up of 60 ticks covers it.
- The three scenes aren't in the bench's default run. They have a baseline.

## Where a tick goes

A container's ms, which are 2 to 3 times the ones of the PC that gave 9.9. By pulses, all three played scenes are a third to a half of `hex`.

| | full-5 | full-15 | full-30 | `hex` |
|---|---|---|---|---|
| a tick, ms | 19.6 | 15.2 | 15.8 | 36 |
| pulses | 5.2 | 5.6 | 4.5 | 9.5 |
| buildings | 41 % | 43 % | 48 % | 31 % |
| units | 32 | 31 | 27 | 35 |
| power | 4.4 | 4.3 | 4.4 | 2.2 |
| teams' statistics | 4.0 | 3.8 | 3.2 | 4.5 |
| units that push each other | 3.8 | 3.6 | 3.2 | 4.1 |
| what players ask | 3.0 | 2.6 | 3.2 | not measured apart |
| what clients are sent | 2.9 | 2.6 | 2.7 | 2.0 |
| bullets, and what they hit | 4.5 | 3.5 | 2.0 | 12.4 |
| the mode itself | 0.1 | 0.1 | 0.1 | 0.1 |

**By player.** full-15 takes 6.0 ms with 4 players, 11.7 with 8 and 15.2 with 16. The part that a server does once for each player (what they ask, what they are sent) is some 5 to
6 in 100 of a tick.

**What grows faster than the players**, in `hex` from 4 of them to 16: bullets that hit (19 times), units' own ways (10) and bullets (9), since there is more of a fight. The
mode, the teams' statistics (2) and what clients are sent (2.5) grow more slowly than the players do.

So **no part of a usual tick that is this lane's is worth 3 in 100**. The goal is up to buildings and units, which other lanes have.

## What was done

**Moments** (medians of three runs of each in turn, full-5, ms, container). The worlds' hashes are the same.

| | before | after |
|---|---|---|
| the next round begins, 16 clients | 1,440 | 970 |
| a player comes, and their client is ready | 28 | 3 |
| the same where ruins have to be cleared | 92 | 61 |
| a hex falls (that tick) | 47 | 39 |
| a player leaves | 42 | 35 |

- `Provider.together` (`src/api/Connections`): the world of a new round, or of a campaign's next sector, was written once for each player. Now it is written for the first, and the
  others get it with their own part in the first one's place. Only while `travel` runs, when the world stands still, only for clients with deltas, and not with fog.
- `HexPvp.clear` looked at all 105,000 tiles for one hex. It looks as far as a hex reaches (`HexGrid.reach`).
- `HexPvp.mayStand` measured from every core by `dst2` for every building of who loses a hex. The cores' places are now taken once for all of them, with the same rounding.

**The grid** (#564): `HexGrid.nearest` went over 61 middles for each tile. Now the few that can be nearest are kept for each square of 16 tiles, and it takes 53 ms in place of 243 as a
round's map is made. A round began in 970 ms in place of 1,264. A Hex PvP world is made in 2.9 million steps since, so the least that `tests/api/Rests.spec.luau` counts is 2 million: it only proves
that the counter counts.

**The packing** (`lane/hexserver-03-join`): `WorldPack.pack` still went over the whole map for each of the 16. Its last parameter keeps what it made of the map, for streams that are the same from there on, and
`Provider.together` has one such map for as long as its world. A round begins in 649 ms in place of 727 (medians of ten in turns, on `train/1224-q`). Someone who watches without fog may be sent another world than the players in the same
`together`: so the map comes with the world that it is of (`worldFor`), and is never taken from the provider.

**Run `tests/run Bench`** after any change to `bench/`: every scenario needs a baseline, those of `MORE` too.

What is left of a round's start is the map: its noise and tiles, the ways' first look at each tile, the darkness of walls. It grows with the map and not with the players.

**In Roblox Studio** (the coordinator's, 2026-12-24): two real clients in a local server, four `startRound` each, s.

| | before (ee0b80ff) | now (bb4f1bf0) |
|---|---|---|
| the call of `startRound` | 1.09 to 1.15 | 0.82 to 1.04 |
| until they play again | 3.60 to 3.82 | 1.44 to 1.71 |
| until they have a unit | 4.71 to 5.18 | 2.66 to 3.08 |

Each had their name, team and core each time. Falling out, the notice, the next round by itself and leaving were right too. Other lanes' work of the same batches is between the two commits as well, so not all of it is
this lane's. With two clients, what is done once for all of them saves the least.

**The lane is ended.** In the last measurement (`full-15` on `train/1224-q`) none of its parts was 3 in 100 of a tick: what clients are sent 2.9, what players ask 2.9, the teams' statistics 2.7, the mode 0.1.

## What was tried or looked at, and left

- **A late join** still stops the server for 90 to 115 ms (`full-5`): `SaveVersion.writeMap` is more than half, `WorldPack.pack` a quarter, `TeamRules.write` 7 in 100. A short way for the team rules that
  are all defaults, and keeping the ground's bytes, would save 20 in 100 together (an estimate from the profile, not built). Packing in the next tick would take a quarter off the longest stop, but then `packets()` right
  after `join()` is empty, which hosts and specs count on.
- **Teams' statistics**: 256 teams are gone over in each tick, which is 1 to 2 in 100 of it. The rest is each unit's.
- **`Units.nearbyEnemies`** asks each other team's tree in turn: 81 calls of 14.5 µs in `hex`, 3 in 100 of a tick. Teams out of reach could be left out as `BlockIndexer.findEnemyTile` does, for perhaps half of
  that. It is for the lane `targets`.
- **A hex's fall** is now mostly `BuildingComp.changeTeam`, 0.15 ms for each building, spread over the index, the ways and the belts' looks. Clearing ruins is the same, 0.2 ms each.
- For `flows`: 476 solar panels are updated in each tick of `full-5`, 2 in 100, and the power graphs add up as much again.
- For `unitcost`: `BuildingComp.findClosestEdge` from `CommandAI` was 0.9 ms of 18 for 20 calls, under the profiler.
