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

## Power (the first pull request)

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
