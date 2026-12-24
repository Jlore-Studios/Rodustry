# Lane: crowds

See [LANES.md](../LANES.md). What happens when it gets really large: 300, 500 and 800 units, 200 turrets, 16 players, on a server and on a client. Which parts of a tick and of
a frame grow with the number, which faster, which not at all, and what a player sees of a fight of 400.

## The tool

`bench/crowd.luau` is one fight of any size, the same each time, and `tools/crowds` plays it at one size after another and says how each part grows:

```sh
. tools/env.sh
lune run tools/crowds                                  # a server's ticks, 100, 300, 500 and 800 units. A minute
lune run tools/crowds --teams 16                       # Hex PvP's kind: a camp for each team
lune run tools/crowds --by function                    # the same by function, all interpreted
lune run tools/crowds client                           # a client's frames, the whole demo place's. Two minutes
lune run tools/crowds client --room 10 --zoom 2        # hundreds on one screen
UNITS=500 lune run bench/pair build/before crowd       # two versions of the code, tick by tick, with the hash of the world
UNITS=400 ROOM=10 CROWD_ZOOM=2 MODE=crowd WINDOW=911x416 sh tools/play/run.sh tools/crowds/client.txt build/crowd.png   # its picture
```

- `UNITS`, `TURRETS` (a quarter of the units), `PLAYERS` (one for fifty, 16 at most), `TEAMS` (2), `ROOM` (70 tiles of ground for a unit), `WARM` (120 ticks before it is timed) say what fight. The tool's options have
  the same names. `--field 300` keeps the ground of 300 units at every size.
- With two teams it is a late wave: a third of the units and all turrets hold a line, and two thirds come at them. With more it is a round of PvP. Nobody dies, so that the number stays, and
  all shoot, burn, push and aim.
- Growth is an exponent: 1.0 is in step with the units, 0 not at all, 2 their square.
- The client looks where most units are. How many it has in view is in the table, and is what its cost goes by.
- The first frames of a client's scene decode pages of sprites, which `tools/play` does and Roblox doesn't: the middle frame and the counts of commands are to be trusted more than the mean and the longest.
- The scene isn't in `bench/scenarios`, since each of those has a baseline and this one has no one size.
- Run nothing else meanwhile. One run on this container is good to 10 in 100, and 300 units once took 30 ms where they mostly take 23 to 25.

## What grows how

On 2026-12-24, `train/1224-n` at `a8d6a4446`, in Lune, in a container on which `bench hex` takes 14.2 ms (9.9 on the one of the targets).

**A server's tick**, ms, compiled as Roblox does it for a server. A late wave (2 teams), and PvP (16 teams):

| part | 100 | 300 | 500 | 800 | growth | 16 teams, 800 | growth |
|---|---|---|---|---|---|---|---|
| a tick | 7.29 | 25.18 | 45.72 | 77.75 | 1.14 | 58.59 | 0.87 |
| the longest, once they have met | 15.16 | 42.17 | 73.34 | 133.87 | 1.05 | 90.16 | 0.90 |
| units | 4.19 | 14.72 | 27.01 | 48.56 | 1.18 | 37.22 | 0.89 |
| of it `AIController.updateTargeting` | 0.61 | 2.48 | 4.75 | 9.00 | 1.30 | 5.07 | 0.94 |
| of it `CommandAI.updateUnit` | 0.87 | 3.27 | 6.18 | 11.46 | 1.24 | 20.98 | 0.92 |
| of it weapons | 0.39 | 1.28 | 2.32 | 3.73 | 1.09 | 2.26 | 0.78 |
| of it `EntityCollisions.move` | 0.29 | 1.10 | 2.02 | 3.89 | 1.25 | 2.46 | 0.92 |
| units that push each other (`AsyncCore.begin`) | 0.55 | 2.44 | 4.88 | 9.52 | 1.37 | 3.76 | 1.08 |
| bullets fly | 0.44 | 1.76 | 3.14 | 4.00 | 1.06 | 3.30 | 0.86 |
| bullets hit | 0.41 | 1.42 | 2.85 | 3.93 | 1.09 | 3.97 | 0.82 |
| what the players are sent | 0.21 | 0.81 | 1.57 | 2.75 | 1.25 | 2.07 | 0.95 |
| teams counted, their trees | 0.30 | 0.94 | 1.68 | 3.03 | 1.11 | 2.26 | 0.87 |
| buildings | 0.53 | 1.33 | 1.68 | 1.92 | 0.62 | 2.43 | 0.72 |
| power | 0.03 | 0.07 | 0.08 | 0.10 | 0.60 | 0.19 | 0.66 |

- **Nothing on a server grows with the square.** What is over 1.1 is what meets: a unit has more neighbours at a longer front, so it aims at, pushes and is pushed by more. That is upstream's rule and in the
  world's hash. 800 units on the ground of 300 take 62.4 ms, where 300 take 24.1: growth 0.97.
- By function only `NetServer.sync` is clearly over (1.78): each player is sent each unit, and there are more players. It is 0.8 ms of 133 interpreted at 800, so nobody has to mend it yet. The lane network has it.
- **So on a server it is what each unit costs, not how it grows**: some 0.07 to 0.1 ms a unit and tick. Units are 62 in 100 of a tick, pushing 12, bullets 10. This container keeps 60 ticks a
  second up to some 200 units that all fight. The lanes unitcost, targets, collide and bullets2 have those files, and this scene shows what they gain in a crowd.
- A server that is late takes up to 4 ticks in one update, and slows the game after that. It doesn't fall over.

**A client's frame**, ms, interpreted, 911 by 416. As the crowd is usually spread, and then with ten tiles a unit and a step further out:

| part | 100 | 300 | 500 | 800 | growth | packed: 100 | 300 | 500 | 800 | growth |
|---|---|---|---|---|---|---|---|---|---|---|
| units in view | 28 | 73 | 38 | 49 | | 56 | 126 | 152 | 217 | |
| the middle frame | 24.4 | 37.8 | 40.5 | 40.6 | 0.24 | 35.8 | 37.3 | 48.1 | 60.1 | 0.25 |
| the game (`Logic.update`) | 4.3 | 11.5 | 17.2 | 18.5 | 0.71 | 4.3 | 14.3 | 24.7 | 39.2 | 1.07 |
| what moves is drawn (`EntityGroup.draw`) | 5.4 | 8.3 | 9.0 | 6.8 | 0.11 | 8.7 | 21.7 | 30.8 | 35.9 | 0.68 |
| shown (`WorldView.show`) | 4.6 | 7.9 | 5.3 | 4.5 | 0 | 7.9 | 21.8 | 28.8 | 42.2 | 0.81 |
| the interface | 0.6 | 0.9 | 1.4 | 1.6 | 0.49 | 0.9 | 1.3 | 1.5 | 3.4 | 0.65 |
| commands of the world | 1191 | 1640 | 1737 | 1512 | 0.11 | 2111 | 3928 | 5287 | 5526 | 0.46 |
| parts moved | 1067 | 1817 | 1232 | 1162 | 0.04 | 2016 | 4098 | 5224 | 5549 | 0.49 |

- **A client's picture costs by what is in view**, not by how many there are. Its game grows with them, by 0.7 where most are out of view (`FarUnits`, `Shots`), and nothing faster than the crowd.
- `Pace` cuts the game's work into slices, so many units make the picture's updates rarer before they make its frames longer.

## 400 units on one screen

At 400 units, 241 in view, one picture has 11,774 commands: effects 6,542, units some 3,250 (13 a unit), bullets 633, others 668. There are 1,474 effects in view, but only some 600 that differ in kind and place
(a square of 12 world units): 221 burning in 67 places, 190 trails of artillery in 110, 169 melting in 41.

- **What is left out today** is only small dust, smoke and casings, while frames are late (`Detail`): one of two, then three of four. No unit, bullet, hit or bar is ever left out.
- **A player doesn't see what happens.** The effects cover the units. One can tell that there is a fight, not who stands where.

In play it is not that many effects: Studio's scene (next) had 189, since most of a crowd walks and waits. There it is the units that cost.

## Studio's crowd, and what a unit in view costs

`tools/crowds/wave.txt` is the scene that Studio had: Tower Defense, 401 units on the path (mace, nova, dagger, atrax and fortress in the shares it had there), 36 turrets that shoot, 911 by 416, a step out. Some 210 to 230 are in view.
In Studio, on a laptop, 14.5 frames a second.

```sh
MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/crowds/wave.txt build/wave.png        # FRAME=1 for its parts. 40 s
MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/crowds/wave.txt        # 70 s
```

What moved in a frame there, on `main` at `ee0b80ff1` with the lane sparks (#568), some 1,700 to 1,970 parts:

| | in view | parts | each |
|---|---|---|---|
| atrax | 22 | 498 | 23 |
| mace, nova, dagger, fortress | 217 | 833 | 3.85: the soft shadow, two legs, the base. The body is one picture that stays |
| indicators, which show where enemies off the screen are | 1 player | 201 | |
| all effects | | 165 | |

## Less for each unit in view

- **`src/view/Strides`: what is under a mech is one sprite.** Its legs, base, sway and soft shadow depend only on how far it is in its step, and turn with it. So each type has one sheet of 32 pictures, made from what upstream's own `drawMech`,
  `sway` and `drawUnitSoftShadow` draw, once the type was drawn 60 times. It is made beside the frames, a millisecond in each. `Pictures` asks it (`strides`), and leaves out the legs and the shadow if it drew. The host gives the pixels of sprites and makes the image (`Cells`).
  A mech that hovers, drowns or stands in a liquid draws itself, and so does a type with draws of its own (a mod's). Those with a sheet: dagger, mace, fortress, nova, pulsar, crawler. A scepter's or a reign's would be 6 to 9 MB, and they don't come in crowds. The four of a wave have 5 MB together, and
  all sheets together never have more than 32. A sheet goes by the type's regions, sizes and numbers, and is made again when one changes.
- **`Strides` for insects: legs, joints, feet, base and shadows are one sprite**, where an atrax had 22. Its feet stay where they stand, so no one number says what they look like. But one that walks straight on does the same again after each
  round of its groups of legs, which is 15.75 units for an atrax. So upstream's own `LegsComp.update` walks a stand-in for some rounds, once, and the sheet has 32 pictures of the last. An insect gets the one for how far it has walked (`totalLength`).
  Only where eight or more of a type are in the picture, and until there are fewer than five: few of them keep their own legs. Those with a sheet: atrax (3.3 MB), spiroct, corvus and merui, the last three with 2 to 4 pixels a unit. The painting is in `src/view/Sheets`, for whoever wants a sheet of something else.
- **`src/view/Bodies`: the body of a unit in a crowd is one sprite**, with its outline, cell and weapons, where it was a SurfaceGui with some six labels that change whenever it shoots or is hurt. Its look goes by its type, its team and how far each weapon is drawn back, so there is a sheet for each type and team, with three or four
  places of each weapon. Upstream's own draw methods draw every cell. A hurt unit has a second sprite, the shape of its cells in black as far as they are dark, and one that was hit a third, all of its shape in the flash's color: both come to the color that upstream has, within 6 of 255 (`tests/view/Bodies.spec` compares them point by point). Only where eight or more of a type and team
  are in the picture, until there are fewer than five. Those that can: dagger, mace, fortress, nova, pulsar, crawler, atrax. Not: those whose weapons turn, glow or lie on another layer, and whose engines run (all that fly). A wave's dagger, mace, fortress and nova have 3.8 MB of sheets together.
- **`OverlayRenderer.apart`: one indicator for all enemies of a team within two degrees**, on a client only. In a crowd hundreds lay on each other. One is four degrees wide.

In turns, three runs each, every sheet made before:

| `wave.txt` | before | after | |
|---|---|---|---|
| parts moved, a frame | 1414 | 751 | 47 in 100 fewer |
| the mean, ms | 23.5 23.7 23.8 | 19.8 20.0 19.6 | 17 less |
| the middle frame, ms | 24.9 25.7 24.4 | 20.3 20.4 19.7 | 20 less |
| 95 in 100 within, ms | 39.1 39.6 41.6 | 32.6 32.3 33.3 | 18 less |

| `fight.txt`, 121 units | before | after | |
|---|---|---|---|
| parts moved, a frame | 497 | 331 | 33 in 100 fewer |
| the time, by the middle one of the ratios | 1 | 0.90 0.91 0.93 | 9 less |

**The insects' legs**, against `main` at `48b2f2930`, which has the rest, in `wave.txt`, three runs, in turns:

| | before | after | |
|---|---|---|---|
| parts in the view | 1178 | 811 | 31 in 100 fewer: as many as without any legs |
| parts moved, a frame | 685 | 480 | 30 fewer |
| draw calls, about | 959 | 743 | 23 fewer |
| the time of our script, by the middle one of the ratios | 1 | 0.96 0.92 0.93 | 7 less |
| 95 in 100 within, ms | 26.8 27.7 28.3 | 25.6 25.2 25.9 | 7 less |

In `fight.txt`, one run: 205 parts moved a frame, was 323, and 0.93 of the time. In Studio they have 29 in 100 more frames (below).

**The bodies**, against the branch with the insects' legs, in `wave.txt`, three runs, in turns:

| | before | after | |
|---|---|---|---|
| SurfaceGuis, and labels on them | 219, 1354 | 0, 0 | |
| parts in the view | 811 | 822 | a second or third sprite for the hurt and the hit |
| draw calls, about | 743 | 429 | 42 in 100 fewer |
| parts moved, a frame | 480 | 487 | |
| the time of our script, by the middle one of the ratios | 1 | 0.96 0.98 0.96 | 4 less |
| 95 in 100 within, ms | 27.8 27.4 26.3 | 26.4 26.1 25.9 | 4 less |

In `fight.txt`, one run: 0.95 of the time. What it gains is on Roblox's side: 23 in 100 more frames in Studio (below).

- **What a player could notice**: a mech's legs don't flash white when it is hit, only its body does. Its step has 32 places. Around the player there is one mark where many lay on each other.
- **Of insects, where there are many**: their feet turn with them and glide a little where they turn, are pushed or stand still, instead of staying where they are. A lifted foot has no shadow of its own, and legs don't flash when they are hit. When the eighth comes into view, the others' legs jump to another place of
  their step, once. A picture of
  an atrax that stands still, from the sheet and by its own sprites, has the same brightness; from the sheet its edges are a little softer.
- **Of bodies, where there are many**: a weapon goes back in two or three steps in place of any number. Nothing else that a point by point comparison or a picture of the wave shows.
- What this leaves is flat: by function nothing has more than 2.6 ms of 39 with the profile on, and the time goes by how many parts there are. Half of the game's part is `UnitSteps` and the units' trees, which their own lanes have.

## What a crowd's sprites cost Roblox

The trial [#591](https://github.com/Jlore-Studios/Rodustry/pull/591) (branch `lane/crowds-05-trial`, closed, never merged) took one thing away at a time, in turns, in one running place. In Studio, on a quiet laptop, on 2026-12-24, 400 units, 911 by 416:

| what was shown | frames a second | ms a frame | 95 in 100 within | render thread, CPU, ms | GPU, ms | draw calls |
|---|---|---|---|---|---|---|
| as it is, with `Strides` | 26.8 | 37.3 | 53.1 | 18.1 | 5.8 | 977 |
| each body is one sprite | 31.3 | 32.0 | 42.7 | 15.8 | 5.0 | 642 |
| insects have no legs | 33.6 | 29.8 | 39.2 | 15.6 | 4.6 | 693 |
| both | 37.0 | 27.1 | 35.0 | 14.1 | 4.1 | 342 |
| no bodies | 28.4 | 35.2 | 48.7 | 16.1 | 5.0 | 546 |
| every second sprite | 32.7 | 30.6 | 40.0 | 14.7 | 4.2 | 516 |
| nothing | 46.1 | 21.7 | 28.1 | 10.5 | 2.1 | 7 |

- **In Lune it looked like nothing**: a body as one sprite took 0.97 and 0.98 of our script's time. What it saves is on Roblox's side, which only Studio shows.
- What there was to draw, by `tools/draws` on a recording of `wave.txt`, 212 units in view: 1,178 parts, of them 219 with a SurfaceGui and 1,354 labels on those. Some 16 atrax had 350 of the parts.
- The retained lane's trial (#592) agrees: labels that change cost the render thread 3.2 ms, SurfaceGuis that stand 1.8, Decals that stand 2.4, parts that move 4.5, and parts out of sight nothing.

## What the sheets gain in Studio

#599 and #602, tried on 2026-12-24 on a warm laptop, 400 units, 911 by 416, 8 rounds of the five ways within one run:

| | frames a second | script, ms | render thread, CPU, ms | 95 in 100 within, ms | draw calls |
|---|---|---|---|---|---|
| both drawn as before | 22.1 | 22.4 | 21.0 | 62.8 | 1029 |
| legs as sheets | 28.5 | 14.7 | 18.7 | 49.6 | 709 |
| bodies as sheets | 27.2 | 17.3 | 18.0 | 53.9 | 689 |
| both | 33.5 | 12.1 | 16.5 | 39.6 | 350 |
| both, and the steps of a late client (#594) | 42.1 | 9.3 | 13.2 | 34.2 | |

- In a cooler run both had 38.1 frames a second without the steps. Zoomed in twice as far, bodies, weapons and outlines looked as sharp as before, and still pictures showed no difference.
- The script gains far more there than in Lune, which had 7 and 4 in 100 less. Probably since Lune's stand-ins for Roblox's objects cost next to nothing to write to; that wasn't measured.

## Tried and left out

- **Throngs: few effects of a kind at one place** (#567, closed; the branch `lane/crowds-02-throngs`). Where many effects of a kind are at a place, no more were made. In the crowd of `tools/crowds client --units 400 --room 10 --zoom 2`, with 1,474 effects in view, 25 in 100 fewer commands and 17 less time, and 10 less beside #568, which makes
  an effect one sprite. But in `wave.txt`, with 305 effects, 1,723.8 parts moved with it and 1,723.7 without, and Studio saw nothing change either. No fight that is played has so many effects that it pays.
- **Not working out insects' legs that a sheet shows**: `LegsComp.update` still runs for each, 0.87 of the 39 ms that a frame of `wave.txt` takes with the profile of functions on, so 2 in 100. Their dust, their place when they get their own legs back and how they fall apart go by it, so it would need all
  three from the sheet's poses. Not built. (In Studio it is worked out, not measured: the lane clientunits has these legs at 28 in 100 of the units' update, which has 3.3 of 37 ms there, so some 2 in 100 too.)
- **Simpler units in a crowd.** Without soft shadows and the outlines of weapons together, 400 units' picture had 3455 commands instead of 3767, 8 in 100, and the frame was as long as far as one run can tell (a middle one of 39.7
  ms against 38 to 40). The outlines are what tells one unit from the next in a crowd.
- **A server's tick**: nothing that grows faster than the crowd is large enough to mend, and what each unit costs has its own lanes.

## Next

The lane has ended: by its own count nothing is left that has 3 in 100 of a crowd's frame and is its own. The wave with both sheets and `main`'s eighteenth batch, by function, of 26.8 ms in Lune with the profile on:

- **The units' steps**, `UnitSteps.step` with all it calls, 4.1 ms, 15 in 100. That is the lane clientunits', which found no waste in it.
- **`QuadTree.intersect`**, 1.5 ms, 6 in 100: who is near whom, which the lanes targets and collide have.
- **Drawing** is spread thin: `SpriteFrame.draw` has 1.7 ms by itself, `DrawList.draw` 0.7 for 592 sprites, `Pictures.again` 0.6, `Bodies.draw` and `Strides.again` 0.4 together. It goes by how many sprites there are.
- **Legs of insects**, which are worked out though a sheet shows them, 0.7 ms, under 3 in 100 (above).
- **Sprites**: a unit in the crowd has two, its legs and its body, which turn by themselves. Fewer would mean to leave units out, and a player should see them.

If a step, a turn or a recoil looks coarse one day: `STEPS` in `Strides`, `APART` and `LEVELS` in `Bodies`.
