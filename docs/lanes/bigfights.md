# Lane: bigfights

See [LANES.md](../LANES.md). A server of the campaign with a large base under attack: what is awake in a fight, and why. [bases.md](bases.md) has how
buildings rest; this lane keeps `Idle`, `Zones`, `IdleSync` and `EntityGroup` since that one ended.

## The scene

A hundred units at the most crowded place of serpulo-27 (tile 520, 54), two of five the player's, as in `tools/bases/fight.txt`. None dies and
nothing breaks, so its seconds are alike. In Studio on 2026-12-24 such a server had 60 ticks a second at rest and 46 with 110 units.

```sh
. tools/env.sh
lune run tools/bases/battle                      # ms a tick in each second, the long ticks, how many don't rest. 50 s
lune run tools/bases/battle --by wakes           # who woke whom, by the function that did, and why rests were over
lune run tools/bases/battle --by nothing         # which updates changed nothing, or only a timer or a charge, and whether those could rest
lune run tools/bases/battle --by kind            # also stages and function
lune run tools/bases/battle --mortal 1           # units die and buildings break
sh tools/before.sh origin/main && lune run tools/bases/pair build/before --length 1 --settle 200 --pairs 100 --fight 100   # before and after
```

`--late 1` makes every third update two ticks long, as a server's are at 45 a second. It has as many awake.

## What was found

By pulses (bases.md), interpreted, on 2026-12-24: a tick takes 17.5 before the fight and 28 to 30 in it, one in 20 up to 50.

- **A fight wakes hardly anybody.** 2,842 of 14,833 were awake before it and 2,500 to 3,100 in it. 21 a tick are woken, with units dying and buildings
  breaking as many: unloaders and bridges, by crafters that use an item, as at rest.
- **All 322 tsunamis were awake for one fire anywhere**, 6.7 of 70 ms. They were placed together, so they looked for it in the same tick, each at 2,209
  tiles: that was most of the longest ticks.
- **170 buildings a tick were settled and asked whether they can rest on, and nearly all could.** An overdrive dome's boost often lapses for a tick before
  the next one, and each end and each return asked every building with power under it again.
- Half of 370 water extractors that were awake only cooled down after they had filled up, for 230 ticks.
- What the fight itself adds is units (7 ms), bullets (3), collisions (2 to 3), ways (3) and turrets that shoot.

## Done

1. `lane/bigfights-01-awake`. `pair --fight 100`, three runs: 0.914 after the first two points alone, then 0.897 and 0.903 of the middle tick, 0.89 of the
   mean, 0.85 to 0.87 of the tick that 95 in 100 are within and 0.63 to 0.67 of the longest. At rest 0.94. The same world after it.
   - **Fires have squares** (`Tiles.burns`, `Zones.lit` and `unlit`), as units and buildings have. A turret that puts out fires waits for one that starts in its reach.
     With one in reach it rests until its timer comes round, as with an enemy near. It looks at the fires, not at every tile. Of those as near as
     each other it takes the one in the lowest column, then the lowest row, which is the first that Java comes to.
   - **A pump on solid ground rests as it cools down** (`SolidPump.idleFor`): `catchUp` made up for that already.
   - **What a building said holds through its boosts** (`owns` and `paces` in `Idle`): until when, and at which time scale it was asked. A boost that ends or comes back
     at no greater scale only changes what its power graph needs. `Idle.lasts` has the rest go on until the new boost ends.
   - **What a projector charges is summed at once** (`Idle.charge`, `Idle.added`): between two powers of two each addition adds as much. Its heat stops a rounding short
     of 1, so each pass asked `lerps` again, for 2,537 mend projectors.
   - `Zones.spec` and `IdleLapses.spec` fail if a fire's start wakes nobody, a fire's end isn't counted, a boost's end isn't set anew, a greater one asks nobody,
     or one that is given in the middle of a pass counts that pass twice.

## Tried and left out

- **To ask a building as soon as an update moved no item and no liquid**, not at its turn once in 8 ticks. Of 2,340 updates a tick 450 change nothing, and 400 of
  those could rest. But most move something every few ticks: hardly more rested, and a tick took 1.07 of the time.
- The updates that change nothing, one by one: force projectors with a bullet in their square but not in reach (33 a tick, 0.9 ms), unloaders that wait for their
  timer (58, some 0.3 ms by estimate). Each is under 2 in 100 of a tick.
- An overdrive dome boosts 880 buildings in one tick, 4 ms once a second for each dome, 0.9 ms a tick for all. What is left of that is `Idle.boosted`, 3 us a building.

## Next

Nothing in this lane's files is worth 3 in 100 of a tick any more. What is left of the fight is others': one tick in 20 takes 21 ms more than the rest, since 137 turrets
look for a target in it (`targets`), the liquids are the largest part of what the base does (`flows`), then units (`unitcost`) and ways (`paths`).
