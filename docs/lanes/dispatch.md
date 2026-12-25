# Lane: dispatch

See [LANES.md](../LANES.md). What an update of any building costs *around its own work*, on a server: `BuildingComp.update` and `updateConsumption`, the questions whether it can rest (`Idle`), the walk over the
group, and the power graphs, which ask every consumer that is awake. [longsector.md](longsector.md) is about the late game as a whole, [bases.md](bases.md) about the buildings that rest.

**The result: nothing here takes 4 in 100 off an update, and `src` stays as it is.** What is around the buildings' own work is some 14 ms of 48 to 58, but in seven parts, each of them small. Three changes were
built and measured, and gave nothing. The largest idea left was measured with its bookkeeping for free, and gives some 2 in 100 even then ([below](#the-most-that-keeping-answers-could-give)). What the lane
leaves is the tool that takes an update apart.

Everything here is **interpreted**, since Roblox runs no native code at the moment, and on the late game of Serpulo 27 (its fifth minute), 3 ticks an update, unless it says otherwise. Main at ed497b3c. Nothing was
tried in Studio.

## How to measure

```sh
lune run tools/bases/long --length 3 --as native --minutes 5 --keep build/late.campaign           # the late game, once. 4 minutes; in the background
lune run tools/bases/around --from build/late.campaign --settle 40 --ticks 60 [--rows 30]         # what is around each kind's own work. 1 minute
lune run tools/bases/pair build/before --from build/late.campaign --length 3 --settle 40 --pairs 60 [--swap 1]   # a change
```

- `around` has a clock around one part only in a building's turn, and which one goes by the building and the update, so that none sees another's clock. "Rest" is a difference: of a kind with few updates, or with a few
  very long ones (overdrive domes, segments), it is noise, and can be below 0.
- **Who wraps a method of the buildings has to wrap it once for all classes.** `LiquidFlow` compares `class.updateConsumption` with `BuildingComp`'s. A tool that gives each class a wrapper of its own switches the flows
  off without a word, and then counts 300 updates too many.
- One `pair` is good to 1 or 2 in 100. A single one said 0.982 here, and its twin without `--swap 1` took it back.

## Where it goes

An update of the world has 1,520 to 1,570 full updates of a building, of 14,830 that are there:

| what | how often | µs each | ms |
|---|---|---|---|
| its own `updateTile` | 1,520 to 1,570 | 13.0 | 20 |
| `updateConsumption` | 1,130 to 1,170 | 2.7 | 3.1 |
| the rest of `BuildingComp.update` | 1,520 to 1,570 | 0.6 | 0.9 |
| `Idle.ask`: can it rest? | 703 to 717 | 4.9 | 3.5 |
| `Idle.settle`: what a rest left to be done | 302 | 5.6 | 1.7 |
| `Idle.more`: can it rest on? | 271 | 4.6 | 1.2 |
| `Idle.begin`, `calm`, `cheating` | | | 0.5 |
| the power graphs, before the buildings | 815 consumers that are awake | 3.4 | 3.5, with what else a graph does |

The sector's first minute has the same shape: 1,470 updates, own work 12.4 µs each, consumption 2.7, the rest 0.4, 690 questions at 5.7.

The ten kinds that are awake most, µs for each update of one:

| kind | updates | own work | consumption | rest | a question |
|---|---|---|---|---|---|
| unloader | 303 | 19.1 | 0 | 1.0 | 6.7 |
| mend-projector | 231 | 3.2 | 2.0 | 0.3 | 2.4 |
| bridge-conveyor | 132 | 7.8 | 0.8 | 0.4 | 3.6 |
| differential-generator | 81 | 2.9 | 3.8 | 1.0 | 2.4 |
| cryofluid-mixer | 76 | 12.1 | 3.7 | 0.6 | 2.4 |
| landing-pad | 70 | 16.3 | 2.3 | 0.6 | 9.4 |
| blast-drill | 64 | 19.7 | 3.4 | 0.9 | 10.1 |
| phase-conveyor | 60 | 10.0 | 1.7 | 1.1 | 4.8 |
| water-extractor | 57 | 6.6 | 2.1 | 0.9 | 9.3 |
| impact-reactor | 48 | 3.8 | 3.3 | 0.7 | 0.2 |

So own work is where the time is, and the unloaders are the largest piece of it, with 5 to 6 ms.

**The cost is memory, not code.** The same call takes three to four times as long on a building that nobody touched in this update as on one that somebody just did: `updateConsumption` 3.1 µs and 0.9, `idleFor` 4.2 and 1.1,
`shouldConsume` 0.8 and 0.13, `power.status` alone 0.29 and 0.02. That is why the parts don't add up. If one of them leaves a building alone, the next one that comes to it pays instead.

## The most that parts could give

Each part was left out in random updates of one game. That isn't the game any more, but nothing can save more:

| left out | an update takes |
|---|---|
| all of `updateConsumption` (which also switched the flows off, so it is a little more than this) | 0.93 |
| all power graphs | 0.91 |
| all questions | 0.91 |
| `applyBoost` of the overdrives | 0.97 |
| the 1,230 steps of `LiquidFlow`, 3.2 µs each | 0.88 |

To take 4 in 100 off, about half of one of the first three has to go, with whatever decides which half.

## The most that keeping answers could give

Of the 912 consumers that are awake in an update, 495 have had the same efficiency, status and wish for power for at least 3 updates, and only 19 such runs end in an update. So their consumption could rest while they
themselves don't, and the graph needn't ask them. Before building that, it was measured what it would give for free: every eighth update a tool marked them, outside the time, and then the marked ones were passed over.

- 344 to 362 had their consumption passed over. The others use up a liquid in `updateConsumption` each time (`plan[4]`), which is the game and has to be done.
- 422 to 442 weren't asked by their power graph.

28 updates of each kind, in a random order, three runs. The mean, and in brackets the middle one, against the update as it is:

| | run 1 | run 2 | run 3 |
|---|---|---|---|
| consumption kept | 0.978 (0.972) | 0.984 (1.000) | 0.964 (0.957) |
| power needs kept | 1.005 (0.984) | 1.025 (1.092) | 0.976 (0.977) |
| both | 0.977 (0.960) | 1.000 (1.059) | 0.976 (0.969) |

The second run was a restless one. Some 2 in 100, then, and that is before anything is paid for: whoever changes items, liquids, status, time scale, team or `enabled` would have to say so, and several specs write such fields directly.
**Not built.**

A first version of this also passed over those that use up a liquid, and said 0.94. That is wrong, and easy to do again.

## Built, measured, and left out

All three keep the world's hash. None is on a branch.

1. **What `updateConsumption` found, kept in a list for each building** with all that it goes by, and only compared in the next update. It hit in 506 of some 1,550 updates. `pair`: 1.010 of the time, 1.006 of the mean.
   To compare costs 2.3 µs on a cold building, which is nearly what it saves.
2. **A mend projector asked right after it has mended**, rather than in its next turn to be asked. `pair`: 1.008, and 0.982 with `--swap 1` (means 1.004 and 0.986). 21 more of them rest.
3. **A mend projector that rests on a server though `smoothEfficiency` and `phaseHeat` haven't arrived**, since `catchUp` makes both up to the bit. Of those awake, 76 seemed to wait for the first and 28 for the second. `pair`: 1.013,
   and 0.991 with `--swap 1` (means 1.014 and 0.990). Only 32 more rest: their graph's status flickers, and wakes them again.

And without a `pair`:

- **A status that changes wakes nobody**: the small graph (255 consumers, 233 of them awake) gives another status in half of the updates. Held still by hand, 1,267 buildings were awake rather than 1,322, and the update took as long
  (49.1 ms, 48.3 before).
- **`Idle`'s 14 lists as one**, with all of a building's next to each other: reckoned at 1 in 100, not tried.
- **Smaller tables for the buildings**: they have 30 to 57 fields, and nothing is won by moving any.

## If somebody goes on here

- Changes to one part of what is around a building's work don't pay, for the reason above. What pays is that a building isn't touched at all: a rest, or a list that has all that its update needs, as `LiquidFlow` has. That is a change
  to one kind of block at a time, with its own work in it.
- The unloaders are the first to look at: 280 to 300 are awake, each update of one takes 18 to 19 µs, and in a third of them nothing at all changes.
