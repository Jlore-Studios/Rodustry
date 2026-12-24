# Lane: sixty

See [LANES.md](../LANES.md). The last 2 ms of the usual fight (Tower Defense, 121 units, 36 turrets, 911 by 416), so that a player has 60 frames a second in it. The lane owns
`roblox/client/Share`, `tools/frame/budget` and `tools/frame/share`. [pace.md](pace.md) has the frames in slices, which this builds on.

Where it began, in Studio on 2026-12-24: 53.1 frames a second, 18.8 ms each, of which our script had 6.1 and Roblox's render thread 11.6.

## The budget

`BUDGET=1` says what each frame of a player did, with the game's frames and Roblox's held apart, since Pace spreads the ones over the others:

```sh
. tools/env.sh
sh tools/sprites/run.sh                        # once
BUDGET=1 FRAME=1 FPS=real VSYNC=0 PACE=6 SLOW=1 ROBLOX=12.5 MODE=towerDefense WINDOW=911x416 sh tools/play/run.sh tools/play/fight.txt
LIST=1                                         # with it: each of Roblox's frames on a line of its own
```

- `SLOW=1` times this container and has the script take what it does on the laptop. `SPEED` is a guess that is wrong on the next container: this one was twice as fast as the one before it.
- `ROBLOX` is what Roblox takes of a frame. 12.5 has `main` at 55 to 56 frames a second here, near Studio's 53.
- The clock of a stage stands while the game's frame waits for Roblox's next one.

On `main` at `38a0ef95`, 18 seconds of the fight:

| the game's frame | how many a second | ms each | ms of each of Roblox's frames |
|---|---|---|---|
| draws the world | 25.1 | 6.3 | 2.8 |
| lets it rest, with the interface | 20.9 | 4.0 | 1.5 |
| draws the world, with the interface | 4.1 | 7.8 | 0.6 |
| lets it rest | 4.0 | 3.2 | 0.2 |
| **all** | **54.1** | | **5.2** |

What glides (`Stage.between`) is 0.1 to 0.2 ms more.

**So the game had 54 of its own frames a second, 29 of them with a new picture, while Roblox's came late for it.** Pace gives the game 6 ms of each frame whether it needs them or not, and the next of its frames begins as soon as one is over.
That is the waste, and not a stage.

**About Studio's times by stage**: `Groups.draw` 3.6 ms and `updateEntities` 5.3 there are 1.4 and 2.1 in this model, while `WorldView.show`, `glide` and `Screen` are alike. The first two have places inside at which the game's frame waits for
Roblox's next one, and the others have none. So a clock around those in Studio most likely counts the waiting too. That is a guess from these numbers. Who asks Studio again should take `app.pace.cost`, which counts the slices alone.

## Slice 1: a late client gives the game less of each frame

`roblox/client/Share`. When Roblox's frames come later than 58.5 a second, the game gives back as much of its 6 ms as they are late by, but keeps enough for 30 of its own frames a second on average. What moves glides on in each of Roblox's frames, as before.

- **It is found by trying.** What is given back stays only if frames are shorter for it by at least a third of that. If not, the game takes all of it again and tries again after 10 seconds, then 20, up to 160. So a client whose graphics card or screen is the limit isn't
  made worse for nothing.
- **Once there is room, it is taken back** by half a millisecond after 4 seconds on time. If frames are late for that, the next try comes after twice the time.
- **A press, a wheel or a finger that goes down or up has the whole budget** until the frame that hears it is over (`Pace.hurry`). So has whoever holds a block or plans in hand, or drags something, for as long (`Pace.eager`, `Slow.busy`). Who shoots holds a button too, and isn't dragging.
- **A mean of 4 seconds says what a frame of the game's costs**, since costs jump (4 to 17 ms in Studio). Half a second that is more than 15 in 100 dearer is believed at once, or the game had 27 frames a second and not 30 as a fight began. It doesn't stay in the mean, though: see below.
- **One long frame isn't a late client.** A frame counts for 1.5 times the middle one of its half second at most, and two half seconds in a row have to be late before the first is given back.
- Another world begins anew.

In turns, both at the same time on one machine, `main` first and then this. (The first version of `Share`; the second has a section of its own below.)

| | frames a second | the game's frames a second | script, ms a frame | 95 in 100 within, ms | the game's clock |
|---|---|---|---|---|---|
| the fight, `ROBLOX=12.5` | 55.2, 55.9, 55.2 | 52, 53, 51 | 5.5, 5.3, 5.5 | 6.6, 6.5, 6.8 | 1.00 |
| | **59.8, 59.8, 59.6** | 36, 35, 38 | **3.7, 3.7, 4.0** | 5.2, 5.1, 5.5 | 1.00, 1.00, 0.99 |
| time to spare, `ROBLOX=6` | 60.5, 60.5 | 56, 58 | 5.5, 5.2 | 6.6, 6.6 | 1.00 |
| | 60.5, 60.9 | 55, 55 | 5.7, 4.9 | 7.0, 6.4 | 1.00 |
| a slow phone, `SLOW=3 ROBLOX=8` | 56.5, 57.7 | 17, 17 | 8.6, 7.9 | 15.7, 13.5 | 1.00, 0.98 |
| | 55.9, 58.2 | 17, 17 | 8.9, 7.6 | 15.2, 13.5 | 0.99 |
| 400 units (`tools/crowds/wave.txt`), `ROBLOX=13` | 50.5, 51.3 | 18, 18 | 6.8, 6.5 | 10.0, 8.1 | 0.98, 1.00 |
| | 50.2, 51.5 | 17, 18 | 6.9, 6.4 | 10.3, 7.9 | 1.01, 1.00 |

The phone and the crowd have fewer than 30 of the game's frames a second already, so there is nothing to give back there.

`lune run tools/frame/pace`, a made-up game that costs the same each time, says the same: 55 frames a second become 60 where Roblox takes 12 ms, at a speed of 2 and more (the laptop is at some 2.3 there). **Every other row is as before, to the last digit**: who has time to spare, and who is so slow that the game has fewer than 30
frames a second already.

**What it costs:**

- The game has some 36 of its frames a second and not 53, so there are 18 to 20 new pictures of the world a second and not 29. Legs, turning turrets, effects and shots change that often. What moves still moves in every frame.
- Other units are shown some 85 ms late, where it was 50, and 24 px from where the server has them, where it was 23.
- A press costs nothing to tell: `tools/frame/share` has it heard after 16.0 ms on average and what it does seen after 61.2, where `main` has 16.1 and 61.9. **The line on presses in the summary of `FRAME=1` says otherwise** (heard after 16 to 18 ms and seen after 56 to 62, where `main` has 9 to 10 and 41 to 42):
  that is worked out from how far apart the game's frames are, for a press that the game doesn't know of. A mouse that moves without a button is such a one.

To turn it off and on within one run, with `Share` from the client's own modules:

```lua
local on = Share.frame
Share.frame = function(self) self:forget() end   -- as main
Share.frame = on                                 -- as it is now
```

Turns of 12 seconds, each without its first 4: it begins anew in each turn.

### What Studio said, and the second version

911x416, on 2026-12-24, turns of 12 seconds within one run, the first 4 of each left out, with the first version:

| | frames a second | script, ms | render thread, ms | 95 and 99 in 100 within, ms | draw calls | given back, ms |
|---|---|---|---|---|---|---|
| the usual fight, off | 51.7 | 6.18 | 11.93 | 23.4, 26.0 | 325 | 0 |
| on | **56.2** | 5.36 | 11.06 | 21.8, 24.4 | 311 | 0.92 |
| sector 27's core, off | 60.0 | | | | | 0 |
| on | 59.7 | | | | | 0.36, once 2.54 |
| its crowded spot, off | 55.1 | 6.07 | | 99: 23.4 | | 0 |
| on | **58.3** | 5.12 | | 99: 21.5 | | |

**So frames there are shorter for less script**, the render thread's part too: 1.5 ms of a frame for 0.92 given back. Two things were asked.

**Why did it give back 2.54 ms at the core, which has 60 anyway?** One long frame made the mean of its second late, and that one second was enough. From then on it took back half a millisecond at a time, every 4 seconds, and the next long frame came before it was at 0. Now it takes two half seconds in a row, and a long frame hardly counts.

**Could it give back more in the fight?** `lune run tools/frame/share [folder ...]` is a made-up game with frames as uneven as Studio's, ten runs of two minutes for each row:

| | `main` | the first version | the second |
|---|---|---|---|
| the usual fight | 51.0 | 53.4, 0.89 ms given back | 53.6, 0.98 ms |
| the same, costs jump by 40 in 100 | 51.2 | 52.9, 0.69 ms | 53.0, 0.75 ms |
| time to spare, a long frame every 12 s | 59.7 | 59.7, **2.45 ms** | 59.7, **0** |
| a fight begins there, its 1st, 2nd and 8th second | 50.4, 50.9, 50.9 | 56.8, 55.0, 54.0 | 51.1, 53.6, 55.0 |

- **Little more, and the mean isn't why: 30 of the game's frames a second are.** With `Share.GAP` at 1/27 the usual fight has 55.0 frames a second (1.51 ms given back), at 1/25 56.0 (1.93), at 1/20 57.5 (2.75), for 28, 26 and 22 of the game's and not 31. That is 14, 13 and 11 new pictures of the world a second, and legs and turrets would step. It stays at 30.
- **Not sooner either.** The first version was only quicker as a fight began since it had already given back what it shouldn't have at the core. From nothing, both take a second.
- **A dear half second mustn't stay in the mean.** A try at this put it there: with costs that jump, 0.34 ms were given back and not 0.69. `Share.spec` has that now.
- A try that helped has the next doubt cost 10 seconds again, and not up to 160.
- When the game's frames become dearer by a fifth while it is late, it has 26 to 28 of them a second for some seconds, until the mean has it.

**Studio with the second version** (`35d8cd07`), the same scenes and turns, on a somewhat faster machine, so compare only within a run:

| | frames a second | script, ms | render thread, ms | 95 and 99 in 100 within, ms | given back, ms |
|---|---|---|---|---|---|
| the usual fight, off | 54.0 | 6.07 | 11.34 | 22.0, 24.4 | 0 |
| on | **57.7** | 5.06 | 10.74 | 20.8, 23.4 | 1.20 |
| sector 27's core, off | 60.0 | | | 99: 21.9 | 0 |
| on | 60.0 | | | 99: 21.2 | 0.62, once 1.89 |
| its crowded spot, off | 54.2 | 6.07 | | 99: 23.0 | 0 |
| on | **59.3** | 4.65 | | 99: 21.4 | 1.65 |

- One of the four turns of the fight ended with nothing given back, when a frame of the game's cost 11.7 ms. That is the floor: 30 of those a second need 6.1 ms of each of Roblox's frames, and the budget is 6.
- **The core's 0.62 ms is left as it is.** Frames there are uneven (99 in 100 within 21.9 ms), so most likely two half seconds in a row are late now and then. In `tools/frame/share` with a core like that (`roblox = 11.6`) it is of use: 59.3 frames a second with it and 58.6 without. It also looks like more than it is, since the game doesn't use
  all of its 6 ms there: 2.63 ms given back took 0.53 off the script. Two simple changes were tried, and each fails a test of `Share.spec`: three late half seconds and not two (still 1.93 of the 2.63), and nothing given back by a game that doesn't use all it has (0, but 58.6 frames a second).

In the model of the client (`SLOW=1 ROBLOX=12.5`, two runs each, `main` and then this): 54.8, 54.5 and 59.3, 59.2 frames a second, script 5.7, 5.8 and 3.9, 4.0 ms, the game's clock 1.00. With time to spare (`ROBLOX=6`) all four runs have 60.0. The first and the second version next to each other: 59.0, 59.2 and 58.8, 58.8, so no gain there, where costs hardly jump.

Flying over the fight at 400 px a second (`ROBLOX=12.5`, two runs, `main` and then this), px off an even way on average: the camera 0.86, 0.81 and 0.68, 1.02, the player's own unit 2.28, 2.28 and 2.01, 2.44. So both go as evenly as before. There the
fight is mostly out of view and little is late: 59.0, 58.3 frames a second and 59.5, 60.0.

## Looked at and left

The bar for a slice is half a millisecond of a frame, script and render thread together.

- **The script is flat.** By function (`BY=function FPS=60`, 15 ms a whole frame with the profile on), the largest by its own time are `SpriteFrame.draw` 0.94 ms, 6 in 100, then `UnitSteps.step` 0.53, `EntityGroup.update` 0.46, `DrawList.draw` 0.42 and `Breaks.beside` 0.35, which makes sheets
  and ends with them. With what they call: a picture of the entities 3.1, the units' steps 1.6, `SpriteFrame.draw` 1.8, turrets' updates 0.8 and their drawing 0.8, legs 0.5. Nothing found is worked out twice between the game and the picture. For half a millisecond of one of Roblox's frames, a third or so of the drawing would have to go.
- **Sprites that needn't be there.** `tools/draws` has 411 parts in the view with the sheets made (994 before those), 369 with a Decal, none with a SurfaceGui and none with nothing to show, in some 209 draw calls. What is left is a sprite or two for a unit, a turret's base and top, effects of one sprite each, and the floor. [sheets.md](sheets.md)
  has what lies under others, which pays nothing.
- **Changes that Roblox is told**, in one of its frames on average, with this slice: 18 sizes, 12 parts of images, 9 colors and clearnesses. By [retained.md](retained.md)'s prices that is some 0.3 ms, and fewer pictures already make it less.

## For whoever works on this next

- `tools/sprites/run.sh` failed in a new container with "Could not find" for files that are there: Maven Central answers 404, and not 429, to who asked too much. Asking again made it worse, and Gradle remembers a file as missing. A script in `~/.gradle/init.d` that puts Google's mirror of Central,
  `https://maven-central.storage-download.googleapis.com/maven2/`, in its place built it at once.
- `Share.GAP` is the knob. If a player should see more than 18 new pictures a second in a fight, `1 / 36` gives some back. More than `1 / 30` isn't advised: legs and turrets would step.

## Next

1. **How keys and sliders feel** with [#620](https://github.com/Jlore-Studios/Rodustry/pull/620), which nobody has tried: hold a key to fly, drag a slider in the settings, build a line of conveyors.
2. Nothing else that was found is worth a slice.
