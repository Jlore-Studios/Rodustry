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

TABLE

- **It is flat.** Beyond `LegsComp` no part has more than a tenth. A call of a method takes some 28 ns, so what counts is how often something is asked,
  not how it is worked out.
- **It doesn't grow with the crowd**, but for `Units.closestTarget`, which has more to choose from.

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

RATIOS

`LegsServer.spec` and `UnitAsks.spec` hold what Java's vectors (`UnitRuns`, `ControllerVectors`) don't come upon. Twelve conditions were taken away one at a time, and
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
