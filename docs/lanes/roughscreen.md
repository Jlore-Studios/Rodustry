# Lane: roughscreen

See [LANES.md](../LANES.md). What the interface may show a little late, rounded or shared while a client has much to do, and what that saves. It goes on from [hud.md](hud.md) and
[interface.md](interface.md), whose ways all show the very same picture. This lane needn't, for what is unimportant.

It began on 2026-12-26, on `main` at c593d9ec.

## What is hidden costs as much as what is seen

The coordinator found this with the MicroProfiler, in Studio, on 2026-12-26: Roblox lays out a whole ScreenGui again as soon as the Position, Size, Rotation, Visible or Parent of any one object in it changes, and hidden
objects count as much as the others. Color, transparency and ZIndex cost nothing. The interface's gui had 21,300 objects, 20,500 of them hidden, and a layout took 26 ms, some three times a second in the usual fight.
With 396 left it takes 0.27 ms. No measurement of ours in Lune can show that: nothing lays out there.

**The pile was the loading screen's** (`LoadRenderer`), not the menu's background: 18,965 sprites in a window of 1920 by 1080, 4,219 in one of 911 by 416. Its lattice is 627 diamonds there, and each is 28 sprites, since every side of
one is a line with mitred ends. All are seen while it loads. After that the gui's own list was never shown again, and `SpriteFrame` lets go of what is idle only as it shows something.

**Now** `Launcher` says that this picture never comes again (`Screen.frame`'s `passes`). It has a layer, and so a ScreenGui, of its own (below), which is switched off in the first frame without it, and
its sprites are destroyed in there, 45 a frame (`SpriteFrame.release`), and the gui once it is empty. `tests/roblox/ScreenPile.spec` counts what is in the interface's gui after the loading screen, in the menu, after dialogs and in a game.

**What Roblox takes for each way to be rid of 19,500 sprites**, measured by the coordinator in Studio:

| | |
|---|---|
| `Parent = nil` of the Frame they are in | 3.7 to 4.5 s in one frame, in or out, hidden or not: some 0.2 ms for each. The first try here did that |
| `Enabled = false` of their ScreenGui | nothing, and no long frame after it |
| 200 of them destroyed in a frame, in a ScreenGui that is off | up to 12 ms |
| the same in the game's own gui | 70 to 86 ms |
| 9,700 destroyed with their ScreenGui | 1.1 s |

**In Studio** (the coordinator, 1920 by 1080): no frame takes over 125 ms as the loading screen goes, for 3,690 with the first try. While it is cleared, 95 in 100 of 437 frames are within 34 ms and the longest has 92.
The gui has 1,439 objects for 20,986. The usual fight went from 33.7 to 36.8 frames a second, together with #748, and 95 in 100 frames from within 51 ms to within 34.

### Each layer has a ScreenGui of its own

A layer is what the sprites of one pane are in: a part of the HUD, a dialog, the small map. It was a frame in the interface's gui, and is now a ScreenGui beside it (`ScreenBackend.layer`), called `RodustryLayer`, with the
same insets and ZIndexBehavior. Its DisplayOrder says which it is from the back. So what moves in one has only that one laid out, and one that is closed, or spare, is `Enabled = false` and isn't laid out at all.
Nothing is ever taken out by its `Parent`. A layer that is over for good is switched off, and its sprites go 45 a frame like the loading screen's (`Screen`'s `drop` and `clear`). The dots of the small map stay a frame
within their map's layer, since they lie among its sprites and are cut by it.

`tools/play/laid.txt` compares what is in the guis that are on from one frame to the next, and so counts what Roblox has to lay out again. The usual fight, 1920 by 1080, 80 frames:

| | before | after |
|---|---|---|
| objects in guis that are on | 1,433 | 858 |
| the most in one | 1,433 | 440 |
| frames with a layout | 8 | 8 |
| objects laid out in such a frame, at most | 1,433 | 135 |
| objects laid out a frame, on average | 143 | 14 |

To open a dialog or a category, or the chat, takes as long as before (`tools/play/open.txt`, two runs of each in turns: the differences are smaller than those between two runs of the same).

**What a builder of a place could notice**: the interface's guis have a DisplayOrder from -1000 up, where the one there was had 0. A ScreenGui of theirs with 0 or more is in front of it, always. One with a DisplayOrder just below 0
was behind it and is in front now.

`tests/roblox/ScreenPile.spec` bounds it, in the menu and in a game: nothing outside a layer, at most 300 objects in one gui of a game's and 600 in those that are on, at most 45 guis. `tests/roblox/guis` gives the specs and the
tools the interface as one tree.

**What moves in each frame, apart from what stands still**, was to be a step of its own. This is that step too: the dots, the HUD's parts and the dialogs each have only their own laid out, and what is left is 14 objects a frame.

### The loading screen's lattice is stripes

A side of each diamond goes on as a side of the next one, from one end of the screen to the other. So the 627 diamonds are what 100 stripes make, one sprite each, where they were 17,556 sprites. `LoadRenderer.stripes`, off
unless a host turns it on (`init.client`), draws those. `LoadRenderer.spec` still compares the diamonds with Java's, and asks at 200 random points of each of its screens that the stripes cover what they do, to a
hundredth of a pixel, and that all else drawn is the same.

The loading screen, 1920 by 1080, a container, interpreted, three runs of each in turns (`MENU=1`):

| | diamonds | stripes |
|---|---|---|
| sprites | 18,956 | 1,500 |
| script of the first picture | 625, 630, 641 ms | 19, 20, 20 ms |
| of the second | 189, 189, 191 | 102, 102, 106 |
| of the last | 212, 214, 249 | 123, 126, 123 |
| the last one is there after | 5.5, 5.6, 5.8 s | 4.5, 4.7, 4.7 s |

What Roblox takes to make the objects and to lay them out, as the bars move, comes on top and can't be measured here. They are gone some 34 frames after the loading screen, for 420.

## Where it goes

A container, interpreted, `tools/crowds/wave.txt` (401 units), 911 by 416, `FPS=10`: a frame has some 21 ms of script, and `Screen.turn` 4.7 of them, 22 in 100. One pass of the interface, which comes in every
second frame, in ms: the small map 2.5 (0.96 drawing, 1.54 showing), the other panes that show the same again 2.4 (0.8 acting, 1.5 drawing), and the scene around them the rest of 6.7. The coordinator's 6 ms a pass in
Studio is the same.

## Step 1: the interface takes its time while there is much to do

**What there is much of** is `roblox/client/Ease`: a step, 0 to `Ease.MOST`, that `Stage.between` tells the frames. It goes up by one a second while the game's own frames come less than 46 times a second and it has
0.3 of the time, or whenever it has 0.6 of it with 60 frames a second. It goes down by one after three seconds with room. With 0 everything is as it was.
In slices (`Pace`) the game never has much more than a third of the time, however late it is, so its part alone says nothing: a laptop with 60 pictures and 24 of the game's frames a second is one with much to do.

**What each step does** is `EASED` in `roblox/client/Screen`:

| | as ever | step 1 | step 2 |
|---|---|---|---|
| a pass of the interface, at most so often | 1/30 s | 1/15 | 1/10 |
| a pane that shows the same waits at most | 1/5 s | 1/3 | 1/2 |
| a label is asked whether it says something else | each pass | 1/6 s | 1/4 |
| the small map, while the camera stands and while it moves | 1/7, 1/15 s | 1/5, 1/12 | 1/4, 1/10 |
| 60 units or more on the small map | a dot each | one for each 2 pixels and team | the same |

**What never waits**: whatever the player does (a press, the pointer moving over the interface, a finger, a field that is written in) has all of it as ever in that frame and for half a second after it
(`BRISK`). So does whatever has an action. A building's options and what is in it keep their 1/30 s. The health and shield of the player's unit, the attack on the core and a text that a mode shows are there
with the next pass (`warn`), and the warning of a spawner is asked for as often as before.

**The dots** (`src/view/Specks`, `ScreenDots.showSpecks`): the squares are the world's and not the screen's, so while the camera moves one frame moves with the map and no dot does. A dot keeps its label for as long as
somebody of the team is in its square. A dot larger than 6 pixels (zoomed in, or the large map) is drawn exactly.

**What a player could see**: with much going on, a number is up to a quarter of a second old, a button greys out up to half a second late, bars and fading lines of chat move in ten steps a second in place of
fifteen to thirty, and the dots of a crowd on the small map sit up to 2 pixels off and move four times a second.

**Switches**, fields of the running client's own modules, as `Pace.BUDGET` is (the command bar may have a copy of a module for itself, which wasn't tried here): `Ease.MOST = 0` turns all of it off and 2 on again. `Ease.LEAST = 2` has it on a fast computer too. `Panes.SPECKS = nil` turns off the dots alone.

### What it gains

`EASE=2 PARTS=Screen.turn sh tools/frame/pair.sh build/before <script>` against `main` at c593d9ec, interpreted, 911 by 416, three runs of each, the second with the new one first. `EASE=2` since frames that run whole
tell `Ease` nothing.

| scene | frames a second | the middle ratio | by the means | `Screen.turn`, ms | less of the frame, in 100 | 95 in 100 within, ms |
|---|---|---|---|---|---|---|
| the crowd, 401 units | 10 | 0.89, 0.92, 0.88 | 0.90, 0.94, 0.88 | 3.0 to 1.7 | 6.9, 6.4, 6.8 | 28.0 to 25.3, 25.9 to 25.1, 24.8 to 22.8 |
| | 30 | 0.97, 0.97, 0.97 | 0.96, 0.96, 0.97 | 1.57 to 0.70 | 5.7, 5.7, 5.5 | 22.2 to 22.3, 23.0 to 22.6, 22.0 to 22.4 |
| | 60 | 0.97, 0.95, 0.94 | 0.98, 0.94, 0.94 | 1.09 to 0.38 | 5.4, 5.4, 5.3 | 19.6 to 19.9, 19.7 to 18.8, 20.0 to 19.5 |
| the fight, 121 units | 10 | 0.92, 0.94, 0.93 | 0.93, 0.93, 0.92 | 1.93 to 1.07 | 8.4, 8.7, 8.6 | 14.6 to 12.9, 14.8 to 12.9, 14.5 to 13.0 |
| | 30 | 0.93, 0.94, 0.94 | 0.94, 0.92, 0.93 | 1.29 to 0.63 | 7.9, 7.7, 7.9 | 12.4 to 10.9, 12.8 to 11.6, 13.1 to 11.6 |
| | 60 | 0.91, 0.94, 0.92 | 0.91, 0.93, 0.91 | 0.96 to 0.33 | 9.1, 8.6, 9.1 | 10.5 to 9.6, 10.0 to 9.5, 10.2 to 9.2 |
| sector 27, settled: `tools/bases/client.txt` with `play(700)` before it measures | 30 | 0.93, 0.93, 0.94 | 0.95, 0.95, 0.96 | 0.56 to 0.31 | 5.1, 5.0, 4.8 | 7.4 to 7.9, 7.3 to 6.9, 7.4 to 7.1 |

"Less of the frame" is what `Screen.turn` itself took less, which is steadier than the whole frame. In the crowd at 30 and 60 the longest frames are those that draw the world, so they stay.
Roblox is told a third to a fifth as much in the crowd: labels moved 69.5 to 12.6 a frame at 30, 157 to 29 at 10.

With real slices (`FPS=real PACE=6`, the script's own print): the crowd at `SPEED=1` (60 pictures, 24 of the game's frames) comes to step 2 by itself, and so does the fight at `SLOW=6`; the fight at `SPEED=1.8` and
the crowd there, with 50 of the game's frames a second, stay at 0.

### What proves it

- `tests/roblox/Ease.spec`: when it comes and goes, never to and fro, and off unless a host turns it on.
- `tests/roblox/PanesEased.spec`, the whole client at step 2: each pane has its turn within half a second and a pass, a number within a quarter and a pass, after a press all panes are acted in that frame and
  the next half second is as ever, the player's health and the core's warning come with the next pass, and once nothing changes the picture is the same as with nothing kept. It also runs all of
  `PanesBeyond.spec` at that step (what an element does besides its picture), except for its steps of a text, which by design may be a quarter of a second late here.
- `lune run tools/sight/interface game window` tells 99 of 190 looks apart in this container, and the very same ones on `main`.
- `EASE=2 LATE=90 lune run tools/sight/faces game window` and `game phone`: 152 looks at screens with things changing behind them, and none differs once a second and a half went by. After 0.75 s two did,
  whose bars and words were still coming.
- `tests/roblox/ScreenSpecks.spec`: over random units, teams, fog, deaths and cameras each unit has a dot of its team within 2 pixels and each dot a unit; exact again with fewer, or zoomed in; nobody that is gone is held.

## Step 3: a dialog that only stands there

(Step 2 is the small map's picture after a landing, which is exact: [arrive.md](arrive.md). In Studio the coordinator had sector 27's whole map
painted in 611 ms for 893, all 360,000 tiles the same.)

Until now a dialog that was up had the whole interface in every frame, at any load: 3.7 ms of the 8.4 of a fight's frame with the database open, 2.6 of 7.1 with the settings. At steps 1 and 2 it now has the passes that
the rest of the interface has, 15 and 10 a second, as long as nothing happens in it. It has every frame, as before, in the frame of any of these and for half a second (`BRISK`) after it: a press, the pointer that moves
over it, a finger, a wheel or a flick (and the second in which it rolls on), a key or a button that is held, a field that is written in, and a pane with a step that is never done, as the planet (`Panes.works`).
Whatever has an action, as one that opens or closes, has every frame until it is done (`Panes.moves`). With `Ease` at 0 nothing changed.

**What a player could see**: what moves by itself in a dialog, without an action and with nobody touching anything, goes in ten steps a second: the dots of "searching", a bar that fills, the numbers that count up when
the game is over.

`EASE=2 FPS=30 PARTS=Screen.turn MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before <script>`, against `main` at 254926a9, interpreted, the second run with the new one first. The scripts are `busy.txt`'s
fight up to its first `move`, then the dialog's `show()`, `play(120)` and `measure(name, 60)`.

| | the middle ratio | by the means | `Screen.turn`, ms | less of the frame, in 100 | 95 in 100 within, ms |
|---|---|---|---|---|---|
| the database is open | 0.66, 0.69, 0.67 | 0.66, 0.67, 0.66 | 3.73 to 0.93 | 33.4, 33.6, 33.4 | 13.0 to 9.3, 13.3 to 9.4, 13.0 to 9.2 |
| the settings are open | 0.72, 0.73, 0.70 | 0.72, 0.72, 0.71 | 2.63 to 0.63 | 28.2, 27.5, 28.2 | 11.6 to 8.8, 11.4 to 8.9, 12.0 to 9.4 |

One run each: at 60 frames a second 27.9 and 23.4 in 100 less. With the mouse going over the dialog, and without `EASE=2`, the same as before within 1.5 in 100. The fight
without a dialog, three runs: 1.018, 1.009 and 0.985 by the middle ratio, with `Screen.turn` at 0.6 ms in both.

`PanesEased.spec` has the bound: a dialog opens and closes in every frame though nobody pressed anything, stands with at most 11 passes in 60 frames, and has every frame while a key is held, right after it, and while something in it
turns by itself.

**Switch**: `Ease.MOST = 0` and 2, with a dialog open.

## Notes for whoever measures

- `tools/frame/pair.sh` runs the game's frames whole: `Pace` counts nothing then, and `Slow`, `Longer` and `Ease` stay where they are. `EASE=2` forces the step.
- In `tools/play`'s scripts `pass(n)` lets the server go on, and `play(n)` plays the client's frames. `tools/bases/client.txt` measures right after the landing, while the small map's picture is still made (below).
- `tests/roblox/ingame` has no server behind it: after some 11 seconds the client leaves the game, and what a spec sees then is the menu.

## What was looked at and isn't worth it

- **Bars, status icons and names over units and buildings**: under 0.1 ms of a frame of the crowd, all together (`tools/play`, `BY=function`).
- **The marks around the player's unit for enemies out of view** (`OverlayRenderer.drawTop`): 0.45 ms a frame in the crowd of some 20, 2 in 100, if they were gone altogether.
- **The small map's rows that nobody sees yet, slower**, and **fewer copies of its picture on a large map**: [arrive.md](arrive.md) and [overlays.md](overlays.md).
- **The letters of the chat as it fades** (`Letters.color`): 0.28 ms a frame at the most, and only for the seconds in which lines fade.

## What is left of the script

This is about the script's time alone. What Roblox takes to lay the interface out was found after it was written, and is at the top.

With `Ease` at 2 the whole interface, `Screen.turn`, is what follows (a container, interpreted, on `main` at 7e0c7883 with step 3). Another 5 in 100 of a frame would take half to four fifths of that away in the crowd,
and what remains is what a player reads and presses.

| | `Screen.turn`, ms | the frame, ms | in 100 |
|---|---|---|---|
| the crowd, 10 frames a second | 1.49 | 15.8 | 9 |
| the crowd, 30 | 0.67 | 11.2 | 6 |
| the fight, 30 | 0.61 | 6.7 | 9 |

What is dear still is a mouse that goes over a large dialog: 6.4 ms of 9.4 with the database, in each frame. That is what the player does at that moment, so it stays exact.
