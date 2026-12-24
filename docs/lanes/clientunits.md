# Lane: clientunits

See [LANES.md](../LANES.md). What units, bullets, effects and the other entities cost a client in a server's game. The server's game stays as
it is to the bit; on a client, what a player can't see may be left out, done less often, or done for both frames of a pair.

The lane owns `src/view/FarUnits`, `UnitSteps`, `Reach` and `Detail`, and the short ways of units, bullets and effects on a client. Turns
(whose turn a frame is) is pace's, `Idle` and `EntityGroup` are bases', the wire is network's.

## What a client's units are

A client is told where a unit is, how it is turned, whom it aims at and whether it shoots (`SyncComp.interpolate` glides between two
snapshots). It runs no AI, moves nothing and has nothing collide but its own unit. So of the fifteen components' updates most ask, in
every frame, what has the same answer every time.

| | When it is updated | How |
|---|---|---|
| in view | every other frame, for both (`Turns`): legs, weapons, dust, statuses | `UnitSteps.step` |
| in view, but a trail, a beam, a boat's wake, a weapon that reloads in under 18 ticks | every frame | `UnitSteps.step` |
| far (more than 32 units out of the view) | once in 24 ticks, for all of them | `UnitSteps.step` |
| far, but shooting | every other frame | `UnitSteps.step` |
| in the frames between | every frame | `UnitSteps.glide`: only its place, its turn and its sounds |
| a player's own, any player's, one that builds, mines or falls, a missile, a unit that a mod gave an update of its own | every frame | upstream's |

`UnitSteps.step` runs upstream's components in upstream's order. Each has a short way, taken once it is seen that nothing but counting
happens; else the component's own update runs. It isn't a second set of rules: `tests/view/UnitSteps.spec.luau` plays every kind of unit
there is by both, told the same, and compares every number, answer, status, leg, weapon, trail and ability after each frame **to the bit**,
and that chance fell the same way. What isn't kept up is in the module's header (`drag`, `targetRotation` of a weapon at rest).
A change to an upstream component's update that this spec doesn't see fails there: change the short way with it.

What is kept from frame to frame is `kinds`, what is known of a unit's type. It goes with the world, and whether a type can live in an
environment goes with the environment. **Nothing here holds a world**: its tiles lead to every building, so `UnitSteps.finish` lets go of them
after each frame, and only a weak reference says whether the next frame is in the same world. Else whoever leaves one would have all of it in memory
until units are updated in the next. Each of these has a test that fails without it.

## What a client's bullets and effects are

The server says what is hit and hurt. A client makes its own bullets from the shots it is told of, and they only have to look right and end
where they hit. `src/view/Shots.luau` updates them as the world is drawn, in every other frame:

| | In a frame that draws the world | In the other |
|---|---|---|
| a bullet in view | its update, for both frames, along the whole way of both | goes on by its speed and drag, as in upstream's `update` |
| one far from the view | the same once in 12 ticks | the same |
| one that weaves, turns, circles, speeds up, sticks, has a mover or goes on through walls | upstream's | upstream's |
| an effect, a fire, a puddle | its update, for both | nothing (a fire is heard) |

`tests/view/Shots.spec.luau` shoots every kind of bullet of the content at units, walls and nothing, and holds it to upstream's in every
frame (what it hits first, and when it ends) and to upstream's with half the frames (its place, age and turn after each pair).

What to know before a change:

- A bullet that may end in the next frame doesn't wait: it could hit someone in this one, and upstream removes it before it asks.
- `EntityCollisions.collideEntityGroup` loses all but the first unit on a long way: `checkCollide` writes over the box that the others are
  held to. That is upstream's, and stays on the server. `Shots` passes `long`, which keeps the box.
- A bullet that flies at exactly 0, 90, 180 or 270 degrees misses what it doesn't overlap at the end of a frame, in upstream too: a speed of
  0 on one axis gives an infinite time of entry. Don't aim a test along an axis.

## Measuring

```sh
sh tools/before.sh origin/main
lune run tools/frame/units build/before             # 15 s: units, teams, physics, effects, bullets, by part, interpreted, in one process
lune run tools/frame/units --rows 45                # where it goes, by function
lune run tools/frame/units build/before --count 400 --length 4    # a late wave's 400, at 15 frames a second
FPS=30 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt     # whole frames, a minute
FRAME=1 FPS=30 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt             # by stage
FRAME=1 FPS=30 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/throng.txt            # the same of 400 units
```

`tools/frame/units` is good to some 3 %, and says at once what a change of a component does. `--shoot 1` has all shoot. Whole frames differ by a tenth from run to
run. The numbers below are ms a frame of the fight (121 units, 36 turrets) on a container, interpreted, at 30 frames a second,
the means of three runs.

## Done

1. `lane/clientunits-01-steps`: units.

   | ms a frame | before | after |
   |---|---|---|
   | Turns.updateUnits | 3.64 | 1.91 |
   | Logic.update | 6.45 | 4.68 |
   | a frame, the middle one | 25.1 | 21.6 |

   - `UnitSteps`, as above.
   - Units that shoot wait every other frame, as turrets do. A shot comes a frame later at most. Tanks wait too, and are heard in each.
   - `LegsComp.update`, on the server too: its places are Luau vectors, whose sums are floats as Java's are, and legs that
     aren't straightened look their angle up once. Half the time (100 to 50 µs a unit), and the same to the bit: UnitLooks holds it to Java's.
     A `lerp` is `from * (1 - by) + target * by`, as Arc's; the shorter way to write it is another number.

2. `lane/clientunits-02-teams`: the teams' statistics and the physics of a client.

   | ms a frame | before | after |
   |---|---|---|
   | Turns.updateTeamStats | 0.92 | 0.18 |
   | AsyncCore.begin | 0.38 | 0.18 |

   - `Teams.updateTeamStats` on a client counts when a unit came, went or changed its team, and else every 10 ticks (a boss, a payload, the first
     building of a team). It knows by a sum over the units' ids and teams, and by the teams' own numbers. A team's tree of units is filled once
     somebody asks (`TeamData.treeWaits`), with where they are then. In the fight a mending unit or a bullet asks for one of them, mostly in the
     units' part, so some 0.2 ms of what is saved comes back there.
   - `PhysicsProcess.begin` does nothing on a client while nobody of its layer is within reach of its own unit, and once in 60 it does all the
     same, to let go of who is gone. The own unit is where it was, to the bit.
   - After counting, `Teams` holds no team's data in its module any more, on a server neither: it led to every building of a world that was left.

3. `lane/clientunits-03-bullets`: bullets, effects, fires and puddles.

   | ms a frame, all shoot (`tools/frame/units --shoot 1`) | before | after |
   |---|---|---|
   | bullets, 201 of them | 1.53 | 0.93 |
   | effects | 0.20 | 0.12 |

   - `Shots`, as above.
   - On the server too, and the same to the bit: a bullet's look at the tiles on its way, `updateLastPosition` of a group and the question whether
     anyone is near a bullet do without their calls.

4. `lane/clientunits-04-weapons`: a weapon that reloads.

   | | before | after |
   |---|---|---|
   | units, all shoot (`tools/frame/units --shoot 1`), ms a frame | 2.11 | 1.73 |
   | a server's tick in `bench/pair build/before fight` | 1 | 0.96 |

   - `Weapon.update`, on the server too and the same to the bit: where the muzzle is and at what angle it shoots is worked out as it shoots, as its
     beam goes on or its sound fades (`barrelOf`), and how fast the unit is once all else says that it may shoot. A weapon that reloads did all of it for
     nothing.

## Looked at and left

- **Drawing effects** (10 of 117 ms in a crowd in sector 27): their random vectors are kept by seed already, and what is left is shapes, each in
  another size than in the last picture.
- **What a bullet does as it hits**: most of what bullets cost in that crowd. It is what a player sees: effects, lightning, a unit that flashes.
- **A liquid turret that looks for a fire** (`LiquidTurretBuild.findTarget`): 0.14 ms each time in range of a burning base, 4.6 ms a frame there. It asks
  every tile in its range. The turrets are horizon's.

### 400 units that walk (2026-12-24)

Studio had 14.5 frames a second with a late wave of 400, 277 in view. `tools/play/throng.txt` is like it, with 398 in view. What its units' update consists of was asked by
taking one thing out at a time and playing that against the whole (`tools/frame/units --count 400 --length 4`, one run each, 3.8 ms a frame for the units; the same code
against itself has 0.998):

| without | the units' update takes |
|---|---|
| any step (`UnitSteps.step`), only gliding | a quarter |
| legs of insects (`LegsComp`) | 28 % less |
| the ground, dust, abilities and what falls due (`live`) | 23 % less |
| weapons | 13 % less |
| mechs' walk and footfalls | 9 % less |

So it is what is seen, spread over all of it, and no waste was found. Units out of view cost next to nothing already: without their gliding no
time was saved that this measure can tell. Tried, and left out:

- **A shorter step for a unit that only walks**, with a whole one every 96 ticks. Seven in ten steps were short ones, and it gained less than 1 %: what a calm
  unit skips are tests that `step` makes cheaply. It would have been one more way to hold to upstream.
- **`drawLegs` and `sway` with less asked twice**: an atrax 17.7 µs instead of 18.5, by the middle ones of ten runs each in turns. 24 are drawn a frame, so 0.02 ms.
- **One picture of legs for all mechs of a type**, in 24 parts of a stride, as a group of labels each. The scene had 2,027 commands instead of 2,488 and 3,065 parts
  moved instead of 4,086. But the lane crowds' `Strides` (`lane/crowds-03-strides`) has a mech's legs and soft shadow as one sprite of a sheet: 1,337 commands and
  2,299 parts in the same scene, with the lane sparks' `Bursts`, which is in that branch. It is the better one. Ours is in the history of
  `lane/clientunits-05-crowd` (its first commit), for when a client can't make images. It works and has tests, but was never tried in Studio.

What is left in that scene are the insects' legs, some 26 sprites an atrax, that all move by themselves.

## Next

1. `NetClient.entitySnapshot`: 26 µs a unit, some 60 units at once, so 2 ms interpreted in one frame of three or four. It would go into two or three frames,
   but a unit's glide counts from when it is read. The wire is network's.
