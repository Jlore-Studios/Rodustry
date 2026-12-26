# The roughsprites lane: the sprites, rougher while a client can't keep up

What this lane is for: a client's sprites (`WorldView.show` and `glide`, `Bodies`, `Strides`, `Sheets`, `Stage`) may be rougher where nobody
notices, and only while there is more than a client can show in time. Nothing here touches a server or `src/core`. With few things on the
screen, or with frames in time, all is drawn as before, to the bit.

A sprite that isn't written saves twice: the script that writes it, and Roblox that takes it in. In Studio a moved part is 2.5 to 3.5 µs of script and
some of the render thread (docs/lanes/crowds.md). In Lune a stand-in costs next to nothing, so **count the parts moved as well as the time**: what
is saved here shows as half as much in Lune as it is.

## What is built

**A unit of a crowd as one sprite** (`src/view/Wholes`). In a crowd drawn as before, a unit that walks is two sprites (legs and body), three when
hurt, and one that flies some six: body, soft shadow, cast shadow, and two circles an engine. Here one that walks is one, and one that flies two, the
second its shadow on the ground. A type has a sheet for each team, painted from what upstream's own methods draw: 8 places of a step at each of 6
turns of the legs to the body. A flier's has one cell. The body is painted once and copied to each cell.

**Sprites that a unit keeps** (`roblox/client/render/Herd`). A pool gives the sprite of the first unit to the first one, so when one comes or leaves,
all after it are told anew. Here each unit has its own for as long as it is seen, and it is told to move once it is 2 pixels off, or 3 degrees.
Then it goes to where the unit is, so nothing adds up. Its level never changes, so of two units that touch the same one stays on top.

**When** (`src/view/Rough`). After a second with fewer than 40 of the screen's frames (or 20 of the game's own) and 20 units of crowds in view, or
56 (28) and 40. A flier counts as two. Not if the game has less than 0.3 of its frames' time: then it isn't the crowd. Once there it stays while the
crowd does, also when frames are in time again, since that is what it is for. It ends when fewer than half of those units are there for 2 seconds, or
when there is time for all of it for 5 seconds; if that was wrong, 10 the next time, and so on up to 80. So it can't swing.
A sixteenth of the units go over with each picture, by their ids, and back the same way.
The sheets are painted once a crowd takes 0.3 of the time, so they are there before it is late.

Drawn as before, whatever the load: the player's own unit and any other player's, a boss, one with a status that shows, a shield, cargo or a
payload, one that drowns, lands or takes off, a flier that is hit, and what has abilities or parts that draw. The flash of a hit is there at once.

### What a player could see

In a crowd of more than some 40 units on a machine that is late: weapons don't kick back, legs swing in 8 steps in place of 32 and may be
turned 15 degrees otherwise than they are (30 for an insect), shadows are fainter, an insect's feet have none, engines glow evenly, and a hurt unit is evenly darker, in four steps, where it pulsed.
Each unit is within 2 pixels of its place. Side by side, still pictures of 220 units look nearly the same.

### The switches

Fields that work while the game runs:

| | |
|---|---|
| `Wholes.on` | false: as before. The host sets it to true (`init.client.luau`) |
| `Wholes.always` | true: whatever the frames do, to compare |
| `Wholes.STEP` | how much of a crowd goes over with each picture: 1 is at once |
| `Herd.STILL`, `Herd.STILL_TURN` | how far off a sprite may be: 0 tells each in every picture |
| `Rough.now` | whether it is so at the moment, to read |

## What it saves

Interpreted, 911x416, at the zoom of a small screen, both ways by turns within one game (`tools/crowds/turns.txt`), three runs of each, on main at
254926a98 with this merged. A run has 72 frames of either way:

| | a crowd that walks, 228 of 401 in view | one that flies, 129 of 365 in view |
|---|---|---|
| ms a frame, on average | 11.9 → 10.5 | 13.5 → 9.4 |
| the middle ratio of each run | 0.92, 0.89, 0.85 | 0.67, 0.69, 0.70 |
| parts moved a frame | 657 → 266 | 849 → 379 |
| 95 in 100 within, ms | 16.8 to 19.4 → 15.7 to 17.2 | 25.2 to 26.2 → 14.4 to 15.2 |
| the longest, ms | 21.2 to 23.9 → 17.6 to 20.2 | 28.3 to 30.3 → 16.1 to 17.7 |

Against main, frame by frame (`tools/frame/pair.sh`), where there is no such crowd and it isn't used: the usual fight takes 0.99, 1.00 and 0.98 of the
time (three runs), sector 27 1.00 (one run), and Roblox is told exactly as much in both. That was on main at fda39f99d.

### On a slow client, when the crowd comes all at once

`tools/crowds/late.txt`: a client three times as slow as the laptop, with its real pacing, and 400 units from one moment to the next, so that its sheets are
painted while it is late already. Two runs each way, as before → rough:

| | the first 15 s | the next 15 s |
|---|---|---|
| script, ms a frame | 12.0, 12.8 → 10.6, 10.2 | 9.2, 10.1 → 7.5, 7.5 |
| 95 in 100 within, ms | 19.1, 24.2 → 21.8, 21.1 | 16.8, 18.6 → 13.3, 12.6 |
| 99 in 100 within, ms | 30.7, 32.1 → 33.2, 27.7 | 25.3, 26.1 → 17.2, 18.8 |
| the screen's frames a second | 37.8, 36.3 → 43.5, 44.7 | 46.4, 43.5 → 54.6, 55.0 |
| parts moved a frame | 590, 590 → 313, 310 | 430, 440 → 167, 168 |

The long frames of the first 15 seconds are no shorter: that is the painting. It was a cost and no gain at first. On main at fda39f99d, before the units
of a crowd were rough too (`CrowdUnits`), the first 15 seconds took 8 in 100 more script with this than without, and 20 before the shadows were painted
once. So whoever changes how sheets are painted should run this scene, and not `turns.txt` alone, which begins when they are there.

A stand-in costs nothing to move in Lune, and in Studio 2.5 to 3.5 µs on a laptop, so Studio should show more. In a settled crowd of 280 there `Stage` is the
largest part of a frame, with 8.3 ms, before Logic.updateUnits (6.5), Screen (3.1) and Renderer (3.0).

A sheet is painted once for a type and a team, and stays for the next wave and the next world. A crowd that grows has its sheets before it is late.

## How to measure

```sh
FRAME=1 MODE=towerDefense WINDOW=911x416 ROUNDS=3 sh tools/play/run.sh tools/crowds/turns.txt     # one way and the other in turns, in one game
KINDS=flare,horizon,zenith,poly ALL=1 ... tools/crowds/turns.txt                                   # a crowd that flies
WAYS=exact,wholes,told,far WHO=1 ... tools/crowds/turns.txt                                        # other ways, and what it is that moves
PACE=6 TICKS=200 SLOW=3 FPS=real FRAME=1 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/crowds/late.txt   # whether a slow client goes over
```

`wave.txt`'s crowd walks on, so a script that measures has to move the camera with it. `late.txt` has the pacing of a real client, and says when
it went over. Its numbers differ by a tenth from run to run.

## Decisions, and what they came from

- **One sheet for legs and body, not fewer cells in two.** A unit that is two sprites is told twice, however few cells there are.
- **8 steps and 6 turns, 3 pixels a unit.** 8 turns at 4 pixels were tried first and took more to paint and to hold. Half of a turn is enough for a
  mech, whose legs look the same turned by half a turn.
- **What is the same in all cells is painted once.** The body copied to its place, and the soft shadow under it, blended only where something may lie on it.
  Painting the shadow into each of 48 cells was most of the work: a mech's sheet went from 68 to 160 ms to 22 to 50, interpreted. An insect's
  went from 290 to 250, and to 105 without the four large shadows of its feet.
- **Never dear.** `Breaks` gives work that is worth 200 sprites a third of a long frame. These sheets come when frames are late already, so they say 150
  at most.
- **A soft shadow is a third as dark** (`SHADE`). It lies on the neighbors here, and in a dense crowd a whole one made them dark.
- **2 pixels.** In one run 1/8 of a pixel had 475 parts move, 2 pixels 323 and 3 pixels 281, and 3 took no less time than 2.
- **Levels by number, never by place.** A unit's level going by its row in the pool made two that touch swap.
- **The count of units is of a whole picture.** The renderer flushes more than once in one, and the count of the last flush was mostly 0: then nothing ever
  went over. `tests/view/Wholes.spec` has it.
- **A gate of its own.** Another lane's (`src/view/Load`, for effects) gives a level from 0 to 1 by the frames alone. This is on or off, by the frames and by
  how many units there are, since it saves nothing without a crowd, and it stays while the crowd does. If both are there, one can have the
  other's measure of the frames; they don't work against each other, as neither ends because the other has begun, only because there is time.
- **Beside #738**, which draws a crowd's world less often: both save on the frames that draw it, so what they save doesn't add up. Not measured together.

## Left out

- **The small fight** (58 units in view): 13 ms a frame, mostly effects and bullets, and 309 parts. Units are a small part of it.
- **Fewer directions for the body** and **groups of units as one object**: not tried. The body turns with its part, which moves anyway, and a crowd's units
  don't keep their places to each other, so neither looked worth it.

## Next

- Zoomed far out, one small sprite a unit from a sheet of 1 pixel a unit, or dots.
- `Bodies` alone for small turns of a turret.
- An `EditableMesh` for a crowd (docs/lanes/objects.md), which needs Studio and a permission.
- What Studio says of the numbers above, first of all.
