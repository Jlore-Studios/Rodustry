# Benchmarks

How long the port takes for a tick (docs/PLAN.md, M17), on worlds of `src/api` that are the same every time:

| Scenario | World |
|---|---|
| `serpulo` | A large map late in a game: 400 by 400 tiles, 16 bases with about 6,600 buildings, 316 units, 4 players |
| `hex` | A round of Hex PvP: 37 hexes, 16 players, each with a base and an army of 14 |
| `tower` | Wave 40 of Tower Defense: 44 enemies against 550 buildings along the path, 4 players |
| `tower60` | Wave 60 of a round of 8 on Switchback: the units of three waves on the road, 136 turrets as eight players would have built them, their drills, smelters and power, and clients that are sent everything |
| `tower20`, `tower40` | The same at waves 20 and 40, with 44 and 90 turrets. Only by name |
| `show` | The four battles that play behind a menu (`src/core/modes/ShowScenes.luau`), 20 seconds in. Only by name |
| `show1` | The same, while somebody looks at one of them, so that the other three rest. Only by name |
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

Lune compiles every module to native code. A Roblox server interprets each one that doesn't say `--!native`. So the
bench has its own loader (`loader.luau`), which does as Roblox does. `--as native` shows what native code everywhere would
give, which is also what `lune run` does with the port, and `--as none` what no native code would.

### Which modules say `--!native`

Those that take most of a server's tick, and no others: native code is about 20 times the size of a module's bytecode, and
Roblox stops compiling at a limit on memory that it doesn't publish. (`debug.dumpcodesize()` on a server says how much is in use.)
All of the modules of `src` would be 69 MB or more. The 136 that say it are about 13.3 MB, and native code everywhere would give
next to nothing more. To compile them takes a server a second.

A module joins them when `sh bench/native-falls.sh <name> 200 time` has it high in the interpreter's part, and it takes clearly less for each 100
of all the others with the directive than without (`native-falls.luau` says how to ask). What counts numbers in loops takes half or less.
What mostly calls methods and reads fields takes as long as before, however hot it is, and isn't worth its memory. The small helpers
that everything calls matter most: `java/Num` alone, at 38 KB, gave a tenth or more. The profiler can't see them, since their
tables are frozen. `sh bench/native-size.sh` prints what a module costs.

### Where interpreted time goes

`UNITS=400 sh bench/native-falls.sh crowd 100 spent` looks at the stack of calls five times a millisecond, with everything interpreted and no clock in the
code: ms a tick by function, its own and with all it calls. A name after `spent`, such as `Ranks.update`, counts only what that calls.

`sh bench/instructions.sh fight 40` counts the interpreter's instructions instead, by kind and by line, the calls, and the reads of fields that go the long way, with where
the field was found. `sh bench/instructions.sh fight 900 time` says where the time goes by instruction (`instructions.luau`).

### Whether it really runs natively

`sh bench/native-falls.sh <name>` counts, by Luau's own counters, where native code gives a call up to the interpreter. There should be next to
no such exits. Those that were found had one cause: a local without a type that is set in two branches, in a function where `f32` is
inlined. Native code takes it for the vector that `f32` makes. `local x: number` puts it right.

`lune run bench/pair <folder> <name> --as server` compares two checkouts as a Roblox server compiles them. With native code one run of it can be off by 6 in 100 with
the same code on both sides, however many ticks it has, so take several, or `compare`.
