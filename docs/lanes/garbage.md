# Lane: garbage

See [LANES.md](../LANES.md). What is allocated and thrown away, and what Luau's collector takes for it.

## The answer

**There is nothing worth taking away.** All that the collector does costs a server's tick some 1 in 100 in Hex PvP's round, and a client's frame of script 2.5 in 100 in the fight. A change has to
gain 3 in 100 to be worth it here, and that is more than there would be if nothing were allocated at all. The dearest found is a full place, whose 30 players send so much that it may be 0.25 ms a tick; half of what they
cause taken away would be 0.1. Nothing in the port was changed.

What a tick or a frame costs with the collector working and with it stopped, two processes in turns, tick by tick, on this container (2026-12-24, `train/1224-n` at a8d6a444):

| | working, ms | stopped, ms | working over stopped, by the middle ratio | by the means |
|---|---|---|---|---|
| Hex PvP, a server's tick (`bench` `hex`, 1,400 ticks) | 19.46 | 19.23 | 1.005 | 1.011 |
| the same, the other one first | 17.38 | 17.35 | 0.998 | 1.003 |
| stopped in both, which is chance | | | 0.999 | 0.998 |
| the fight, a client's frame (`tools/play/fight.txt`, 1,200 frames) | 10.29 | 10.01 | 1.022 | 1.027 |
| the same, stopped in the other one | 10.14 | 9.85 | 1.028 | 1.029 |
| stopped in neither, which is chance | | | 1.002 | 1.005 |

The client's has the tool's own garbage in it, so the game's share is less. Of a whole frame, 22 ms in Studio, it is some 1 in 100.

## Who makes how much

KB a tick, with the collector stopped so that nothing is missed. "Both" is what the collector takes for them and what making them takes.

| A server | KB a tick | 95 in 100 within | the most | both, ms a tick |
|---|---|---|---|---|
| `fight`, 133 units | 31 | 68 | 137 | 0.04 |
| `hex`, 16 bases | 77 | 181 | 426 | 0.09 |
| `tower`, wave 40 | 13 | 42 | 67 | 0.02 |
| `serpulo` | 62 | 150 | 229 | 0.08 |
| `logic` | 49 | 116 | 442 | 0.06 |
| `factory` | 3 | 4 | 12 | 0.004 |
| `serpulo-27` | 32 | 52 | 62 | 0.05 |
| `place-hexPvp`, the demo place with 30 players | 185 to 303 | | | 0.25 to 0.4 |

The place's 445 KB a tick have the simulated players' in them. The server's own are 76 in its Heartbeat (42 in `place-towerDefense`), and for what players send at least the 109 of `Intents.apply` and at most the 227 of
`Game.take`. That waits for the text filter, and what others make meanwhile is counted in it. The largest there are what `Plain.decode` reads (55, the players' too) and the `BuildPlan`s that each client snapshot has (37).

| A client | KB a frame, the middle one | 95 in 100 within |
|---|---|---|
| the fight | 220 | 393 |
| Hex PvP, 25 units | 26 | 50 |
| sector 27, at its core | 50 | 69 |
| sector 27, flying over it, which has much come into view | 31 | 600 |

- **A MB of garbage takes the collector 0.7 to 1.0 ms here**, and making it 0.35 to 0.7. That goes by the garbage and hardly by what is in use: the collector goes over all that is in use once for each time that as
  much was allocated.
- **The longest that it works in one piece is 1 to 2 ms** (`hex`, `fight`, `tower`, a client's fight), and 3 to 4 with sector 27 in memory. Two readings, of 6 (`serpulo`) and 8 (sector 27), were taken with four processes at once; sector 27 alone had 3.
  It comes once in a cycle: in some 1,400 ticks of `hex`, 16 seconds of a client's fight, minutes of sector 27. So it is no stutter that a player feels.
- By function, a server: `Seq.__iter` (a closure for each loop, 100 bytes), `Units.closestEnemy` (170 bytes a call), `BuilderComp.updateBuildLogic`, `BlockIndexer.findEnemyTile`. The first is the largest everywhere, 7 to 17 KB a tick: 0.02 ms.
- By function, a client's fight: `PartBackend.move` 117 KB, which are the `CFrame`s that Roblox is told, one for each part that moves. A stand-in here is a table of 176 bytes, more than Roblox's own, so
  that is too much rather than too little. Then colors (17), `Groups.set` (10), `Glides.adopt` (9). Fewer parts that move is what makes fewer of them, and that is the lanes `pace`'s and `retained`'s.
- `Sources.fresh`, up to 13 MB in one frame, is `tools/play` decoding a page of sprites. Roblox does that outside of Luau.

## Looked at

- **Strings built to be compared** don't show in bytes: Luau finds one that is there already. `Idle.cheating` makes one a tick, mostly an empty one. The keys of `SpriteFrame`, `Whites` and `Sources` are
  behind a look by number, so they are made when something is new.
- Varargs that are passed on allocate nothing. `table.pack` and `{ ... }` are nowhere among the first 40 of any list.
- `bench.md`, `fights.md` and `costs.md` said the same of a server before, by smaller measures ("the collector isn't where the time is").

## Measuring

```sh
. tools/env.sh
lune run tools/garbage hex                      # KB a tick, what they cost, and who makes them. Half a minute
lune run tools/garbage serpulo-27 --by most     # the same of the one tick that made most
lune run tools/garbage place-hexPvp             # the demo place's own server with 30 players
lune run tools/garbage/pair hex                 # a tick with the collector working and stopped, in turns. A minute and a half
BY=memory FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt     # who makes a client's
COLLECTOR=cost FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt    # and what they cost
sh tools/before.sh HEAD && STOPPED=before FPS=60 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt
```

- `tools/garbage/still.luau` stops the collector, for which Lune has no call: with a buffer of a gigabyte in use it rests while the next gigabyte is allocated.
- **Only pairs say anything.** Two runs one after the other had 3 to 6 in 100 more with the collector working, three times in a row, and it was the machine: runs of the same code were 10 in 100 apart.
- **And only whole cycles do**: `hex` needs 1,400 ticks, and the client's fight some 1,000 frames (`measure("the fight", 400)` in the script, of which `pair.sh` plays three times as many). In between the collector rests.
- To give the gigabyte back takes the allocator 10 to 30 ms at once. The longest piece is measured before there is one.
- A module's frozen helpers and its local functions count for whoever calls them (`bench/Profiler`).
- `FRAME=1` didn't get into the game since #535: the light stand-ins had no `BindableEvent` with an `Event`. `tools/frame/side` takes the specs' own now.

## Next

Nothing. What only Roblox can say: how much its own collector takes. In a fight, `gcinfo()` in each Heartbeat for 20 seconds, with all that it goes up added together, is the KB a second. Here it would be some 13 MB. If Roblox has
several times that, somebody should look again.
