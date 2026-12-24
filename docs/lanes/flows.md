# Lane: flows

See [LANES.md](../LANES.md). Power, liquids, heat and logic on a server: what a tick of them costs, and what is worked out anew though nothing changed.
[power.md](power.md), [liquids.md](liquids.md) and [systems.md](systems.md) are about how they were ported, [bases.md](bases.md) about what rests. The game stays the same to
the bit: every world hash and every parity scenario is as it was.

## Measuring

`tools/flows/base.luau` is a base in which all of it runs: 216 plots of solar panels, consumers, pumps, drills, steam and combustion generators, processors, reactors, heat, diodes and
leaking conduits. 8,841 buildings, 6,552 of them updated, one power network of 5,634 (1,027 make power, 2,863 use it, 420 are batteries) and many small ones. Nothing comes by
belt: the crafters are filled once a second.

```sh
lune run tools/flows --by kind             # the base alone: by kind of building, or --by function
lune run tools/flows --check 1             # each update that is passed over, held to what is made up for it
sh tools/before.sh <commit>                # the earlier code into build/before, then in turns with this one's:
lune run bench/pair build/before tools/flows/base [--swap 1] [--as server]
lune run bench/pair build/before hex5      # rounds of Hex PvP: hundreds of solar panels in small networks
lune run tools/bases/pair build/before --length 1 --settle 200 --pairs 60    # sector 27
```

- `feed()` wakes every crafter in one tick of 60. What rests has to be counted in another tick.
- The diode plots' networks end up joined to the large one by the nodes' own links, so the diodes have next to nothing to do.
- Two or more large jobs at once on a container add 1 or 2 in 100 of noise to a ratio, and far more to a time in ms. The ratios here are the middle one of all ticks.

## Power (pull request #617)

A graph asked every producer and every consumer in each tick, and added all of it up. Now (`PowerGraph.luau`):

- It asks only those that don't rest (`open`, `makersOpen`). What the others need or make is kept, as consumers' needs were before.
- A sum of floats hangs on its order, so it can't be corrected by a difference. `Sum` keeps what it was before each 64 values, and adds up again from the first that has changed.
- It gives a status only to those that don't rest, unless how much there is for each has changed. `loose` are those that rest and may still have another status than they should.
- Capacity, what is stored and what is missing of the batteries are found in one pass.

A **solar panel** did the same work in each tick as every other: a rule times the light. It rests now, always, and its graph goes by the light (`Idle.light`, taken as a pass begins). A rule that a
world processor sets in the midst of a pass wakes the panels (`Idle.relight`), since some have had their turn and some haven't.

A **combustion generator** never rested while it burnt, though it was meant to: the consumer that has blast compound explode in it counted as one that takes something in each update. It does so only
while there is any in it, and the items are watched.

| Scene | Of the time, three runs | A tick before, in pulses | 99 in 100 ticks, ms |
|---|---|---|---|
| hex5 | 0.941, 0.944, 0.942 | 6.5 | 30.5 to 28.3, 30.5 to 29.0, 24.4 to 25.2 |
| hex15 | 0.918, 0.943, 0.947 | 6.6 | 32.9 to 39.5, 29.3 to 28.9, 48.0 to 47.7 |
| the flows base | 0.905, 0.903, 0.922 | 12.2 | 45.7 to 45.7, 65.0 to 59.9, 57.3 to 55.9 |
| serpulo | 0.975 | 12.8 | 49.8 to 43.0 |
| sector 27 | 0.987, 0.988, 0.996 | 17.2 | |
| sector 27 at 15 updates a second (`--length 4`) | 1.013, one run | 26.2 | |
| sector 27 with 100 units fighting (`--fight 100`) | 1.007, 0.995, 1.003 | 25.7 | |

Measured on 2a8c07f1, before main was merged once more, and the fights on b13f02bb after it. One run of hex15 had a longer 99 in 100 (39.5 ms after 32.9), the other two didn't. Sector
27 gains nothing in a fight or with long ticks.

Sector 27 gains the least: some 1,200 of its consumers don't rest, and have to be asked. What asking one costs is what is left there, 1.7 µs interpreted.

`tests/core/world/blocks/power/PowerSums.spec.luau` holds all of that to a world where nothing rests, tick by tick. The code was broken in 16 places, one at a
time: 14 made it fail, and the other two change nothing that a game can show.

### Traps

- A spec's replay (`tests/powerreplay.luau`) sorts a graph's lists by itself. What a graph keeps of a building that doesn't rest, by its place, is wrong then. Keeping each consumer's power module and
  `shouldConsume` that way gained 1 in 100, and was taken out again.
- `steadyPower` has to be the class's own `getPowerProduction`: a class with another one is asked in each tick, unless it says so for itself.
- Batteries have no update, so they aren't in `Groups.build`.

## Logic (pull request #618, `lane/flows-02-logic`)

`bench logic` is the scene: 300 processors at six programs. `src/core/logic/LRuns.luau` makes the commonest instructions, `set`, `op`, `jump` and `sensor`, ready once: what the operation is, and whether it
senses an item or a property, doesn't change while a program is loaded. Variables are read each time. The functions belong to the executor (`runs`, for the instructions `runsOf`).
A processor looked at each of its links in every tick, too. `linked()` in `LogicBlock.luau` asks whether all is as it was when last looked at, and only else does what upstream does.

| `bench logic` | Of the time, three runs | 95 in 100 ticks, ms | 99 in 100 ticks, ms |
|---|---|---|---|
| interpreted | 0.908, 0.909, 0.903 | 32.5 to 28.8, 30.8 to 29.5, 27.1 to 25.5 | 40.5 to 32.8, 34.5 to 34.9, 34.9 to 32.1 |
| as a server | 0.918, 0.924, 0.943 | 30.5 to 26.7, 22.5 to 20.0, 28.9 to 26.9 | 31.7 to 29.6, 24.7 to 22.7, 33.9 to 44.7 |

A world's globals wait for the next world when it closes (`Host.leave`). A spec that sets `Core.camera` inside of a world has to put it back before it closes the world: `keep` can't.

## Liquids: tried and left out

Sector 27 spends some 16 of its 43 ms on what moves liquids. It isn't there to be saved:

- **Flows that repeat themselves.** In tick 503, 340 of 1,496 liquid buildings that are awake find and leave the same amounts as a tick before. In tick 123 it was 222 of 2,524. The rest really move something.
- **Buildings woken for nothing.** A change of liquids wakes 2 to 6 buildings a tick, of 2,200 to 3,000 that are updated.
- **A cheaper `dumpLiquid`** and what goes with it: what a neighbor's class decides kept in its list, `LiquidModule.add` in place, a router not asked whether it takes more of what it holds, a short way
  for blocks that need only power, and conduits that keep who is behind them. The branch `lane/flows-03-liquids` has it: a trial whose hashes are equal, with no specs of its own. It gains less than 3 in 100:

| Scene | Of the time |
|---|---|
| sector 27 | 0.982, 0.984 without the conduits; 0.974, 0.983 with them |
| the flows base | 0.972, 0.985, 0.966, 0.962, 0.983 |
| the flows base, as a server | 0.993, 0.976 |

What is left in a tick of the flows base, by function: the update loop itself 2.6 ms of 29, `dumpLiquid` 2.2, `updateConsumption` 1.3, `moveLiquid` 1.3, puddles 1.7, heat 0.5.

**Heat** wasn't changed. `calculateHeat` is worked out in every update, though heat seldom changes. With all that it calls it takes 0.95 of the flows base's 29 ms, so even heat that costs nothing would just come
to 3 in 100 there, in a base with far more of it than one that is played.
