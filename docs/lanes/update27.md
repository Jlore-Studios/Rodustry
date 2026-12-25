# Lane: update27

See [LANES.md](../LANES.md). What an update of a large sector (Serpulo 27) costs a server from the start. [bases.md](bases.md) is the lane before it.
The goal: 60 ticks a second on a server, so 16.7 ms an update of one tick, or 33 of two. Studio took 32 to 46 ms an update of two in the first minute, Roblox's own server 21 to 24.

Everything here is **interpreted**, since Roblox runs no native code at the moment ([nativefit.md](nativefit.md)). Calls and reads of tables are what is dear then.

## How to measure

```sh
sh tools/before.sh origin/main                                        # another checkout into build/before
lune run tools/bases/table --length 2 [--as server] [--units 40]      # all of an update in one table, 26 s
lune run tools/bases/without --length 2                               # what is there to gain, by families of buildings
lune run tools/bases/pair build/before --length 2 --settle 150 --pairs 60 [--swap 1] [--fight 100]
```

- `table` takes the whole server's update: `Logic.update` by stage, kind and function, and what is around it, the snapshots and the campaign.
- `without` has all buildings of a family do nothing in some updates, chosen without a pattern, and compares those with the rest. That is an upper bound: nobody can gain more there. Its first version left out every
  fourth update, as often as a building is asked whether it can rest, and was wrong by 9 in 100.
- `pair` is what counts: both sides in one process, update by update, and it fails if their hashes differ. It prints the long updates always now.

## Where the time is

Main at 6e9138fb, 2 ticks an update, 200 updates after the landing, 49 units, one client, 47.3 ms. In 100 of it, each function without what it calls:

| | % | | % |
|---|---|---|---|
| `BuildingComp.update` | 20.4 | `dump` | 4.0 |
| `dumpLiquid` | 13.3 | `UnitComp.update` | 3.6 |
| `EntityGroup.update` | 11.4 | `Pathfinder` | 3.4 |
| `Unloader.updateTile` | 8.0 | `applyBoost` | 3.1 |
| `updateConsumption` | 6.8 | `Idle.settle` | 2.1 |
| `PowerGraph.update` | 6.1 | `moveLiquid` | 1.9 |
| `Idle.ask` | 5.3 | `Idle.more` | 1.8 |

`NetServer.sync` is 1.5, the teams' sums 1.0, the campaign's own 0.2, and all else below 1. With `--as server` and with 4 ticks an update the order is the same. So it is the buildings: of 14,833 that update some 2,000 are awake
at any time, and most of those will always be. In Studio's profile they take 70 to 82 in 100.

The bounds (`without`, the time that is left if a family did nothing):

| what moves liquids | pumps | unloaders | overdrive domes | crafters and drills | bridges for items | landing pads | menders | force projectors | all of these |
|---|---|---|---|---|---|---|---|---|---|
| 0.82 | 0.89 | 0.84 | 0.90 | 0.92 | 0.92 | 0.94 | 0.95 | 1.02 | 0.32 |

## Done

### 1. Liquid that flows on (`lane/update27-01-measure`)

**Why this one.** What moves liquids and the pumps are 1,300 of the 2,300 updates and 28 in 100 at most, the largest family by far. Something always flows there, so none of it rests, and an update of a router is a hundred
reads and a dozen calls around one sum.

**What.** `src/core/world/blocks/liquid/LiquidFlow.luau`: a building that only passes its liquid on (routers, containers, tanks, bridges for liquids, pumps, extractors) *rests* for all that `Idle` knows, and in its turn only the flow is done, from a flat list
of whom it gives to. Its file says how. Whatever wakes a resting building ends that. Only on a server, and not with `Idle.check`.

`pair`, three runs each, the second with `--swap 1`. All hashes are main's:

| | the middle ratio | the mean | 95 in 100 within | the longest | ms before and after |
|---|---|---|---|---|---|
| 1 tick an update | 0.830, 0.807, 0.814 | 0.83, 0.83, 0.82 | 0.88, 0.88, 0.87 | 0.87, 0.95, 0.91 | 35.1 to 28.5 |
| 2 ticks | 0.858, 0.847, 0.844 | 0.85, 0.84, 0.85 | 0.85, 0.85, 0.86 | 0.90, 0.92, 0.91 | 37.6 to 32.0 |
| 4 ticks | 0.887, 0.877, 0.867 | 0.89, 0.88, 0.88 | 0.89, 0.91, 0.90 | 0.90, 0.92, 0.90 | 43.9 to 37.8 |
| 2 ticks, 100 units fight | 0.896, 0.887, 0.885 | 0.90, 0.89, 0.89 | 0.91, 0.90, 0.87 | 0.93, 0.94, 0.87 | 54.5 to 49.3 |

What mattered on the way, by `pair` at 2 ticks: the first version 0.896. A building is asked for a Flow *before* it is asked whether it can rest, and rests wholly only after eight still turns: 0.863, since those at the edge were woken again and again. A list
in place of a table with thirty names: 0.848.

**The test.** `tests/core/world/blocks/liquid/LiquidFlow.spec.luau`: six random waterworks, every number of every building after every tick, and a small world for each thing that is kept. Each of those was broken once, on purpose, to see a test fail. Two guards
have none: a bridge that leads on asks `ItemBridge.changes` as its own update does, though `wakeLinked` wakes both ends anyway, and `checkIncoming` wakes one that doesn't lead there any more.
More worlds are a matter of `for seed = 1, 60`.

**Traps**, each of which cost something:

- A small world hides what is stale: `Idle`'s net (`tidy`) asks one building in each tick again, so in a world of ten each is new after ten ticks. The spec has 140 more that sleep.
- Sixty worlds agreed while 18 of 28 breaks went unnoticed. Break it first, then trust it.
- `keep` puts the fields of `Idle` back after each test, so what a module writes into `Idle` when it loads is gone for the next one. It is a local there.
- `efficiency` is read by the AI and the sector's records without settling anybody. So a pump writes its own at once. Three maps of the parity scenarios found that, and no test of ours.
- A bridge that was just unlinked has its old efficiency for one update more.

The bench's other worlds take as long as before: `serpulo` 1.006, `works` 0.989, `factory` 0.996, `tower20` 1.002, `logic` 0.990.

## Tried or looked at, and left out

A second pull request was to take 5 in 100 at least. Nothing that was found does. By `pair` against the state after the first one, 2 ticks an update, if nothing else is said:

- **Asking at another time whether a building can rest.** Of 512 questions in an update 268 get a yes, so it looks as if half of the 1,300 updates were of buildings that only wait to be asked. But who rests sooner is woken more often:
  137 come to rest in each update, and as many are woken. All that are woken asked after their next update: 0.990. Unloaders that have just looked at every item rest at the first yes: 0.979. Both: 0.989, and with 1 tick an update 0.989 too.
  Both, and every 4 ticks in place of 8: 0.991. Every 16: 1.021. All hashes were the same.
- **Overdrive domes that share one boost** in place of 470 `applyBoost` in an update. The bound above, 0.90, is too kind: without a dome its buildings go slower too. The boosts themselves are 1.5 ms of 40. Those with power need their
  rest's end told all the same, so 3 or 4 in 100 at most, for a second way to say how long a boost lasts.
- **Unloaders** (3.7 ms of 40): 139 of 249 updates move something, 19 µs each, half of it the search and half the sort and the move; 90 find nothing, 14 µs each. What an update asks twice is some 2 in 100. The chains of unloaders and mend projectors pass phase
  fabric round for ever, and mostly without a period that could be skipped.
- **Crafters and drills with a flat list like the Flow's** (cryofluid mixers, blast drills, landing pads): the bound is 0.92, a list saves about half of that, so 4 to 5 in 100 for three more such modules. That is an estimate, it wasn't built. It is
  what I would take next if every ms counts.
- **Passing over those that rest**: the bare walk over 14,833 places is 0.09 ms.
- **A base that repeats itself**, whose cycle could be skipped: of 1,983 that update, 705 hold the same after each tick, 168 have a period of 2 to 120 ticks and 1,110 none. Too few.
- **What `NetServer.sync`, the campaign and the snapshots do**: 2 in 100 together, and 1.4 KB an update.

## Next

Nothing: the lane ends with the first pull request. After it an update is 28.5 ms in this container with 1 tick, 32.0 with 2 and 37.8 with 4. So with 1 tick an update a server this large still doesn't keep 60 ticks a second interpreted, and it needs 2 or more. What is left is spread
over some 1,300 updates of 50 kinds, none of which is more than a tenth.

## Seen, and not of this lane

- A `wave` that rests while it is boosted shows a `potentialEfficiency` from before the boost to whoever reads it, on main too (seeds 29 and 59 of the spec, with resting on and no flows). It was found by comparing all numbers of all buildings, and
  no hash is another for it.
