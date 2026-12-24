# Lane: sixty

See [LANES.md](../LANES.md). The last 2 ms of the usual fight (Tower Defense, 121 units, 36 turrets, 911 by 416), so that a player has 60 frames a second in it. The lane owns
`roblox/client/Share` and `tools/frame/budget`. [pace.md](pace.md) has the frames in slices, which this builds on.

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

`roblox/client/Share`. When Roblox's frames come later than 58.5 a second, the game gives back as much of its 6 ms as they are late by, but keeps enough for 30 of its own frames a second. What moves glides on in each of Roblox's frames, as before.

- **It is found by trying.** What is given back stays only if frames are shorter for it by at least a third of that. If not, the game takes all of it again and tries again after 10 seconds, then 20, up to 160. So a client whose graphics card or screen is the limit isn't
  made worse for nothing.
- **Once there is room, it is taken back** by half a millisecond after 4 seconds on time. If frames are late for that, the next try comes after twice the time.
- **A press, a wheel or a finger that goes down or up has the whole budget** until the frame that hears it is over (`Pace.hurry`). So has whoever holds a block or plans in hand, or drags something, for as long (`Pace.eager`, `Slow.busy`). Who shoots holds a button too, and isn't dragging.
- **A mean says what a frame of the game's costs**, as one second can be a third off. A dearer second is believed at once, though, or the game had 27 frames a second and not 30 for some seconds as a fight began. The spec for that failed when this lane's first session ended, and it was the code that was
  wrong.
- Another world begins anew.

In turns, both at the same time on one machine, `main` first and then this:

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
- A press is heard after 9 to 11 ms on average, as before. What it does is seen after 42 to 44 ms, where it was 37 to 38, and at most after 54, where it was 56.

Only Studio can say whether frames there are shorter by what the script leaves. If they aren't, `Share` gives it all back after two to three seconds. To turn it off and on within one run, with `Share` from the client's own modules:

```lua
local on = Share.frame
Share.frame = function(self) self:forget() end   -- as main
Share.frame = on                                 -- as it is now
```

Turns of 12 seconds, each without its first 4: it looks at frames for a second at a time, and begins anew in each turn. In a made-up game that gave 53.2 and 59.3 frames a second in each of three rounds.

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

1. **Studio's answer to slice 1** ([#620](https://github.com/Jlore-Studios/Rodustry/pull/620)). If `spared` goes back to 0 there, frames aren't shorter for less script, and it should be closed.
2. Nothing else that was found is worth a slice.
