# Lane: costs

See [LANES.md](../LANES.md). What an update of a building costs, for those that do have something to do. [bases.md](bases.md) is about those that
don't: which buildings rest, and what is far outside a client's view. `Idle`, `Zones`, `EntityGroup`, `IdleSync` and `FarBuildings` are that lane's.

## The target

Sector 27 of Serpulo, of whose 14,833 buildings that update some 5,500 are awake. In Studio, which interprets everything, a server's tick took 135 ms on
2026-12-23, and 16 is wanted: several times less, not a few percent.

## How to measure

- `lune run tools/bases/pair <another checkout>`: both in one process, an update of one and then an update of the other. It prints how
  much of the other's time this one takes, and fails if their worlds differ. A minute, and good to 1 or 2 %. A checkout of main:
  `mkdir -p build/before && git archive origin/main | tar x -C build/before && ln -s ../../upstream build/before/upstream`.
- `lune run tools/bases --ticks 100 --length 4`: a base's tick in ms and pulses, by kind. Two runs of the same code differ by 10 % here, so take turns
  with main, three times.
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
| `trades` | `Unloader` | those that can give, and those that can take. `onProximityUpdate` forgets it too, with `possibleBlocks` |
| `sides` | `OverflowGate` | the building on each side |

**`BuildingComp.itemsWanted(other)`** says which items a building may take at all, so that most questions need no call: `Building.acceptItem` goes by the block's `itemFilter` and by how
much there is, and a class with an `acceptItem` of its own may say which items it can take (`itemsTaken`, `ItemTurret`). Any other class is asked each time.

**`linkBuild`** (`ItemBridge`): where a bridge leads. `ItemBridge.changes` counts the changes of any bridge, and one looks at its links again when that moved on (`checkLinks`). `Idle.changed` counts through `wakeLinked`, and so
do `read` and a patch. `linksAt = -1` has one bridge look again.

**`updated`**, the second argument of `idleFor`: it is asked right after an update of that building. Some kinds note what that update found, in a local of the module by the building's id (`flowed`,
`refused`), and so don't ask all neighbors a second time.

A cache that goes stale has to fail a test: `KeptLiquids`, `KeptBridges` and `KeptTakers` (`tests/core/entities`) play a world of removals, replacements, teams, links, saves, a server's bytes and patches, once as it is and once
with nothing kept, and compare them tick by tick. Take one of the lines away that forget something, and they fail.

Only `Groups.build` updates, and gates, containers and walls aren't in it: whoever has to reach all buildings goes by `state.teams` (`TeamData.buildings`).

## Slices

1. `lane/costs-01-liquids`: liquids, dumps, bridges, unloaders and gates ask less. An update of 4 ticks takes 0.83 to 0.84 of main's time, 50 to 61 pulses from 61 to 75, in four runs of `pair`.

**Tried and left out:** without `flowed`, 87 more liquid routers rest (one that was just level with its neighbors may, though something flowed), and the tick takes 0.855 instead of 0.828: to ask them costs more
than their updates.

## Next

By what it costs in an update of 4 ticks:

1. `BuildingComp.update` and `updateConsumption`, which each building pays: 3.5 to 10 us for one that consumes something. Consumers whose `update` is empty, the look at whether its team cheats.
2. Pumps, water extractors and crafters. Turrets (`updateTile`, `idleFor`). `PowerGraph`. Blast drills, whose `idleFor` costs 32 us.
3. A base of a player's own with full conveyors (`lune run bench serpulo`), then units and bullets in a fight (`lune run bench`).

For the lane `bases`: `Idle.ask` and `Idle.more` are a fifth of a tick here. One that keeps saying no could be asked less and less often, and `Idle.still` and `Idle.blocked` could go by what is kept in `near`.
