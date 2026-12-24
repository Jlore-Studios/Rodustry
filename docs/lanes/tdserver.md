# Lane: tdserver

See [LANES.md](../LANES.md). What a server's tick costs late in a round of Tower Defense, and where it goes. Such a round has many units that walk one road,
and many turrets that look at the same ones. The rounds themselves are in [modes.md](modes.md), a server's tick in general in [bench.md](bench.md) and
[costs.md](costs.md), buildings that rest in [bases.md](bases.md).

## The scene

`bench/TowerRound.luau` makes it, `bench/scenarios/tower20`, `tower40` and `tower60` are three waves of it: a round of 8 on the bundled map Switchback.

- Each player's part of the turrets that a team of 8 has by then: 44, 90 and 136 of them, each in the free cell from which it reaches most of the road,
  with ammo or power. Behind them drills, belts, smelters, solar panels, batteries and menders.
- The last three waves are on the road, as far apart as the round has them, those that lived marched along it.
- Eight clients that are sent all that a server sends, with deltas.
- A turret looks for a target every 20 ticks. Here each has its own phase, as when they were built one after the other. With all of them in one phase, as
  a world begins, every 20th tick is a long one, which no round has.

```sh
sh tools/before.sh origin/main
lune run bench/pair build/before tower60 --ticks 160
```

`bench/pair` interprets everything, which is what the rounds were measured with: 11.4 to 12.4 ms at wave 60 on a cloud container. As a Roblox server runs it, with native code
where a module says so, the same takes 5.9 (`lune run bench tower60`).

## What was done

### Turrets rest while they aim (`lane/tdserver-01-scene`)

At wave 60 112 turrets had an update in each tick. In 72 of those they had the same target as before, reloaded a little, turned after it, and that was all.
What comes of it is known until the turret has reloaded or looks for a target again. So it rests until then, as `Idle.luau` has buildings rest, and
`AimRest.luau` makes up for it to the bit when it wakes or somebody asks.

- To turn after a target one has to know where it was in each tick. `Marks.luau` writes that down once for each unit that is followed, for all the turrets that
  follow it.
- A turret that turns faster than its aim does gets all the way after its target and stays so. Then only the last two ticks are worked out, however long
  it rested. `arrives` has the bound that says so, and goes by how far the target has come and how much its speed has changed.
- It has to know at once when its target dies, leaves, changes its team or is put elsewhere, also in the midst of a tick: `Marks.lost`.
- Whoever reads how a turret is turned, reloaded or warmed up asks `Idle.settled` first.
- `AimRest.on = false` keeps any more from resting so, to compare in one running round.
- Only on a server. A client draws its turrets in each frame.
- Only turrets with nothing of their own in their update: `METHODS` in `AimRest.luau`. Not one that is cooled just now, that is in the midst of a salvo, that
  somebody controls, or that heals.

35 updates of turrets a tick are left of 112, and 7 times a tick one makes up for 11 ticks on average.

`bench/pair`, everything interpreted, in turns within one process, three runs of each:

| | before | now | of the time | 99 in 100 ticks within, before | now |
|---|---|---|---|---|---|
| `tower60` | 11.4, 11.4 ms | 9.8, 9.9 | 0.864, 0.854, 0.860 | 15.4, 14.8 | 13.6, 13.7 |
| `tower40` | 11.8, 11.9 | 10.6, 10.7 | 0.901, 0.896, 0.897 | 15.0, 15.7 | 15.3, 16.0 |
| `tower20` | 4.3, 4.4 | 3.6, 3.7 | 0.821, 0.835, 0.825 | 7.6, 7.5 | 6.4, 6.3 |

(In the first run the machine was slow for a while, so only its ratios count.) `tower` takes 0.92 of the time. `hex` 0.98, `fight` 0.98 and 1.01, and a crowd of 150 units 1.01:
the same, for one run of these is good to 2 in 100. Their turrets wait less, and are a smaller part of the tick.

`tests/core/world/blocks/defense/turrets/AimRest.spec.luau` plays a fight in which all of that happens to units and turrets, with rests and without, and compares
every turret in each tick, and also when nobody reads them for 23 ticks. Taken out one at a time, each of these fails it: `Marks.lost` in `setProp`, `changeTeam`, `killed` and `remove`, the look at
the team, short ticks, coolant that runs out in the same update, and each part of the bound in `arrives`.

## Where a tick goes now

Everything interpreted, ms a tick, by `Logic.update`'s parts:

| | wave 60 | wave 40 |
|---|---|---|
| units | 3.25 | 4.98 |
| buildings | 2.80 | 2.22 |
| physics (units push each other) | 1.02 | 1.55 |
| bullets | 0.90 | 0.53 |
| bullets that hit | 0.85 | 0.50 |
| teams (trees, who is near) | 0.58 | 0.71 |
| power | 0.32 | 0.25 |
| what clients are sent | 0.23 | 0.27 |
| the clock's own | 0.22 | |
| all | 10.6 | 11.6 |

Wave 40 has more units on the road than wave 60, 43 to 25. A unit that walks takes 58 µs a tick.

## Looked at and left

- **All turrets in one phase.** In a world that is made at once, as the bench's `tower`, all turrets look for a target in the same tick, every 20th. Those that rested
  make up for it in that tick too: 35 of them take 1.6 ms, everything interpreted, and 99 in 100 of its ticks are within 15.6 ms instead of 13.7, while the mean
  falls from 6.8 to 6.2. That was 2.1 ms before `arrives` was made to go by sums. In a round turrets are built one after the other, and the three scenes, whose turrets are,
  have long ticks that are shorter than before (20 and 60) or the same (40). After a server loads a save they are in one phase, too. To have some make up for it half way would cost as much again.
- **What clients draw.** A turret on a client is drawn in each frame, and turned for it, so nothing rests there.
- **The way of the units (`PathAI`, `TowerPath`).** 67 updates a tick at wave 40 take 1.1 ms with the profiler, some 0.6 without: `moveTo` more than half of it, the
  nearest point of the road 0.08. The point ahead is another in each tick, so nothing of it can be kept, and to do the same with fewer calls saves 0.3 ms at most, 2.5 in 100.
