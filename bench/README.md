# Benchmarks

How long the port takes for a tick (docs/PLAN.md, M17), on worlds of `src/api` that are the same every time:

| Scenario | World |
|---|---|
| `serpulo` | A large map late in a game: 400 by 400 tiles, 16 bases with about 6,600 buildings, 316 units, 4 players |
| `hex` | A round of Hex PvP: 37 hexes, 16 players, each with a base and an army of 14 |
| `tower` | Wave 40 of Tower Defense: 44 enemies against 360 buildings along the path, 4 players |
| `tower60` | Wave 60 of a round of 8 on Switchback: the units of three waves on the road, 136 turrets as eight players would have built them, their drills, smelters and power, and clients that are sent everything |
| `tower20`, `tower40` | The same at waves 20 and 40, with 44 and 90 turrets. Only by name |
| `fight` | 90 units against 40 and 36 turrets, 4 players who shoot, and hardly anything else. Nobody dies |
| `logic` | 300 processors with six programs, 3,400 instructions a tick: math, memory, sensors, messages, turrets, 50 units, and 200 displays that are drawn |
| `factory` | A base of a player's own at its best: 3,000 conveyors with items on them, 312 drills, 200 crafters, some ducts, nobody at war |
| `ducts` | The same on Erekir: 3,000 ducts, duct routers and gates in 24 lines, of which a quarter each is full, nearly empty, blocked, and ends in routers |
| `works` | A base where everything runs: 5,000 belts with items on them, plastanium lines, ducts, routers, bridges, unloaders, drills, 500 crafters and cores that take in items (docs/lanes/belts.md) |

```sh
lune run bench                      # each once but for those only by name, against bench/baseline.json
lune run bench hex --runs 3         # one of them, the run in the middle of three
lune run bench save                 # writes the baseline, from three runs each
lune run bench profile hex          # where its time goes, by function, without what the profiler itself costs
lune run bench allocations hex      # what makes garbage, by function
lune run bench kinds factory        # by kind of building, and how many of each rest (docs/lanes/bases.md)
lune run bench check factory        # holds each update that is passed over to what is made up for it, as tools/bases --check
lune run bench clients              # what clients cost: how long a late join stops the server, and the KB/s each is sent
lune run bench joins hex            # where the time of a late join goes, by function
lune run bench steps hex            # what longer steps cost: 1 to 4 ticks at once
lune run bench compare ../before    # this checkout against another, such as a git worktree of the code before a change
lune run bench/pair build/before hex  # the same in one process, tick by tick: slower to start, and good to 1 or 2 %
```

A target of 60 ticks a second leaves 16.7 ms for everything.

## What it prints

- `mean`, `p95`, `worst`: ms per tick, with the players' intents, over the ticks that count. `over` is how many took more
  than 16.7 ms.
- `opening`: the slowest tick of the first second, which isn't in the others: a game begins with work it does once.
- `MB`: the most Luau had in use at the end of a tick. `start`: seconds to make the world.
- How the mean compares with the baseline's. A fixed piece of work, timed between the ticks, says how fast the machine
  was meanwhile, so two machines can be compared, roughly.

It fails when a scenario takes more than twice the baseline's time, and when its world ends with another hash.

A scenario whose work isn't all in the world adds a hash of its own: `logic`'s has what its displays drew.

**Another hash** means that the game plays another way. If your change was only to make it faster, it is wrong. If it was
meant to change the game, run `lune run bench save` and commit the baseline with it.

**Run nothing else meanwhile.** On a shared machine, single runs of the same code were up to 1.5 times apart, and 1.2 times
once scaled by the machine's speed. To judge a change, use `compare`. It runs the two checkouts in turn, three times each,
and takes each tick's least time: a tick does the same work in every run, so what it took beyond the least was the
machine's. That finds changes of a tenth, and with `--runs 6` one of a few percent. Its means include the opening second, all but the first tick.

## As a Roblox server

The bench calls the API's `settleClasses`, as a server should once it has a world.

Lune compiles every module to native code. A Roblox server interprets all but what says `--!native` before a module or `@native` before a
function. So the bench has its own loader (`loader.luau`), which does as Roblox does. `--as native` shows what native code everywhere would
give, and `--as none` what no native code would. (`lune run` by itself does with a module that has `@native` as Roblox does, too.)

### Which functions say `@native`

Those that are worth most for each byte, and no others. Roblox stops compiling at a limit on memory that it doesn't publish, and interprets
the rest without a word. (`debug.dumpcodesize()` in a server's command bar says how much is in use.) All of `src` would be 77 MB. The 410 functions
that say it are 2.2 MB in 99 modules, and a tick takes 1.00 to 1.05 of what it took with `--!native` before 145 whole modules, 14.5 MB.

```sh
lune run bench/native-choose measure          # what each function gains and costs, in twelve scenes. x64 Linux, g++, four minutes
lune run bench/native-choose                  # the functions by what they are worth, and what 0.5 to 8 MB give in each scene
lune run bench/native-choose mark --mb 2.25   # writes @native before those that fit, and takes every other one away
```

**Don't write one by hand**: the next `mark` takes it away. For a function that no scene runs, add a scene to `SCENES`. **The most that all may take** is
`LIMIT` in `nativesize.luau`, and `tests/NativeSize.spec.luau` holds it. To lower it, change it there and `mark` with a little less.

- **A call over the border costs**: from native code to native code it takes some 13 ns, to an interpreted function 21 to 24, and from the interpreter into
  native code 30 to 33, more than the 25 between two that are both interpreted. So a small function that is called often is worth it with its
  callers and not alone, and the choice counts the calls. Chosen without them, 2 MB were 7 to 13 in 100 slower than everything, and with them 0 to 5.
- What counts numbers in loops takes half or less. What mostly calls methods and reads fields gains little, however hot it is.
- `sh bench/native-size.sh` prints what a module costs. `sh bench/native-falls.sh <name> 200 time` says where the time goes.

### Whether it really runs natively

`sh bench/native-falls.sh <name>` counts, by Luau's own counters, where native code gives a call up to the interpreter. There should be next to
no such exits. Those that were found had one cause: a local without a type that is set in two branches, in a function where `f32` is
inlined. Native code takes it for the vector that `f32` makes. `local x: number` puts it right.

`lune run bench/pair <folder> <name> --as server` compares two checkouts as a Roblox server compiles them. With native code one run of it can be off by 6 in 100 with
the same code on both sides, however many ticks it has, so take several, or `compare`.
