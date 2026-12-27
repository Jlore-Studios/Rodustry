# Lane: rounding

See [LANES.md](../LANES.md). What it costs that Java's float has 32 bits and Luau's number 64: `Num.f32` and each module's own `f32`, interpreted, since
Roblox runs no native code at the moment.

**The lane is done.** A rounding costs half of what it did (the first pull request), and nothing that is left takes 4 in 100 off a scene. Then it counted what else the
interpreter pays for everywhere: nothing of that gives 3 in 100 either, so the second pull request has only the counter and [the numbers](#what-else-the-interpreter-pays-for).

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

## What else the interpreter pays for

Asked on 2026-12-25, on top of the first pull request: calls of small functions, methods found through several metatables, global names such as `math.abs`, constants read from a
module's table. `sh bench/instructions.sh <scene> [ticks] [time]` counts each instruction of an update, and says where its time goes. An update of `fight` has 1,139,000 of them, of the
crowd of 401 units 2,979,000, and of sector 27 1,964,000.

Shares of an update's time, in 100, three runs each. **Each is all there is of its kind, and no change ends all of one:**

| | `fight` | crowd | sector 27 |
|---|---|---|---|
| a global name such as `math.abs` (`GETIMPORT`) | 0.0 to 0.1 | 0.0 | 0.0 |
| any field of a module, constants and functions alike (`Num.max`, `Vars.state`) | 2.4 to 2.5 | 2.0 to 2.2 | 1.9 to 2.0 |
| to call and return, all functions (`CALL`, `RETURN`) | 4.0 to 4.3 | 3.4 to 3.8 | 2.5 to 3.0 |
| a method that isn't where it was expected, beyond what one costs that is | 2.0 to 2.2 | 1.8 to 2.0 | 2.3 to 2.5 |
| a field that isn't where it was expected, the same | 3.1 to 3.5 | 3.9 to 4.1 | 4.6 to 4.9 |

A module's field needs the module first (`GETUPVAL`, some 1.5 more), which a function kept in a local needs as well, and only a constant kept in one doesn't. A call also has its arguments moved.

- **Global names** cost nothing: Luau looks them up as a module loads, and calls `math.abs` and its like without a call.
- **Small functions:** the most called one of the crowd is `java/lazy`'s, 4,012 times in 110,866 calls. At some 25 ns that is 0.3 in 100. `f32`, `max`, `toInt`, `min` and `int16` of `Num`
  are 3,000 calls in `fight`, 0.7 in 100 together.
- **Constants** are part of 2 in 100, spread over hundreds of lines: the first line has 691 of `fight`'s 19,812 reads.
- **Methods:** `settleClasses` has done it for blocks and buildings. Of what is left, 31 in 100 in `fight` are found two or more classes up, as controllers' and streams' are. To settle
  those classes too would give 0.7 in 100 at most, worked out and not tried. Most of the others are in the object's own class, but the object has another field in the place where Luau looks
  first, or the class has over 256 fields, and an instruction remembers only the first 256 places.
- **Fields:** in sector 27, 10,500 are the buildings' own, which different blocks have in different places, 5,500 are in their class, and 6,700 are nowhere (`flow`, 2,840 times:
  `false` in each building, or in the class, would end the search sooner). No line of code has more than 1,521 of 26,000.

With the thirty-second batch (#648) in, one run each: the same shares, within 0.4 but for the crowd's calls, which are 3.2 now.

All searches together are 5 to 7 in 100, and would have to be ended in hundreds of places, half of them in files of other lanes. **So nothing was changed.**

**For the lane that has `EntityGroup` and `Idle`: the walk over 14,833 places in `updateAwake`.** [longsector.md](longsector.md) has it at 0.5 ms. By itself, right after an update, it takes
0.2 ms. But in its place each building's update comes between, and the arrays have left the near memory by the next step. The same walk done twice more, once over arrays of its own, made sector 27's update 5 to 6
in 100 longer (three runs of `tools/bases/pair`), and the samples give lines 176 and 192 5 in 100. What was tried in a copy, with the same hashes:

- `draws[place]` is read for each of the 11,200 places that rest, from an array of 16 bytes a place. As a byte in a buffer, written where `Idle` writes `draws` (four places) and read by the walk, the update
  takes some 0.98 of the time (0.979, 0.978, 0.986, 0.985). It is under 3 in 100 and in files that `works` has open, so it isn't in this branch.
- Not tried: `untils` in a buffer too, or the items of those awake close together. That is what is left of the 5.

**A trap:** samples taken ten times a millisecond made an update half again as long. Two in a millisecond cost a tenth and give the same shares. Go by shares, and time without them (`plain`).
