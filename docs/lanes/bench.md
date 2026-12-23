# Lane: bench

See [LANES.md](../LANES.md). M17: how long a tick takes, and making it shorter. `bench/README.md` says how to run it.

## How far from the target

A Roblox server has 16.7 ms for a tick, and other things to do in it. Measured as a Roblox server compiles (native code only
where a file says `--!native`), on a cloud container's 2.3 GHz Xeon, the middle of three runs, in ms:

| Scenario | mean | p95 | worst | opening | against 16.7 ms |
|---|---|---|---|---|---|
| `serpulo`: 6,600 buildings, 316 units | 101.1 | 131.5 | 2,848 | 13,165 | 6 times too slow |
| `hex`: 16 players with a base and 14 units each | 83.6 | 149.8 | 338 | 1,509 | 5 times too slow |
| `tower`: wave 40, 44 enemies, 360 buildings | 11.4 | 17.2 | 26 | 37 | holds, with little room |

So today a server could hold a full tower defense wave, but neither a full hex round nor a large late map: those would run at
about 12 and 10 ticks a second. `serpulo` would also stand still for 13 s as it starts, and for 3 s in the middle.

These are not Roblox's own numbers: nobody has run the port on a Roblox server yet. Its processors and its native code
differ, so take them as a guide to size, not as a promise.

## Done

1. `lane/bench-01-runner`: `lune run bench`, the three scenarios, the baseline and the profiler.
   - **Lune flatters the port.** `lune run` compiles every module to native code, whether or not it says `--!native`, and
     Roblox doesn't. So the bench has its own loader, which compiles modules as Roblox does. The directive also raises a
     module to optimization level 2 in Lune; the loader does that for all, as Roblox's live servers do.
   - Worlds come from a seed and are held to a hash. Runs in processes of their own end in the same one.
   - Belts start with items on them. Otherwise the conveyors fall asleep, as upstream's do, and the bench measures nothing.
   - The tower scenario moved `Lightning.lastSeed`, which no spec's end put back, so `UnitGaps` failed after it. The runner
     watches it now (`tests/globals.luau`), and `tests/keep.luau` restores it.
   - A mode has no place in the API yet, so `hex` and `tower` make a world and start the mode on its `Host`. Use
     `ModeServer` (`lane/game-08-players`) once it is in `main`.

## Next

The hottest paths first, a slice each. `lune run bench profile <name>` says which.

1. `ControlPathfinder.clusterAstar`: nearly all of `serpulo`'s opening and its worst tick. 68 searches of 220 ms.

## For the other lanes

- `pathfinding`: upstream searches for the units' paths on a thread, and the port does every request in the tick it is made.
  Making a search faster makes the stall shorter, but a big order will always be felt in one tick. Spreading the requests
  over ticks would change when units get their paths, so it isn't this lane's to do.
- `api`: `Status.buildings` leaves out what doesn't update (walls) and conveyors that sleep: `serpulo` has 6,592 buildings
  and it says about 4,600. docs/API.md could say so.

## For CI

`.github/` isn't this lane's to change. For the coordinator:

- A `bench` job: the toolchain's steps as in `build`, then `lune run bench`. It takes about 100 s, and fails on a world that ends
  another way or on twice the baseline's time.
- `bench` in the folders that `format` and `lint` check.
