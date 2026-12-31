# Lane: belts

See [LANES.md](../LANES.md). Items on the move on a server: a base with thousands of conveyors that all carry something. [factories.md](factories.md) is what was
done before, whose lane has ended, and [bases.md](bases.md) is about buildings that rest.

## Measuring

`bench/scenarios/works.luau` is `factory` twice as large: 6,000 conveyors, 500 crafters, 780 drills, nobody at war.

```sh
sh tools/before.sh origin/main                       # the code before, into build/before. Copy bench/ there if it has no `works`
lune run bench/pair build/before works               # interpreted, as in Studio
lune run bench/pair build/before works --as server   # as a server of Roblox runs it. Those are what players play on
lune run bench/pair build/before works --swap 1      # the other side made first: that alone is up to 6 in 100
```

Three runs of each, one at a time: the container's speed changes by a half within minutes. Both worlds have to end with the same hash.

A tick of `works` before: 15 to 16 ms interpreted and 9 native, of which the scan over all that rest is 0.3 and 0.13. Leaving out every conveyor's update, and
what follows from it, brought the interpreted tick from 16 to 5 ms. So the conveyors were two thirds of it. Of 6,000 some 1,070 had an update in a tick:

| updates a tick | why |
|---|---|
| 480 | Items touch each other, or the last one of the next conveyor |
| 360 | An item goes on to the next building |
| 110 | An item is about to |
| 50 | The way is free from now on |
| 40 | Nothing moved |

## 1: conveyors that work have their items in lists

`src/core/world/blocks/distribution/BeltFlow.luau`, whose header says how it works. A conveyor is a table of some hundred fields with five more under it, and what an update costs is mostly
to fetch and to call those. One that only carries has its items in lists by slot, and its updates are done on those (`step`), with no table of
its own touched. The sums, their order and their rounding are `ConveyorBuild.updateTile`'s.

- **Whoever looks at it needn't know.** Its fields are gone meanwhile, and its class is one that has it `leave` as soon as somebody reads or writes one: then it is an
  ordinary conveyor, as upstream has it at that moment. It is back 16 ticks later, after an update of its own. One that rested goes on resting.
- **What is asked all the time is answered from the lists**: `acceptItem`, `handleItem`, what a save or a late join writes, and whoever waits for room (`watched`).
- **It isn't there** with consumers, slowed down or turned off, with a speed that isn't a 32-bit float, or if it has an `acceptItem` or `handleItem` of its own. A boost is fine.
- **On a client too, if `BeltFlow.CLIENTS` is true**, which it isn't for now (`bases.md` has why). It is drawn (`ConveyorBuild.drawHeld`) and heard from the lists, and has its answers to what the renderer asks of each building in each frame itself
  (`ASKED`), as its class would need a function for each. One that the client lets stand (`Idle.live`) holds what it held. What the server sends of one has it `leave` first (`Idle.show`).
- `Idle.check` has them all leave, so `bench check` and `tools/bases --check` hold ordinary conveyors to their updates, as before.
- The net under a forgotten wake (`tidy`) looks whether it is still what it was as it came, and has it leave if not.
- `run` is a short step for those whose items touch, which are more than half of the steps.

`lune run bench/pair build/before works`, by the middle one of the ratios, against main of 24 December (`ee0b80ff1`):

| | as it is | `--swap 1`, before that merge |
|---|---|---|
| Interpreted | 0.780, 0.794, 0.805 | 0.818, 0.788 |
| Native | 0.797, 0.787, 0.749 | 0.747, 0.715 |

The long ticks go with it, in ms by the middle run: 95 in 100 were within 24.2 and are within 18.9 (interpreted), 17.0 and 13.7 (native), and 99 in 100 within 29.3 and 22.4, 19.1 and 16.6.

`BeltRest.spec.luau` plays random worlds with and without all of it. `BeltFlow.spec.luau` does things to lines of every kind and compares what is answered, what is saved and
the worlds, and has a test for each thing that is kept: the next one's slot, whose it is, its boost, the waiting ones, the count for an unloader. Each of these was
broken once to see one of the two specs fail.

The replays of Java's own worlds (`BridgesReplay`, `MixedReplay`, `StorageReplay`) go through it too: they are played on a server's side, and ask each belt for its fields.

### Traps

- What is put away of a building must not be named with `Field` at the end. That is the port's name for a field of Java's, and the replays look for it first.
- What draws one gets its items as vectors, straight from the lists. Copied into three tables for each picture they took 2.4 µs a belt, more than its updates had.
- Nothing that is set when the module loads may be a field of `Idle`: `tests/keep.luau` puts those back as they were before. The step is a field of the group's rests.

- A conveyor's `ids`, `xs` and `ys` behind its last item stay as they were, as upstream's arrays do. Somebody reads `ids[1]` of an empty one.
- `minitem` isn't changed by an item that comes in, only by the next update. So two can come in within a tick.
- A conveyor of another team is still the next one of the one behind it (`nextc`): it takes nothing, but holds up what comes near.
- One pace is shared by all of a speed. It is measured anew when a tick has another length, also for one that is made up for in the middle of another's step.
- When a building has its turn, those after it are a pass behind. What makes one leave at the beginning of its own turn must not count that turn (`quit`).
- `acceptItem` answers no before it asks from which side, so `giver` may be another one's when `watched` is asked.

## 2: the others that move items rest sooner

By kind, what `works` spent on the rest of its buildings: routers, plastanium conveyors, ducts, drills and unloaders some 0.4 to 0.5 ms each, interpreted.

- **Plastanium and surge conveyors rest** (`StackConveyorBuild.idleFor`): while a stack is on its way, while there is none, and while nobody takes it. 528 of them had 528 updates a tick and have 13.
- **One that is sure says so once.** Idle has a building say after two updates in a row that it can rest, since the first may have been worked out from what was before it. A third result of
  `idleFor`, true, says that this can't be. Routers, ducts, junctions and plastanium conveyors always are, a drill once the speed that it shows has caught up, and a crafter if it hasn't just made something.
  One whose last rest was a sure one is asked right after the update that something woke it for, not in the next of its turns.
- **A junction rests until its first item is due**, not just when it is empty or blocked.

| `works`, against step 1 | as it is | `--swap 1` |
|---|---|---|
| Interpreted | 0.897, 0.895, 0.889 | 0.923 |
| `--as server` | 0.938, 0.911, 0.896 | 0.896 |

`StackRest.spec.luau` plays random worlds of such lines, in which things are done to them, with every update and without. Taking out any one of what wakes them makes it fail.

### Traps

- A loading dock takes nothing until it has cooled down by one, and only its own update tells whoever waits. So its rest ends there.
- A drill shows (`lastDrillSpeed`) what its warmup was before its last update. A crafter that has just made something learns only in the next update that it lacks something.
- Only those that were sure may be asked at once after a wake: `Idle.spec` holds the others to their turn.

## Tried and left out

- **Conveyors whose items touch rest too, as buildings** (each made up for item by item, by a short record of where the next one's last item was). Updates went from 1,068 to 737 a tick, all
  exact, and a tick took 1.05 to 1.06 of the time: to rest and to make up through a building's tables costs what an update does.
- **The same within the lists.** Steps went from 1,023 to 509 a tick, and it took 0.94 of the time interpreted and 1.01 native, before it was right in all worlds. Each conveyor of a line needs the
  next one's record, so whenever one of a line has a step, all in front of it are made up for by one pass. The short step (`run`) gives more: 0.96 and 0.86 of the step's time before it.
- **All of it in one buffer** in place of a list for each thing: 0.96 of the time interpreted, where the lists had 0.90. Native about the same. A vector of three floats is one read in a list
  and three in a buffer.
- **A short way through `step`** for one that passes an item on, and for the first step after a rest, by the sum that `run` has: 0.98 of the time interpreted, 1.01 and 1.02 as a server.
- Not tried, by what they cost at most: unloaders between two items (30 updates a tick that only count; not timed by themselves), bridges whose arrows move (0.3 ms, but they may not rest while those do),
  ducts (an item takes four ticks, and less than four aren't worth a rest). Separators, liquids and power belong to the lane `flows`: 0.4 ms, 0.2 ms and 1.2 ms of a tick of `works`.
- In a campaign's sector nothing is gained. In sector 27 nearly all 2,237 belts stand still, and those rest already.
