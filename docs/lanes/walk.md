# Lane: walk

See [LANES.md](../LANES.md). The walk over all 14,833 places of sector 27 in `EntityGroup.updateAwake`, to find those that have an update: 3,400 in an update of one tick (2026-12-25).

**The lane is done, and changed no code.** What it tried takes 1 to 2 in 100 off sector 27's update, under the 2 that was asked for, and nothing off the other scenes. A perfect list of those awake,
kept at no cost, would take 2.7.

## What it costs

By a clock around each of its steps, in its place, less the clock's own time: 1.9 to 2.1 ms of 28. By itself right after an update the same loop takes 0.2 ms ([longsector.md](longsector.md) has 0.5): between
two steps a building has its update, and what the walk reads next has left the near memory. But what the walk doesn't read any more, the update isn't quicker by: a third to a half of what the clock says is
saved shows in the whole. "5 in 100", from doubling the walk, was too much: what is read in addition also drives out what the updates need.

## What was tried

One world, which goes on with the walk of before and another one in turns of ten updates, 450 updates each, and again with the sides changed. Three times both. Everything interpreted, the
same hash in each run.

| | mean time of an update, of what it was | all six |
|---|---|---|
| `draws` as a byte in a buffer, read by the walk alone | 0.980 | 0.948, 0.974, 0.998, 0.993, 0.985, 0.984 |
| one number for each place in a buffer, `turns`: see below | 0.987 | 0.974, 0.989, 0.993, 0.990, 0.969, 1.005 |
| a list of who is visited, from a run before, so with nothing to keep in order: the most that any list can give | 0.973 | 0.967, 0.983, 0.953, 0.974, 0.989, 0.971 |

The first two can't be told apart. `tools/bases/pair` has the byte at 0.982 (eight runs, 0.974 to 0.992).

- **A bit for each place, and a word of 32 skipped at once:** 3 of 464 words rest whole, and 399 of 1,855 bytes. Those awake are everywhere. To go from bit to bit with `countrz`, with a time for each word before which none of its rests ends,
  took 1.01 of the time: five calls into `buffer` and `bit32` for each one awake cost more than the 3.4 places that they pass over.
- **A byte for each place that says whether to look, in place of both `untils` and `draws`:** 1.00. Which rests are over has to be found before each walk.
- **`turns`:** the clock's time before which the walk needn't look, 8 bytes a place. Who writes `untils` or `draws` makes it 0, and the walk makes it `untils` once it finds one that rests and draws nothing. Nothing has to be found out before a walk.
  With it, one that only passes liquid on (2,104 of the 3,400) goes straight to its Flow, and `untils` and `items` aren't read for it. It is commit `a0c0f6ec8` of `lane/walk-01`, with
  `tests/core/entities/IdleTurns.spec.luau`: that fails for each of the 22 places in `Idle`, `BeltFlow` and `EntityGroup` where a write could miss the buffer.
- `fight`, `hex`, `serpulo` and the crowd of 401 with `turns`: the same hashes, and 0.99 to 1.02 of the time, which is the noise.

**Worth taking up again** if somebody changes `Idle` anyway: the byte for `draws` is four writes (where `Idle` writes `draws`) and one read. It is as good as the rest, and a miss is easy to test for.

## Traps

- **Two processes in turns differ by 5 in 100**, so five of each say nothing about 2 in 100: this lane first read 0.97 from them, and then 0.985.
- **`tools/bases/pair` holds two worlds**, which drive each other's arrays out of the near memory. The same code on both sides is within 1 in 100. What saves reads of memory can look smaller there than it is.
- **One world with both ways in turns** is within 1 in 100 as well, but only if the sides are changed: the same updates always fall on the same side, and some are longer.
