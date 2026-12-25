# Lane: nativefit

See [LANES.md](../LANES.md). A server that has its native code where it counts, however little of it Roblox allows. [native.md](native.md) is the lane before it. How to
measure and choose is in `bench/README.md`, "Which functions say `@native`".

## Where it stands: Roblox runs no native code at the moment (2026-12-25)

Measured by the coordinator. On Roblox's own server a loop with `--!native` took 2.63 ms and the same plain one 2.64, before any module of the game was loaded. A second server and Studio 0.751 say the same, also
in an almost empty place, with `--!native`, with `--!optimize 2` and with `@native`: 26 to 32 ms in all five, where Lune's native code is some ten times as fast as its interpreter. The shape fits too:
natively the buffer loop takes half of the number loop's time, interpreted nearly as much, and the server has the interpreter's.

So it isn't the port's size, and nothing in the port can change it. Roblox's staff wrote on the developer forum on 2026-07-17 that they had found an issue and switched native code off for a week, and on 2026-10-30 that servers,
Android and Studio's plays have it. Most likely it is off once more and will come back. **Pull request #630 stays a draft until then**: nobody can try it now, and whether Roblox's limit is below 14.5 MB is still unknown.

**What to measure when it is back**, in this order:

1. **A loop in an almost empty place**, on Roblox's own server: the same module with `--!native` and without, numbers and a buffer. If both take as long, native code is still off: stop here.
2. **`debug.dumpcodesize()` in the server's command bar** with a game running, on main and on #630: what is in use, and the limit.
3. **Three scenes** on that server, main and #630 in turns, three runs each, the mean and the longest updates: Tower Defense at wave 40, Hex PvP after 15 minutes, and sector 27 with one player.

Then: a limit above 14.5 MB and main as fast or faster, close #630 or `mark --mb 4`. A limit below that, merge it. One below 2.2 MB, first lower `LIMIT` and `mark` with a little less. If `src/core` has changed since, measure the functions anew
(`bench/README.md`).

## What was found

What native code gives, in 100 of an interpreted tick, by its size (`lune run bench/native-choose`, twelve scenes; the first column is all of them by their weights):

| MB | functions | modules | all | `tower40` | `hex15` | `fight` | sector 27 | a late join | a landing |
|---|---|---|---|---|---|---|---|---|---|
| 0.5 | 91 | 34 | 19.1 | 20.5 | 23.2 | 21.0 | 16.5 | 40.4 | 16.0 |
| 1 | 182 | 56 | 25.9 | 26.7 | 29.1 | 27.0 | 21.3 | 49.5 | 20.9 |
| 1.5 | 260 | 75 | 30.1 | 33.6 | 31.9 | 33.9 | 22.9 | 52.4 | 24.4 |
| 2 | 365 | 92 | 32.9 | 36.1 | 33.7 | 35.5 | 26.1 | 58.7 | 29.9 |
| 3 | 552 | 126 | 35.8 | 40.0 | 35.3 | 37.1 | 27.9 | 61.7 | 36.8 |
| 4 | 758 | 160 | 37.1 | 41.3 | 35.8 | 37.7 | 28.6 | 62.7 | 41.5 |
| 8 | 1,484 | 294 | 38.5 | 42.3 | 36.5 | 38.5 | 29.3 | 64.3 | 45.1 |
| all, 77 | 20,736 | 1,066 | 36.5 | 38.9 | 33.6 | 35.5 | 26.8 | 64.3 | 43.3 |

The scenes' columns leave out what calls over the border cost, the first one has it. Some of what 3 to 8 MB seem to have over "all" is the measure's noise: what a function lost by
chance isn't chosen. Real ticks of several choices are below.

- **`@native` works** in Lune 0.10.5, luau-lsp 1.70.1, stylua 2.6.0 and selene 0.32.0, also before `function` in the middle of a line. Two things to know: stylua tears it from
  an anonymous function that begins its own line, as an argument does (`mark` leaves those out). And Luau doesn't put it on the functions inside of one that has it. It changes nothing of
  what the compiler puts in place of a call.
- **The border counts** (`bench/README.md`). A choice by gain for each byte alone, 2 MB, was 7 to 13 in 100 slower than main.
- **The lines that `bench/native-falls` printed were one too high**, since the loader puts a line before each module. Now they are the files'.

## Done

1. `lane/nativefit-01-worth`: the tools, and `@native` before 410 functions in 99 modules in place of `--!native` before 145, 2.04 MB for 14.5 by `bench/native-size.sh` (2.24 with whole pages). The spec
   `NativeSize` holds the sum below `LIMIT` in `bench/nativesize.luau`, 2.4 MB. Tick by tick in turns in one process, three runs that each began with another side, by main's time:

   | | 2.2 MB, the middle ratio | the mean | 95 in 100 within | the longest | interpreted, the middle ratio |
   |---|---|---|---|---|---|
   | `tower40` | 1.035, 1.032, 1.026 | 1.02, 1.02, 1.04 | 0.98, 1.06, 1.02 | 0.93, 1.07, 1.28 | 1.58, 1.62, 1.64 |
   | `fight` | 1.079, 1.030, 1.050 | 1.06, 1.03, 1.05 | 1.09, 1.02, 1.02 | 1.07, 1.22, 1.14 | 1.76, 1.74, 1.74 |
   | `hex15` | 1.034, 1.037, 1.041 | 1.03, 1.04, 1.06 | 1.15, 1.05, 1.13 | 1.18, 1.13, 1.29 | 1.54, 1.53, 1.51 |
   | sector 27, 3 ticks an update | 1.030, 0.996, 0.975 | 1.05, 1.01, 0.98 | 1.04, 1.02, 0.93 | 1.29, 1.15, 0.98 | 1.44, 1.38, 1.33 |

   One run each: `serpulo` 1.02, `logic` 1.11, `ducts` 1.02, `works` 1.06, `factory` 1.06, a late join 1.01 (interpreted 2.2). A landing in sector 27, two in each of two runs: 0.97 and 1.00 by the means.
   **So it is worth it only where Roblox's limit is below 14.5 MB.** Where all of that is compiled, a server loses 0 to 5 in 100 by it, and somewhat more of its longest ticks, which are of what seldom runs.
   Then `mark --mb 3` or 4 and a higher `LIMIT` is right: 3 MB took 0.95 to 1.03 of main's time.

## Tried, and left out

- **Less**: 1 MB takes 1.21 (`tower40`), 1.25 (`fight`), 1.13 (`hex15`) and 1.04 (sector 27) of main's time, 1.5 MB 1.12, 1.12 and 1.11. If the limit is there, that is still far better than nothing.
- **A module that requires the others by their worth**, so that what is worth most is compiled first. A module is compiled before what it requires, so what comes first pulls the rest with it. After 1 MB a server would have
  21.9 of the gain where today's order has 18.6, after 0.5 MB 13.5 and 11.6, after 1.75 MB 30.0 and 27.8, and with room for all of it the same. To mark only 1 MB gives 25.9. So the number is
  the better lever, and the order of requires stays as it is.

## Next

Nothing until Roblox runs native code again. Then what the top of this file says.
