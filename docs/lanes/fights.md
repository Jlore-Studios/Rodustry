# Lane: fights

See [LANES.md](../LANES.md). A big fight: what units, bullets, turrets that shoot and effects cost, a server's tick and a client's frame. [speed.md](speed.md) is
how the client's frame was before, and how it differs from upstream's. [bases.md](bases.md) and [costs.md](costs.md) are about buildings.

## The target

16 ms for a server's tick and 8 ms for a client's frame, in Studio on the PC of docs/lanes/bases.md, where everything is interpreted.

**By pulses** (`bench/pulse`, a fixed work timed between ticks): 113 ms there were 120 of them, so a pulse is some 0.94 ms, the server's target 17 pulses and the
client's 8.5. A container's own ms differ from one hour to the next; pulses less so, but a pulse that is timed beside a large heap of other
things is slower itself, so compare two states of the code only with a `pair`.

| Interpreted, before this lane (main with #407) | pulses |
|---|---|
| a server's tick in `fight`: 133 units, 36 turrets, 80 to 170 bullets | 9 |
| a server's tick in `hex`: 180 units, 320 turrets, 390 bullets | 15.5 |
| a client's frame in `tools/play/fight.txt`, 20 frames a second: 121 units, 36 turrets | 10.5 of our script, by `tools/frame/pair.sh` |

In Studio the client's script took 27 ms a frame in that scene on 2026-12-23, so there the client is the one that is far from its target.

## Measuring

```sh
. tools/env.sh
sh tools/before.sh origin/main            # the code before a change, in build/before, with this checkout's bench and tools
lune run bench/pair build/before fight    # a server's ticks, now against before, in turn. 20 s. hex, tower and serpulo too
FPS=20 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt    # a client's frames. A minute
lune run bench profile fight --as none    # where a tick's time goes, by function
ROWS=130 BY=function FPS=20 FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt   # and a frame's
```

- `tools/frame/pair.sh` loads two whole clients at once, each in a process of its own and on a server of its own that plays the same. Their frames come in turn. The same code against
  itself gives 0.99, and "Roblox was told as much". Any other line there means that the picture may differ.
- For that the client's clock stands and the date is fixed (`DATE`): chance is seeded by the time, and how many frames a client takes to load went by how fast
  the machine was.
- The profiler had a clock around `HitboxComp.hitbox`, but not around the one that `QuadTree.sized` keeps to know it by. So a profile showed the long way, which the
  game doesn't take: 7.9 ms of `QuadTree.intersect` in `hex` where there are 3.7. `Profiler.start` puts that right.

## Slices

1. `lane/fights-01-measure`: `fight` in the bench, `tools/before.sh`, `tools/frame/pair.sh`, the profiler, this baseline. Nothing in the port changes.
