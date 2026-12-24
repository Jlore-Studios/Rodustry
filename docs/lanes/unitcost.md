# Lane: unitcost

See [LANES.md](../LANES.md). What one unit costs in a tick on a server, component by component: `UnitComp` and the other components, the
controllers, weapons and their mounts, abilities, legs. The game stays as it is to the bit. How a client updates units is clientunits',
how units push each other collide's, whom they look for targets', where they go paths'.

## Measuring

```sh
. tools/env.sh
lune run tools/unitcost                                       # microseconds for each unit and tick, by kind and by part. A minute and a half
lune run tools/unitcost --kinds dagger,zenith --units 100,300,600
lune run tools/unitcost --kinds nova --by function            # every function has a row; --by calls says how often each is called
KINDS=spiroct UNITS=150 lune run bench/pair build/before crowd --as server --swap 0       # a kind of its own, against another checkout
```

- `tools/unitcost` has the scene of `bench/crowd` with units of one kind. A row under 1 µs is mostly the profiler's clock. Its times differ by a
  tenth from run to run; what a change saves is `bench/pair`'s to say.
- `bench/pair --as server` has native code where a file asks for it, as a server has. Without it all is interpreted, as in Studio. The side that is made
  first is a few percent faster, so take both `--swap`s.

## What a unit costs

Microseconds for each unit and tick, 100 of a kind (39 crawlers), all of a unit's components together, before (`train/1224-p`) and now. Both ran at the
same time, so the container was as busy for both. The profiler's own clocks are in it.

| | before | now | most of it now |
|---|---|---|---|
| mix | 48 | 45 |  |
| dagger | 38 | 34 |  |
| mace | 45 | 37 |  |
| fortress | 47 | 39 |  |
| scepter | 76 | 79 | weapons 28 |
| nova | 44 | 40 |  |
| quasar | 96 | 67 | its force field 11 |
| atrax | 99 | 81 | legs 19 |
| spiroct | 172 | 85 | legs 20, weapons 23 |
| arkyid | 137 | 94 | legs 22, weapons 28 |
| crawler | 50 | 34 | its own update 10, its way 8 |
| flare | 23 | 18 |  |
| horizon | 42 | 25 | whom it looks for 4 |
| zenith | 38 | 33 |  |
| antumbra | 64 | 50 | weapons 21 |
| poly | 28 | 35 | weapons 9, building 5 |

One run each, and a run differs by a tenth or more. Scepter and poly look dearer than they were and aren't: with 150 of them, `bench/pair` has a
server's whole tick at 0.957 and 0.928 of the time, and at 0.963 and 0.877.

- **It is flat.** Beyond legs, a big unit's weapons and a force field, no part has more than some 15 in 100, `UnitComp.update` and the
  way it goes the most. A call of a method takes some 28 ns, so what counts is how often something is asked,
  not how it is worked out.
- **It doesn't grow with the crowd** as far as this container can tell. With 100, 300 and 600 of a kind a dagger took 55, 42 and 53, an atrax 66, 54
  and 35, a zenith 23, 31 and 37, a nova 39, 61 and 44: that goes up and down with how busy the container is. Only `Units.closestTarget` goes up
  steadily, since it has more to choose from: 0.7, 1.9 and 2.8 for a zenith.

## Done

`lane/unitcost-01-measure`:

- **A dedicated server doesn't work out where legs bend.** Only drawing asks for `leg.joint`: each took an angle from the triangle, two lerps and two
  limits. A host that plays too still does. Tiles below feet are asked for only over deep floor, or as a foot comes down.
- **`UnitComp.update`** asks once for the unit's tile, its floor, and whether it flies. A unit with abilities asks again after them. Well inside of the map its
  bounds are done with (`+ 0` makes a 0 of a -0, as upstream's does). What can't drown and wasn't drowning asks for no floor.
- **`AIController.updateWeapons`** passes over a mount that has nobody, doesn't look, and has nothing to stop. Its place is worked out only for those that aim.
- **A builder without plans** is done once its counter has counted.
- `Angles.moveToward`, `UnitComp.moveAt` and the drag of `VelComp` in numbers, each done once or more by every unit in a tick.
- **`Position`** reads `x` and `y` of what says that it has them (`hasPlace`: entities and buildings) instead of asking `getX()` and `getY()`.

A tick of a server against `train/1224-q`, `bench/pair --as server`, three runs each, the hashes the same in all:

| | the middle ratio | 99 in 100 ticks within, ms: before | now |
|---|---|---|---|
| `fight` | 0.952, 0.872, 0.966 | 21.7, 21.6, 20.4 | 22.1, 18.8, 21.0 |
| `hex` | 0.911, 0.938, 0.925 | 48.5, 47.6, 46.3 | 46.4, 46.5, 45.8 |
| `tower` | 0.991, 0.956, 0.938 | 6.5, 6.6, 12.1 | 6.7, 7.4, 11.8 |
| `crowd`, 300 units of the usual mix | 0.927, 0.860, 0.899 | 53.4, 50.2, 47.7 | 48.7, 44.1, 45.3 |
| `crowd`, 400: mace, nova, dagger, atrax, fortress | 0.871, 0.846, 0.889 | 56.9, 60.6, 62.2 | 49.8, 54.0, 54.4 |
| `crowd`, 150 spirocts | 0.874, 0.787, 0.786 | 34.8, 31.2, 28.9 | 26.6, 24.7, 23.7 |

`LegsServer.spec` and `UnitAsks.spec` hold what Java's vectors (`UnitRuns`, `ControllerVectors`) don't come upon. Ten conditions were taken away one at a time, and
each time a spec failed.

## What was found out

- `MechComp.drownFloor` can't stop at shallow floor below the unit: it answers that floor when the eight around are deep. A mech on land asks for one
  of the eight only, so there was nothing to win either.
- A foot's blow hurts buildings at the end of the frame (`Core.app.post`), but what dies of it may take a wall away at once. So `LegsComp` asks for
  the floor again after a kind whose feet strike.
- A client has short ways of its own for units (`src/view/UnitSteps`, [clientunits.md](clientunits.md)), so little of this reaches it.

## Left to others, and not worth it

- `AIController.pathfind`, 5 to 7 µs, nearly all of it `Pathfinder.getTargetTile`: lane paths.
- `CommandAI.updateUnit`, `faceTarget`, `SyncComp.isRemote`, `speed()` asked twice: some 1 in 100 of a tick each.
