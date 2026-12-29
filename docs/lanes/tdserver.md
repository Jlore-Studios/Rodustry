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
- Only turrets with nothing of their own in their update: `METHODS` in `AimRest.luau`. Not one that is cooled just now, that
  somebody controls, or that heals. One in the midst of a salvo and one that aims at a building rest since [servertick.md](servertick.md).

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

### The units' way is worked out in place (`lane/tdserver-02-road`)

Each unit on the road has its next steps from `PathAI` in each tick: 8.7 in 100 of a tick at wave 40, with 76 units. The point that it walks to is another in each tick,
so it can't be kept, nor shared. But it went through a dozen calls and four vectors.

- `PathAI.updateMovement` does what `AIController.moveTo(ahead, 0)` and `faceMovement()` do, in place, for units whose class has nothing of its own there (`isPlain`).
  Others, as ships and tanks, go on as before.
- A unit keeps which run of the path it is on (`TowerPath.run`), so nobody looks at the runs behind it.
- `UnitComp.moveAt`, for all units, does without its two vectors.

In turns against slice 1, interpreted, three runs each, all hashes equal:

| scene | of the time | mean, before and after | 99 in 100 ticks within |
|---|---|---|---|
| `tower20` | 0.959, 0.954, 0.969 | 4.1 to 3.9 ms | 7.0 to 6.5 ms |
| `tower40` | 0.961, 0.973, 0.961 | 11.2 to 10.8 ms | 16.1 to 15.6, 15.8 to 15.8 ms |
| `tower60` | 0.982, 0.962, 0.974 | 10.3 to 10.0 ms | 14.2 to 14.1, 14.7 to 14.0 ms |
| `fight`, one run | 0.999 | 18.9 to 18.8 ms | 26.0 to 26.3 ms |

The third runs of `tower40` and `tower60` had a slower machine: 13.2 to 12.7 ms, with 99 in 100 within 22.8 and 21.9, and 99 in 100 within 19.8 and 19.0. At wave 60, where fewer units walk, it is a little less than 3 in 100.

`tests/core/modes/PathAI.spec.luau` has 13 kinds of units walk a path in both ways, pushed, slowed, set back and put elsewhere: they are the same in every tick.

### With the other lanes' work of that day (`train/1224-q`)

Both slices together, against the train without them, two runs each, all hashes equal: `tower60` 0.853 and 0.848 (11.4 to 9.8 ms, 99 in 100 within 15.8 to 13.6), `tower40` 0.870 and 0.868
(12.2 to 10.6, 15.8 to 15.4), `tower20` 0.843 and 0.809 (4.5 to 3.9, 7.6 to 6.6).

`Squares.luau` wants to be told when somebody moves a unit (`Squares.moved`). It notes all units anew in each tick, so what matters is a jump in the midst of one. A rest moves nobody. On the road
only a unit that is stuck jumps, by `unit:set`, which tells: `PathAI.spec` has that, and fails if x and y are written there instead. `AimRest.spec` plays its fight with units found by squares too.

## Where a tick goes now

Everything interpreted, ms a tick, by `Logic.update`'s parts, with slice 1 and without slice 2 (which takes 0.3 to 0.4 ms off the units):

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
- **Lancers and salvos.** Of the 39 turrets still awake in a tick at wave 60, 6 are lancers that charge, 4 salvos between the shots of one round, and 3 lancers without
  a target. All of these take 0.32 ms of 9.4 with what is left of an update when they rest. A shot that waits reads how its turret is turned when it leaves
  (`Time.run`), so each would have to ask first: 2 in 100 at best, for more that can go wrong. Done since: [servertick.md](servertick.md).
- **Where a unit is.** Each asks for its tile and floor four or five times a tick (`PosComp.floorOn`, `tileOn`). With all of it in place in both, `tower40` took 0.969 of the time in
  one run, and 0.957 and 0.959 without in two: nothing that can be told from chance.
- **The mode itself** (`TowerDefense`, `Rounds`) isn't in the lists of the functions that take most of a tick.
- **What others have in hand, by this scene's profile at wave 60:** weapons at rest 3.6 in 100 (155 updates of weapons a tick, and no enemy ever shoots), legs 3.4 (six units), what the
  teams count and their trees 6, bullets that look for what they hit 9, conveyors 2.5.

## Where this stands

Two slices, the second on top of the first. Interpreted, late rounds are at 10 to 11 ms a tick, from 11.4 to 11.9: not at 8. As a server runs it, with native code, `lune run bench` has wave 40 and 60
at 5.0 to 6.2. What is left is spread thin, and its larger parts are other lanes' (above). Nothing left in the mode, the road or what turrets know of their targets is worth 3 in 100.
How long a tick takes in Studio or on a Roblox server hasn't been measured.
