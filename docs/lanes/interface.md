# Lane: interface

What the interface costs in a fight, what of it is made anew though nothing changed, and what resting elements could keep. It goes on from
[hud.md](hud.md), whose panes already leave out most of it. See [LANES.md](../LANES.md).

**In short.** On a slow client the interface is 14 to 16 in 100 of a frame's script. The largest part is the units on the small map, and they were made by a long way:
now they are one step of the map's list (`src/view/Dots`, `roblox/client/render/ScreenDots`). The whole frame takes **0.95** of its time in the crowd and
**0.94** in the usual fight at 10 frames a second, and 0.98 to 0.99 at 60. What draws the same again is 4 and 8 in 100, spread thin over some 130 elements, and nothing in
it is worth its notices. `Panes.DOTS = false` turns the new way off while the game runs.

All numbers are of a container, interpreted, Tower Defense in a window of 911 by 416: the crowd is `tools/play/throng.txt` (400 enemies), the fight `fight.txt` (120).

## Where it goes

The interface's work goes by the clock: a pane that shows the same is asked 5 times a second, the small map is drawn 7 times. So the fewer frames there
are, the more of them have all of it. In ms a frame, `Screen.turn` with all that is in it, before this lane:

| | 10 a second | 15 | 30 | 60 |
| --- | ---: | ---: | ---: | ---: |
| the crowd: a frame's script | 28.8 | 26.6 | 21.7 | 19.1 |
| the interface | 4.1 (14 in 100) | 2.8 (10) | 1.8 (8) | 1.3 (7) |
| the fight: a frame's script | 13.6 | | | 7.4 |
| the interface | 2.2 (16) | | | 0.8 (11) |

By pane, at 10 frames a second, in ms a frame:

| | crowd | fight | shows something else |
| --- | ---: | ---: | --- |
| the small map | 2.40 | 0.79 | each time: units move by a pixel |
| the blocks to build, with their categories | 0.58 | 0.53 | never |
| the waves, with frames and ping | 0.23 | 0.19 | never while no wave comes and none dies |
| the chat, 267 letters | 0.20 | 0.18 | only while it fades |
| the items of the core | 0.13 | 0.12 | never while they stay |
| "enemy spawn near", the inventory, one more | 0.09 | 0.08 | never |
| all that were drawn the same again | **1.23** (4.3 in 100) | **1.09** (8.0) | |

## The small map's units

Each unit went through `Draw.rect`, a record of 92 bytes, the comparison with the last list, `SpriteFrame`'s long way (the map is scissored and scaled), `Levels` and three
passes in `ScreenBackend`: 12 µs. And Roblox was told more than the picture needs. A sprite's `ZIndex` is how high the pile is that it lies on, so in a crowd it is another
one for three units in four at each showing, though what lies over what is the same.

Now `MinimapRenderer.drawEntities` adds them to a `Dots`, if the list that it draws into takes them, and `ScreenDots` shows them in a frame of their own, at the step's place
in the list. A unit keeps its label, its turn and its height, which only has to be above that of the one before it. Sizes, rounding, cuts and turns are `ScreenBackend`'s
as before. The big map, and a map that isn't scaled the same both ways or is half clear, are drawn as they were.

| one showing of the map, ms | before | now |
| --- | ---: | ---: |
| the crowd: drawing | 1.62 | 0.76 |
| showing | 3.60 | 1.34 |
| the fight: drawing | 0.53 | 0.31 |
| showing | 1.02 | 0.46 |

The whole frame, `tools/frame/pair` against `main`, 720 ticks, by the means (by the middle one of the ratios):

| | 10 a second | 60 a second |
| --- | --- | --- |
| the crowd | 0.956 (0.974), 0.948 (0.959); this one first 0.966 (0.956), 0.934 (0.957) | this one first 0.987 (0.997) |
| the fight | 0.939 (0.941); this one first 0.935 (0.940) | 0.981 (0.989); this one first 0.982 (0.987) |
| the crowd with `DOTS` off | 0.993 (0.996); this one first 0.998 (0.992) | |

- The long ones, 95 in 100 within, before and now, at 10 a second: the crowd 48.0 to 46.0, 50.2 to 50.1, 42.9 to 42.5, 51.5 to 49.3; the fight 21.7 to 19.2, 18.9 to 17.4.
- What a clock around the map alone says is 1.5 ms a frame in the crowd, 5 in 100, and 0.35 in the fight, 3 in 100. The pairs say 6 for the fight. Why it is more isn't found: go by the 3.
- Labels are told, a frame of the crowd: `ZIndex` 85 to 8, `Rotation` 28 to 18, `Position` 114 as before. The stand-ins here take that in next to no time, and Roblox doesn't.
- A second run of the crowd at 60 with the other one first ran out of its time, and isn't in the table.

`tests/roblox/ScreenDots.spec` plays the same units on two screens, one with each way: whatever moves, turns, dies, comes, changes team, icon or place in the order, the pictures
are the same, the units lie over each other in their order, over the map and under what comes after them. Of 26 changes to the code that forget one thing (a size, a
color, a cut, a level, a unit that is gone, each part of the comparison), it finds each one that shows. Those it didn't find first were conditions that did nothing, and are gone.

### In Studio

1. Tower Defense, the crowd of 401, a window of 911 by 416, the camera still. Best with the client held to some 10 frames a second, as it was when Screen took 2.7 of 20 ms.
2. By turns, some ten seconds each: `Panes.DOTS = false` and `true`, in the client's `ReplicatedStorage.Rodustry.view.Panes`.
3. The clock around `Screen.turn`, and the map before and after a turn: the same dots, the same ones on top, none left behind.

If a frame's script gains less than 4 in 100 there, leave it out: at 60 frames a second it is 1 to 2 here.

## What rests, and why it stays

What draws the same again is 1.1 to 1.2 ms of a frame at 10 a second and 0.19 at 60. To keep it, one has to know that nothing changed without asking:

- **What it would take.** An element's picture comes from its fields, its style, the color it holds (which is changed in place), the input, and what its `update` and `visible` ask of the
  game. `Element.__newindex` sees a field only when it is new. So each write would have to say so, in all of `arc/scene`, `ui` and `gen/Tex`, and one that is
  forgotten leaves a wrong picture on the screen.
- **What it could save.** The acting has to go on, since it is what finds out: 0.35 of the 1.23 in the crowd, 0.33 of the 1.09 in the fight. The drawing is left, 0.8 to 0.9 ms, with
  asking each element whether it changed taken off again. hud.md found that asking for a mark costs what going through the elements did.
- **By function** it is flat, and neither laying out nor measuring text is among the largest sixty. `Group.drawChildren`, `Draw.rect`, `DrawList.draw` and `drawVertices` are each below 3 in 100 of the fight's frame.
- **Less often** would be seen: a fifth of a second is what a number may be late now.
- **The chat** draws its 267 letters again 5 times a second for as long as they are to be read, 0.2 ms. They are gone soon after, so a fight that goes on doesn't have them.
- **The comparison** of a pane's bytes with its last ones, which has all of these cost nothing in Roblox, is 0.05 ms for the map and nothing for the rest.

## What to mind when measuring this

- Two ways by turns in one client, with turns of 48 or 90 ticks: the turns fell in step with the map's showings and with the frames in which the world is drawn, and the whole frame came out
  3 to 5 ms better, which it isn't. Clocks around the part itself, or `tools/frame/pair`, where both play the same ticks.
- `FPS=10` still plays 60 ticks a second: 240 ticks are 40 frames.
