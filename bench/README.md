# Benchmarks

How long the port takes for a tick (docs/PLAN.md, M17), on three worlds of `src/api` that are the same every time:

| Scenario | World |
|---|---|
| `serpulo` | A large map late in a game: 400 by 400 tiles, 16 bases with about 6,600 buildings, 316 units, 4 players |
| `hex` | A round of Hex PvP: 37 hexes, 16 players, each with a base and an army of 14 |
| `tower` | Wave 40 of Tower Defense: 44 enemies against 360 buildings along the path, 4 players |

```sh
lune run bench                      # each once, against bench/baseline.json
lune run bench hex --runs 3         # one of them, the run in the middle of three
lune run bench save                 # writes the baseline, from three runs each
lune run bench profile hex          # where its time goes, by function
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

**Another hash** means that the game plays another way. If your change was only to make it faster, it is wrong. If it was
meant to change the game, run `lune run bench save` and commit the baseline with it.

**Run nothing else meanwhile.** On a shared machine, single runs of the same code were up to 1.5 times apart, and 1.2 times
once scaled by the machine's speed. To judge a change, run the code before and after it in turn, three times each or more,
and compare the medians.

## As a Roblox server

Lune compiles every module to native code. A Roblox server interprets each one that doesn't say `--!native`. So the
bench has its own loader (`loader.luau`), which does as Roblox does. `--as native` shows what native code everywhere would
give, which is also what `lune run` does with the port, and `--as none` what no native code would.
