# Lane: tick

See [LANES.md](../LANES.md). What a server's tick costs, everything interpreted, since Roblox runs none of it natively now. The aim is 8 ms.

## Where it stands

`lune run bench <name> --as none` in a container with 4 cores, two processes at once, one run each, on 2026-12-31 (9c1731ca). "Worst" is the longest of some hundred ticks, "opening" that of the first second.

| | mean, ms | 95 in 100 within | worst | opening |
|---|---|---|---|---|
| `serpulo` | 25.7 | 31.0 | 72.5 | 113 |
| `hex` | 18.2 | 35.9 | 58.6 | 87 |
| `logic` | 18.1 | 20.8 | 28.6 | 30 |
| `fight` | 10.2 | 13.3 | 15.5 | 54 |
| `works` | 9.8 | 12.7 | 17.5 | 66 |
| `hex15` | 8.9 | 11.9 | 22.5 | 103 |
| `show` | 7.8 | 11.5 | 17.2 | 26 |
| `hex30` | 7.6 | 11.3 | 20.1 | 91 |
| `tower40` | 5.4 | 7.1 | 12.3 | 13 |
| `tower60` | 5.3 | 7.3 | 13.5 | 17 |
| `ducts` | 4.9 | 5.5 | 7.2 | 10 |
| `factory` | 4.5 | 6.5 | 11.1 | 30 |
| `tower` | 3.0 | 4.4 | 9.2 | 18 |

## Done

### Only the battles of the show that somebody looks at go on (`lane/fast-tick-01-show`)

- `Show.look` takes the units, bullets, fires and puddles of the other battles out of their groups as they are (`rest`), and their buildings stand still as those do that a client doesn't see
  (`Idle.limit`). Their power graphs have no update either. All of it comes back as it was. A battle rests only after its first 20 seconds (`ShowConfig.ready`), so there is something to see, and
  one at a time comes that far.
- A world that is only watched has updates of two ticks (`Game.WATCHED_TICKS`).
- Both are the program's own: a show of which nobody says who looks has the same hash as before, and so have all other worlds.

A second of the show, counted, 20 seconds in. The counts are the same on every run. Milliseconds are by the tick, interpreted, two runs where there are two numbers:

| | updates | of units | buildings gone over | ms a tick | longest update, ms |
|---|---|---|---|---|---|
| before | 60 | 2,878 | 50,509 | 8.8, 11.2 | 20, 32 |
| somebody at all four | 30 | 1,404 | 25,241 | 6.1, 9.8 | 27, 54 |
| at `campaign` alone | 30 | 207 | 6,228 | 0.8, 1.1 | 4, 7 |
| at `survival` | 30 | 333 | 6,087 | 2.8 | 16 |
| at `hex` | 30 | 552 | 6,335 | 1.9 | 8 |
| at `towers` | 30 | 347 | 6,635 | 2.8 | 12 |

With all four watched the longest update is longer, since it has two ticks to do.

What it costs in looks: a screen that is much higher than it is wide sees some of the neighbor's ground, where all may stand still.

## Next

- The longest ticks of the other scenes, `serpulo` and `hex` first.
- Saving a large world while it runs.
