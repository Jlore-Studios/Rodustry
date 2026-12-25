# Lane: crowdserver

See [LANES.md](../LANES.md). Units on a server, with their weapons and bullets, when there are hundreds of them, **interpreted**: Roblox runs no native code at the
moment. A server with 401 units in a fight takes 29 to 30 ms an update there (2026-12-25 UTC). The game stays the same to the bit.

## Measuring

```sh
. tools/env.sh && sh tools/before.sh origin/main
UNITS=400 sh bench/native-falls.sh crowd 100 spent                                # where a tick goes, everything interpreted, and no clock in it. 10 s
UNITS=400 ROWS=140 sh bench/native-falls.sh crowd 150 spent 'EntityProcess.?'      # of it what the units' updates call
KINDS=oct UNITS=150 sh bench/native-falls.sh crowd 40 spent                        # one kind
UNITS=400 lune run bench/pair build/before crowd --ticks 100                      # against another checkout, then again with --swap 1
```

`spent` looks at Luau's stack of calls five times a millisecond, in a host of its own (`bench/native-falls.cpp`; the first time it builds Luau, some minutes).
The profile by clocks (`tools/crowds --by function`, `tools/unitcost`) makes the same tick 66 ms in place of 35, and small functions seem three times as dear as they are.

## What a unit costs

Of a tick of 35.5 ms with 400 units, on `main` at ed497b3cb: the units' updates 24.1, bullets that hit 1.9 and that fly 1.6, units that push each other 2.4, the teams' statistics 1.8,
buildings 1.5, the players' snapshots 0.8.

Microseconds for each unit and tick, 150 of a kind in the same fight, one run each:

| | its update | its AI | of that: intercept | the field's next tile | its weapons | moving | legs | abilities |
|---|---|---|---|---|---|---|---|---|
| dagger | 55 | 33 | 4.9 | 3.9 | 7.0 | 4.5 | 2.2 | |
| mace | 62 | 35 | 3.4 | 4.8 | 6.3 | 6.0 | 3.3 | |
| fortress | 70 | 42 | 7.0 | 5.7 | 6.5 | 6.9 | 2.9 | |
| nova | 74 | 44 | 6.4 | 5.6 | 8.2 | 5.1 | 2.5 | 2.1 |
| atrax | 65 | 30 | 5.1 | 3.0 | 6.8 | 5.0 | 12.4 | |
| spiroct | 97 | 43 | 4.3 | 4.0 | 18.6 | 6.7 | 18.4 | |
| crawler | 29 | 15 | 0.3 | 4.0 | 1.5 | 4.0 | 1.7 | |
| flare | 36 | 23 | 2.4 | | 4.1 | 1.4 | | |
| horizon | 39 | 29 | 2.8 | | 3.0 | 1.1 | | |
| zenith | 49 | 31 | 4.6 | | 8.8 | 1.3 | | |
| poly | 45 | 41 | 4.5 | | 6.1 | 1.2 | | 0.3 |
| mega | 49 | 28 | 4.9 | | 13.6 | 1.5 | | |
| oct | 52 | 15 | 0.3 | | 0.4 | 1.3 | | 24.6 |

Besides that each unit costs some 4 to 9 for pushing, 4 to 6 for the statistics, 2 to 8 for the bullets that may hit it and 2.5 for the snapshots.

So it is flat, but it asks the same things over and over: its tile and floor five times, whether it flies nine times, where to aim once for each of two mirrored weapons and again to face
the target, whether the target is in reach twice for each weapon, and the flow field's next tile in each tick though it stands on one tile for ten or more.
