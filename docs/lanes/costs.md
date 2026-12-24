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
at a patch (`Block.afterPatch`, for all buildings).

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
