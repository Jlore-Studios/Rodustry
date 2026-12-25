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


### Which part of it gains, and how to switch lists off

In Studio, `flowFor` of unloaders switched off and on within one game gave 0.999 of the time: nothing. Here is what that switch measures. A building is asked `flowFor` only after an update of its
own. One that is in a list has none, so it stays there for as long as nobody wakes it: with `flowFor` off, 170 of 222 unloaders still had their list after some seconds, and on/off compares nearly the same
thing twice. To have them out, wake those that have one (`build.pours`, or `Idle`'s `pauses`) as `flowFor` goes. `tools/bases/switch.luau` does both, and with `--keep 1` only the first.

| what | on takes of the time |
| --- | --- |
| `switch unloader --keep 1`: `flowFor` alone | 1.028, 1.042 |
| `switch unloader`: with the wakes, 201 to 219 in lists, then none | 0.96, 0.97, 0.95 |
| `pair` with a copy whose unloaders have no lists, at 4 ticks an update | 0.940, 0.947, 0.948 |
| the same at 2 ticks and at 1 | 0.945, 0.948 |
| `pair` with main before #645: all of it | 0.922, 0.932, 0.919 |

So some 5 of the 7 in 100 are the lists, and 2 the rest. `switch` is the coarse tool: its rounds are up to 15 in 100 apart and its sums 5, since each half has other ticks. Studio hasn't repeated it with the
wakes yet, so that the lists gain as much there is not shown.

## 2. Drills, crafters, generators and landing pads (lane/works-02-steady)

What has an update in each tick because it takes or makes a liquid, or gives away all the time: blast drills 19 to 24 µs, cryofluid mixers 20, differential generators 11, landing pads 19.
`src/core/world/blocks/production/WorkFlow.luau` has a list and a step for each of the four, which share the first half of the update (`gets`: power, items and liquids are there, and the liquids go). A mixer took
4.4 µs a turn then, a generator 2.5, a blast drill 13.5: that one makes an item every few ticks, and giving it away is most of its work. A step does only the usual case. Anything else, an item done
or something missing, has an update of its own. Silicon smelters and all that take no liquid rested between two items already.

Against main with #645 in it, interpreted, three runs each, 60 pairs:

| before -> after | middle | mean | 95 in 100 are within | longest |
| --- | --- | --- | --- | --- |
| landing, `--length 2 --settle 100` | 0.939, 0.950, 0.930 | 0.939, 0.941, 0.936 | 1.000, 0.888, 0.924 | 0.938, 0.897, 0.971 |
| landing in a fight, `--fight 100` | 0.957, 0.959, 0.969 | 0.967, 0.973, 0.970 | 0.935, 0.996, 0.983 | 0.967, 1.015, 1.018 |
| late, `--from build/late.campaign --length 3 --settle 60` | 0.973, 0.982, 0.967 | 0.970, 0.977, 0.966 | 0.982, 0.959, 0.971 | 0.975, 0.956, 0.998 |

What else is in it:

- **A pad's water woke it.** One with nobody to take its items watched its own water, which rises all the time, so it never rested. Once it has enough for a landing, only less matters:
  `Idle.watchLess`. 98 to 129 rested, now 111 to 152.
- **An item is offered to those that could take it.** `give` (offload, put) asked every neighbor, and goes by the same kept list as `dump` now.
- **Two updates before one rests after its list** (`twice`). The first may have used up the last water or given away what kept it from working, which shows in its efficiency only in the next.
- **The power graph asks one in a list in each update.** What it keeps of one that rests is a tick late when that fills up or has room again (`Idle.unwatch`).

`WorkFlow.spec` has a test for each thing that is kept, and each check was taken out once to see one fail. Three don't show there: that a pad in a list goes on keeping the time for all (`updateTimers`), which only
a campaign has; that others who watch its liquids are told (`stirOthers`), which is LiquidFlow's rule; and a turn whose building somebody sees (`wasVisible`), which no server has.
Besides, 63 more random works than the spec has were the same.

### Tried or measured, and left out

- Impact reactors (48 of them, 7 µs each) and cultivators (15): 0.3 in 100 each at most.
- Multi-presses: most of their updates find them full or short of something. A list does nothing for those.
- A calm drill that rests straight from its list: `Idle.calm` doesn't write the draw that a resting drill owes. It ends its list instead, and rests by the usual way.

### Found on the way, and not mended

A belt that BeltFlow has and whose items are cleared or set from outside (`InputHandler.clearItems`, an admin's) shows `items.totalField` 3 for 0. It does on main before #645, too. No game does it by itself.

## 3. Mend projectors, overdrive domes and bridges: tried, and left out

Together they take some 9 of 100 late, and no change found takes 4 off. The code for the first two rows is on `lane/works-03-projectors` (44aa4964c), without a pull request. It has no tests of its own, and only the
late scene's hash was compared (equal), so whoever takes it up has to check it as the lists were checked.

| what | what it did |
| --- | --- |
| Menders rest on a server though their light is still on its way, rest at once after a pulse, and rest up to the tick before the next one | 210 updates of menders a tick, now 106 |
| A dome boosts one that rests in one step, not three, and settling passes over even ticks | 3.95 to 3.57 µs a boost, some 640 of them an update |
| both, late, `pair --length 3 --settle 60`, three runs | middle 0.989, 1.009, 0.988; mean 0.991, 1.023, 0.983 |
| the first alone, with part of the second, landing, one run | middle 0.988, mean 0.987 |

So 1 in 100, which is hardly more than the noise. Why there isn't more:

- **A dome's boost is over for a tick before the next one comes**, at 3 ticks an update. Each building in reach that rests then has to be settled in two parts, at its old scale and at 1. That is the game's own rule, and
  280 of the 640 boosts do it. Nothing is left to share, since what is settled is each building's own.
- **Of the 106 updates some 60 are the pulses themselves**, and most of the rest are menders on a grid that is short of power, whose status changes in each tick.
- **Bridges**, 1.2 ms for bridge conveyors and 0.7 for phase conveyors: 1 ms of it goes to those that move nothing and wait for `moved` and their animation to run out. Not written: it could give 2 in 100 at the very most.
- **Unloaders that go to rest later.** 19 of the 35 rests that a list begins in an update end within two. But with `calm` at 2, 3 and 5 in place of 1 unloaders take 3.6, 4.0 and 4.9 ms for 3.2.
- **Fewer questions to those in lists whether they can rest.** Nearly all of them are answered yes, so there is nothing to spare.

## What is left

Nothing in this part that a change of 4 in 100 is known for. By the clocks of a probe (which add to it), late, of some 46 ms: unloaders 3.2, domes 1.9, menders 1.6, water extractors 1.5, blast drills 1.5, bridge conveyors 1.4, landing
pads 1.0. Whoever goes on should look for what these have in common, and not take one kind after the other.
