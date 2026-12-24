# Lane: costs

See [LANES.md](../LANES.md). What an update of a building costs, for those that do have something to do. [bases.md](bases.md) is about those that
don't: which buildings rest, and what is far outside a client's view. `Idle`, `Zones`, `EntityGroup`, `IdleSync` and `FarBuildings` are that lane's.

## The target

Sector 27 of Serpulo, of whose 14,833 buildings that update some 5,500 are awake. In Studio, which interprets everything, a server's tick took 135 ms on
2026-12-23, and 16 is wanted: several times less, not a few percent. With the first slice it took 98 to 102 ms, from 130 an hour before.

## How to measure

- `lune run tools/bases/pair <another checkout>`: both in one process, an update of one and then an update of the other. It prints how
  much of the other's time this one takes, and fails if their worlds differ. A minute, and good to 1 or 2 %. The one that lands second takes some
  2 % longer than it should: run it with `--swap 1` as often as without. A checkout of main:
  `mkdir -p build/before && git archive origin/main | tar x -C build/before && ln -s ../../upstream build/before/upstream`.
- `lune run tools/bases --ticks 100 --length 4`: a base's tick in ms and pulses, by kind. Two runs of the same code differ by 10 % here, so take turns
  with main, three times.
- `lune run bench/pair <another checkout> hex`, or `serpulo`: the same for the bench's worlds, tick by tick. `bench compare` differs by 5 % from one run to the next, this by 1 to 2, more in `serpulo`.
- `lune run tools/bases --check`, with and without `--stir`: that those that rest miss nothing.

About half of the time is memory: 5,000 buildings of 2 to 4 KB each don't fit the processor's cache, so an update that was just done costs half as much when it is done
again. Fewer tables touched is worth as much as fewer steps. Garbage is no matter here, some 50 KB a tick.

## What is kept, and what makes it invalid

All of it in fields of the building, never in a table by building.

**`near`** (`BuildingComp`): what a building found out about its neighbors, flat lists by what they are for. `proximityChanged(build)` forgets it: when a neighbor comes, goes or changes its team, and
`BuildingComp.forgetKept` does for all buildings, once for each patch that is applied or taken back (`DataPatcher`).

| List | Of | Has |
|---|---|---|
| a liquid's slot | `dumpLiquid` | those that can ever take that liquid, with their module and capacity |
| `takers` | `dump` | those that can ever take an item, with `itemsWanted` |
| `trades` | `Unloader` | those that can give, those that can take, and the items that any of these can take. `onProximityUpdate` forgets it too, with `possibleBlocks` |
| `sides` | `OverflowGate` | the building on each side |
| `accepts` | `ItemBridge` | what `checkAccept` said to each source, by the building and where it stood, until `ItemBridge.changes` moves on |
| `behind` | `LiquidJunction` | for each source who stands behind the junction, if that is a neighbor of its team: of others nobody tells it |

**`BuildingComp.itemsWanted(other)`** says which items a building may take at all, so that most questions need no call: `Building.acceptItem` goes by the block's `itemFilter` and by how
much there is, and a class with an `acceptItem` of its own may say which items it can take (`itemsTaken`: `ItemTurret`, `UnitFactory`, `ItemBridge`), or false for any. Any other class is asked each time.

**`linkBuild`** (`ItemBridge`): where a bridge leads. `ItemBridge.changes` counts the changes of any bridge, and one looks at its links again when that moved on (`checkLinks`). `Idle.changed` counts through `wakeLinked`, and so
do `read` and a patch. `linksAt = -1` has one bridge look again.

**`consumePlan`** (`Block`, made by `BuildingComp`'s `planOf`): the block's consumers in one flat list, with what each is and takes, so that `updateConsumption` asks only those that go by more than
power, a liquid or items. `init`, `reinitializeConsumers` and `afterPatch` forget it.

**`wants`** (`PowerGraph`, a local, good for one update): which consumers `getPowerNeeded` found to want power, for `distributePower` in the same update. `PowerGraph.forget` clears a place, since a consumer may wake between the two.

**`consumePlan[2]`**: whether a block has no consumers and its class says nothing of its own about running. `BuildingComp.update` passes over `updateConsumption` for one of those that stands as the last one left it.

**What a graph knows of a consumer** (`needs`, `asks`, `scales` and `given` of `PowerGraph`): what one that rests asks for and has. It is kept from the first tick of a rest, since most rests are short, and `Idle` has the graph forget it
when the rest ends.

**`still`** (`PowerGraph`): nothing makes or holds power in it, and every consumer rests. An update then only adds the same balance once more. 165 of the 218 graphs in `tower` are so, most of them one mender. A consumer that stops resting (`forget`), another time
scale (`rescale`), another place (`forgetAll`), a building that joins (`add`), energy that somebody moves and a tick of another length end it. `PowerGraphRest.spec` has each. 0.97 of the time before in `tower` (`lane/costs-06-power`).

**`silent`** (`Sound`): whether its file is empty. A client gives each sound that the place doesn't have an empty file, so it has a handle and is never heard. `SoundControl` asks nothing for those. `load` sets it.

**The squares of `EntityCollisions`** (numbers, good for one pass over the bullets): where the units of each team's tree are, so that a bullet with no enemy near asks no tree. A hit may move units, so it has them made anew,
three times in a pass at most.

**`updated`**, the second argument of `idleFor`: it is asked right after an update of that building. Some kinds note what that update found, in a local of the module by the building's id (`flowed`,
`refused`), and so don't ask all neighbors a second time.

A cache that goes stale has to fail a test: `KeptLiquids`, `KeptBridges`, `KeptTakers` and `KeptConsumers` (`tests/core/entities`) play a world of removals, replacements, teams, links, saves, a server's bytes and patches, once as it is and once
with nothing kept, and compare them tick by tick. `KeptAnswers` has the changes that such a
world doesn't come by, one by one. Take one of the lines away that forget something, and one of them fails.

Only `Groups.build` updates, and gates, containers and walls aren't in it: whoever has to reach all buildings goes by `state.teams` (`TeamData.buildings`).

**A turret's rest until it looks again** (`Turret.idleFor`): with ammo and an enemy near, but no target, it rests until its timer comes round (`Idle.left`), at most 20 ticks. Nothing gives it a target in between, and all else that its update reads wakes it as before. 56 turrets are
updated in `tower` instead of 104, and 215 in `hex` instead of 316. `Zones.spec` has somebody hover near four of them. 0.91 of the time before in `tower`, 0.96 in `hex` (`lane/costs-07-search`).

## Slices

1. `lane/costs-01-liquids`: liquids, dumps, bridges, unloaders and gates ask less. An update of 4 ticks takes 0.83 to 0.84 of main's time, 50 to 61 pulses from 61 to 75, in four runs of `pair`.

2. `lane/costs-02-update`: consumers in one list, and `Drill`, `BufferedItemBridge`, `ItemBridge`, `LiquidJunction`, `Unloader`, `PowerGraph` and the pumps ask less. 0.87 of main's time with `lane/bases-07-kinds` in it (the pull request has the runs).

3. `lane/costs-03-fights`: units and bullets in a fight. A tree of units works out their boxes itself and passes over empty nodes, a bullet asks no tree where no enemy is near, a search for a target passes over teams out of reach. 0.88 of the
   time before in `hex`, 0.98 in `serpulo`.

4. `lane/costs-04-woken`: a power graph knows a consumer from the first tick of its rest, an unloader goes over the items that somebody near takes and no others, a filter of items looks at the amounts first, and a sound that is never heard costs
   nothing. 0.96 of the time before on a server. On a client, the sounds take 2.3 ms of a frame instead of 5.5, and the frame 0.95 of the time.

5. `lane/costs-05-hex`: a turret's update asks once whether its target still counts, what ammo it has and who controls it, and its unit is told only what is new. 0.95 of the time before in `tower` (0.948, 0.965 and 0.942 in three runs of `pair`), 0.975 in `hex` (0.969, 0.979, 0.977). `KeptTurrets.spec` has what changes
   an answer within an update: logic that lets go, a cooling that spends the ammo, a turret that heals, moves or changes its team.

**A local of a module never keeps a building after the call that put it there**, nor a stat, a graph or a list with one in it: a building leads to its whole base, and that stays in
memory when its world is closed. Keep numbers in such a list (where in `near.takers` it is, a graph's ID), or let go of the slots on the way out. `IdleMemory.spec` closes a world and runs
an empty one after it, since a world like the first overwrites the slots and hides this.

**Tried and left out:**

- Without `flowed`, 87 more liquid routers rest (one that was just level with its neighbors may, though something flowed), and the tick takes 0.855 instead of 0.828: to ask them costs more
  than their updates.
- `f32` as a local function that the compiler puts in place of each call, in 94 more modules: 19 ns instead of 32, and nothing that `pair` can see. It is worth it only where a tick rounds thousands of times.

- `distributePower` reads the status of each awake consumer, though it is nearly always what the graph set last. To pass over it, whoever else sets a status (a save, a client's snapshot) would have to tell the graph. All of `distributePower` is
  2 ms of 90, and less than half of it is this.
- What a player more costs in `hex` is mostly that each search for a unit asks the tree of every other team: 2,000 of them in a tick, and 1 in 100 finds one. A box around each team's units would answer most of them, but a tree asks
  its units where they are now, and they move after it was filled, so such a box can miss one. A question is 0.9 us, and the test would cost half of that: 2 % at best.
- `dumpLiquid` is the dearest function, 8 ms of 90, and has nothing left that is asked in vain: of 2,000 calls 1,500 move something, and the rest look at two or three neighbors.

## Next

Other lanes own a part of this now: `factories` the conveyors, ducts, junctions, routers, sorters, gates, buffered bridges and crafters, and `fights` the units, bullets and what turrets aim at. This one has the update itself, consumers, power, unloaders, bridges,
drills, pumps, liquids and sounds.

By what it costs in an update of 4 ticks, of about 90 ms (updates 55, questions of `idleFor` 9, power 8):

1. The updates are flat. By kind: unloaders 7 ms (260 of 28 us), water extractors 6, bridge conduits 4.5, liquid routers 4, blast drills 2.7, impulse pumps 2.5, overdrive domes 2.4, and 35 more below 2. An update of any of them moves something, and half of
   its time is memory.
2. `updateConsumption` is 7 ms for 2,700 calls, and 98 of 100 find what the last one did. To know that without looking would take a mark on the power, the liquids and the items, which `Idle` has, for those that rest.
3. A client's first seconds after it lands: each overdrive projector looks once for whom it boosts, 1 ms each. It keeps them after that.

In the bench, with slices 5 to 7 together (interpreted, in the container of 2026-12-24):

- `hex`, some 37 ms: all buildings take 7.8, of which turrets with a target 5 to 6 (`fights`) and conveyors 1. Units, bullets and the trees they are looked up in take most of the rest. What is this lane's comes to about 6 ms, and none of it to more than 2:
  the paths 1.8, `Teams.updateTeamStats` 1.8 (nearly all of it putting units in their team's tree), searches for buildings 1.2, snapshots 0.9, power 0.6, unloaders 0.3.
- `tower`, some 4.5 ms: buildings 1.1. Twelve players instead of four add 0.6 ms, 0.08 each.
- Tried and left out: passing over the 256 teams that have nothing in `updateTeamStats` saves 13 us. Half of the clusters that `ControlPathfinder` searches anew have the tiles they had, but past the first second that is 0.1 ms a tick.
- A turret whose timer came round is updated twice before it rests again. With `-2` as below it would be once: 17 updates fewer in `hex`, 8 of 56 in `tower`.

To measure a client's steady state, have `tools/bases/client.txt` wait longer than 8 frames before it measures (a copy with `pass(80)`, played by `tools/play/run.sh`). It needs the packed sprites: `sh tools/sprites/run.sh`. If that stops at a file that
Maven Central has, Gradle remembers a refusal: run it once with `--refresh-dependencies`.

For the lane `bases`, measured and not done here:

- **`Idle.ask` has a building say twice that it may rest, and `Idle.nudge` and a rest that ended by its own clock (`-2`) don't need that.** Let `-2` rest after one update, as `-1` does:
  `elseif untils[place] == -1 or untils[place] == -2 then`. `pair` went from 0.857 to 0.800, 7 % of a tick, with the same hash, and `--check` passes for 40 updates with and without `--stir`. The same for those that a change woke
  gives 0.768, but another hash: some kind's answer doesn't hold after its first update.
- Questions are a fifth of a tick, 4,100 of them, and 1,900 are answered no: bridge conduits, liquid routers and water extractors nearly always. One that keeps saying no could be asked less and less often.
- `Idle.still` could go by what is kept in `near`, as `BuildingComp.dumpBlocked` does for `Idle.blocked`, which nobody calls any more: crafters ask `dumpBlocked(item)` now.
