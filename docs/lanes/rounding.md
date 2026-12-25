# Lane: rounding

See [LANES.md](../LANES.md). What it costs that Java's float has 32 bits and Luau's number 64: `Num.f32` and each module's own `f32`, interpreted, since
Roblox runs no native code at the moment.

**The lane is done**, with one pull request. A rounding costs half of what it did, and nothing that is left takes 4 in 100 off a scene.

## Measuring

```sh
. tools/env.sh
lune run tools/rounding serpulo-27                 # how many roundings an update of a server has, by file. --by line for lines
lune run tools/rounding fight                      # any world of the bench, or `UNITS=401 lune run tools/rounding crowd`
lune run tools/rounding/ways                       # what one costs, in each way that Luau has. A quarter of a minute
FRAME=1 BY=roundings FPS=30 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt    # a client's frame
```

The counts are the same in each run. What a change saves is `bench/pair`'s, `tools/bases/pair`'s and `tools/frame/pair.sh`'s to say.

## How many there are

In an update of one tick, or a client's frame, before anything was changed (2026-12-25):

| | roundings | of them calls of `Num.f32` |
|---|---|---|
| server, the bench's `fight` | 72,600 | 4,200 |
| server, `hex` | 72,600 | 9,600 |
| server, `serpulo` | 96,000 | 12,000 |
| server, sector 27, 200 to 260 ticks after landing | 92,100 | 27,800 |
| server, a crowd of 401 units | 201,800 | 8,900 |
| client, the usual fight, 121 units | 11,100 | 2,500 |
| client, sector 27 at its core | 10,000 | 5,200 |

The other functions of `Num` (`min`, `max`, `toInt`, `idiv` and the rest) are called 2,400 times in sector 27, 4,600 in the fight and 12,600 in the crowd: all together
some 1 in 100 of the crowd's update and less in the others. Most of `idiv` is one line of `Pathfinder`.

## What one costs

Interpreted, in ns, without the loop around it:

| | ns |
|---|---|
| `Num.f32(x)` | 46 |
| `local f32 = Num.f32`, called | 41 |
| a module's own function with `vector.create(x, 0, 0).x`, which the compiler puts in place | 22 to 26 |
| **the same with `vector.create(x, 0).x`** | 12.7 |
| the same with `(x * vector.one).x` | 12.6 |
| `t = x * 536870913; t - (t - x)` (Dekker), wrong for large numbers | 11.8 |
| `buffer.writef32` and `readf32` | 24.5 |
| `string.pack` and `unpack` | 167 |
| for scale: a call that does nothing, a field read, a field written | 20, 7, 10 |

`vector.create(x, 0).x` was taken: its bits are the old one's, and native code has it as fast as before, while the product with `vector.one` takes three times
as long there. Two numbers rounded in one vector take 18 for 25.

## Done

`lane/rounding-01-cheaper`: every rounding of `src/` goes without the third number, and 25 modules that called `Num.f32` most have the function themselves. The time that an update
takes, of what it took before, everything interpreted, the same hashes in all:

| | runs |
|---|---|
| server, `fight` | 0.974, 0.938, 0.950 |
| server, a crowd of 401 units | 0.978, 0.930, 0.951 |
| server, sector 27, updates of one tick | 0.952, 0.967 |
| server, `fight`, native code where a file asks for it | 0.983, 0.930 |
| client, the usual fight | 0.976, 0.979 |
| server, the crowd, after #642 rewrote how units are updated | 0.960, 0.951 |
| client, `throng.txt`, 400 units, after #642 | 0.960, 0.968, 0.976 |
| client, sector 27 at its core, after #642: no more than the noise | 1.012, 0.966 |

`tests/core/java/Rounding.spec` holds the function to a buffer's 32-bit float for four million values: any bits, sums and products, halfway between two floats and the doubles beside
it, subnormal ones, the ends. It fails too when a module of `src/` rounds with a third number.

**For a new module:** one that rounds some 300 times a tick or more takes the function itself, as `Turret` has it. Any other keeps `local f32 = Num.f32`, 32 ns.

## Tried, and left out

- **No rounding at all**, in every module but the generators and `src/core/java`, is the most that is left to win, and another game: the crowd would take 0.93 of the time and `fight` 0.94. A client's
  fight 0.95 to 0.98.
  So a client without roundings gains some 3 in 100 at best, for two versions of its hot paths. Left out.
- **Roundings that can be proven to change nothing**, written for the largest places at once: 55,000 of the crowd's 201,800 fewer, the same hash, and 0.996, 0.985 and 0.984 of the time.
  Some 1 in 100, in seven files of other lanes. What it was, for who changes these functions anyway:
  - `Position.within` and `Units.closestEnemy` compare in doubles first, and round only within a millionth of the limit.
  - `floor(x / 8 + 0.5)` needs no rounding of `x / 8` (`PosComp`'s `tileOf`, `World`'s `roundFloat`), nor do half and twice a float: a power of two is exact.
  - `QuadTree.insert` can read a node's `middleX` and `middleY`, which `split` keeps, in place of working them out.
  - `Predict.solve` and `AIController.updateWeapons` (a mount's place) as products and sums of vectors. Luau rounds each number of a vector after each operation, as Java's floats.
- **`vector.dot`** wasn't tried: whether it rounds between its products and sums is up to the machine that Roblox was compiled for. Not for what a server works out.
- Sums whose rounding is done once: a float's sum depends on each step's rounding, so `f32(f32(a + b) + c)` can't be `f32(a + b + c)`.

## In Roblox itself

`tools/rounding/studio.luau`, in a Script in ServerScriptService of an empty place, asks Roblox. In Studio 0.751, two runs (2026-12-25, by the coordinator): 0 of 500,000 doubles
differ, and one takes 16.4 and 17.7 ns with a third number, 9.9 and 10.8 without: 0.6 of the time. What a whole update there gains wasn't measured yet.
