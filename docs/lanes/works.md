# Lane: works

See [LANES.md](../LANES.md). Whole families of buildings out of a server's full update, as [LiquidFlow](update27.md) does it for liquids: unloaders, crafters, drills and what
has the same shape. [update27.md](update27.md) and [longsector.md](longsector.md) are the lanes before it.

All numbers are interpreted ones (`codegenEnabled = false`), of Sector 27: "the landing" is a hundred updates after it, two ticks each, "late" the fifth minute, three ticks each
(`tools/bases/long --as native --minutes 5 --length 3` writes that game to `build/late.campaign`). A container is up to twice as fast from one minute to the next, so what counts is
`tools/bases/pair`, which has both versions take turns in one process and fails if their worlds differ.

## 1. Unloaders (lane/works-01-measure)

Late, 325 of them had an update in each tick, 20 µs each and 1 ms of questions whether they can rest: 6 to 7 ms of 58. 185 move something, 171 find nothing to move.

`src/core/world/blocks/storage/UnloadFlow.luau` does that from a list, in the mechanism that LiquidFlow has (`Idle.pouring`). To Idle such an unloader rests.

| before -> after | runs | middle | mean | 95 in 100 are within | longest |
| --- | --- | --- | --- | --- | --- |
| late, `--from build/late.campaign --length 3 --settle 60` | 3 | 0.941, 0.926, 0.947 | 0.945, 0.929, 0.947 | 0.948, 0.905, 0.947 | 0.948, 0.937, 0.938 |
| landing, `--length 2 --settle 100` | 3 | 0.930, 0.943, 0.938 | 0.931, 0.958, 0.935 | 0.897, 1.101, 0.940 | 0.952, 1.058, 0.995 |
| landing in a fight, `--fight 100` | 3 | 0.940, 0.929, 0.954 | 0.943, 0.921, 0.944 | 0.944, 0.993, 0.974 | 0.958, 0.900, 0.855 |

What did it, by what each took off late:

- **One pass over the neighbors.** The search, the stats and the sort ask each neighbor once for the item. 0.98 to 0.99 alone, no more, since every wake still cost two full updates.
- **Items wake nobody out of a list.** Most wakes were items that came or went beside an unloader that had found none. It keeps its Flow while it rests (`Idle`'s `pauses`) and goes on with it
  (`resumes`).
- **A boost that ends isn't a reason for a full update.** An overdrive dome boosts for 61 ticks once in 60 or a little more, so at three ticks an update it lapses for one each time, and each
  Flow that goes by its scale had two full updates and a question for it. `Idle.boostEnds` does what BuildingComp.update would. It holds for LiquidFlow's pumps
  too: water extractors went from 56 full updates a tick to 42. With both, unloaders went from 61 to 3.

Kept from one tick for the next, and the test in `UnloadFlow.spec` that fails without what renews it: who is beside it, what those take (`note`), a storage's items and core, what passes a gate
(`OverflowGate.passes`), the end of a boost, the item it is set to. Each was broken once to see that.

